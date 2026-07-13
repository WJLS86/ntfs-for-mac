import Foundation

struct DependencyInspector: Sendable {
    func inspect(ignoreSystemDrivers: Bool) -> DependencyStatus {
        let fileManager = FileManager.default
        let macFUSEPath = macFUSECandidates.first {
            fileManager.fileExists(atPath: $0)
        }
        let macFUSEVersion = macFUSEPath.flatMap(bundleVersion)
        let systemDriver = ignoreSystemDrivers
            ? nil
            : systemDriverCandidates.first { fileManager.fileExists(atPath: $0.path) }

        return DependencyStatus(
            macFUSEInstalled: macFUSEPath != nil,
            macFUSEPath: macFUSEPath,
            macFUSEVersion: macFUSEVersion,
            macFUSESupportsFSKit: supportsFSKit(macFUSEVersion: macFUSEVersion),
            ntfs3gPath: ntfs3gCandidates.first {
                fileManager.isExecutableFile(atPath: $0)
            },
            brewPath: brewCandidates.first {
                fileManager.isExecutableFile(atPath: $0)
            },
            systemDriverName: systemDriver?.name,
            systemDriverPath: systemDriver?.path,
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

    private var systemDriverCandidates: [(name: String, path: String)] {
        [
            ("Paragon NTFS", "/Library/Filesystems/ufsd_NTFS.fs"),
            ("Omni NTFS", "/Library/Filesystems/omni_ntfs.fs"),
            ("Tuxera NTFS", "/Library/Filesystems/fusefs_txantfs.fs"),
            ("Tuxera NTFS", "/Library/Filesystems/tuxera_ntfs.fs")
        ]
    }

    private func bundleVersion(at path: String) -> String? {
        guard let info = NSDictionary(contentsOfFile: path + "/Contents/Info.plist") as? [String: Any] else {
            return nil
        }
        return info["CFBundleShortVersionString"] as? String
            ?? info["CFBundleVersion"] as? String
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
