import Foundation

struct NTFS3GCommandBuilder: Sendable {
    func mountScript(
        for volume: NTFSVolume,
        dependencies: DependencyStatus,
        mountPoint: String
    ) -> String {
        let ntfs3g = dependencies.ntfs3gPath ?? "/opt/local/bin/ntfs-3g"
        let backendOption = dependencies.preferredBackend.kind == .macFUSEFSKit
            ? " -obackend=fskit"
            : ""

        return """
        set -e
        /usr/sbin/diskutil unmount force \(volume.devicePath.shellQuoted) || true
        mkdir -p \(mountPoint.shellQuoted)
        \(ntfs3g.shellQuoted) \(volume.devicePath.shellQuoted) \(mountPoint.shellQuoted) -olocal -oallow_other -oauto_xattr -oauto_cache -ouid=$(id -u) -ogid=$(id -g)\(backendOption)
        """
    }
}
