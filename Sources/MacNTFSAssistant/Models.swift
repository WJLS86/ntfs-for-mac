import Foundation

struct NTFSVolume: Identifiable, Hashable, Sendable {
    let id: String
    let deviceIdentifier: String
    let parentDisk: String
    let volumeName: String
    let fileSystem: String
    let mountPoint: String?
    let size: Int64
    let isInternal: Bool
    let isReadOnly: Bool

    var displayName: String {
        let trimmed = volumeName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? deviceIdentifier : trimmed
    }

    var devicePath: String {
        "/dev/\(deviceIdentifier)"
    }

    var isMounted: Bool {
        guard let mountPoint else { return false }
        return !mountPoint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var formattedSize: String {
        guard size > 0 else { return "未知容量" }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    var locationLabel: String {
        isInternal ? "内置磁盘" : "外接磁盘"
    }
}

enum NTFSBackendKind: String, Equatable, Sendable {
    case systemDriver
    case macFUSEFSKit
    case macFUSELegacy
    case unavailable
}

struct NTFSBackend: Equatable, Sendable {
    let kind: NTFSBackendKind
    let name: String
    let detail: String
    let isReady: Bool
    let priority: Int

    var badgeText: String {
        switch kind {
        case .systemDriver:
            return "推荐"
        case .macFUSEFSKit:
            return "现代后端"
        case .macFUSELegacy:
            return "开源后端"
        case .unavailable:
            return "未就绪"
        }
    }
}

struct DependencyStatus: Equatable, Sendable {
    let macFUSEInstalled: Bool
    let macFUSEPath: String?
    let macFUSEVersion: String?
    let macFUSESupportsFSKit: Bool
    let ntfs3gPath: String?
    let brewPath: String?
    let systemDriverName: String?
    let systemDriverPath: String?
    let ignoresSystemDrivers: Bool

    static let unavailable = DependencyStatus(
        macFUSEInstalled: false,
        macFUSEPath: nil,
        macFUSEVersion: nil,
        macFUSESupportsFSKit: false,
        ntfs3gPath: nil,
        brewPath: nil,
        systemDriverName: nil,
        systemDriverPath: nil,
        ignoresSystemDrivers: false
    )

    var canReadWrite: Bool {
        preferredBackend.isReady
    }

    var usesNTFS3G: Bool {
        systemDriverName == nil && macFUSEInstalled && ntfs3gPath != nil
    }

    var usesSystemDriver: Bool {
        systemDriverName != nil
    }

    var headline: String {
        canReadWrite ? "读写组件就绪" : "需要安装读写组件"
    }

    var providerLabel: String {
        preferredBackend.name
    }

    var preferredBackend: NTFSBackend {
        if let systemDriverName {
            return NTFSBackend(
                kind: .systemDriver,
                name: systemDriverName,
                detail: "优先使用已安装的系统级 NTFS 写入驱动，稳定性最好。",
                isReady: true,
                priority: 1
            )
        }

        if macFUSEInstalled, ntfs3gPath != nil, macFUSESupportsFSKit {
            return NTFSBackend(
                kind: .macFUSEFSKit,
                name: "macFUSE FSKit + ntfs-3g",
                detail: "使用 macFUSE 的用户态 FSKit 后端，仍由 ntfs-3g 处理 NTFS 格式。",
                isReady: true,
                priority: 2
            )
        }

        if macFUSEInstalled, ntfs3gPath != nil {
            return NTFSBackend(
                kind: .macFUSELegacy,
                name: "macFUSE + ntfs-3g",
                detail: "可读写 NTFS，但属于兼容后端；macOS 15.4+ 配合 macFUSE 5+ 可使用 FSKit 路线。",
                isReady: true,
                priority: 3
            )
        }

        return NTFSBackend(
            kind: .unavailable,
            name: "未检测到",
            detail: "macOS 原生通常只能读取 NTFS；写入需要商业 NTFS 驱动，或 macFUSE + ntfs-3g。",
            isReady: false,
            priority: 4
        )
    }

    var backendCandidates: [NTFSBackend] {
        [
            NTFSBackend(
                kind: .systemDriver,
                name: systemDriverName ?? "Paragon / Omni / Tuxera",
                detail: systemDriverDetail,
                isReady: systemDriverName != nil,
                priority: 1
            ),
            NTFSBackend(
                kind: .macFUSEFSKit,
                name: "macFUSE FSKit + ntfs-3g",
                detail: macFUSESupportsFSKit
                    ? "macFUSE 版本和系统版本满足 FSKit 路线。"
                    : "需要 macOS 15.4+、macFUSE 5+，并安装 ntfs-3g。",
                isReady: macFUSEInstalled && ntfs3gPath != nil && macFUSESupportsFSKit,
                priority: 2
            ),
            NTFSBackend(
                kind: .macFUSELegacy,
                name: "macFUSE + ntfs-3g",
                detail: macFUSEInstalled && ntfs3gPath != nil
                    ? "开源读写后端已就绪。"
                    : "需要同时安装 macFUSE 与 ntfs-3g。",
                isReady: macFUSEInstalled && ntfs3gPath != nil,
                priority: 3
            )
        ]
    }

    private var systemDriverDetail: String {
        if ignoresSystemDrivers {
            return "测试开源后端时已临时忽略系统级 NTFS 驱动。"
        }

        if systemDriverName != nil {
            return "已检测到系统级 NTFS 写入驱动。"
        }

        return "未检测到商业或系统级 NTFS 写入驱动。"
    }
}

enum LogLevel: String, Sendable {
    case info = "信息"
    case success = "完成"
    case warning = "提醒"
    case error = "错误"
}

struct LogEntry: Identifiable, Sendable {
    let id = UUID()
    let date = Date()
    let level: LogLevel
    let message: String

    var timeLabel: String {
        Self.timeFormatter.string(from: date)
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()
}

enum VolumeOperation: Equatable, Sendable {
    case mountReadOnly
    case mountReadWrite
    case unmount
    case eject
}
