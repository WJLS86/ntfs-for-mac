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
    systemDriver: String? = nil
) -> DependencyStatus {
    DependencyStatus(
        macFUSEInstalled: macFUSE,
        macFUSEPath: macFUSE ? "/Library/Filesystems/macfuse.fs" : nil,
        macFUSEVersion: macFUSE ? "5.0.0" : nil,
        macFUSESupportsFSKit: supportsFSKit,
        ntfs3gPath: ntfs3g,
        brewPath: nil,
        systemDriverName: systemDriver,
        systemDriverPath: systemDriver == nil ? nil : "/Library/Filesystems/driver.fs",
        ignoresSystemDrivers: false
    )
}

private let volume = NTFSVolume(
    id: "disk4s1",
    deviceIdentifier: "disk4s1",
    parentDisk: "disk4",
    volumeName: "Work:Disk",
    fileSystem: "Windows_NTFS",
    mountPoint: nil,
    size: 1_000_000,
    isInternal: false,
    isReadOnly: true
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
    mountPoint: "/Volumes/Test-RW"
)
expect(fsKitScript.contains("-obackend=fskit"),
       "FSKit 后端必须显式传入 backend=fskit")
let legacyScript = commandBuilder.mountScript(
    for: volume,
    dependencies: status(macFUSE: true, ntfs3g: "/ntfs-3g"),
    mountPoint: "/Volumes/Test-RW"
)
expect(!legacyScript.contains("-obackend=fskit"),
       "传统后端不应传入 FSKit 选项")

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
