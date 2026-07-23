import SwiftUI

/// Drives a menu bar extra that shows NTFS volume status and offers
/// quick mount / unmount actions without opening the full window.
struct MenuBarView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if model.volumes.isEmpty {
            Text("未发现 NTFS 卷")
                .font(.headline)
            Divider()
            Button("打开 Mac NTFS") {
                model.selectSection(.volumes)
                openMainWindow()
            }
        } else {
            ForEach(model.volumes) { volume in
                volumeMenuItem(volume)
            }
            Divider()
            Button("打开 Mac NTFS") {
                model.selectSection(.volumes)
                openMainWindow()
            }
        }

        Divider()
        Button("设置") {
            model.selectSection(.settings)
            openMainWindow()
        }
        Button("诊断中心") {
            model.selectSection(.diagnostics)
            openMainWindow()
        }

        Divider()
        Button("退出") {
            NSApplication.shared.terminate(nil)
        }
    }

    @ViewBuilder
    private func volumeMenuItem(_ volume: NTFSVolume) -> some View {
        Menu {
            if !volume.isMounted {
                Button {
                    model.select(volume)
                    model.mountReadOnly()
                } label: {
                    Label("只读挂载", systemImage: "eye")
                }
                .disabled(model.isPerformingVolumeOperation)

                if model.dependencies.canReadWrite {
                    Button {
                        model.select(volume)
                        openMainWindow()
                        model.mountReadWrite()
                    } label: {
                        Label("读写挂载", systemImage: "lock.open.fill")
                    }
                    .disabled(model.isPerformingVolumeOperation)
                }
            } else {
                Button {
                    model.select(volume)
                    model.unmount()
                } label: {
                    Label("卸载", systemImage: "eject")
                }
                .disabled(model.isPerformingVolumeOperation)
            }

            Divider()

            Button {
                model.select(volume)
                openMainWindow()
            } label: {
                Label("查看详情", systemImage: "info.circle")
            }

            if !volume.isInternal {
                Button {
                    model.select(volume)
                    model.eject()
                } label: {
                    Label("推出磁盘", systemImage: "externaldrive.badge.xmark")
                }
                .disabled(model.isPerformingVolumeOperation)
            }
        } label: {
            HStack {
                Image(systemName: volume.isMounted ? "externaldrive.fill" : "externaldrive")
                    .font(.system(size: 13, weight: .medium))
                Text(volume.displayName)
                    .lineLimit(1)
                if volume.isMounted {
                    Circle()
                        .fill(Theme.success)
                        .frame(width: 6, height: 6)
                }
            }
        }
    }

    private func openMainWindow() {
        NSApplication.shared.activate(ignoringOtherApps: true)
        for window in NSApplication.shared.windows {
            if window.title.contains("Mac NTFS") || window.identifier?.rawValue == "main" {
                window.makeKeyAndOrderFront(nil)
                return
            }
        }
    }
}
