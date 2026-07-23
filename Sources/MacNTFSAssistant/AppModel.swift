import AppKit
import Foundation
import UniformTypeIdentifiers

private struct PendingReadWriteMount: Sendable {
    let volume: NTFSVolume
    let dependencies: DependencyStatus
    let profile: NTFS3GMountProfile
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var volumes: [NTFSVolume] = []
    @Published private(set) var selectedVolumeID: String?
    @Published private(set) var dependencies: DependencyStatus = .unavailable
    @Published private(set) var logs = [
        LogEntry(level: .info, message: "应用已启动，等待扫描 NTFS 卷。")
    ]
    @Published private(set) var isRefreshing = false
    @Published private(set) var activeVolumeOperation: VolumeOperation?
    @Published private(set) var autoDetectionActive = false
    @Published private(set) var autoDetectionLabel = "未开启"
    @Published private(set) var testsOpenBackend = false
    @Published private(set) var installerMessage = "安装助手就绪。"
    @Published private(set) var selectedSection: AppSection = .volumes
    @Published private(set) var latestHealthReport: VolumeHealthReport?
    @Published private(set) var healthConfirmation: VolumeHealthReport?
    @Published private(set) var loginItemState: LoginItemState
    @Published private(set) var loginItemMessage = "由 macOS 管理登录项。"
    @Published private(set) var diagnosticReport = "正在等待首次诊断快照。"
    @Published private(set) var diagnosticMessage = "诊断信息仅保存在本机。"
    @Published private(set) var isRefreshingDiagnostics = false
    @Published private(set) var operationFeedback: OperationFeedback?

    let settings: AppSettings

    private let diskService: any DiskServicing
    private let mountService: any MountServicing
    private let installerService: any InstallerServicing
    private let loginItemManager: any LoginItemManaging
    private let diskMonitor: DiskMonitor
    private let diagnosticBuilder: DiagnosticReportBuilder
    private var pendingReadWriteMount: PendingReadWriteMount?
    private var autoMountAttempts = Set<String>()

    convenience init() {
        self.init(
            diskService: DiskService(),
            mountService: MountService(),
            installerService: InstallerService(),
            loginItemManager: LoginItemManager(),
            settings: AppSettings(),
            diskMonitor: DiskMonitor(),
            diagnosticBuilder: DiagnosticReportBuilder()
        )
    }

    init(
        diskService: any DiskServicing,
        mountService: any MountServicing,
        installerService: any InstallerServicing,
        loginItemManager: any LoginItemManaging,
        settings: AppSettings,
        diskMonitor: DiskMonitor,
        diagnosticBuilder: DiagnosticReportBuilder
    ) {
        self.diskService = diskService
        self.mountService = mountService
        self.installerService = installerService
        self.loginItemManager = loginItemManager
        self.settings = settings
        self.diskMonitor = diskMonitor
        self.diagnosticBuilder = diagnosticBuilder
        loginItemState = self.loginItemManager.state
        if loginItemState == .unavailable {
            loginItemMessage = "请将 App 移到“应用程序”文件夹后再启用。"
        }
    }

    var selectedVolume: NTFSVolume? {
        volumes.first { $0.id == selectedVolumeID }
    }

    var hasBundledMacFUSEInstaller: Bool {
        installerService.bundledMacFUSEInstallerURL != nil
    }

    var isMountingReadWrite: Bool {
        activeVolumeOperation == .mountReadWrite || activeVolumeOperation == .healthCheck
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
        if !automatic {
            append(.info, "正在读取系统磁盘与驱动状态。")
        }

        let previousSignature = volumeSignature(volumes)
        let ignoreSystemDrivers = testsOpenBackend
        Task { [weak self] in
            guard let self else { return }

            async let inspectedDependencies = mountService.inspectDependencies(
                ignoreSystemDrivers: ignoreSystemDrivers
            )
            async let scannedVolumes = diskService.listNTFSVolumes()

            let newDependencies = await inspectedDependencies
            dependencies = newDependencies

            do {
                let newVolumes = try await scannedVolumes
                volumes = newVolumes
                isRefreshing = false
                preserveSelection(in: newVolumes)
                retainRelevantAutoMountAttempts(for: newVolumes)

                let changed = previousSignature != volumeSignature(newVolumes)
                if automatic {
                    if changed {
                        append(.success, "\(reason ?? "检测到磁盘变化。")已自动刷新。")
                    }
                } else {
                    append(.success, "已扫描到 \(newVolumes.count) 个 NTFS 卷。")
                }

                if selectedSection == .diagnostics {
                    rebuildDiagnosticReport(message: "诊断信息已随磁盘状态更新。")
                }
                processAutomaticMountIfNeeded()
            } catch {
                isRefreshing = false
                append(.error, error.localizedDescription)
            }
        }
    }

