import Foundation

struct DiskService: DiskServicing {
    private let commandRunner: any CommandRunning

    init(commandRunner: any CommandRunning = SystemCommandRunner()) {
        self.commandRunner = commandRunner
    }

    func listNTFSVolumes() async throws -> [NTFSVolume] {
        try await Task.detached(priority: .userInitiated) {
            try scanVolumes()
        }.value
    }

    private func scanVolumes() throws -> [NTFSVolume] {
        let result = try commandRunner.run(
            "/usr/sbin/diskutil",
            ["list", "-plist"],
            timeout: 30
        )
        guard result.succeeded else {
            throw AppShellError.commandFailed(result.combinedOutput)
        }

        guard
            let data = result.standardOutput.data(using: .utf8),
            let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
        else {
            throw AppShellError.invalidDiskUtilityOutput
        }

        let identifiers = partitionIdentifiers(from: plist)
        var volumes: [NTFSVolume] = []

        for candidate in identifiers {
            guard let info = diskInfo(for: candidate.identifier) else { continue }
            guard isNTFS(info: info, contentHint: candidate.contentHint) else { continue }
            volumes.append(volume(from: info, contentHint: candidate.contentHint))
        }

        return volumes.sorted {
            $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }
    }

    private func partitionIdentifiers(from plist: [String: Any]) -> [(identifier: String, contentHint: String?)] {
        guard let disks = plist["AllDisksAndPartitions"] as? [[String: Any]] else { return [] }

        var seen = Set<String>()
        var identifiers: [(String, String?)] = []

        for disk in disks {
            let partitions = disk["Partitions"] as? [[String: Any]] ?? []

            if partitions.isEmpty, let identifier = disk["DeviceIdentifier"] as? String {
                appendUnique(identifier, disk["Content"] as? String, &seen, &identifiers)
            }

            for partition in partitions {
                guard let identifier = partition["DeviceIdentifier"] as? String else { continue }
                appendUnique(identifier, partition["Content"] as? String, &seen, &identifiers)
            }
        }

        return identifiers
    }

    private func appendUnique(
        _ identifier: String,
        _ contentHint: String?,
        _ seen: inout Set<String>,
        _ identifiers: inout [(String, String?)]
    ) {
        guard !seen.contains(identifier) else { return }
        seen.insert(identifier)
        identifiers.append((identifier, contentHint))
    }

    private func diskInfo(for identifier: String) -> [String: Any]? {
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

        return plist
    }

    private func isNTFS(info: [String: Any], contentHint: String?) -> Bool {
        let values = [
            stringValue(info, "FileSystemPersonality"),
            stringValue(info, "FileSystemName"),
            stringValue(info, "Content"),
            stringValue(info, "TypeName"),
            contentHint
        ]
        .compactMap { $0 }
        .joined(separator: " ")
        .lowercased()

        return values.contains("ntfs") || values.contains("windows_ntfs")
    }

    private func volume(from info: [String: Any], contentHint: String?) -> NTFSVolume {
        let identifier = stringValue(info, "DeviceIdentifier") ?? "unknown"
        let mountPoint = stringValue(info, "MountPoint")
        let name = stringValue(info, "VolumeName") ?? stringValue(info, "MediaName") ?? "未命名 NTFS"
        let fileSystem = stringValue(info, "FileSystemPersonality")
            ?? stringValue(info, "FileSystemName")
            ?? contentHint
            ?? "NTFS"

        return NTFSVolume(
            id: identifier,
            deviceIdentifier: identifier,
            parentDisk: stringValue(info, "ParentWholeDisk") ?? identifier,
            volumeName: name,
            fileSystem: fileSystem,
            volumeUUID: stringValue(info, "VolumeUUID"),
            mountPoint: mountPoint,
            size: int64Value(info, "TotalSize") ?? int64Value(info, "Size") ?? 0,
            isInternal: boolValue(info, "Internal") ?? false,
            isReadOnly: boolValue(info, "ReadOnlyVolume") ?? false,
            isMediaReadOnly: boolValue(info, "ReadOnlyMedia") ?? false
        )
    }

    private func stringValue(_ info: [String: Any], _ key: String) -> String? {
        guard let value = info[key] as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func int64Value(_ info: [String: Any], _ key: String) -> Int64? {
        if let value = info[key] as? Int64 { return value }
        if let value = info[key] as? Int { return Int64(value) }
        if let value = info[key] as? NSNumber { return value.int64Value }
        return nil
    }

    private func boolValue(_ info: [String: Any], _ key: String) -> Bool? {
        if let value = info[key] as? Bool { return value }
        if let value = info[key] as? NSNumber { return value.boolValue }
        return nil
    }
}
