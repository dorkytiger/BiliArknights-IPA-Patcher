import SwiftUI

/// 空态卡片：拖放区 + 打包设置 + 保存位置。
struct MacDropCard: View {
    @Binding var applyBiliIcons: Bool
    let destination: URL
    let isEnabled: Bool
    let onChooseSource: () -> Void
    let onChangeDestination: () -> Void
    let onDrop: (URL) -> Void

    @State private var isTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            dropZone
            MacOptionsSection(applyBiliIcons: $applyBiliIcons)
            destinationRow
        }
        .padding(20)
        .appCard(cornerRadius: 22)
    }

    private var dropZone: some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.down.doc")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(AppTheme.brandCyan)

            VStack(spacing: 3) {
                Text("拖入砸壳 IPA")
                    .font(.headline)
                Text("或点击下方按钮选择文件；原包不会被修改")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button(action: onChooseSource) {
                Label("选择砸壳 IPA", systemImage: "doc.badge.plus")
            }
            .buttonStyle(AppPrimaryButtonStyle(compact: true))
            .frame(maxWidth: 260)
            .disabled(!isEnabled)
            .padding(.top, 2)

            if !isEnabled {
                Text("内置补丁组件不可用，暂时无法打包")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isTargeted ? AppTheme.brandCyan.opacity(0.12) : Color.appTertiaryFill.opacity(0.6))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    isTargeted ? AppTheme.brandCyan : Color.secondary.opacity(0.3),
                    style: StrokeStyle(lineWidth: 1.5, dash: [7, 5])
                )
        )
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            onDrop(url)
            return true
        } isTargeted: { targeted in
            isTargeted = targeted
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("拖放区：拖入已砸壳的 IPA 文件")
    }

    private var destinationRow: some View {
        HStack(spacing: 10) {
            IconBadge(systemName: "folder", color: AppTheme.brandCyan, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text("保存到")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(destination.path)
                    .font(.caption.monospaced())
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 8)
            Button("更改…", action: onChangeDestination)
                .buttonStyle(.link)
                .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.appTertiaryFill.opacity(0.5))
        )
    }
}

/// 打包设置：桌面图标二选一。
struct MacOptionsSection: View {
    @Binding var applyBiliIcons: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("桌面图标")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                tile(
                    title: "B 服图标",
                    subtitle: "默认推荐",
                    showBadge: true,
                    isSelected: applyBiliIcons
                ) { applyBiliIcons = true }

                tile(
                    title: "保留原版",
                    subtitle: "维持原图标",
                    showBadge: false,
                    isSelected: !applyBiliIcons
                ) { applyBiliIcons = false }
            }

            Text(applyBiliIcons
                 ? "桌面显示带「B」角标的新图标，方便和官服区分"
                 : "保留游戏原本的桌面图标，不做额外修改")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func tile(
        title: String,
        subtitle: String,
        showBadge: Bool,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                iconPreview(showBadge: showBadge)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 2)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isSelected ? AppTheme.brandCyan : Color.appTertiaryLabel)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(isSelected ? AppTheme.brandCyan.opacity(0.10) : Color.appTertiaryFill.opacity(0.65))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(isSelected ? AppTheme.brandCyan.opacity(0.65) : .clear, lineWidth: 1.4)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func iconPreview(showBadge: Bool) -> some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [AppTheme.brandNavyStart, AppTheme.brandNavyEnd],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 32, height: 32)
                .overlay(
                    Image(systemName: "gamecontroller.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                )

            if showBadge {
                Text("B")
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 15, height: 15)
                    .background(
                        RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                            .fill(AppTheme.brandCyan)
                    )
                    .offset(x: 3, y: 3)
            }
        }
        .padding(.trailing, showBadge ? 2 : 0)
    }
}
