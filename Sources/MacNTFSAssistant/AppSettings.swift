import Foundation

@MainActor
final class AppSettings: ObservableObject {
    @Published private(set) var autoMountEnabled: Bool
    @Published private(set) var mountProfile: NTFS3GMountProfile
    @Published private(set) var automaticVolumeIDs: Set<String>
    @Published private(set) var appearance: AppAppearance

    private let defaults: UserDefaults

    private enum Key {
        static let autoMountEnabled = "autoMountEnabled"
        static let mountProfile = "ntfs3gMountProfile"
        static let automaticVolumeIDs = "automaticVolumeIDs"
        static let appearance = "appearance"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        autoMountEnabled = defaults.bool(forKey: Key.autoMountEnabled)
        mountProfile = NTFS3GMountProfile(
            rawValue: defaults.string(forKey: Key.mountProfile) ?? ""
        ) ?? .balanced
        automaticVolumeIDs = Set(defaults.stringArray(forKey: Key.automaticVolumeIDs) ?? [])
        appearance = AppAppearance(rawValue: defaults.string(forKey: Key.appearance) ?? "") ?? .light
    }

    func setAutoMountEnabled(_ enabled: Bool) {
        autoMountEnabled = enabled
        defaults.set(enabled, forKey: Key.autoMountEnabled)
    }

    func setMountProfile(_ profile: NTFS3GMountProfile) {
        mountProfile = profile
        defaults.set(profile.rawValue, forKey: Key.mountProfile)
    }

    func setAutomaticMount(_ enabled: Bool, for volumeUUID: String) {
        if enabled {
            automaticVolumeIDs.insert(volumeUUID)
        } else {
            automaticVolumeIDs.remove(volumeUUID)
        }
        defaults.set(automaticVolumeIDs.sorted(), forKey: Key.automaticVolumeIDs)
    }

    func setAppearance(_ appearance: AppAppearance) {
        self.appearance = appearance
        defaults.set(appearance.rawValue, forKey: Key.appearance)
    }

    func automaticallyMounts(_ volume: NTFSVolume) -> Bool {
        guard let volumeUUID = volume.volumeUUID else { return false }
        return automaticVolumeIDs.contains(volumeUUID)
    }
}
