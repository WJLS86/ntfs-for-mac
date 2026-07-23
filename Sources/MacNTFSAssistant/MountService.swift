import Foundation

struct MountService: MountServicing {
    private let commandRunner: any CommandRunning
    private let mountPointResolver: MountPointResolver
    private let dependencyInspector: DependencyInspector
    private let commandBuilder: NTFS3GCommandBuilder
    private let healthInterpreter: VolumeHealthInterpreter

    init(
        commandRunner: any CommandRunning = SystemCommandRunner(),
        mountPointResolver: MountPointResolver = MountPointResolver(),
        dependencyInspector: DependencyInspector? = nil,
        commandBuilder: NTFS3GCommandBuilder = NTFS3GCommandBuilder(),
        healthInterpreter: VolumeHealthInterpreter = VolumeHealthInterpreter()
    ) {
        self.commandRunner = commandRunner
        self.mountPointResolver = mountPointResolver
        self.dependencyInspector = dependencyInspector ?? DependencyInspector(commandRunner: commandRunner)
        self.commandBuilder = commandBuilder
        self.healthInterpreter = healthInterpreter
    }

    func inspectDependencies(ignoreSystemDrivers: Bool = false) async -> DependencyStatus {
        await dependencyInspector.inspect(ignoreSystemDrivers: ignoreSystemDrivers)
    }

    func checkHealth(
        _ volume: NTFSVolume,
        dependencies: DependencyStatus
    ) async -> VolumeHealthReport {
        await Task.detached(priority: .userInitiated) {
            checkHealthSynchronously(volume, dependencies: dependencies)
        }.value
    }

    func mountReadOnly(_ volume: NTFSVolume) async throws {
        try await runInBackground {
            let result = try commandRunner.run(
                "/usr/sbin/diskutil",
                ["mount", volume.deviceIdentifier],
                timeout: 60
            )
            try requireSuccess(result)
        }
    }

    func unmount(_ volume: NTFSVolume) async throws {
        try await runInBackground {
            let result = try commandRunner.run(
                "/usr/sbin/diskutil",
                ["unmount", volume.deviceIdentifier],
                timeout: 60
            )
            try requireSuccess(result)
        }
    }

    func eject(_ volume: NTFSVolume) async throws {
        try await runInBackground {
            let result = try commandRunner.run(
                "/usr/sbin/diskutil",
                ["eject", volume.parentDisk],
                timeout: 60
            )
            try requireSuccess(result)
        }
    }

    func mountReadWrite(
        _ volume: NTFSVolume,
        dependencies: DependencyStatus,
        profile: NTFS3GMountProfile
    ) async throws {
        try await runInBackground {
            try mountReadWriteSynchronously(volume, dependencies: dependencies, profile: profile)
        }
    }

    private func mountReadWriteSynchronously(
        _ volume: NTFSVolume,
        dependencies: DependencyStatus,
        profile: NTFS3GMountProfile
    ) throws {
        guard dependencies.canReadWrite else {
            throw AppShellError.commandFailed(installHint(dependencies: dependencies))
        }

        switch dependencies.preferredBackend.kind {
        case .systemDriver:
            try mountUsingSystemNTFSDriver(volume)
        case .macFUSEFSKit, .macFUSELegacy:
            try mountUsingNTFS3G(volume, dependencies: dependencies, profile: profile)
        case .unavailable:
            throw AppShellError.commandFailed(installHint(dependencies: dependencies))
        }
    }

    private func requireSuccess(_ result: ShellResult) throws {
        guard result.succeeded else {
            throw AppShellError.commandFailed(result.combinedOutput)
        }
    }

    // MARK: - System driver path

