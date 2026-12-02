import IPAPatcherCore
import SwiftUI

/// 主窗口根视图（M1 骨架版）。
///
/// 结构：顶部品牌卡 → 主体区域 → 底部版本信息。
/// 主体在 M3 会替换为：拖放区 / 选项 / 进度 / 结果 / 失败 五种状态卡片。
struct MacRootView: View {
    @EnvironmentObject private var kitHealth: KitHealthMonitor

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 14) {
                    headerCard
                    placeholderCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .frame(maxWidth: MacLayout.contentMaxWidth)
                .frame(maxWidth: .infinity)
            }

            footer
        }
        .background(AppBackgroundView())
    }

    private var headerCard: some View {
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
            switch kitHealth.health {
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

    private var placeholderCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "shippingbox")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(AppTheme.brandCyan)
            Text("打包界面接入中")
                .font(.headline)
            Text("拖放或选择砸壳 IPA 的入口将在下一阶段接入。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .appCard(cornerRadius: 22)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text("v\(Self.appVersion) (Build \(Self.appBuild))")
                .monospacedDigit()
            Spacer()
            Text("仅支持已砸壳 IPA")
        }
        .font(.caption2)
        .foregroundStyle(.tertiary)
        .padding(.horizontal, 22)
        .padding(.vertical, 12)
    }

    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    private static var appBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
    }
}
