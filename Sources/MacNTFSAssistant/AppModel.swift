import AppKit
import Foundation
import UniformTypeIdentifiers

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var volumes: [NTFSVolume] = []
    @Published private(set) var selectedVolumeID: String?
    @Published private(set) var dependencies: DependencyStatus
    @Published private(set) var logs = [
        LogEntry(level: .info, message: "应用已启动，等待扫描 NTFS 卷。")
    ]
    @Published private(set) var isRefreshing = false
    @Published private(set) var activeVolumeOperation: VolumeOperation?
    @Published private(set) var autoDetectionActive = false
    @Published private(set) var autoDetectionLabel = "未开启"
    @Published private(set) var testsOpenBackend = false
    @Published private(set) var installerMessage = "安装助手就绪。"

    private let diskService: any DiskServicing
    private let mountService: any MountServicing
    private let installerService: any InstallerServicing
    private let diskMonitor: DiskMonitor

    init(
        diskService: any DiskServicing = DiskService(),
        mountService: any MountServicing = MountService(),
        installerService: any InstallerServicing = InstallerService(),
        diskMonitor: DiskMonitor = DiskMonitor()
    ) {
        self.diskService = diskService
        self.mountService = mountService
        self.installerService = installerService
        self.diskMonitor = diskMonitor
        dependencies = mountService.inspectDependencies(ignoreSystemDrivers: false)
    }

    var selectedVolume: NTFSVolume? {
        volumes.first { $0.id == selectedVolumeID }
    }

    var hasBundledMacFUSEInstaller: Bool {
        installerService.bundledMacFUSEInstallerURL != nil
    }

    var isMountingReadWrite: Bool {
        activeVolumeOperation == .mountReadWrite
    }

    var isEjecting: Bool {
        activeVolumeOperation == .eject
    }

    var isPerformingVolumeOperation: Bool {
        activeVolumeOperation != nil
    }

    func startAutoDetection() {
        guard !autoDetectionActive else { return }

        if diskMonitor.start(onChange: { [weak self] reason in
            self?.refresh(automatic: true, reason: reason)
        }) {
            autoDetectionActive = true
            autoDetectionLabel = "事件监听"
            append(.info, "已开启磁盘事件自动检测。")
        } else {
            autoDetectionLabel = "未开启"
            append(.warning, "系统磁盘事件监听不可用，请使用刷新按钮。")
        }

        refresh()
    }

    func stopAutoDetection() {
        diskMonitor.stop()
        autoDetectionActive = false
        autoDetectionLabel = "未开启"
    }

    func refresh(automatic: Bool = false, reason: String? = nil) {
        guard !isRefreshing else { return }

        isRefreshing = true
        dependencies = mountService.inspectDependencies(ignoreSystemDrivers: testsOpenBackend)
        if !automatic {
            append(.info, "正在读取系统磁盘列表。")
        }

        let previousSignature = volumeSignature(volumes)
        Task { [weak self] in
            guard let self else { return }

            do {
                let scannedVolumes = try await diskService.listNTFSVolumes()
                volumes = scannedVolumes
                isRefreshing = false
                preserveSelection(in: scannedVolumes)

                let changed = previousSignature != volumeSignature(scannedVolumes)
                if automatic {
                    if changed {
                        append(.success, "\(reason ?? "检测到磁盘变化。")已自动刷新。")
                    }
                } else {
                    append(.success, "已扫描到 \(scannedVolumes.count) 个 NTFS 卷。")
                }
            } catch {
                isRefreshing = false
                append(.error, error.localizedDescription)
            }
        }
    }

    func select(_ volume: NTFSVolume) {
        selectedVolumeID = volume.id
    }

    func mountReadOnly() {
        performVolumeOperation(
            .mountReadOnly,
            startingMessage: { "开始只读挂载 \($0.displayName)。" },
            successMessage: { "\($0.displayName) 已按系统默认方式挂载。" }
        ) { service, volume, _ in
            try await service.mountReadOnly(volume)
        }
    }

    func mountReadWrite() {
        guard dependencies.canReadWrite else {
            append(.warning, installHint())
            return
        }

        performVolumeOperation(
            .mountReadWrite,
            startingMessage: { [dependencies] volume in
                "将使用 \(dependencies.providerLabel) 读写挂载 \(volume.displayName)，正在请求管理员授权。"
            },
            successMessage: { "\($0.displayName) 已按读写方式挂载。" }
        ) { service, volume, dependencies in
            try await service.mountReadWrite(volume, dependencies: dependencies)
        }
    }

    func unmount() {
        performVolumeOperation(
            .unmount,
            startingMessage: { "正在卸载 \($0.displayName)。" },
            successMessage: { "\($0.displayName) 已卸载。" }
        ) { service, volume, _ in
            try await service.unmount(volume)
        }
    }

    func eject() {
        performVolumeOperation(
            .eject,
            startingMessage: { "正在安全推出 \($0.displayName)。" },
            successMessage: { "\($0.displayName) 已安全推出。" }
        ) { service, volume, _ in
            try await service.eject(volume)
        }
    }

    func installHint() -> String {
        mountService.installHint(dependencies: dependencies)
    }

    func setOpenBackendTesting(_ enabled: Bool) {
        guard testsOpenBackend != enabled else { return }
        testsOpenBackend = enabled
        append(.info, enabled ? "已开启开源后端测试模式。" : "已恢复自动选择最佳后端。")
        refresh()
    }

    func openBundledMacFUSEInstaller() {
        guard let installerURL = installerService.bundledMacFUSEInstallerURL else {
            installerMessage = "未找到内置 macFUSE 安装文件。请选择本地 .pkg 或 .dmg 文件。"
            append(.warning, installerMessage)
            return
        }

        openInstaller(installerURL, bundled: true)
    }

    func chooseLocalMacFUSEInstaller() {
        let panel = NSOpenPanel()
        panel.title = "选择 macFUSE 安装文件"
        panel.message = "请选择已经下载好的 macFUSE .pkg 或 .dmg 文件。"
        panel.allowedContentTypes = supportedInstallerTypes
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true

        guard panel.runModal() == .OK, let url = panel.url else {
            installerMessage = "已取消选择安装文件。"
            return
        }

        openInstaller(url, bundled: false)
    }

    func openURL(_ urlString: String) {
        guard let url = URL(string: urlString) else {
            append(.error, "链接无效：\(urlString)")
            return
        }
        NSWorkspace.shared.open(url)
    }

    private var supportedInstallerTypes: [UTType] {
        ["pkg", "dmg"].compactMap { UTType(filenameExtension: $0) }
    }

    private func performVolumeOperation(
        _ operation: VolumeOperation,
        startingMessage: (NTFSVolume) -> String,
        successMessage: @escaping (NTFSVolume) -> String,
        action: @escaping @Sendable (
            any MountServicing,
            NTFSVolume,
            DependencyStatus
        ) async throws -> Void
    ) {
        guard activeVolumeOperation == nil, let volume = selectedVolume else { return }

        let currentDependencies = dependencies
        activeVolumeOperation = operation
        append(.info, startingMessage(volume))

        Task { [weak self] in
            guard let self else { return }

            do {
                try await action(mountService, volume, currentDependencies)
                activeVolumeOperation = nil
                append(.success, successMessage(volume))
                refresh()
            } catch {
                activeVolumeOperation = nil
                append(.error, error.localizedDescription)
            }
        }
    }

    private func openInstaller(_ url: URL, bundled: Bool) {
        NSWorkspace.shared.open(url)
        installerMessage = installerOpenedMessage(for: url, bundled: bundled)
        append(.info, installerMessage)
    }

    private func installerOpenedMessage(for url: URL, bundled: Bool) -> String {
        let source = bundled ? "内置安装文件" : url.lastPathComponent
        if url.pathExtension.lowercased() == "dmg" {
            return "已打开\(source)。请在磁盘映像窗口中运行 macFUSE 安装包，允许系统扩展并按提示重启。"
        }
        return "已打开\(source)。安装并允许系统扩展后，请回到本应用刷新。"
    }

    private func preserveSelection(in newVolumes: [NTFSVolume]) {
        if let selectedVolumeID,
           newVolumes.contains(where: { $0.id == selectedVolumeID }) {
            return
        }
        selectedVolumeID = newVolumes.first?.id
    }

    private func append(_ level: LogLevel, _ message: String) {
        logs.append(LogEntry(level: level, message: message))
        if logs.count > 80 {
            logs.removeFirst(logs.count - 80)
        }
    }

    private func volumeSignature(_ volumes: [NTFSVolume]) -> Set<String> {
        Set(volumes.map { "\($0.deviceIdentifier)|\($0.mountPoint ?? "-")|\($0.isReadOnly)" })
    }
}
