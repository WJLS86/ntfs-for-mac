import Foundation

struct MountPointResolver: Sendable {
    let volumesRoot: String

    init(volumesRoot: String = "/Volumes") {
        self.volumesRoot = volumesRoot
    }

    func suggestedMountPoint(for volume: NTFSVolume) -> String {
        suggestedMountPoint(for: volume) {
            FileManager.default.fileExists(atPath: $0)
        }
    }

    func suggestedMountPoint(
        for volume: NTFSVolume,
        isOccupied: (String) -> Bool
    ) -> String {
        let baseName = sanitizedName(volume.displayName, fallback: volume.deviceIdentifier)
        let primary = "\(volumesRoot)/\(baseName)-RW"
        guard isOccupied(primary) else { return primary }

        var suffix = 2
        while isOccupied("\(primary)-\(suffix)") {
            suffix += 1
        }
        return "\(primary)-\(suffix)"
    }

    func sanitizedName(_ name: String, fallback: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_ "))
        let sanitized = name.unicodeScalars
            .map { allowed.contains($0) ? Character($0) : "-" }
            .reduce(into: "") { $0.append($1) }
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return sanitized.isEmpty ? fallback : sanitized
    }
}
