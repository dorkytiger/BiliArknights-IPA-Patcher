import SwiftUI

@main
struct ArknightsPatcherMacApp: App {
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    @StateObject private var kitHealth = KitHealthMonitor()

    var body: some Scene {
        WindowGroup("方舟补丁工具") {
            MacRootView()
                .environmentObject(kitHealth)
                .frame(minWidth: MacLayout.minWindowWidth, minHeight: MacLayout.minWindowHeight)
                .task { kitHealth.startIfNeeded() }
        }
        .defaultSize(width: MacLayout.idealWindowWidth, height: MacLayout.idealWindowHeight)
        .windowResizability(.contentMinSize)
        .commands {
            // 新建文档语义不适用；后续里程碑在此挂"选择 IPA"等命令。
            CommandGroup(replacing: .newItem) {}
        }
    }
}

enum MacLayout {
    static let minWindowWidth: CGFloat = 560
    static let minWindowHeight: CGFloat = 520
    static let idealWindowWidth: CGFloat = 660
    static let idealWindowHeight: CGFloat = 760
    static let contentMaxWidth: CGFloat = 620
}
