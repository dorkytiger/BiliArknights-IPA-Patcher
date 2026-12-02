import Foundation
import IPAPatcherCore

/// 任务级状态机的展示态（单一权威：`PatchCoordinator.phase`）。
///
/// 合法迁移（其余一律拒绝）：
/// ```
/// idle ──▶ running ──▶ finished
///                    ├─▶ failed
///                    └─▶ cancelled
/// 终态 ──▶ idle（用户重置）
/// ```
/// 不变量：
/// 1. 任何时刻最多一个 `running`；
/// 2. 终态不可直接跳到 `running`，必须先回到 `idle`（防止旧任务的回调污染新任务）；
/// 3. `finished` / `failed` / `cancelled` 都表示任务已经不再持有任何资源。
enum PatchPhase: Equatable {
    case idle
    case running(RunningPatch)
    case finished(PatchCommit)
    case failed(PatchFailure)
    case cancelled(fileName: String)

    var isTerminal: Bool {
        switch self {
        case .idle, .running: return false
        case .finished, .failed, .cancelled: return true
        }
    }

    var isRunning: Bool {
        if case .running = self { return true }
        return false
    }

    /// 状态迁移表。集中在此处，便于单测穷举，避免散落在视图里的隐式布尔判断。
    func canTransition(to next: PatchPhase) -> Bool {
        switch self {
        case .idle:
            return next.isRunning
        case .running:
            switch next {
            case .finished, .failed, .cancelled: return true
            default: return false
            }
        case .finished, .failed, .cancelled:
            if case .idle = next { return true }
            return false
        }
    }
}

/// 进行中的任务展示态。
struct RunningPatch: Equatable {
    let fileName: String
    let fileSize: UInt64
    var host: HostIPAProfile?
    var progress: PatchProgress

    init(fileName: String, fileSize: UInt64, host: HostIPAProfile?, progress: PatchProgress) {
        self.fileName = fileName
        self.fileSize = fileSize
        self.host = host
        self.progress = progress
    }
}

/// 失败展示态：标题 + 原因 + 技术详情 + 可选的不兼容条目。
///
/// 文案来源统一为 `PatchError.userTitle` / `errorDescription`，避免 Mac 与 iOS 两套措辞。
struct PatchFailure: Equatable {
    let fileName: String
    let host: HostIPAProfile?
    let title: String
    let message: String
    let detail: String
    /// 不兼容清单（`fieldLabel` / `expected` / `actual`），非不兼容失败时为空。
    let mismatches: [String]

    init(
        fileName: String,
        host: HostIPAProfile?,
        title: String,
        message: String,
        detail: String,
        mismatches: [String] = []
    ) {
        self.fileName = fileName
        self.host = host
        self.title = title
        self.message = message
        self.detail = detail
        self.mismatches = mismatches
    }
}