    func select(_ volume: NTFSVolume) {
        selectedVolumeID = volume.id
        selectedSection = .volumes
    }

    func selectSection(_ section: AppSection) {
        selectedSection = section
        if section == .diagnostics {
            rebuildDiagnosticReport(message: "当前诊断快照已就绪。")
        }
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
        guard let volume = selectedVolume else { return }
        guard dependencies.canReadWrite else {
            let message = installHint()
            operationFeedback = OperationFeedback(
                volumeID: volume.id,
                kind: .warning,
                title: "读写后端尚未就绪",
                detail: message
            )
            append(.warning, message)
            return
        }
        beginReadWriteMount(for: volume, automatic: false)
    }

    func confirmReadWriteMount() {
        guard activeVolumeOperation == nil, let pendingReadWriteMount else { return }
        self.pendingReadWriteMount = nil
        healthConfirmation = nil
        executeReadWriteMount(pendingReadWriteMount)
    }

    func cancelReadWriteMount() {
        pendingReadWriteMount = nil
        healthConfirmation = nil
        operationFeedback = nil
        append(.info, "已取消本次读写挂载。")
    }

    func dismissOperationFeedback() {
        guard operationFeedback?.showsProgress != true else { return }
        operationFeedback = nil
    }

    func unmount() {
        markSelectedVolumeAsHandledForAutoMount()
        performVolumeOperation(
            .unmount,
            startingMessage: { "正在卸载 \($0.displayName)。" },
            successMessage: { "\($0.displayName) 已卸载。" }
        ) { service, volume, _ in
            try await service.unmount(volume)
        }
    }

    func eject() {
        markSelectedVolumeAsHandledForAutoMount()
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

    func setMountProfile(_ profile: NTFS3GMountProfile) {
        settings.setMountProfile(profile)
        append(.info, "ntfs-3g 挂载策略已切换为\(profile.title)模式。")
    }

    func setAppearance(_ appearance: AppAppearance) {
        settings.setAppearance(appearance)
        append(.info, "界面外观已切换为\(appearance.title)。")
    }

    func setAutoMountEnabled(_ enabled: Bool) {
        settings.setAutoMountEnabled(enabled)
        append(.info, enabled
            ? "已开启授权卷自动挂载，将从卷下次接入时生效。"
            : "已关闭 NTFS 自动挂载。")
        if enabled {
            autoMountAttempts.formUnion(volumes.compactMap(\.volumeUUID))
        }
    }

    func setAutomaticMount(_ enabled: Bool, for volume: NTFSVolume) {
        guard let volumeUUID = volume.volumeUUID else {
            append(.warning, "\(volume.displayName) 没有稳定的卷 UUID，无法启用自动挂载。")
            return
        }
        settings.setAutomaticMount(enabled, for: volumeUUID)
        autoMountAttempts.insert(volumeUUID)
        append(.info, enabled
            ? "已允许 \(volume.displayName) 自动挂载，将从下次接入时生效。"
            : "已取消 \(volume.displayName) 的自动挂载授权。")
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try loginItemManager.setEnabled(enabled)
            loginItemState = loginItemManager.state
            loginItemMessage = loginItemState == .requiresApproval
                ? "请在系统设置 > 通用 > 登录项中批准 Mac NTFS。"
                : (enabled ? "已注册登录启动。" : "已取消登录启动。")
            append(.success, loginItemMessage)
        } catch {
            loginItemState = loginItemManager.state
            loginItemMessage = "登录项更新失败：\(error.localizedDescription)"
            append(.error, loginItemMessage)
        }
    }

    func refreshLoginItemState() {
        loginItemState = loginItemManager.state
    }

