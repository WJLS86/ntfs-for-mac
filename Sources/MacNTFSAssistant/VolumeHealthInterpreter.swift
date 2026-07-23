import Foundation

struct VolumeHealthInterpreter: Sendable {
    func report(
        for volume: NTFSVolume,
        tool: String,
        result: ShellResult,
        checkedAt: Date = Date()
    ) -> VolumeHealthReport {
        let output = result.combinedOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = output.lowercased()

        if let reason = blockedReason(in: normalized) {
            return VolumeHealthReport(
                volumeID: volume.id,
                volumeName: volume.displayName,
                state: .blocked,
                title: "已阻止读写挂载",
                detail: reason,
                tool: tool,
                rawOutput: limited(output),
                checkedAt: checkedAt
            )
        }

        if result.succeeded {
            return VolumeHealthReport(
                volumeID: volume.id,
                volumeName: volume.displayName,
                state: .safe,
                title: "健康检查通过",
                detail: "未检测到会阻止写入的 NTFS 状态。",
                tool: tool,
                rawOutput: limited(output),
                checkedAt: checkedAt
            )
        }

        return VolumeHealthReport(
            volumeID: volume.id,
            volumeName: volume.displayName,
            state: .warning,
            title: "健康检查结论不确定",
            detail: "检查工具未返回明确的安全结论。请先在 Windows 中运行 chkdsk，并确认已关闭快速启动。",
            tool: tool,
            rawOutput: limited(output),
            checkedAt: checkedAt
        )
    }

    private func blockedReason(in output: String) -> String? {
        let patterns: [(String, String)] = [
            ("hibernat", "该卷可能处于 Windows 休眠状态。请回到 Windows 完整关机后重试。"),
            ("fast startup", "检测到 Windows 快速启动残留。请关闭快速启动并完整关机后重试。"),
            ("fast restart", "检测到 Windows 快速启动残留。请关闭快速启动并完整关机后重试。"),
            ("unsafe state", "NTFS 卷处于不安全状态，继续写入可能损坏数据。"),
            ("volume is dirty", "NTFS 卷带有脏标记。请先在 Windows 中运行 chkdsk。"),
            ("is marked dirty", "NTFS 卷带有脏标记。请先在 Windows 中运行 chkdsk。"),
            ("metadata kept in windows cache", "Windows 仍保留该卷的缓存元数据，当前不适合写入。"),
            ("run chkdsk", "检查工具要求运行 chkdsk；问题修复前不会执行写入。"),
            ("errors were found", "检查工具发现文件系统错误。请先在 Windows 中运行 chkdsk。"),
            ("corrupt", "检查结果包含文件系统损坏迹象。请先备份并在 Windows 中修复。")
        ]
        return patterns.first { output.contains($0.0) }?.1
    }

    private func limited(_ output: String) -> String? {
        guard !output.isEmpty else { return nil }
        return String(output.prefix(8_000))
    }
}
