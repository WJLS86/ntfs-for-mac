import Foundation

struct NTFSVolume: Identifiable, Hashable, Sendable {
    let id: String
    let deviceIdentifier: String
    let parentDisk: String
    let volumeName: String
    let fileSystem: String
    let volumeUUID: String?
    let mountPoint: String?
    let size: Int64
    let isInternal: Bool
    let isReadOnly: Bool
    let isMediaReadOnly: Bool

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
    let ntfs3gVersion: String?
    let ntfsfixPath: String?
    let brewPath: String?
    let systemDriverName: String?
    let systemDriverPath: String?
    let systemDriverVersion: String?
    let systemDriverCheckPath: String?
    let systemDriverCheckArguments: [String]
    let ignoresSystemDrivers: Bool

    static let unavailable = DependencyStatus(
        macFUSEInstalled: false,
        macFUSEPath: nil,
        macFUSEVersion: nil,
        macFUSESupportsFSKit: false,
        ntfs3gPath: nil,
        ntfs3gVersion: nil,
        ntfsfixPath: nil,
        brewPath: nil,
        systemDriverName: nil,
        systemDriverPath: nil,
        systemDriverVersion: nil,
        systemDriverCheckPath: nil,
        systemDriverCheckArguments: [],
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

    var hasSecurityWarnings: Bool {
        componentChecks.contains { $0.level == .attention || $0.level == .blocked }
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

    var componentChecks: [DependencyCheck] {
        var checks: [DependencyCheck] = []

        if let systemDriverName {
            checks.append(DependencyCheck(
                id: "system-driver",
                title: systemDriverName,
                version: systemDriverVersion,
                level: .attention,
                detail: systemDriverVersion == nil
                    ? "驱动已检测到，但无法读取产品版本；请在驱动自己的设置面板中确认兼容性与更新。"
                    : "已读取产品版本；升级 macOS 前仍需确认驱动厂商的兼容说明。"
            ))
        }

        checks.append(macFUSECheck)
        checks.append(ntfs3gCheck)
        checks.append(DependencyCheck(
            id: "ntfsfix",
            title: "ntfsfix 健康检查",
            version: nil,
            level: ntfsfixPath != nil ? .ready : (ntfs3gPath == nil ? .unavailable : .attention),
            detail: ntfsfixPath != nil
                ? "可在开源后端写入前执行只读健康检查。"
                : "未检测到 ntfsfix；开源后端写入前只能进行基础检查。"
        ))
        return checks
    }

    private var macFUSECheck: DependencyCheck {
        guard macFUSEInstalled else {
            return DependencyCheck(
                id: "macfuse",
                title: "macFUSE",
                version: nil,
                level: .unavailable,
                detail: "未安装；仅在使用 ntfs-3g 开源后端时需要。"
            )
        }

        let version = macFUSEVersion.flatMap(SemanticVersion.init)
        let recommended = SemanticVersion("5.3.3")!
        let currentEnough = version.map { $0 >= recommended } ?? false
        return DependencyCheck(
            id: "macfuse",
            title: "macFUSE",
            version: macFUSEVersion,
            level: currentEnough ? .ready : .attention,
            detail: currentEnough
                ? "版本达到当前推荐基线 5.3.3。"
                : "建议升级到 5.3.3 或更高版本，以获得较新的 FSKit 修复。"
        )
    }

    private var ntfs3gCheck: DependencyCheck {
        guard ntfs3gPath != nil else {
            return DependencyCheck(
                id: "ntfs-3g",
                title: "ntfs-3g",
                version: nil,
                level: .unavailable,
                detail: "未安装；商业 NTFS 驱动可不依赖此组件。"
            )
        }

        let version = ntfs3gVersion.flatMap(SemanticVersion.init)
        let recommended = SemanticVersion("2026.7.7")!
        let currentEnough = version.map { $0 >= recommended } ?? false
        return DependencyCheck(
            id: "ntfs-3g",
            title: "ntfs-3g",
            version: ntfs3gVersion,
            level: currentEnough ? .ready : .attention,
            detail: currentEnough
                ? "版本达到当前安全基线 2026.7.7。"
                : "建议升级到 2026.7.7 或更高版本；旧版本缺少近期安全修复。"
        )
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
    case healthCheck
    case mountReadOnly
    case mountReadWrite
    case unmount
    case eject
}
