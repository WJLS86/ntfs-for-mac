import Foundation

private var failures = 0

@MainActor
private func expect(
    _ condition: @autoclosure () -> Bool,
    _ message: String,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    guard condition() else {
        failures += 1
        fputs("FAIL: \(message) (\(file):\(line))\n", stderr)
        return
    }
}

private func status(
    macFUSE: Bool = false,
    supportsFSKit: Bool = false,
    ntfs3g: String? = nil,
    ntfs3gVersion: String? = nil,
    ntfsfix: String? = nil,
    systemDriver: String? = nil
) -> DependencyStatus {
    DependencyStatus(
        macFUSEInstalled: macFUSE,
        macFUSEPath: macFUSE ? "/Library/Filesystems/macfuse.fs" : nil,
        macFUSEVersion: macFUSE ? "5.0.0" : nil,
        macFUSESupportsFSKit: supportsFSKit,
        ntfs3gPath: ntfs3g,
        ntfs3gVersion: ntfs3gVersion,
        ntfsfixPath: ntfsfix,
        brewPath: nil,
        systemDriverName: systemDriver,
        systemDriverPath: systemDriver == nil ? nil : "/Library/Filesystems/driver.fs",
        systemDriverVersion: systemDriver == nil ? nil : "1.0.0",
        systemDriverCheckPath: systemDriver == nil ? nil : "/Library/Filesystems/driver.fs/verify",
        systemDriverCheckArguments: systemDriver == nil ? [] : ["-n"],
        ignoresSystemDrivers: false
    )
}

private let volume = NTFSVolume(
    id: "disk4s1",
    deviceIdentifier: "disk4s1",
    parentDisk: "disk4",
    volumeName: "Work:Disk",
    fileSystem: "Windows_NTFS",
    volumeUUID: "TEST-UUID",
    mountPoint: nil,
    size: 1_000_000,
    isInternal: false,
    isReadOnly: true,
    isMediaReadOnly: false
)

expect(status(systemDriver: "Paragon NTFS").preferredBackend.kind == .systemDriver,
       "系统驱动应具有最高优先级")
expect(status(macFUSE: true, supportsFSKit: true, ntfs3g: "/ntfs-3g").preferredBackend.kind == .macFUSEFSKit,
       "满足条件时应选择 FSKit 后端")
expect(status(macFUSE: true, ntfs3g: "/ntfs-3g").preferredBackend.kind == .macFUSELegacy,
       "开源组件就绪时应选择兼容后端")
expect(DependencyStatus.unavailable.preferredBackend.kind == .unavailable,
       "缺少依赖时应报告不可用")

let resolver = MountPointResolver(volumesRoot: "/Volumes")
expect(resolver.sanitizedName(volume.displayName, fallback: volume.deviceIdentifier) == "Work-Disk",
       "挂载点名称应替换不安全字符")
expect(resolver.suggestedMountPoint(for: volume, isOccupied: { _ in false }) == "/Volumes/Work-Disk-RW",
       "首选挂载点应稳定可预测")
let occupied = Set(["/Volumes/Work-Disk-RW", "/Volumes/Work-Disk-RW-2"])
expect(resolver.suggestedMountPoint(for: volume, isOccupied: occupied.contains) == "/Volumes/Work-Disk-RW-3",
       "挂载点冲突时应递增后缀")

let commandBuilder = NTFS3GCommandBuilder()
let fsKitScript = commandBuilder.mountScript(
    for: volume,
    dependencies: status(macFUSE: true, supportsFSKit: true, ntfs3g: "/ntfs-3g"),
    mountPoint: "/Volumes/Test-RW",
    profile: .balanced
)
expect(fsKitScript.contains("-obackend=fskit"),
       "FSKit 后端必须显式传入 backend=fskit")
