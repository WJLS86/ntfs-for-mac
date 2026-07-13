import Foundation

struct InstallerService: InstallerServicing {
    var bundledMacFUSEInstallerURL: URL? {
        let candidates = [
            "Installers/macFUSE.pkg",
            "Installers/macFUSE.dmg"
        ]

        return candidates
            .compactMap {
                Bundle.main.resourceURL?
                    .appendingPathComponent($0)
                    .standardizedFileURL
                    .existingFileURL
            }
            .first
    }
}

private extension URL {
    var existingFileURL: URL? {
        FileManager.default.fileExists(atPath: path) ? self : nil
    }
}