    private func mountUsingSystemNTFSDriver(_ volume: NTFSVolume) throws {
        // Force-unmount first so the system driver can retake ownership.
        _ = try? commandRunner.run(
            "/usr/sbin/diskutil",
            ["unmount", "force", volume.deviceIdentifier],
            timeout: 30
        )

        // Retry loop: wait for the unmount to settle before re-mounting.
        let script = """
        /usr/sbin/diskutil mount \(volume.devicePath.shellQuoted)
        """

        let result = try commandRunner.run("/usr/bin/osascript", [
            "-e",
            "do shell script \(script.appleScriptLiteral) with administrator privileges"
        ], timeout: 120)
        guard result.succeeded else {
            throw AppShellError.commandFailed(result.combinedOutput)
        }

        // Verify the volume actually became writable.
        if isReadOnlyVolume(volume.deviceIdentifier) == true {
            throw AppShellError.commandFailed(
                "系统已挂载该 NTFS 卷，但仍然是只读状态。请确认 Paragon/Omni/Tuxera NTFS 驱动已启用，并在系统设置中允许相关扩展。"
            )
        }

    }

    // MARK: - ntfs-3g path

    private func mountUsingNTFS3G(
        _ volume: NTFSVolume,
        dependencies: DependencyStatus,
        profile: NTFS3GMountProfile
    ) throws {
        let script = """
        do shell script \(commandBuilder.mountScript(
            for: volume,
            dependencies: dependencies,
            mountPoint: mountPointResolver.suggestedMountPoint(for: volume),
            profile: profile
        ).appleScriptLiteral) with administrator privileges
        """

        let result = try commandRunner.run("/usr/bin/osascript", ["-e", script], timeout: 120)
        guard result.succeeded else {
            throw AppShellError.commandFailed(result.combinedOutput)
        }

        if isReadOnlyVolume(volume.deviceIdentifier) == true {
            throw AppShellError.commandFailed("ntfs-3g 已挂载该卷，但系统仍报告为只读状态。")
        }
    }

    // MARK: - Helpers

    func installHint(dependencies: DependencyStatus) -> String {
        if dependencies.systemDriverName != nil {
            return "已检测到 \(dependencies.providerLabel)，可直接使用图形界面读写挂载。"
        }

        if dependencies.macFUSESupportsFSKit, dependencies.macFUSEInstalled, dependencies.ntfs3gPath != nil {
            return "已检测到 \(dependencies.providerLabel)，这是当前开源路线里更适合当前 macOS 的后端。"
        }

        if dependencies.macFUSEInstalled, dependencies.ntfs3gPath != nil {
            return "已检测到 macFUSE + ntfs-3g，可使用图形界面读写挂载。"
        }

        if dependencies.ignoresSystemDrivers {
            return "正在测试开源后端，已临时忽略系统级 NTFS 驱动。请安装 macFUSE 与 ntfs-3g 后刷新。"
        }

        // Both missing — guide toward installation.
        if !dependencies.macFUSEInstalled, dependencies.ntfs3gPath == nil {
            if dependencies.brewPath != nil {
                return "未检测到 NTFS 写入驱动。macOS 原生通常只能读取 NTFS。可通过 Homebrew 安装 macFUSE 与 ntfs-3g，或使用下方安装引导。"
            }
            return "未检测到 NTFS 写入驱动。macOS 原生通常只能读取 NTFS；如需写入，请安装 Paragon/Omni/Tuxera，或使用下方安装引导安装开源组件 macFUSE + ntfs-3g。"
        }

        // One of the two is missing.
        if dependencies.ntfs3gPath == nil {
            return "已检测到 macFUSE，但未检测到 ntfs-3g。安装 ntfs-3g 后即可通过本应用图形读写挂载。"
        }

        if !dependencies.macFUSEInstalled {
            return "已检测到 ntfs-3g，但未检测到 macFUSE。安装 macFUSE 并在系统设置中允许扩展后即可读写挂载。"
        }

        return "依赖已经就绪。"
    }

