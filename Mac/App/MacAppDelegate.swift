import AppKit

/// macOS 应用生命周期入口（AppKit 侧）。
///
/// 职责边界：
/// - 只处理"进程级"事件：窗口关完即退出、安全状态恢复。
/// - 不持有任何打包状态；打包状态唯一权威在 `PatchCoordinator`。
/// - 退出前取消在途任务的逻辑在 M2 接入 `PatchCoordinator` 后实现，见 `applicationWillTerminate`。
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }
}
