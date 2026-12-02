import Foundation
import IPAPatcherCore

/// 磁盘空间预检。
///
/// 预算：源文件大小 + max(256 MB, 源文件 10%)。
/// 理由：引擎流式重打包只持有 `.partial` 输出，但目标卷仍需容纳完整成品。
/// 无法读取容量时按"未知即放行"处理，让引擎的 `insufficientDiskSpace` 作为第二道闸。
enum DiskProbe {
    static func ensureSpace(
        at directory: URL,
        sourceBytes: UInt64,
        fileManager: FileManager = .default
    ) throws {
        let values = try? directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let available = values?.volumeAvailableCapacityForImportantUsage, available > 0 else {
            return
        }

        let margin = max(256 * 1024 * 1024, sourceBytes / 10)
        let required = sourceBytes &+ margin
        if UInt64(available) < required {
            throw PatchError.insufficientDiskSpace(
                requiredBytes: required,
                availableBytes: UInt64(available)
            )
        }
    }
}