    func refreshDiagnostics() {
        guard !isRefreshing, !isRefreshingDiagnostics, activeVolumeOperation == nil else {
            diagnosticMessage = "磁盘操作或系统刷新正在进行，请稍候。"
            return
        }

        isRefreshing = true
        isRefreshingDiagnostics = true
        diagnosticMessage = "正在重新检测驱动与 NTFS 卷。"
        let ignoreSystemDrivers = testsOpenBackend

        Task { [weak self] in
            guard let self else { return }
            async let inspectedDependencies = mountService.inspectDependencies(
                ignoreSystemDrivers: ignoreSystemDrivers
            )
            async let scannedVolumes = diskService.listNTFSVolumes()

            let newDependencies = await inspectedDependencies
            dependencies = newDependencies
            do {
                let newVolumes = try await scannedVolumes
                volumes = newVolumes
                preserveSelection(in: newVolumes)
                retainRelevantAutoMountAttempts(for: newVolumes)
                isRefreshing = false
                isRefreshingDiagnostics = false
                append(.success, "诊断中心已重新检测系统状态。")
                rebuildDiagnosticReport(message: "驱动与磁盘状态已重新检测。")
            } catch {
                isRefreshing = false
                isRefreshingDiagnostics = false
                diagnosticMessage = "诊断刷新失败：\(error.localizedDescription)"
                append(.error, diagnosticMessage)
                rebuildDiagnosticReport(message: diagnosticMessage)
            }
        }
    }

    func copyDiagnostics() {
        rebuildDiagnosticReport(message: "诊断信息已复制到剪贴板。")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(diagnosticReport, forType: .string)
    }

