import IPAPatcherCore
import SwiftUI

/// 成功卡片：成品信息、关键指标、定位按钮。
struct MacResultCard: View {
    let commit: PatchCommit
    let onReveal: () -> Void
    let onReset: () -> Void

    private var result: PatchExecutionResult { commit.result }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            header
            pathRow
            metricsGrid
            nextStepHint
            actions
        }
        .padding(20)
        .appCard(cornerRadius: 22)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            IconBadge(systemName: "checkmark.seal.fill", color: .green, size: 42)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("打包完成")
                        .font(.headline)
                    StatusPill(text: result.adaptationMode.badgeTitle, color: .green)
                }
                Text("成品已通过完整性校验，可直接用于签名安装。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
    }

    private var pathRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "doc.badge.checkmark")
                .foregroundStyle(.green)
            Text(commit.savedAt.path)
                .font(.caption.monospaced())
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.green.opacity(0.10))
        )
    }

    private var metricsGrid: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
            spacing: 10
        ) {
            metric(icon: "internaldrive", title: "安装包大小", value: byteText(result.outputBytes))
            metric(icon: "clock", title: "处理耗时", value: String(format: "%.1f 秒", result.durationSeconds))
            metric(icon: "tag", title: "游戏版本", value: "\(result.hostProfile.version) (\(result.hostProfile.build))")
            metric(icon: "app.badge", title: "桌面图标", value: result.appliedCustomBiliIcons ? "B 服图标" : "保留原版")
        }
    }

    private func metric(icon: String, title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.appTertiaryFill.opacity(0.7))
        )
    }

    private var nextStepHint: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "hand.tap.fill")
                .font(.subheadline)
                .foregroundStyle(AppTheme.brandCyan)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text("下一步")
                    .font(.caption.weight(.semibold))
                Text("把生成的 IPA 导入 SideStore 签名安装到 iPhone，打开游戏后在启动页点右上角按钮切到「B服」登录。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(AppTheme.brandCyan.opacity(0.09))
        )
    }

    private var actions: some View {
        VStack(spacing: 10) {
            Button(action: onReveal) {
                Label("在 Finder 中显示", systemImage: "folder")
            }
            .buttonStyle(AppPrimaryButtonStyle())

            Button(action: onReset) {
                Text("处理另一个安装包")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 2)
            }
        }
    }

    private func byteText(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(min(bytes, UInt64(Int64.max))), countStyle: .file)
    }
}

/// 失败卡片：标题、原因、不兼容清单、诊断详情、重试入口。
struct MacFailureCard: View {
    let failure: PatchFailure
    let onRetry: () -> Void
    let onReset: () -> Void
    let onCopyDiagnostics: () -> Void

    @State private var showDetail = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            Text(failure.message)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)

            if !failure.mismatches.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(failure.mismatches, id: \.self) { item in
                        HStack(alignment: .top, spacing: 6) {
                            Text("•")
                            Text(item)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.orange.opacity(0.10))
                )
            }

            DisclosureGroup("查看技术诊断详情", isExpanded: $showDetail) {
                Text(failure.detail)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.appTertiaryFill.opacity(0.7))
                    )
                    .padding(.top, 6)
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)

            VStack(spacing: 10) {
                Button(action: onRetry) {
                    Label("重新选择砸壳 IPA", systemImage: "doc.badge.plus")
                }
                .buttonStyle(AppPrimaryButtonStyle())

                HStack(spacing: 10) {
                    Button(action: onCopyDiagnostics) {
                        Label("复制诊断信息", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(AppSecondaryButtonStyle(compact: true))

                    Button(action: onReset) {
                        Label("返回首页", systemImage: "house")
                    }
                    .buttonStyle(AppSecondaryButtonStyle(tint: .secondary, compact: true))
                }
            }
        }
        .padding(20)
        .appCard(cornerRadius: 22)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            IconBadge(systemName: "xmark.octagon.fill", color: .red, size: 42)
            VStack(alignment: .leading, spacing: 4) {
                Text(failure.title)
                    .font(.headline)
                Text(failure.fileName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
        }
    }
}

/// 取消卡片。
struct MacCancelledCard: View {
    let fileName: String
    let onReset: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                IconBadge(systemName: "stop.circle.fill", color: .secondary, size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text("已取消打包")
                        .font(.headline)
                    Text(fileName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 0)
            }

            Text("未完成的临时文件已由引擎清理，原游戏包没有受到影响。")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Button(action: onReset) {
                Text("返回首页")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .appCard(cornerRadius: 22)
    }
}
