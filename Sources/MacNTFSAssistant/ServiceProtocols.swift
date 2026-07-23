import Foundation

protocol DiskServicing: Sendable {
    func listNTFSVolumes() async throws -> [NTFSVolume]
}

protocol MountServicing: Sendable {
    func inspectDependencies(ignoreSystemDrivers: Bool) async -> DependencyStatus
    func checkHealth(_ volume: NTFSVolume, dependencies: DependencyStatus) async -> VolumeHealthReport
    func mountReadOnly(_ volume: NTFSVolume) async throws
    func mountReadWrite(
        _ volume: NTFSVolume,
        dependencies: DependencyStatus,
        profile: NTFS3GMountProfile
    ) async throws
    func unmount(_ volume: NTFSVolume) async throws
    func eject(_ volume: NTFSVolume) async throws
    func installHint(dependencies: DependencyStatus) -> String
}

protocol InstallerServicing {
    var bundledMacFUSEInstallerURL: URL? { get }
}

@MainActor
protocol LoginItemManaging: AnyObject {
    var state: LoginItemState { get }
    func setEnabled(_ enabled: Bool) throws
}

protocol CommandRunning: Sendable {
    func run(
        _ executable: String,
        _ arguments: [String],
        timeout: TimeInterval
    ) throws -> ShellResult
}

enum ApplicationLinks {
    static let macFUSE = "https://macfuse.github.io/"
    static let macPortsNTFS3G = "https://ports.macports.org/port/ntfs-3g/"
    static let ntfs3gSource = "https://www.tuxera.com/community/open-source-ntfs-3g/"
}
