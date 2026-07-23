import Foundation

struct DependencyInspector: Sendable {
    private let commandRunner: any CommandRunning

    init(commandRunner: any CommandRunning = SystemCommandRunner()) {
        self.commandRunner = commandRunner
    }

    func inspect(ignoreSystemDrivers: Bool) async -> DependencyStatus {
        await Task.detached(priority: .utility) {
            inspectSynchronously(ignoreSystemDrivers: ignoreSystemDrivers)
        }.value
    }

    private func inspectSynchronously(ignoreSystemDrivers: Bool) -> DependencyStatus {
        let fileManager = FileManager.default
        let macFUSEPath = macFUSECandidates.first {
            fileManager.fileExists(atPath: $0)
        }
        let macFUSEVersion = macFUSEPath.flatMap(bundleVersion)
        let systemDriver = ignoreSystemDrivers
            ? nil
            : systemDriverCandidates.first { fileManager.fileExists(atPath: $0.path) }
        let ntfs3gPath = ntfs3gCandidates.first {
            fileManager.isExecutableFile(atPath: $0)
        }
        let systemDriverCheck = systemDriver.flatMap { verificationCommand(at: $0.path) }

        return DependencyStatus(
            macFUSEInstalled: macFUSEPath != nil,
            macFUSEPath: macFUSEPath,
            macFUSEVersion: macFUSEVersion,
            macFUSESupportsFSKit: supportsFSKit(macFUSEVersion: macFUSEVersion),
            ntfs3gPath: ntfs3gPath,
            ntfs3gVersion: ntfs3gPath.flatMap(executableVersion),
            ntfsfixPath: ntfsfixCandidates(near: ntfs3gPath).first {
                fileManager.isExecutableFile(atPath: $0)
            },
            brewPath: brewCandidates.first {
                fileManager.isExecutableFile(atPath: $0)
            },
            systemDriverName: systemDriver?.name,
            systemDriverPath: systemDriver?.path,
            systemDriverVersion: systemDriver.flatMap(productVersion),
            systemDriverCheckPath: systemDriverCheck?.path,
            systemDriverCheckArguments: systemDriverCheck?.arguments ?? [],
            ignoresSystemDrivers: ignoreSystemDrivers
        )
    }

    private var macFUSECandidates: [String] {
        [
            "/Library/Filesystems/macfuse.fs",
            "/Library/Filesystems/osxfuse.fs",
            "/Library/PreferencePanes/macFUSE.prefPane",
            "/Library/PreferencePanes/OSXFUSE.prefPane"
        ]
    }

    private var ntfs3gCandidates: [String] {
        let bundled = Bundle.main.resourceURL?
            .appendingPathComponent("Drivers/ntfs-3g/bin/ntfs-3g")
            .path
        return [
            bundled,
            "/opt/homebrew/bin/ntfs-3g",
            "/usr/local/bin/ntfs-3g",
            "/opt/local/bin/ntfs-3g",
            "/opt/homebrew/sbin/ntfs-3g",
            "/usr/local/sbin/ntfs-3g",
            "/opt/local/sbin/ntfs-3g"
        ].compactMap { $0 }
    }

    private var brewCandidates: [String] {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]
    }

    private func ntfsfixCandidates(near ntfs3gPath: String?) -> [String] {
        let bundled = Bundle.main.resourceURL?
            .appendingPathComponent("Drivers/ntfs-3g/bin/ntfsfix")
            .path
        let sibling = ntfs3gPath.map {
            URL(fileURLWithPath: $0).deletingLastPathComponent().appendingPathComponent("ntfsfix").path
        }
        return [
            bundled,
            sibling,
            "/opt/homebrew/bin/ntfsfix",
            "/opt/homebrew/sbin/ntfsfix",
            "/usr/local/bin/ntfsfix",
            "/usr/local/sbin/ntfsfix",
            "/opt/local/bin/ntfsfix",
            "/opt/local/sbin/ntfsfix"
        ].compactMap { $0 }
    }

    private var systemDriverCandidates: [(name: String, path: String, versionPaths: [String])] {
        [
            (
                "Paragon NTFS",
                "/Library/Filesystems/ufsd_NTFS.fs",
                ["/Applications/NTFS for Mac.app", "/Applications/Paragon NTFS for Mac.app"]
            ),
            (
                "Omni NTFS",
                "/Library/Filesystems/omni_ntfs.fs",
                ["/Applications/Omni NTFS.app"]
            ),
            (
                "Tuxera NTFS",
                "/Library/Filesystems/fusefs_txantfs.fs",
                ["/Applications/Tuxera Disk Manager.app", "/Applications/Tuxera NTFS.app"]
            ),
            (
                "Tuxera NTFS",
                "/Library/Filesystems/tuxera_ntfs.fs",
                ["/Applications/Tuxera Disk Manager.app", "/Applications/Tuxera NTFS.app"]
            )
        ]
    }

    private func productVersion(
        for driver: (name: String, path: String, versionPaths: [String])
    ) -> String? {
        let fileManager = FileManager.default
        if let appPath = driver.versionPaths.first(where: { fileManager.fileExists(atPath: $0) }),
           let version = bundleVersion(at: appPath) {
            return version
        }
        return bundleVersion(at: driver.path)
    }

    private func verificationCommand(at driverPath: String) -> (path: String, arguments: [String])? {
        let infoPath = driverPath + "/Contents/Info.plist"
        guard
            let info = NSDictionary(contentsOfFile: infoPath) as? [String: Any],
            let personalities = info["FSPersonalities"] as? [String: [String: Any]]
        else {
            return nil
        }

        for personality in personalities.values {
            guard let executable = personality["FSVerificationExecutable"] as? String else { continue }
            let path = driverPath + "/Contents/Resources/" + executable
            guard FileManager.default.isExecutableFile(atPath: path) else { continue }
            let arguments = (personality["FSVerificationArguments"] as? String)?
                .split(whereSeparator: \.isWhitespace)
                .map(String.init) ?? ["-n"]
            return (path, arguments)
        }
        return nil
    }

    private func bundleVersion(at path: String) -> String? {
        guard let info = NSDictionary(contentsOfFile: path + "/Contents/Info.plist") as? [String: Any] else {
            return nil
        }
        return info["CFBundleShortVersionString"] as? String
            ?? info["CFBundleVersion"] as? String
    }

    private func executableVersion(at path: String) -> String? {
        for arguments in [["--version"], ["-V"]] {
            guard let result = try? commandRunner.run(path, arguments, timeout: 5) else { continue }
            if let version = SemanticVersion(result.combinedOutput) {
                return version.description
            }
        }
        return nil
    }

    private func supportsFSKit(macFUSEVersion: String?) -> Bool {
        let osVersion = ProcessInfo.processInfo.operatingSystemVersion
        let supportsRequiredOS = osVersion.majorVersion > 15
            || (osVersion.majorVersion == 15 && osVersion.minorVersion >= 4)
        guard supportsRequiredOS, let macFUSEVersion else { return false }
        return majorVersion(from: macFUSEVersion) >= 5
    }

    private func majorVersion(from version: String) -> Int {
        let head = version.split(separator: ".").first ?? ""
        return Int(head.filter(\.isNumber)) ?? 0
    }
}
