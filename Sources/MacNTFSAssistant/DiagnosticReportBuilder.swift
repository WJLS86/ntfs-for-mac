import Foundation

struct DiagnosticSnapshot: Sendable {
    let dependencies: DependencyStatus
    let volumes: [NTFSVolume]
    let logs: [LogEntry]
    let latestHealthReport: VolumeHealthReport?
    let autoDetectionLabel: String
    let autoMountEnabled: Bool
    let automaticVolumeIDs: Set<String>
    let mountProfile: NTFS3GMountProfile
    let appearance: AppAppearance
    let loginItemState: LoginItemState
    let testsOpenBackend: Bool
}

struct DiagnosticReportBuilder: Sendable {
    func makeReport(
        snapshot: DiagnosticSnapshot,
        generatedAt: Date = Date(),
        appVersion: String? = nil,
        operatingSystem: String = ProcessInfo.processInfo.operatingSystemVersionString,
        homeDirectory: String = NSHomeDirectory()
    ) -> String {
        var lines: [String] = [
            "Mac NTFS 诊断报告",
            "生成时间: \(Self.iso8601String(from: generatedAt))",
            "应用版本: \(appVersion ?? detectedAppVersion)",
            "系统: \(operatingSystem)",
            "架构: arm64",
            "",
            "[运行状态]",
            "磁盘检测: \(snapshot.autoDetectionLabel)",
            "后端选择: \(snapshot.dependencies.providerLabel)",
            "开源后端测试: \(snapshot.testsOpenBackend ? "开启" : "关闭")",
            "自动挂载: \(snapshot.autoMountEnabled ? "开启" : "关闭")",
            "登录启动: \(snapshot.loginItemState.label)",
            "挂载策略: \(snapshot.mountProfile.title)",
            "界面外观: \(snapshot.appearance.title)",
            "自动挂载授权卷数: \(snapshot.automaticVolumeIDs.count)",
            "",
            "[组件检查]"
        ]

        for check in snapshot.dependencies.componentChecks {
            lines.append("- \(check.title) | \(check.version ?? "未知版本") | \(check.level.label)")
            lines.append("  \(check.detail)")
        }

        lines += ["", "[NTFS 卷]"]
        if snapshot.volumes.isEmpty {
            lines.append("- 未检测到 NTFS 卷")
        } else {
            for volume in snapshot.volumes {
                lines.append(
                    "- \(volume.displayName) | \(volume.deviceIdentifier) | \(volume.formattedSize) | "
                    + "\(volume.isMounted ? "已挂载" : "未挂载") | \(volume.locationLabel)"
                )
                lines.append("  UUID: \(volume.volumeUUID ?? "不可用")")
                lines.append("  挂载点: \(volume.mountPoint ?? "无")")
                lines.append("  物理只读: \(volume.isMediaReadOnly ? "是" : "否")")
            }
        }

        lines += ["", "[最近健康检查]"]
        if let report = snapshot.latestHealthReport {
            lines.append("卷: \(report.volumeName)")
            lines.append("结论: \(report.state.rawValue) - \(report.title)")
            lines.append("工具: \(report.tool)")
            lines.append("详情: \(report.detail)")
            if let rawOutput = report.rawOutput {
                lines.append("原始输出:")
                lines.append(rawOutput)
            }
        } else {
            lines.append("尚未执行")
        }

        lines += ["", "[最近日志]"]
        for entry in snapshot.logs.suffix(30) {
            lines.append("\(entry.timeLabel) [\(entry.level.rawValue)] \(entry.message)")
        }

        return redact(lines.joined(separator: "\n"), homeDirectory: homeDirectory)
    }

    func redact(_ text: String, homeDirectory: String = NSHomeDirectory()) -> String {
        guard !homeDirectory.isEmpty else { return text }
        return text.replacingOccurrences(of: homeDirectory, with: "~")
    }

    private var detectedAppVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        switch (short, build) {
        case let (.some(short), .some(build)): return "\(short) (\(build))"
        case let (.some(short), .none): return short
        default: return "开发构建"
        }
    }

    private static func iso8601String(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withTimeZone]
        return formatter.string(from: date)
    }
}
