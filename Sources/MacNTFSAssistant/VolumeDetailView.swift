import SwiftUI

struct VolumeDetailView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Group {
            if let volume = model.selectedVolume {
                detail(for: volume)
            } else {
                emptyDetail
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func detail(for volume: NTFSVolume) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VolumeHero(volume: volume)
                actionBar(for: volume)
                if let feedback = model.operationFeedback, feedback.volumeID == volume.id {
                    OperationFeedbackBanner(
                        feedback: feedback,
                        dismiss: model.dismissOperationFeedback
                    )
                }
                SafetyBanner()
                if let report = model.latestHealthReport, report.volumeID == volume.id {
                    HealthSummaryPanel(report: report)
                }
                ReadWritePanel(
                    isReady: model.dependencies.canReadWrite,
                    backend: model.dependencies.preferredBackend,
                    message: model.installHint()
                )
                BackendPriorityPanel(backends: model.dependencies.backendCandidates)
                if !model.dependencies.canReadWrite {
                    InstallGuidePanel(
                        hasBundledMacFUSEInstaller: model.hasBundledMacFUSEInstaller,
                        message: model.installerMessage,
                        openBundledMacFUSEInstaller: model.openBundledMacFUSEInstaller,
                        chooseMacFUSEInstaller: model.chooseLocalMacFUSEInstaller,
                        openMacFUSE: { model.openURL(ApplicationLinks.macFUSE) },
                        openMacPortsNTFS3G: { model.openURL(ApplicationLinks.macPortsNTFS3G) },
                        openNTFS3G: { model.openURL(ApplicationLinks.ntfs3gSource) }
                    )
                }
                LogPanel(logs: model.logs)
            }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func actionBar(for volume: NTFSVolume) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                readWriteButton(for: volume)
                readOnlyButton(for: volume)
                unmountButton(for: volume)
                Spacer()
                ejectButton(for: volume)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    readWriteButton(for: volume)
                    readOnlyButton(for: volume)
                }
                HStack(spacing: 10) {
                    unmountButton(for: volume)
                    ejectButton(for: volume)
                }
            }
        }
    }

    private func readWriteButton(for volume: NTFSVolume) -> some View {
        Button(action: model.mountReadWrite) {
            Label(
                model.activeVolumeOperation == .healthCheck
                    ? "正在检查"
                    : (model.isMountingReadWrite ? "正在挂载" : "读写挂载"),
                systemImage: "lock.open.fill"
            )
        }
        .buttonStyle(GlassPrimaryButtonStyle())
        .disabled(
            model.isPerformingVolumeOperation
                || model.isRefreshing
                || volume.isMounted
                || volume.isMediaReadOnly
                || !model.dependencies.canReadWrite
        )
    }

    private func readOnlyButton(for volume: NTFSVolume) -> some View {
        Button(action: model.mountReadOnly) {
            Label("只读挂载", systemImage: "eye")
        }
        .buttonStyle(GlassSecondaryButtonStyle())
        .disabled(model.isPerformingVolumeOperation || model.isRefreshing || volume.isMounted)
    }

    private func unmountButton(for volume: NTFSVolume) -> some View {
        Button(action: model.unmount) {
            Label("卸载", systemImage: "eject")
        }
        .buttonStyle(GlassSecondaryButtonStyle())
        .disabled(model.isPerformingVolumeOperation || model.isRefreshing || !volume.isMounted)
    }

    private func ejectButton(for volume: NTFSVolume) -> some View {
        Button(action: model.eject) {
            Label(
                model.isEjecting ? "正在推出" : "推出磁盘",
                systemImage: "externaldrive.badge.xmark"
            )
        }
        .buttonStyle(GlassDangerButtonStyle())
        .disabled(model.isPerformingVolumeOperation || model.isRefreshing || volume.isInternal)
    }

    private var emptyDetail: some View {
        VStack(spacing: 20) {
            Image(systemName: "externaldrive.badge.plus")
                .font(.system(size: 56, weight: .regular))
                .foregroundStyle(Theme.accent)
            Text("连接 NTFS 磁盘")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
            Text("检测到磁盘后会在左侧显示可管理的 NTFS 卷。")
                .font(.title3)
                .foregroundStyle(Theme.textSecondary)
            Button { model.refresh() } label: {
                Label("扫描磁盘", systemImage: "arrow.clockwise")
            }
            .buttonStyle(GlassPrimaryButtonStyle())
            .disabled(model.isRefreshing)
        }
    }
}

private struct VolumeHero: View {
    let volume: NTFSVolume

    var body: some View {
        HStack(spacing: 22) {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Theme.accent.opacity(0.12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(Theme.accent.opacity(0.3), lineWidth: 1)
                    )
                Image(systemName: volume.isMounted ? "externaldrive.fill" : "externaldrive")
                    .font(.system(size: 44, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }
            .frame(width: 90, height: 90)

            VStack(alignment: .leading, spacing: 8) {
                Text(volume.displayName)
                    .font(.largeTitle.bold())
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 8) {
                    StatusPill(
                        text: volume.isMounted ? "已挂载" : "未挂载",
                        color: volume.isMounted ? Theme.success : Theme.warning
                    )
                    StatusPill(text: volume.fileSystem, color: Theme.accent)
                    StatusPill(text: volume.formattedSize, color: Theme.neutral)
                }
            }
            Spacer()
        }
        .padding(22)
        .glassCard(cornerRadius: 8)
    }
}
