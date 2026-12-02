import AppKit

/// macOS 应用生命周期入口（AppKit 侧）。
///
/// 所有权：
/// - `coordinator` 由本 delegate 独占持有，是应用内唯一的打包状态权威；
///   SwiftUI 层通过 `environmentObject` 订阅它，而不是各自 new 一个。
/// - 文件关联（Finder 双击 / 拖到程序坞图标 / `open -a`）从 `application(_:open:)` 进入，
///   与界面里的"选择 IPA"走同一条 `start` 入口，行为一致。
///
/// 关闭语义：
/// - 关窗即退出（单窗口工具）；
/// - 退出时若有在途任务，必须先取消并等待引擎清理 `.partial`，再真正退出（terminateLater）。
@MainActor
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    let coordinator = PatchCoordinator()

    private var isTerminating = false

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first(where: { $0.pathExtension.lowercased() == "ipa" }) ?? urls.first else {
            return
        }
        coordinator.start(with: url)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard coordinator.phase.isRunning, !isTerminating else {
            return .terminateNow
        }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "正在打包"
        alert.informativeText = "退出会取消当前任务，并清理未完成的临时文件（原游戏包不受影响）。"
        alert.addButton(withTitle: "取消任务并退出")
        alert.addButton(withTitle: "继续打包")
        guard alert.runModal() == .alertFirstButtonReturn else {
            return .terminateCancel
        }

        isTerminating = true
        Task { @MainActor [coordinator] in
            await coordinator.cancelAndWait()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }
}
