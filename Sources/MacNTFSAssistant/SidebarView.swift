import SwiftUI

struct SidebarView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            appHeader
            navigation
            dependencyCard
            if model.selectedSection == .volumes {
                volumeSection
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(width: 280)
        .background(Theme.sidebar)
    }

    private var navigation: some View {
        VStack(spacing: 6) {
            SidebarDestination(
                title: "卷管理",
                icon: "externaldrive",
                isSelected: model.selectedSection == .volumes,
                action: { model.selectSection(.volumes) }
            )
            SidebarDestination(
                title: "设置",
                icon: "gearshape",
                isSelected: model.selectedSection == .settings,
                action: { model.selectSection(.settings) }
            )
            SidebarDestination(
                title: "诊断中心",
                icon: "stethoscope",
                isSelected: model.selectedSection == .diagnostics,
                action: { model.selectSection(.diagnostics) }
            )
        }
    }

    private var appHeader: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Theme.accentDeep)
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(Theme.accentGlow.opacity(0.4), lineWidth: 1)
                    )
                Image(systemName: "externaldrive.badge.checkmark")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 50, height: 50)

            VStack(alignment: .leading, spacing: 2) {
                Text("Mac NTFS")
                    .font(.title2.bold())
                    .foregroundStyle(Theme.textPrimary)
                Text("读写管理器")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
        }
    }

    private var dependencyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(
                model.dependencies.headline,
                systemImage: model.dependencies.canReadWrite
                    ? "checkmark.seal.fill"
                    : "exclamationmark.triangle.fill"
            )
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(model.dependencies.canReadWrite ? Theme.success : Theme.warning)

            DependencyLine(
                title: "读写后端",
                value: model.dependencies.providerLabel,
                isReady: model.dependencies.canReadWrite
            )
            DependencyLine(
                title: "自动检测",
                value: model.autoDetectionLabel,
                isReady: model.autoDetectionActive
            )
            DependencyLine(
                title: "安全检查",
                value: model.dependencies.hasSecurityWarnings ? "需关注" : "正常",
                isReady: !model.dependencies.hasSecurityWarnings
            )

            if !model.dependencies.usesSystemDriver {
                DependencyLine(
                    title: "macFUSE",
                    value: macFUSELabel,
                    isReady: model.dependencies.macFUSEInstalled
                )
                DependencyLine(
                    title: "ntfs-3g",
                    value: model.dependencies.ntfs3gPath ?? "未检测到",
                    isReady: model.dependencies.ntfs3gPath != nil
                )
            }

            Text(model.installHint())
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
                .lineLimit(4)
        }
        .padding(14)
        .thinGlassCard(cornerRadius: 12)
    }

    private var volumeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("NTFS 卷")
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Button { model.refresh() } label: {
                    Image(systemName: model.isRefreshing
                        ? "arrow.triangle.2.circlepath"
                        : "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(Theme.glassNeutral, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Theme.glassBorder, lineWidth: 0.5)
                        )
                }
                .buttonStyle(.plain)
                .disabled(model.isRefreshing)
                .help("刷新")
            }

            ScrollView {
                LazyVStack(spacing: 8) {
                    if model.volumes.isEmpty {
                        EmptyVolumeView()
                    } else {
                        ForEach(model.volumes) { volume in
                            Button { model.select(volume) } label: {
                                VolumeRow(
                                    volume: volume,
                                    isSelected: volume.id == model.selectedVolumeID
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(volume.displayName)
                            .accessibilityValue(volumeAccessibilityValue(volume))
                            .accessibilityAddTraits(
                                volume.id == model.selectedVolumeID ? .isSelected : []
                            )
                        }
                    }
                }
            }
        }
    }

    private var macFUSELabel: String {
        model.dependencies.macFUSEVersion
            ?? (model.dependencies.macFUSEInstalled ? "已安装" : "未检测到")
    }

    private func volumeAccessibilityValue(_ volume: NTFSVolume) -> String {
        let selection = volume.id == model.selectedVolumeID ? "已选择" : "未选择"
        let mount = volume.isMounted ? "已挂载" : "未挂载"
        return "\(selection)，\(mount)，\(volume.formattedSize)"
    }
}

private struct SidebarDestination: View {
    let title: String
    let icon: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 22)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Spacer()
            }
            .foregroundStyle(isSelected ? Theme.accentDeep : Theme.textSecondary)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isSelected ? Theme.accent.opacity(0.14) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityValue(isSelected ? "已选择" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct VolumeRow: View {
    let volume: NTFSVolume
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: volume.isMounted ? "externaldrive.fill" : "externaldrive")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 3) {
                Text(volume.displayName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text("\(volume.deviceIdentifier) · \(volume.formattedSize)")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            if volume.isMounted {
                Circle().fill(Theme.success).frame(width: 7, height: 7)
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected
                    ? AnyShapeStyle(Theme.accent.opacity(0.14))
                    : AnyShapeStyle(Theme.glassNeutral))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isSelected ? Theme.accent.opacity(0.45) : Theme.glassBorder, lineWidth: 0.5)
        )
    }
}

private struct EmptyVolumeView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "externaldrive.badge.questionmark")
                .font(.system(size: 32))
                .foregroundStyle(Theme.textTertiary)
            Text("未发现 NTFS 卷")
                .font(.headline)
                .foregroundStyle(Theme.textSecondary)
            Text("连接 NTFS 磁盘后会自动检测。")
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .thinGlassCard(cornerRadius: 8)
    }
}

private struct DependencyLine: View {
    let title: String
    let value: String
    let isReady: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isReady ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: 13))
                .foregroundStyle(isReady ? Theme.success : Theme.warning)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            Text(value)
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}
