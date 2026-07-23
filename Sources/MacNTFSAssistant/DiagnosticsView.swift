import SwiftUI

struct DiagnosticsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                componentPanel
                healthPanel
                reportPanel
            }
            .padding(28)
            .frame(maxWidth: 960, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "stethoscope")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 48, height: 48)
                .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 3) {
                Text("诊断中心")
                    .font(.title.bold())
                    .foregroundStyle(Theme.textPrimary)
                Text("检查驱动版本、安全状态与最近一次写入前检查。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Button(action: model.refreshDiagnostics) {
                Group {
                    if model.isRefreshingDiagnostics {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .frame(width: 18, height: 18)
            }
            .buttonStyle(GlassSecondaryButtonStyle())
            .disabled(model.isRefreshingDiagnostics || model.isPerformingVolumeOperation)
            .help("刷新诊断信息")
            .accessibilityLabel(model.isRefreshingDiagnostics ? "正在刷新诊断信息" : "刷新诊断信息")
        }
    }

    private var componentPanel: some View {
        DiagnosticPanel(title: "组件与安全状态", icon: "checkmark.shield") {
            ForEach(model.dependencies.componentChecks) { check in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: symbol(for: check.level))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(color(for: check.level))
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(check.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(check.version ?? "未知版本")
                                .font(.caption.monospaced())
                                .foregroundStyle(Theme.textTertiary)
                        }
                        Text(check.detail)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    StatusPill(text: check.level.label, color: color(for: check.level))
                }
                .padding(.vertical, 5)
            }
        }
    }

    private var healthPanel: some View {
        DiagnosticPanel(title: "最近健康检查", icon: "heart.text.square") {
            if let report = model.latestHealthReport {
                HStack(spacing: 10) {
                    Image(systemName: symbol(for: report.state.level))
                        .foregroundStyle(color(for: report.state.level))
                    Text(report.volumeName)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                    StatusPill(text: report.title, color: color(for: report.state.level))
                }
                Text(report.detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                Text("检查方式：\(report.tool)")
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
            } else {
                Text("尚未执行写入前健康检查。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private var reportPanel: some View {
        DiagnosticPanel(title: "诊断报告", icon: "doc.text.magnifyingglass") {
            HStack(spacing: 10) {
                Button(action: model.copyDiagnostics) {
                    Label("复制", systemImage: "doc.on.doc")
                }
                .buttonStyle(GlassSecondaryButtonStyle())
                .disabled(model.isRefreshingDiagnostics)

                Button(action: model.exportDiagnostics) {
                    Label("导出", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(GlassSecondaryButtonStyle())
                .disabled(model.isRefreshingDiagnostics)

                Text(model.diagnosticMessage)
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
            }

            ScrollView(.vertical) {
                Text(model.diagnosticReport)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(12)
            }
            .frame(height: 280)
            .background(Theme.sidebar, in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Theme.glassBorder, lineWidth: 0.5)
            )
        }
    }

    private func color(for level: SafetyLevel) -> Color {
        switch level {
        case .ready: Theme.success
        case .attention: Theme.warning
        case .blocked: Theme.danger
        case .unavailable: Theme.neutral
        }
    }

    private func symbol(for level: SafetyLevel) -> String {
        switch level {
        case .ready: "checkmark.circle.fill"
        case .attention: "exclamationmark.triangle.fill"
        case .blocked: "xmark.octagon.fill"
        case .unavailable: "minus.circle.fill"
        }
    }
}

private struct DiagnosticPanel<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 8)
    }
}
