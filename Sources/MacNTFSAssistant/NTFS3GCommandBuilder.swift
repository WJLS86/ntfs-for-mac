import Foundation

struct NTFS3GCommandBuilder: Sendable {
    func mountScript(
        for volume: NTFSVolume,
        dependencies: DependencyStatus,
        mountPoint: String,
        profile: NTFS3GMountProfile
    ) -> String {
        let ntfs3g = dependencies.ntfs3gPath ?? "/opt/local/bin/ntfs-3g"
        var options = [
            "-olocal",
            "-oallow_other",
            "-oauto_xattr",
            "-oauto_cache",
            "-owindows_names",
            "-ostreams_interface=openxattr"
        ]

        switch profile {
        case .compatibility:
            break
        case .balanced:
            options += ["-onoatime", "-onegative_vncache"]
        case .performance:
            options += ["-onoatime", "-onegative_vncache", "-obig_writes"]
        }

        if dependencies.preferredBackend.kind == .macFUSEFSKit {
            options.append("-obackend=fskit")
        }

        let optionArguments = options.joined(separator: " ")

        return """
        set -e
        console_uid=$(/usr/bin/stat -f '%u' /dev/console)
        console_gid=$(/usr/bin/stat -f '%g' /dev/console)
        /usr/sbin/diskutil unmount force \(volume.devicePath.shellQuoted) || true
        /bin/mkdir -p \(mountPoint.shellQuoted)
        \(ntfs3g.shellQuoted) \(volume.devicePath.shellQuoted) \(mountPoint.shellQuoted) \(optionArguments) -ouid="$console_uid" -ogid="$console_gid"
        """
    }
}
