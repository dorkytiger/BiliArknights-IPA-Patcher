import AppKit
import Foundation
import IPAPatcherCore

/// 打包任务的唯一权威状态机（主 actor）。
///
/// 职责：
/// - 校验外部输入 → 组装 `PatchJob` → 驱动 `PatchRunner` → 把事件映射成 `PatchPhase`；
/// - 维护保存目录、图标选项等用户意图；
/// - 把引擎错误翻译成带中文文案的展示态（文案取自 `PatchError`，与 iOS 版一致）。
///
/// 并发：主 actor 上只做状态迁移与 UI 值更新；所有阻塞工作都在 `PatchRunner` 的 actor 上。
@MainActor
final class PatchCoordinator: ObservableObject {
    static let applyBiliIconsKey = "ArknightsPatcher.applyCustomBiliIcons"

    @Published private(set) var phase: PatchPhase = .idle
    @Published private(set) var destinationDirectory: URL
    /// 一次性提示（例如"当前任务进行中"），由用户关闭或下次操作时清空。
    @Published private(set) var notice: String?

    @Published var applyBiliIcons: Bool {
        didSet { UserDefaults.standard.set(applyBiliIcons, forKey: Self.applyBiliIconsKey) }
    }

    private let runner = PatchRunner()
    private var consumeTask: Task<Void, Never>?
    private var activeJob: PatchJob?
    /// 用户是否在本次会话中显式改过保存目录；未改过时跟随源文件所在目录。
    private var hasCustomDestination = false

