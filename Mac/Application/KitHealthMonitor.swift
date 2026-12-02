import Foundation
import IPAPatcherCore

/// 内置补丁底座（carrier kit）的健康状态。唯一权威来源：`KitHealthMonitor.health`。
enum KitHealth: Equatable {
    case checking
    case ready(revision: String)
    case failed(reason: String)
}

/// 启动时在后台校验一次内置底座（manifest + payload + 全部条目哈希）。
///
/// 并发模型：
/// - 校验是同步阻塞调用，放全局并发队列执行，绝不占用主线程；
/// - 结果以值类型回主 actor，`@Published` 只由主 actor 写入。
///
/// 生命周期：随 App 启动触发一次（`startIfNeeded` 幂等），无定时器、无订阅、无外部句柄。
@MainActor
final class KitHealthMonitor: ObservableObject {
    @Published private(set) var health: KitHealth = .checking

    private var didStart = false

    func startIfNeeded() {
        guard !didStart else { return }
        didStart = true

        Task { [weak self] in
            let result = await Self.probe()
            guard let self else { return }
            switch result {
            case .success(let kit):
                self.health = .ready(revision: kit.manifest.revision)
            case .failure(let error):
                self.health = .failed(reason: error.localizedDescription)
            }
        }
    }

    private nonisolated static func probe() async -> Result<VerifiedPatchKit, Error> {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                do {
                    let engine = try IPAPatcherEngine.builtInDefault()
                    guard let kit = try engine.verifyConfiguredKits().first else {
                        continuation.resume(
                            returning: .failure(PatchError.missingBuiltInKit("未在资源包中找到内置补丁组件"))
                        )
                        return
                    }
                    continuation.resume(returning: .success(kit))
                } catch {
                    continuation.resume(returning: .failure(error))
                }
            }
        }
    }
}