    private func isReadOnlyVolume(_ identifier: String) -> Bool? {
        guard
            let result = try? commandRunner.run(
                "/usr/sbin/diskutil",
                ["info", "-plist", identifier],
                timeout: 15
            ),
            result.succeeded,
            let data = result.standardOutput.data(using: .utf8),
            let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
        else {
            return nil
        }

        if let readOnlyVolume = plist["ReadOnlyVolume"] as? Bool {
            return readOnlyVolume
        }

        if let readOnlyVolume = plist["ReadOnlyVolume"] as? NSNumber {
            return readOnlyVolume.boolValue
        }

        return nil
    }

    private func checkHealthSynchronously(
        _ volume: NTFSVolume,
        dependencies: DependencyStatus
    ) -> VolumeHealthReport {
        if volume.isMediaReadOnly {
            return VolumeHealthReport(
                volumeID: volume.id,
                volumeName: volume.displayName,
                state: .blocked,
                title: "介质处于物理只读状态",
                detail: "系统报告该存储介质不可写。请检查硬件写保护或设备状态。",
                tool: "diskutil",
                rawOutput: nil,
                checkedAt: Date()
            )
        }

        if dependencies.preferredBackend.kind == .systemDriver {
            guard let checkPath = dependencies.systemDriverCheckPath else {
                return warningReport(
                    for: volume,
                    tool: dependencies.providerLabel,
                    detail: "当前商业驱动没有声明可安全调用的只读验证工具。请确认该卷已在 Windows 中正常关机。"
                )
            }
            return runHealthCommand(
                path: checkPath,
                arguments: dependencies.systemDriverCheckArguments,
                volume: volume,
                tool: "\(dependencies.providerLabel) 只读验证"
            )
        }

        guard let ntfsfixPath = dependencies.ntfsfixPath else {
            return warningReport(
                for: volume,
                tool: "基础检查",
                detail: "未检测到 ntfsfix，无法执行写入前深度检查。建议安装包含 ntfsfix 的 ntfs-3g，并先在 Windows 中运行 chkdsk。"
            )
        }

        return runHealthCommand(
            path: ntfsfixPath,
            arguments: ["--no-action"],
            volume: volume,
            tool: "ntfsfix --no-action"
        )
    }

    private func runHealthCommand(
        path: String,
        arguments: [String],
        volume: NTFSVolume,
        tool: String
    ) -> VolumeHealthReport {
        let argumentString = arguments.map(\.shellQuoted).joined(separator: " ")
        let command = "\(path.shellQuoted) \(argumentString) \(volume.devicePath.shellQuoted)"
        do {
            let result = try commandRunner.run(
                "/usr/bin/osascript",
                ["-e", "do shell script \(command.appleScriptLiteral) with administrator privileges"],
                timeout: 120
            )
            var report = healthInterpreter.report(
                for: volume,
                tool: tool,
                result: result
            )
            if volume.isInternal, report.state == .safe {
                report = warningReport(
                    for: volume,
                    tool: report.tool,
                    detail: "检查未发现明确错误，但这是内置磁盘。为避免影响其他系统分区，自动挂载已禁用，请确认后手动继续。",
                    rawOutput: report.rawOutput
                )
            }
            return report
        } catch {
            return warningReport(
                for: volume,
                tool: tool,
                detail: "健康检查未完成：\(error.localizedDescription)",
                rawOutput: nil
            )
        }
    }

    private func warningReport(
        for volume: NTFSVolume,
        tool: String,
        detail: String,
        rawOutput: String? = nil
    ) -> VolumeHealthReport {
        VolumeHealthReport(
            volumeID: volume.id,
            volumeName: volume.displayName,
            state: .warning,
            title: "需要手动确认",
            detail: detail,
            tool: tool,
            rawOutput: rawOutput,
            checkedAt: Date()
        )
    }

    private func runInBackground(
        _ operation: @escaping @Sendable () throws -> Void
    ) async throws {
        try await Task.detached(priority: .userInitiated, operation: operation).value
    }
}