    init(initialDestination: URL? = nil) {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Self.applyBiliIconsKey) != nil {
            applyBiliIcons = defaults.bool(forKey: Self.applyBiliIconsKey)
        } else {
            applyBiliIcons = true
        }
        destinationDirectory = initialDestination ?? Self.defaultDestination()
    }

    // MARK: - 用户意图

    func chooseSource() {
        guard !phase.isRunning else {
            notice = "当前正在处理另一个安装包，请等待完成或取消后再试。"
            return
        }
        let startDirectory = phase.exportedSourceDirectory ?? destinationDirectory
        guard let url = FilePanels.chooseIPA(startingAt: startDirectory) else { return }
        start(with: url)
    }

    func start(with sourceURL: URL) {
        guard case .idle = phase else {
            notice = "当前正在处理另一个安装包，请等待完成或取消后再试。"
            return
        }
        notice = nil

        let fileName = sourceURL.lastPathComponent
        Diagnostics.lifecycle.info("start request: \(fileName, privacy: .private)")

        do {
            try IPAInputValidator.validate(sourceURL)
        } catch {
            transition(to: .failed(failure(from: error, fileName: fileName, host: nil)))
            return
        }

        if !hasCustomDestination {
            destinationDirectory = sourceURL.deletingLastPathComponent()
        }
        guard Self.isWritableDirectory(destinationDirectory) else {
            transition(to: .failed(PatchFailure(
                fileName: fileName,
                host: nil,
                title: "无法写入保存目录",
                message: "「\(destinationDirectory.path)」不可写。请换一个保存位置后重试。",
                detail: "destination not writable: \(destinationDirectory.path)"
            )))
            return
        }

        let job = PatchJob(
            sourceURL: sourceURL,
            destinationDirectory: destinationDirectory,
            options: PatchOptions(
                applyCustomBiliIcons: applyBiliIcons,
                enableAutoAdaptation: true
            ),
            overwriteExistingOutput: false
        )
        begin(job: job)
    }

    func cancel() {
        guard case .running(let running) = phase else { return }
        consumeTask?.cancel()
        consumeTask = nil
        Task { await runner.cancel() }
        transition(to: .cancelled(fileName: running.fileName))
        activeJob = nil
        Diagnostics.lifecycle.info("cancelled by user")
    }

    /// 退出应用前调用：取消在途任务并等待引擎清理完成。
    func cancelAndWait() async {
        guard case .running = phase else { return }
        cancel()
        await runner.waitForCompletion()
    }

    func reset() {
        guard !phase.isRunning else { return }
        transition(to: .idle)
        activeJob = nil
    }

    func changeDestination() {
        guard !phase.isRunning else { return }
        guard let url = FilePanels.chooseDirectory(
            title: "选择保存位置",
            message: "补丁成品会写入这个目录，文件名由游戏版本自动决定。",
            prompt: "使用此目录",
            startingAt: destinationDirectory
        ) else { return }
        destinationDirectory = url
        hasCustomDestination = true
    }

    func revealOutput() {
        guard case .finished(let commit) = phase else { return }
        SystemActions.reveal(commit.savedAt)
    }

    func dismissNotice() {
        notice = nil
    }

    // MARK: - 流水线驱动

    private func begin(job: PatchJob) {
        activeJob = job
        let sourceSize = (try? job.sourceURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(UInt64.init) ?? 0
        transition(to: .running(RunningPatch(
            fileName: job.sourceURL.lastPathComponent,
            fileSize: sourceSize,
            host: nil,
            progress: PatchProgress(
                stage: .verifyingKit,
                fractionCompleted: 0,
                detailMessage: "正在准备打包环境…"
            )
        )))

        consumeTask?.cancel()
        consumeTask = Task { [weak self] in
            guard let self else { return }
            let stream = await self.runner.start(job)
            do {
                for try await event in stream {
                    self.handle(event)
                }
                self.finishIfStillRunning()
            } catch is CancellationError {
                self.finishIfStillRunning()
            } catch {
                self.handleFailure(error)
            }
        }
    }

    private func handle(_ event: PatchEvent) {
        switch event {
        case .progress(let progress, let host):
            guard case .running(var running) = phase else { return }
            running.progress = progress
            if let host {
                running.host = host
            }
            phase = .running(running)

        case .incompatible(let report):
            guard case .running(let running) = phase else { return }
            transition(to: .failed(failure(from: report, fileName: running.fileName, host: running.host)))
            activeJob = nil

        case .committed(let commit):
            guard case .running = phase else { return }
            transition(to: .finished(commit))
            activeJob = nil
            Diagnostics.lifecycle.info("finished \(commit.result.outputBytes, privacy: .public) bytes")
        }
    }

    private func handleFailure(_ error: Error) {
        guard case .running(let running) = phase else { return }

        // 目标已存在：不静默覆盖，明确询问后再以覆盖模式重跑（重跑只重复读取，不产生半截文件）。
        if let patchError = error as? PatchError, case .outputAlreadyExists(let path) = patchError {
            let name = URL(fileURLWithPath: path).lastPathComponent
            guard let job = activeJob else { return }
            if confirmReplace(name: name) {
                transition(to: .idle)
                begin(job: job.withOverwrite(true))
            } else {
                transition(to: .cancelled(fileName: running.fileName))
                activeJob = nil
            }
            return
        }

        transition(to: .failed(failure(from: error, fileName: running.fileName, host: running.host)))
        activeJob = nil
    }

    /// 流结束但没有终态事件：说明流水线异常退出（不应发生），按失败处理并保留诊断。
    private func finishIfStillRunning() {
        guard case .running(let running) = phase else { return }
        transition(to: .failed(PatchFailure(
            fileName: running.fileName,
            host: running.host,
            title: "打包流程意外结束",
            message: "流水线没有返回结果。请重试；若反复出现，请复制诊断信息反馈。",
            detail: "event stream finished without a terminal event"
        )))
        activeJob = nil
    }

    // MARK: - 辅助

    private func transition(to next: PatchPhase) {
        guard phase.canTransition(to: next) else {
            // 非法迁移是缺陷信号：记录并保持当前状态（fail-safe），不崩溃、不覆盖用户可见状态。
            Diagnostics.lifecycle.error("illegal transition \(String(describing: self.phase), privacy: .public) → \(String(describing: next), privacy: .public)")
            assertionFailure("illegal phase transition")
            return
        }
        phase = next
    }

    private func failure(from report: IncompatibilityReport, fileName: String, host: HostIPAProfile?) -> PatchFailure {
        let mismatches = report.mismatches.map { "\($0.fieldLabel)：期望 \($0.expected)，实际 \($0.actual)" }
        var detail = report.summaryText
        if let reason = report.autoAdaptationFailureReason {
            detail += "\n自动适配原因：\(reason)"
        }
        if !mismatches.isEmpty {
            detail += "\n" + mismatches.joined(separator: "\n")
        }
        return PatchFailure(
            fileName: fileName,
            host: host,
            title: "当前游戏版本暂不兼容",
            message: report.summaryText,
            detail: detail,
            mismatches: mismatches
        )
    }

    private func failure(from error: Error, fileName: String, host: HostIPAProfile?) -> PatchFailure {
        if let patchError = error as? PatchError {
            return PatchFailure(
                fileName: fileName,
                host: host,
                title: patchError.userTitle,
                message: patchError.localizedDescription,
                detail: String(describing: patchError)
            )
        }
        if let inputError = error as? IPAInputError {
            return PatchFailure(
                fileName: fileName,
                host: host,
                title: "无法使用这个文件",
                message: inputError.localizedDescription,
                detail: String(describing: inputError)
            )
        }
        return PatchFailure(
            fileName: fileName,
            host: host,
            title: "处理过程中发生错误",
            message: error.localizedDescription,
            detail: String(describing: error)
        )
    }

    private func confirmReplace(name: String) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "目标目录已存在同名成品"
        alert.informativeText = "「\(name)」已存在。替换会删除旧文件，是否继续？"
        alert.addButton(withTitle: "替换")
        alert.addButton(withTitle: "取消")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private static func defaultDestination() -> URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
    }

    private static func isWritableDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return false
        }
        return FileManager.default.isWritableFile(atPath: url.path)
    }
}

extension PatchPhase {
    /// 失败/取消后"重选文件"时，文件面板的起始目录。
    var exportedSourceDirectory: URL? {
        switch self {
        case .finished(let commit):
            return commit.savedAt.deletingLastPathComponent()
        default:
            return nil
        }
    }
}
