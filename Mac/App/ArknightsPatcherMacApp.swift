import SwiftUI

@main
struct ArknightsPatcherMacApp: App {
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    @StateObject private var kitHealth = KitHealthMonitor()

    var body: some Scene {
        WindowGroup("方舟补丁工具") {
            MacRootView()
                .environmentObject(kitHealth)
                .environmentObject(appDelegate.coordinator)
                .frame(minWidth: MacLayout.minWindowWidth, minHeight: MacLayout.minWindowHeight)
                .task { kitHealth.startIfNeeded() }
        }
        .defaultSize(width: MacLayout.idealWindowWidth, height: MacLayout.idealWindowHeight)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("选择砸壳 IPA…") {
                    appDelegate.coordinator.chooseSource()
                }
                .keyboardShortcut("o", modifiers: .command)

                Button("取消处理") {
                    appDelegate.coordinator.cancel()
                }
                .keyboardShortcut(".", modifiers: .command)

                Divider()

                Button("在 Finder 中显示成品") {
                    appDelegate.coordinator.revealOutput()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            }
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
