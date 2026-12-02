import Foundation
import IPAPatcherCore

/// 打包流水线执行者（actor）。
///
/// 并发契约：
/// - 执行上下文：actor 的执行器（非主线程）。引擎 API 是同步阻塞的，且单次调用会长达数十秒，
///   因此绝不能放在主线程；actor 同时保证"同一时刻只有一个流水线在跑"。
/// - 所有权：`task` 由本 actor 独占持有；`start` 会先取消旧任务再创建新任务。
/// - 通信：只通过 `AsyncThrowingStream<PatchEvent, Error>` 向调用方发送 `Sendable` 值，
///   缓冲策略 `bufferingNewest(1)` —— 消费慢时丢弃过时进度，天然背压，不会堆积事件。
/// - 取消：`cancel()` → `Task.cancel()` → 引擎在重打包/复核循环的检查点抛出 `CancellationError`，
///   并清理 `.partial` 文件（引擎内部 `abortAndRemove`）。
/// - 失败：引擎错误原样从流中抛出，由 `PatchCoordinator` 转成展示态，不做自动重试。
actor PatchRunner {
    private var task: Task<Void, Never>?

    /// 启动流水线。返回的事件流在被消费完或调用方取消后结束。
    func start(_ job: PatchJob) -> AsyncThrowingStream<PatchEvent, Error> {
        task?.cancel()
        task = nil

        let (stream, continuation) = AsyncThrowingStream<PatchEvent, Error>.makeStream(
            bufferingPolicy: .bufferingNewest(1)
        )
        continuation.onTermination = { [weak self] _ in
            Task { await self?.cancel() }
        }

        task = Task {
            do {
                try Self.execute(job) { event in
                    continuation.yield(event)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
            task = nil
        }

        return stream
    }

    /// 取消在途流水线（幂等）。
    func cancel() {
        task?.cancel()
        task = nil
    }

    /// 等待在途流水线彻底退出（含引擎清理 `.partial`）。
    ///
    /// 语义：`cancel()` 之后调用可确保退出前排空；无在途任务时立即返回。
    func waitForCompletion() async {
        let current = task
        _ = await current?.value
    }

    // MARK: - 流水线

    /// 同步流水线：校验底座 → 打开输入会话 → 识别宿主 → 匹配方案 → 磁盘预检 → 写盘 → 复核。
    ///
    /// 之所以是 `nonisolated static`：它不读写 actor 状态，纯粹执行一条直线流程，
    /// 由 `start` 创建的 actor 任务调用，从而保证串行且不占用主线程。
    private nonisolated static func execute(
        _ job: PatchJob,
        emit: @escaping @Sendable (PatchEvent) -> Void
    ) throws {
        let startedAt = Date()
        Diagnostics.pipeline.info("pipeline start: source=\(job.sourceURL.lastPathComponent, privacy: .private)")

        try Task.checkCancellation()

        emit(.progress(
            PatchProgress(stage: .verifyingKit, fractionCompleted: 0, detailMessage: "正在校验内置补丁组件…"),
            nil
        ))
        let engine = try IPAPatcherEngine.builtInDefault()
        let loadedKits = try engine.loadAndVerifyConfiguredKits { progress in
            emit(.progress(progress, nil))
        }
        let verifiedKits = loadedKits.map(\.verifiedKit)
        Diagnostics.pipeline.info("kit verified: \(verifiedKits.first?.manifest.revision ?? "none", privacy: .public)")

        try Task.checkCancellation()

        let session = try engine.openInputSession(at: job.sourceURL)
        emit(.progress(
            PatchProgress(stage: .inspectingHost, fractionCompleted: 0, detailMessage: "正在读取游戏安装包…"),
            nil
        ))
        let host = try engine.inspectHost(session: session) { progress in
            emit(.progress(progress, nil))
        }
        Diagnostics.pipeline.info("host: \(host.bundleID, privacy: .public) \(host.version, privacy: .public)(\(host.build, privacy: .public))")

        emit(.progress(
            PatchProgress(
                stage: .matchingCompatibility,
                fractionCompleted: 0.05,
                detailMessage: "已识别 \(host.displayName) \(host.version)（Build \(host.build)），正在匹配补丁方案…"
            ),
            host
        ))

        try Task.checkCancellation()

        let matchResult = try engine.matchCompatibility(
            for: host,
            verifiedKits: verifiedKits,
            options: job.options,
            sourceIPAURL: job.sourceURL,
            inputSession: session
        ) { progress in
            emit(.progress(progress, host))
        }

        guard case .matched(let configuration) = matchResult else {
            if case .incompatible(let report) = matchResult {
                Diagnostics.pipeline.error("incompatible host: \(report.summaryText, privacy: .public)")
                emit(.incompatible(report))
            }
            return
        }

        try DiskProbe.ensureSpace(at: job.destinationDirectory, sourceBytes: host.sourceFileSize)

        let filename = PatchApplicator.makeSafeExportFilename(
            version: host.version,
            build: host.build,
            applyCustomBiliIcons: job.options.applyCustomBiliIcons
        )
        let destination = job.destinationDirectory.appendingPathComponent(filename, isDirectory: false)

        // 只有用户显式授权覆盖时才删除旧成品；否则交给引擎以 outputAlreadyExists 失败，
        // 由上层弹出"替换？"确认，绝不静默覆盖用户文件。
        if job.overwriteExistingOutput, FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }

        let preloadedKit = loadedKits.first { $0.verifiedKit.profile == configuration.profile }
        let result = try engine.applyPatch(
            configuration: configuration,
            sourceIPAURL: job.sourceURL,
            workingDirectory: job.destinationDirectory,
            options: job.options,
            inputSession: session,
            preloadedKit: preloadedKit,
            overwriteExistingOutput: job.overwriteExistingOutput
        ) { progress in
            emit(.progress(progress, host))
        }

        Diagnostics.pipeline.info(
            "committed \(result.outputBytes, privacy: .public) bytes in \(String(format: "%.1f", Date().timeIntervalSince(startedAt)), privacy: .public)s"
        )
        emit(.committed(PatchCommit(result: result, savedAt: result.outputURL)))
    }
}
