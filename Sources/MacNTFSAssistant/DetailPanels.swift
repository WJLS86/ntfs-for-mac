import SwiftUI

struct OperationFeedbackBanner: View {
    let feedback: OperationFeedback
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Group {
                if feedback.showsProgress {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 17, weight: .semibold))
                }
            }
            .foregroundStyle(color)
            .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: 4) {
                Text(feedback.title)
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                Text(feedback.detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            if !feedback.showsProgress {
                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.textTertiary)
                .help("关闭状态提示")
                .accessibilityLabel("关闭状态提示")
            }
        }
        .padding(14)
        .background(color.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(color.opacity(0.24), lineWidth: 0.5)
        )
    }

    private var color: Color {
        switch feedback.kind {
        case .progress: Theme.accent
        case .success: Theme.success
        case .warning: Theme.warning
        case .error: Theme.danger
        }
    }

    private var symbol: String {
        switch feedback.kind {
        case .progress: "arrow.triangle.2.circlepath"
        case .success: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        }
    }
}

struct SafetyBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.title2)
                .foregroundStyle(Theme.warning)
            VStack(alignment: .leading, spacing: 4) {
                Text("写入前请确认已备份")
                    .font(.headline)
                    .foregroundStyle(Theme.warning)
                Text("应用会先执行只读健康检查，再请求管理员授权。异常断电、强制拔盘或终止挂载进程仍可能损坏分区。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
        }
        .padding(16)
        .thinGlassCard(cornerRadius: 8)
    }
}

struct HealthSummaryPanel: View {
    let report: VolumeHealthReport

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(report.title)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                    StatusPill(text: report.tool, color: color)
                }
                Text(report.detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
        }
        .padding(16)
        .thinGlassCard(cornerRadius: 8)
    }

    private var color: Color {
        switch report.state {
        case .safe: Theme.success
        case .warning: Theme.warning
        case .blocked: Theme.danger
        }
    }

    private var symbol: String {
        switch report.state {
        case .safe: "checkmark.shield.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .blocked: "xmark.shield.fill"
        }
    }
}

struct ReadWritePanel: View {
    let isReady: Bool
    let backend: NTFSBackend
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(
                "读写状态",
                systemImage: isReady ? "checkmark.shield.fill" : "wrench.and.screwdriver.fill"
            )
            .font(.headline)
            .foregroundStyle(isReady ? Theme.success : Theme.warning)

            Text(isReady
                ? "当前读写后端：\(backend.name)。点击“读写挂载”后，授权完成即可在 Finder 中访问该卷。"
                : message)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if isReady {
                Text(backend.detail)
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(18)
        .glassCard(cornerRadius: 8)
    }
}

struct BackendPriorityPanel: View {
    let backends: [NTFSBackend]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("后端优先级", systemImage: "list.number")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)

            VStack(spacing: 8) {
                ForEach(backends, id: \.kind) { backend in
                    BackendRow(backend: backend)
                }
            }
        }
        .padding(18)
        .glassCard(cornerRadius: 8)
    }
}

private struct BackendRow: View {
    let backend: NTFSBackend

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: backend.isReady ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(backend.isReady ? Theme.success : Theme.textTertiary)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("\(backend.priority). \(backend.name)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    StatusPill(
                        text: backend.badgeText,
                        color: backend.isReady ? Theme.success : Theme.neutral
                    )
                }
                Text(backend.detail)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(backend.isReady ? Theme.success.opacity(0.06) : Theme.glassNeutral)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(backend.isReady ? Theme.success.opacity(0.15) : Theme.glassBorder, lineWidth: 0.5)
        )
    }
}

struct InstallGuidePanel: View {
    let hasBundledMacFUSEInstaller: Bool
    let message: String
    let openBundledMacFUSEInstaller: () -> Void
    let chooseMacFUSEInstaller: () -> Void
    let openMacFUSE: () -> Void
    let openMacPortsNTFS3G: () -> Void
    let openNTFS3G: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("安装引导", systemImage: "square.and.arrow.down")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
            Text("没有商业 NTFS 驱动时，需要同时安装 macFUSE 和 ntfs-3g。macFUSE 必须由 macOS 授权，建议选择已下载的本地安装文件。")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            Text(message)
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)

            HStack(spacing: 10) {
                Button(action: chooseMacFUSEInstaller) {
                    Label("选择安装文件", systemImage: "folder")
                }
                .buttonStyle(GlassSecondaryButtonStyle())
                Button(action: openBundledMacFUSEInstaller) {
                    Label("内置安装文件", systemImage: "shippingbox")
                }
                .buttonStyle(GlassSecondaryButtonStyle())
                .disabled(!hasBundledMacFUSEInstaller)
            }

            HStack(spacing: 10) {
                LinkButton("MacPorts ntfs-3g", icon: "shippingbox", action: openMacPortsNTFS3G)
                LinkButton("macFUSE 官网", icon: "safari", action: openMacFUSE)
                LinkButton("ntfs-3g 来源", icon: "safari", action: openNTFS3G)
            }
        }
        .padding(18)
        .glassCard(cornerRadius: 8)
    }
}

private struct LinkButton: View {
    let title: String
    let icon: String
    let action: () -> Void

    init(_ title: String, icon: String, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.action = action
    }

    var body: some View {
        Button(action: action) { Label(title, systemImage: icon) }
            .buttonStyle(GlassSecondaryButtonStyle())
    }
}

struct LogPanel: View {
    let logs: [LogEntry]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("操作日志", systemImage: "list.bullet.rectangle")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)

            VStack(spacing: 8) {
                ForEach(Array(logs.suffix(6).reversed())) { entry in
                    HStack(alignment: .top, spacing: 10) {
                        Text(entry.timeLabel)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.textTertiary)
                            .frame(width: 62, alignment: .leading)
                        Text(entry.level.rawValue)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(color(for: entry.level))
                            .frame(width: 38, alignment: .leading)
                        Text(entry.message)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .padding(18)
        .glassCard(cornerRadius: 8)
    }

    private func color(for level: LogLevel) -> Color {
        switch level {
        case .info: Theme.neutral
        case .success: Theme.success
        case .warning: Theme.warning
        case .error: Theme.danger
        }
    }
}
