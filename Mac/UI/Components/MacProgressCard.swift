import IPAPatcherCore
import SwiftUI

/// 进行中卡片：阶段、进度、字节统计、阶段清单、取消。
struct MacProgressCard: View {
    let running: RunningPatch
    let onCancel: () -> Void

    private var fraction: Double {
        min(max(running.progress.fractionCompleted ?? 0, 0), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            progressBar
            detail
            Divider()
            stageChecklist
            Button(role: .destructive, action: onCancel) {
                Label("取消处理", systemImage: "xmark.circle")
            }
            .buttonStyle(AppSecondaryButtonStyle(tint: .red))
        }
        .padding(20)
        .appCard(cornerRadius: 22)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            IconBadge(systemName: "arrow.triangle.2.circlepath", color: AppTheme.brandCyan, size: 40)

            VStack(alignment: .leading, spacing: 3) {
                Text(running.progress.stage.title)
                    .font(.headline)
                HStack(spacing: 5) {
                    Text(running.fileName)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if running.fileSize > 0 {
                        Text("· \(Self.formattedBytes(running.fileSize))")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 6)

            if running.progress.fractionCompleted != nil {
                Text("\(Int((fraction * 100).rounded()))%")
                    .font(.system(.title3, design: .rounded).monospacedDigit().weight(.bold))
                    .foregroundStyle(AppTheme.brandCyan)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
        }
    }

    private var progressBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            if running.progress.fractionCompleted != nil {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.appTertiaryFill)
                        Capsule()
                            .fill(AppTheme.progressGradient)
                            .frame(width: max(8, geo.size.width * fraction))
                            .animation(.easeOut(duration: 0.18), value: fraction)
                    }
                }
                .frame(height: 8)
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(AppTheme.brandCyan)
            }

            Text(running.progress.detailMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            if let processed = running.progress.processedBytes,
               let total = running.progress.totalBytes,
               total > 0 {
                HStack {
                    Text("已处理 \(Self.formattedBytes(processed)) / \(Self.formattedBytes(total))")
                    Spacer()
                    if let done = running.progress.completedEntries, let all = running.progress.totalEntries {
                        Text("\(done) / \(all) 个文件")
                    }
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.tertiary)
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let host = running.host {
            HStack(spacing: 6) {
                Image(systemName: "shippingbox.fill")
                    .font(.caption2)
                Text("\(host.displayName) \(host.version) (Build \(host.build)) · \(host.isEncrypted ? "未砸壳" : "已砸壳")")
                    .font(.caption2)
            }
            .foregroundStyle(.tertiary)
        }
    }

    private var stageChecklist: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(PatchPipelineStage.allCases.enumerated()), id: \.element.rawValue) { index, stage in
                stageRow(stage, isLast: index == PatchPipelineStage.allCases.count - 1)
            }
        }
    }

    private func stageRow(_ stage: PatchPipelineStage, isLast: Bool) -> some View {
        let isCompleted = stage.rawValue < running.progress.stage.rawValue
        let isActive = stage == running.progress.stage

        return HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 0) {
                Group {
                    if isCompleted {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else if isActive {
                        Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                            .foregroundStyle(AppTheme.brandCyan)
                    } else {
                        Image(systemName: "circle")
                            .foregroundStyle(.quaternary)
                    }
                }
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 18, height: 18)

                if !isLast {
                    Rectangle()
                        .fill(isCompleted ? Color.green.opacity(0.45) : Color.appSeparator.opacity(0.4))
                        .frame(width: 1.5, height: 12)
                        .padding(.vertical, 2)
                }
            }

            Text(stage.title)
                .font(.subheadline.weight(isActive ? .semibold : .regular))
                .foregroundStyle(isActive ? .primary : (isCompleted ? .secondary : .tertiary))
                .padding(.top, 1)

            Spacer()

            if isActive {
                Text("进行中")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppTheme.brandCyan)
                    .padding(.top, 2)
            }
        }
    }

    static func formattedBytes(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(min(bytes, UInt64(Int64.max))), countStyle: .file)
    }
}
