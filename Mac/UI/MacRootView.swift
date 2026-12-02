import IPAPatcherCore
import SwiftUI

/// 主窗口内容：根据 `PatchPhase` 切换五种状态卡片。
///
/// 三态齐备：进行中 / 成功 / 失败；另有取消态与空态（idle）。
struct MacRootView: View {
    @EnvironmentObject private var coordinator: PatchCoordinator
    @EnvironmentObject private var kitHealth: KitHealthMonitor

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 14) {
                    if let notice = coordinator.notice {
                        MacNoticeBanner(text: notice) { coordinator.dismissNotice() }
                    }

                    MacHeaderCard(kitHealth: kitHealth.health)

                    switch coordinator.phase {
                    case .idle:
                        MacDropCard(
                            applyBiliIcons: $coordinator.applyBiliIcons,
                            destination: coordinator.destinationDirectory,
                            isEnabled: kitIsReady,
                            onChooseSource: { coordinator.chooseSource() },
                            onChangeDestination: { coordinator.changeDestination() },
                            onDrop: { coordinator.start(with: $0) }
                        )

                    case .running(let running):
                        MacProgressCard(
                            running: running,
                            onCancel: { coordinator.cancel() }
                        )

                    case .finished(let commit):
                        MacResultCard(
                            commit: commit,
                            onReveal: { coordinator.revealOutput() },
                            onReset: { coordinator.reset() }
                        )

                    case .failed(let failure):
                        MacFailureCard(
                            failure: failure,
                            onRetry: { coordinator.reset(); coordinator.chooseSource() },
                            onReset: { coordinator.reset() },
                            onCopyDiagnostics: { SystemActions.copy(MacDiagnosticsReport.text(for: failure)) }
                        )

                    case .cancelled(let fileName):
                        MacCancelledCard(fileName: fileName) { coordinator.reset() }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .frame(maxWidth: MacLayout.contentMaxWidth)
                .frame(maxWidth: .infinity)
            }

            MacFooter()
        }
        .background(AppBackgroundView())
    }

    private var kitIsReady: Bool {
        if case .ready = kitHealth.health { return true }
        return false
    }
}

/// 顶部品牌卡：标题、离线说明、内置组件健康状态。
struct MacHeaderCard: View {
    let kitHealth: KitHealth

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 14) {
                RhodesEmblemIcon(size: 54)

                VStack(alignment: .leading, spacing: 4) {
                    Text("明日方舟 B 服补丁")
                        .font(.title3.weight(.bold))
                    Text("macOS 版 · 本机离线打包 · 不会改动原游戏包")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }

            kitStatusRow
        }
        .padding(20)
        .appCard(cornerRadius: 22)
    }

    private var kitStatusRow: some View {
        HStack(spacing: 8) {
            switch kitHealth {
            case .checking:
                ProgressView()
                    .controlSize(.mini)
                Text("正在校验内置补丁组件…")
            case .ready(let revision):
                Circle()
                    .fill(Color.green)
                    .frame(width: 7, height: 7)
                Text("补丁就绪 · \(revision)")
            case .failed(let reason):
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text("补丁组件异常：\(reason)")
                    .foregroundStyle(.orange)
            }

            Spacer(minLength: 0)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.appTertiaryFill)
        )
    }
}

/// 一次性提示条（例如"当前任务进行中"）。
struct MacNoticeBanner: View {
    let text: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(.orange)
                .padding(.top, 1)
            Text(text)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(action: onDismiss) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭提示")
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.orange.opacity(0.14))
        )
    }
}

/// 底部版本与提示。
struct MacFooter: View {
    var body: some View {
        HStack(spacing: 10) {
            Text("v\(MacAppInfo.version) (Build \(MacAppInfo.build))")
                .monospacedDigit()
            Spacer()
            Text("仅支持已砸壳 IPA · 出包后用 SideStore 等工具安装")
        }
        .font(.caption2)
        .foregroundStyle(.tertiary)
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
    }
}

enum MacAppInfo {
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
    }
}

/// 失败卡"复制诊断信息"的文本组装（不含用户完整路径与文件内容）。
enum MacDiagnosticsReport {
    static func text(for failure: PatchFailure) -> String {
        var lines: [String] = [
            "ArknightsPatcher macOS \(MacAppInfo.version) (Build \(MacAppInfo.build))",
            "系统：\(ProcessInfo.processInfo.operatingSystemVersionString)",
            "文件：\(failure.fileName)",
            "标题：\(failure.title)",
            "原因：\(failure.message)"
        ]
        if let host = failure.host {
            lines.append("宿主：\(host.bundleID) \(host.version)(\(host.build))")
        }
        if !failure.mismatches.isEmpty {
            lines.append("不兼容项：")
            lines.append(contentsOf: failure.mismatches.map { "  - \($0)" })
        }
        lines.append("详情：\(failure.detail)")
        return lines.joined(separator: "\n")
    }
}
