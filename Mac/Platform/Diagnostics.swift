import Foundation
import IPAPatcherCore
import OSLog

/// 结构化日志入口。
///
/// 纪律：
/// - 只记录阶段、耗时、统计与错误类型，**不记录**用户完整路径与文件内容；
/// - 路径一律 `privacy: .private`，必要时只保留 `lastPathComponent`。
enum Diagnostics {
    private static let subsystem = "com.biios.arknights-patcher.mac"

    static let lifecycle = Logger(subsystem: subsystem, category: "lifecycle")
    static let pipeline = Logger(subsystem: subsystem, category: "pipeline")
    static let io = Logger(subsystem: subsystem, category: "io")
}
