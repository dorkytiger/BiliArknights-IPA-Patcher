import Foundation
import IPAPatcherCore

/// 一次打包请求（不可变值）。
///
/// 所有可变状态由 `PatchCoordinator` 持有；`PatchJob` 只描述"要做什么"，可安全跨线程传递。
struct PatchJob: Sendable, Equatable {
    let sourceURL: URL
    let destinationDirectory: URL
    let options: PatchOptions
    /// 目标目录中已存在同名成品时是否允许替换。
    /// 由用户在确认框中显式授权；默认 `false`，引擎会以 `outputAlreadyExists` 失败而不是静默覆盖。
    let overwriteExistingOutput: Bool

    func withOverwrite(_ overwrite: Bool) -> PatchJob {
        PatchJob(
            sourceURL: sourceURL,
            destinationDirectory: destinationDirectory,
            options: options,
            overwriteExistingOutput: overwrite
        )
    }
}

/// 流水线事件（值类型，跨 actor 传递的唯一通道）。
enum PatchEvent: Sendable {
    /// 阶段进度。`host` 在识别完成后随事件携带，供 UI 提前展示版本信息。
    case progress(PatchProgress, HostIPAProfile?)
    /// 宿主与补丁方案不兼容，流水线在此终止。
    case incompatible(IncompatibilityReport)
    /// 成品已写入并通过引擎复核。
    case committed(PatchCommit)
}

/// 一次成功出包的最终结果。
struct PatchCommit: Sendable, Equatable {
    let result: PatchExecutionResult
    /// 成品在磁盘上的真实位置（等于 `result.outputURL`，单独保留以避免 UI 层理解引擎字段语义）。
    let savedAt: URL
}