    func exportDiagnostics() {
        rebuildDiagnosticReport(message: "请选择诊断报告保存位置。")
        let panel = NSSavePanel()
        panel.title = "导出诊断报告"
        panel.nameFieldStringValue = "Mac-NTFS-Diagnostics.txt"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let url = panel.url else {
            diagnosticMessage = "已取消导出。"
            return
        }

        do {
            try diagnosticReport.write(to: url, atomically: true, encoding: .utf8)
            diagnosticMessage = "诊断报告已导出到 \(url.lastPathComponent)。"
            append(.success, diagnosticMessage)
        } catch {
            diagnosticMessage = "导出失败：\(error.localizedDescription)"
            append(.error, diagnosticMessage)
        }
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

    private func beginReadWriteMount(for volume: NTFSVolume, automatic: Bool) {
        guard activeVolumeOperation == nil, !volume.isMounted else { return }

        let currentDependencies = dependencies
        let profile = settings.mountProfile
        activeVolumeOperation = .healthCheck
        operationFeedback = OperationFeedback(
            volumeID: volume.id,
            kind: .progress,
            title: "正在执行写入前健康检查",
            detail: "正在只读检查 \(volume.displayName)，请保持磁盘连接。"
        )
        append(.info, "正在对 \(volume.displayName) 执行写入前健康检查。")

        Task { [weak self] in
            guard let self else { return }
            let report = await mountService.checkHealth(volume, dependencies: currentDependencies)
            latestHealthReport = report
            activeVolumeOperation = nil

            if report.state == .blocked {
                operationFeedback = OperationFeedback(
                    volumeID: volume.id,
                    kind: .error,
                    title: report.title,
                    detail: report.detail
                )
                append(.error, report.detail)
                processAutomaticMountIfNeeded()
                return
            }

            let pending = PendingReadWriteMount(
                volume: volume,
                dependencies: currentDependencies,
                profile: profile
            )

            if report.requiresConfirmation {
                if automatic {
                    operationFeedback = OperationFeedback(
                        volumeID: volume.id,
                        kind: .warning,
                        title: "已跳过自动挂载",
                        detail: report.detail
                    )
                    append(.warning, "自动挂载已跳过 \(volume.displayName)：\(report.detail)")
                    processAutomaticMountIfNeeded()
                } else {
                    pendingReadWriteMount = pending
                    healthConfirmation = report
                    operationFeedback = OperationFeedback(
                        volumeID: volume.id,
                        kind: .warning,
                        title: report.title,
                        detail: report.detail
                    )
                    append(.warning, report.detail)
                }
                return
            }

            executeReadWriteMount(pending)
        }
    }

    private func executeReadWriteMount(_ pending: PendingReadWriteMount) {
        guard activeVolumeOperation == nil else { return }

        activeVolumeOperation = .mountReadWrite
        operationFeedback = OperationFeedback(
            volumeID: pending.volume.id,
            kind: .progress,
            title: "正在请求授权并读写挂载",
            detail: "使用 \(pending.dependencies.providerLabel) 的\(pending.profile.title)策略，请完成 macOS 授权。"
        )
        append(
            .info,
            "将使用 \(pending.dependencies.providerLabel) 以\(pending.profile.title)策略读写挂载 \(pending.volume.displayName)。"
        )

        Task { [weak self] in
            guard let self else { return }
            do {
                try await mountService.mountReadWrite(
                    pending.volume,
                    dependencies: pending.dependencies,
                    profile: pending.profile
                )
                activeVolumeOperation = nil
                operationFeedback = OperationFeedback(
                    volumeID: pending.volume.id,
                    kind: .success,
                    title: "读写挂载完成",
                    detail: "\(pending.volume.displayName) 已可在 Finder 中读写。"
                )
                append(.success, "\(pending.volume.displayName) 已按读写方式挂载。")
                refresh()
            } catch {
                activeVolumeOperation = nil
                operationFeedback = OperationFeedback(
                    volumeID: pending.volume.id,
                    kind: .error,
                    title: "读写挂载失败",
                    detail: error.localizedDescription
                )
                append(.error, error.localizedDescription)
                processAutomaticMountIfNeeded()
            }
        }
    }

    private func processAutomaticMountIfNeeded() {
        guard
            settings.autoMountEnabled,
            activeVolumeOperation == nil,
            !isRefreshing,
            dependencies.canReadWrite
        else {
            return
        }

        guard let candidate = volumes.first(where: automaticMountCandidate) else { return }
        guard let volumeUUID = candidate.volumeUUID else { return }
        autoMountAttempts.insert(volumeUUID)
        append(.info, "检测到已授权卷 \(candidate.displayName)，准备自动挂载。")
        beginReadWriteMount(for: candidate, automatic: true)
    }

    private func automaticMountCandidate(_ volume: NTFSVolume) -> Bool {
        guard
            !volume.isMounted,
            !volume.isInternal,
            !volume.isMediaReadOnly,
            let volumeUUID = volume.volumeUUID,
            settings.automaticVolumeIDs.contains(volumeUUID)
        else {
            return false
        }
        return !autoMountAttempts.contains(volumeUUID)
    }

    private func retainRelevantAutoMountAttempts(for volumes: [NTFSVolume]) {
        let presentIDs = Set(volumes.compactMap(\.volumeUUID))
        autoMountAttempts.formIntersection(presentIDs)
    }

    private func markSelectedVolumeAsHandledForAutoMount() {
        guard let volumeUUID = selectedVolume?.volumeUUID else { return }
        autoMountAttempts.insert(volumeUUID)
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
        let start = startingMessage(volume)
        operationFeedback = OperationFeedback(
            volumeID: volume.id,
            kind: .progress,
            title: start,
            detail: "请保持磁盘连接，完成后卷状态会自动更新。"
        )
        append(.info, start)

        Task { [weak self] in
            guard let self else { return }

            do {
                try await action(mountService, volume, currentDependencies)
                activeVolumeOperation = nil
                let success = successMessage(volume)
                operationFeedback = OperationFeedback(
                    volumeID: volume.id,
                    kind: .success,
                    title: success,
                    detail: "操作已完成，正在刷新磁盘状态。"
                )
                append(.success, success)
                refresh()
            } catch {
                activeVolumeOperation = nil
                operationFeedback = OperationFeedback(
                    volumeID: volume.id,
                    kind: .error,
                    title: "磁盘操作失败",
                    detail: error.localizedDescription
                )
                append(.error, error.localizedDescription)
                processAutomaticMountIfNeeded()
            }
        }
    }

    private func rebuildDiagnosticReport(message: String) {
        let snapshot = DiagnosticSnapshot(
            dependencies: dependencies,
            volumes: volumes,
            logs: logs,
            latestHealthReport: latestHealthReport,
            autoDetectionLabel: autoDetectionLabel,
            autoMountEnabled: settings.autoMountEnabled,
            automaticVolumeIDs: settings.automaticVolumeIDs,
            mountProfile: settings.mountProfile,
            appearance: settings.appearance,
            loginItemState: loginItemState,
            testsOpenBackend: testsOpenBackend
        )
        diagnosticReport = diagnosticBuilder.makeReport(snapshot: snapshot)
        diagnosticMessage = message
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
        Set(volumes.map {
            "\($0.deviceIdentifier)|\($0.volumeUUID ?? "-")|\($0.mountPoint ?? "-")|\($0.isReadOnly)"
        })
    }
}
