import AppKit
import UniformTypeIdentifiers

/// 系统文件面板封装（主线程使用）。
///
/// 全部使用 `runModal()`：面板是模态的，调用点就在主 actor 上，
/// 不引入额外状态；面板关闭后对象立即释放。
@MainActor
enum FilePanels {
    static func chooseIPA(startingAt directory: URL?) -> URL? {
        let panel = NSOpenPanel()
        panel.title = "选择砸壳 IPA"
        panel.message = "选择已砸壳的《明日方舟》官服 IPA，原文件不会被修改。"
        panel.prompt = "选择"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.resolvesAliases = true
        if let ipa = UTType(filenameExtension: "ipa") {
            panel.allowedContentTypes = [ipa]
        }
        if let directory {
            panel.directoryURL = directory
        }
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func chooseDirectory(
        title: String,
        message: String,
        prompt: String,
        startingAt directory: URL?
    ) -> URL? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.message = message
        panel.prompt = prompt
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        if let directory {
            panel.directoryURL = directory
        }
        return panel.runModal() == .OK ? panel.url : nil
    }
}
