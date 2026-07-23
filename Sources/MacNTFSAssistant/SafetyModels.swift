import Foundation

struct SemanticVersion: Comparable, CustomStringConvertible, Sendable {
    let components: [Int]

    init?(_ rawValue: String) {
        let range = NSRange(rawValue.startIndex..<rawValue.endIndex, in: rawValue)
        let pattern = #"\d+(?:\.\d+)+"#
        guard
            let expression = try? NSRegularExpression(pattern: pattern),
            let match = expression.firstMatch(in: rawValue, range: range),
            let matchRange = Range(match.range, in: rawValue)
        else {
            return nil
        }

        let values = rawValue[matchRange].split(separator: ".").compactMap { Int($0) }
        guard values.count >= 2 else { return nil }
        components = values
    }

    static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        let count = max(lhs.components.count, rhs.components.count)
        for index in 0..<count {
            let left = index < lhs.components.count ? lhs.components[index] : 0
            let right = index < rhs.components.count ? rhs.components[index] : 0
            if left != right { return left < right }
        }
        return false
    }

    var description: String {
        components.map(String.init).joined(separator: ".")
    }
}

enum SafetyLevel: String, Equatable, Sendable {
    case ready
    case attention
    case blocked
    case unavailable

    var label: String {
        switch self {
        case .ready: "正常"
        case .attention: "需关注"
        case .blocked: "已阻止"
        case .unavailable: "未安装"
        }
    }
}

struct DependencyCheck: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let version: String?
    let level: SafetyLevel
    let detail: String
}

enum NTFS3GMountProfile: String, CaseIterable, Identifiable, Sendable {
    case compatibility
    case balanced
    case performance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .compatibility: "兼容"
        case .balanced: "均衡"
        case .performance: "性能"
        }
    }

    var detail: String {
        switch self {
        case .compatibility:
            "保留必要的 macOS 元数据与 Windows 文件名约束，参数最少。"
        case .balanced:
            "减少无效访问时间写入并启用负缓存，适合日常使用。"
        case .performance:
            "在均衡模式基础上启用大块写入，适合大文件传输。"
        }
    }
}

enum VolumeHealthState: String, Equatable, Sendable {
    case safe
    case warning
    case blocked

    var level: SafetyLevel {
        switch self {
        case .safe: .ready
        case .warning: .attention
        case .blocked: .blocked
        }
    }
}

struct VolumeHealthReport: Equatable, Sendable {
    let volumeID: String
    let volumeName: String
    let state: VolumeHealthState
    let title: String
    let detail: String
    let tool: String
    let rawOutput: String?
    let checkedAt: Date

    var allowsManualMount: Bool { state != .blocked }
    var allowsAutomaticMount: Bool { state == .safe }
    var requiresConfirmation: Bool { state == .warning }
}

enum AppSection: String, CaseIterable, Identifiable, Sendable {
    case volumes
    case settings
    case diagnostics

    var id: String { rawValue }
}

enum LoginItemState: Equatable, Sendable {
    case enabled
    case disabled
    case requiresApproval
    case unavailable

    var label: String {
        switch self {
        case .enabled: "已启用"
        case .disabled: "未启用"
        case .requiresApproval: "等待系统批准"
        case .unavailable: "当前不可用"
        }
    }
}

enum AppAppearance: String, CaseIterable, Identifiable, Sendable {
    case light
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: "浅色"
        case .system: "跟随系统"
        }
    }
}

enum OperationFeedbackKind: Equatable, Sendable {
    case progress
    case success
    case warning
    case error
}

struct OperationFeedback: Identifiable, Equatable, Sendable {
    let id = UUID()
    let volumeID: String
    let kind: OperationFeedbackKind
    let title: String
    let detail: String

    var showsProgress: Bool { kind == .progress }
}
