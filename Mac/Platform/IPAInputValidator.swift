import Foundation

/// 输入文件校验错误（领域错误，带中文文案）。
enum IPAInputError: LocalizedError, Equatable {
    case notAnIPA(pathExtension: String)
    case missingFile
    case notRegularFile
    case emptyFile
    case unreadable

    var errorDescription: String? {
        switch self {
        case .notAnIPA(let ext):
            let shown = ext.isEmpty ? "无扩展名" : ".\(ext)"
            return "所选文件不是 .ipa 安装包（扩展名：\(shown)）。请选择已砸壳的《明日方舟》官服 IPA。"
        case .missingFile:
            return "文件不存在，可能已被移动或删除。"
        case .notRegularFile:
            return "所选路径不是普通文件。"
        case .emptyFile:
            return "文件大小为 0，可能下载未完成。"
        case .unreadable:
            return "没有读取该文件的权限。"
        }
    }
}

/// 纯函数式输入校验：不依赖 SwiftUI/AppKit，可直接单测。
///
/// 契约：一切来自拖放、打开面板、文件关联的路径都是**外部输入**，
/// 进入流水线前必须在这里完成类型、存在性、可读性校验。
enum IPAInputValidator {
    static func validate(_ url: URL, fileManager: FileManager = .default) throws {
        let ext = url.pathExtension.lowercased()
        guard ext == "ipa" else {
            throw IPAInputError.notAnIPA(pathExtension: ext)
        }

        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            throw IPAInputError.missingFile
        }
        guard !isDirectory.boolValue else {
            throw IPAInputError.notRegularFile
        }

        let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        if let isRegular = values?.isRegularFile, isRegular == false {
            throw IPAInputError.notRegularFile
        }
        if let size = values?.fileSize, size == 0 {
            throw IPAInputError.emptyFile
        }

        guard fileManager.isReadableFile(atPath: url.path) else {
            throw IPAInputError.unreadable
        }
    }
}