let legacyScript = commandBuilder.mountScript(
    for: volume,
    dependencies: status(macFUSE: true, ntfs3g: "/ntfs-3g"),
    mountPoint: "/Volumes/Test-RW",
    profile: .compatibility
)
expect(!legacyScript.contains("-obackend=fskit"),
       "传统后端不应传入 FSKit 选项")
expect(fsKitScript.contains("/usr/bin/stat -f '%u' /dev/console"),
       "挂载脚本应使用当前控制台用户，而不是管理员进程的 root UID")
expect(fsKitScript.contains("-owindows_names") && fsKitScript.contains("-ostreams_interface=openxattr"),
       "挂载脚本应保护 Windows 文件名并映射扩展属性")
expect(fsKitScript.contains("-onoatime") && fsKitScript.contains("-onegative_vncache"),
       "均衡策略应减少无效写入并启用负缓存")

let performanceScript = commandBuilder.mountScript(
    for: volume,
    dependencies: status(macFUSE: true, ntfs3g: "/ntfs-3g"),
    mountPoint: "/Volumes/Test-RW",
    profile: .performance
)
expect(performanceScript.contains("-obig_writes"),
       "性能策略应启用大块写入")

expect(SemanticVersion("macFUSE 5.3.3")! > SemanticVersion("5.3.2")!,
       "语义版本应按数字组件比较")
expect(SemanticVersion("ntfs-3g 2026.7.7 integrated FUSE")?.description == "2026.7.7",
       "版本解析应忽略产品名中的单个数字")
expect(AppAppearance.allCases == [.light, .system],
       "外观设置应提供浅色与跟随系统两种选择")

let progressFeedback = OperationFeedback(
    volumeID: volume.id,
    kind: .progress,
    title: "正在检查",
    detail: "测试"
)
expect(progressFeedback.showsProgress,
       "进行中的卷操作应暴露进度状态")

let currentStatus = status(
    macFUSE: true,
    supportsFSKit: true,
    ntfs3g: "/ntfs-3g",
    ntfs3gVersion: "2026.7.7",
    ntfsfix: "/ntfsfix"
)
expect(currentStatus.componentChecks.first { $0.id == "ntfs-3g" }?.level == .ready,
       "达到安全基线的 ntfs-3g 应报告正常")

let interpreter = VolumeHealthInterpreter()
let safeHealth = interpreter.report(
    for: volume,
    tool: "ntfsfix --no-action",
    result: ShellResult(terminationStatus: 0, standardOutput: "NTFS volume processed successfully", standardError: "")
)
expect(safeHealth.state == .safe && safeHealth.allowsAutomaticMount,
       "明确通过的健康检查应允许自动挂载")
let blockedHealth = interpreter.report(
    for: volume,
    tool: "ntfsfix --no-action",
    result: ShellResult(terminationStatus: 1, standardOutput: "Volume is dirty. Run chkdsk.", standardError: "")
)
expect(blockedHealth.state == .blocked && !blockedHealth.allowsManualMount,
       "脏卷应阻止读写挂载")

let diagnostic = DiagnosticReportBuilder().redact(
    "path=/Users/example/private/file",
    homeDirectory: "/Users/example"
)
expect(diagnostic == "path=~/private/file",
       "诊断报告应隐藏用户主目录")

do {
    let result = try SystemCommandRunner().run(
        "/usr/bin/printf",
        ["hello"],
        timeout: 2
    )
    expect(result.succeeded && result.standardOutput == "hello",
           "命令执行器应完整读取标准输出")
} catch {
    expect(false, "命令执行器不应失败：\(error)")
}

do {
    _ = try SystemCommandRunner().run("/bin/sleep", ["1"], timeout: 0.05)
    expect(false, "超时命令应抛出错误")
} catch AppShellError.commandTimedOut {
    // Expected.
} catch {
    expect(false, "超时应返回 commandTimedOut：\(error)")
}

if failures == 0 {
    print("PASS: domain and command runner tests")
} else {
    exit(1)
}
