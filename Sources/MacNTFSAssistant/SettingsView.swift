import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var settings: AppSettings

    init(model: AppModel) {
        self.model = model
        settings = model.settings
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                pageHeader
                appearancePanel
                mountProfilePanel
                automaticMountPanel
                startupPanel
                backendPanel
            }
            .padding(28)
            .frame(maxWidth: 920, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var appearancePanel: some View {
        SettingsPanel(title: "外观", icon: "sun.max") {
            Picker(
                "界面外观",
                selection: Binding(
                    get: { settings.appearance },
                    set: { model.setAppearance($0) }
                )
            ) {
                ForEach(AppAppearance.allCases) { appearance in
                    Text(appearance.title).tag(appearance)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Text(settings.appearance == .light
                ? "始终使用清晰明亮的浅色界面。"
                : "根据 macOS 的浅色或深色外观自动切换。")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private var pageHeader: some View {
        HStack(spacing: 14) {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 48, height: 48)
                .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 3) {
                Text("设置")
                    .font(.title.bold())
                    .foregroundStyle(Theme.textPrimary)
                Text("控制 ntfs-3g 参数、自动挂载与登录启动。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private var mountProfilePanel: some View {
        SettingsPanel(title: "挂载策略", icon: "slider.horizontal.3") {
            Picker(
                "ntfs-3g 挂载策略",
                selection: Binding(
                    get: { settings.mountProfile },
                    set: { model.setMountProfile($0) }
                )
            ) {
                ForEach(NTFS3GMountProfile.allCases) { profile in
                    Text(profile.title).tag(profile)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(model.isPerformingVolumeOperation)

            Text(settings.mountProfile.detail)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private var automaticMountPanel: some View {
        SettingsPanel(title: "自动挂载", icon: "bolt.horizontal.circle") {
            Toggle(
                "自动读写挂载已授权的外接卷",
                isOn: Binding(
                    get: { settings.autoMountEnabled },
                    set: { model.setAutoMountEnabled($0) }
                )
            )
            .toggleStyle(.switch)
            .disabled(model.isPerformingVolumeOperation)

            Text("设置变更从卷下次接入时生效。只有健康检查明确通过才会自动挂载，系统仍可能显示管理员授权窗口。")
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)

            Divider().overlay(Theme.glassBorder)

            if model.volumes.isEmpty {
                Text("连接 NTFS 卷后，可在这里逐个授权自动挂载。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                ForEach(model.volumes) { volume in
                    AutomaticVolumeRow(model: model, settings: settings, volume: volume)
                }
            }
        }
    }

    private var startupPanel: some View {
        SettingsPanel(title: "登录启动", icon: "power") {
            Toggle(
                "登录 macOS 后启动 Mac NTFS",
                isOn: Binding(
                    get: {
                        model.loginItemState == .enabled || model.loginItemState == .requiresApproval
                    },
                    set: { model.setLaunchAtLogin($0) }
                )
            )
            .toggleStyle(.switch)
            .disabled(model.loginItemState == .unavailable)

            HStack(spacing: 8) {
                StatusPill(
                    text: model.loginItemState.label,
                    color: model.loginItemState == .enabled ? Theme.success : Theme.warning
                )
                Text(model.loginItemMessage)
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
            }

            Button(action: model.refreshLoginItemState) {
                Label("刷新登录项状态", systemImage: "arrow.clockwise")
            }
            .buttonStyle(GlassSecondaryButtonStyle())
        }
    }

    private var backendPanel: some View {
        SettingsPanel(title: "后端测试", icon: "wrench.and.screwdriver") {
            Toggle(
                "忽略商业驱动，测试 macFUSE + ntfs-3g",
                isOn: Binding(
                    get: { model.testsOpenBackend },
                    set: { model.setOpenBackendTesting($0) }
                )
            )
            .toggleStyle(.switch)
            .disabled(model.isPerformingVolumeOperation)

            Text("此设置只改变本应用的后端选择，不卸载或停用 Paragon、Omni、Tuxera。")
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
        }
    }
}

private struct AutomaticVolumeRow: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: AppSettings
    let volume: NTFSVolume

    private var unavailableReason: String? {
        if volume.isInternal { return "内置磁盘不支持自动写入挂载" }
        if volume.isMediaReadOnly { return "介质处于物理只读状态" }
        if volume.volumeUUID == nil { return "缺少稳定卷 UUID" }
        return nil
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "externaldrive")
                .foregroundStyle(Theme.accent)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(volume.displayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(unavailableReason ?? volume.volumeUUID ?? "UUID 不可用")
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
            }
            Spacer()
            Toggle(
                "",
                isOn: Binding(
                    get: { settings.automaticallyMounts(volume) },
                    set: { model.setAutomaticMount($0, for: volume) }
                )
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .disabled(unavailableReason != nil || model.isPerformingVolumeOperation)
        }
        .padding(.vertical, 5)
    }
}

private struct SettingsPanel<Content: View>: View {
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
