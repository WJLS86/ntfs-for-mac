import Darwin
import Foundation

struct ShellResult: Sendable {
    let terminationStatus: Int32
    let standardOutput: String
    let standardError: String

    var succeeded: Bool { terminationStatus == 0 }

    var combinedOutput: String {
        [standardOutput, standardError]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}

enum AppShellError: LocalizedError, Sendable {
    case executableMissing(String)
    case commandFailed(String)
    case commandTimedOut(executable: String, seconds: Int)
    case invalidDiskUtilityOutput

    var errorDescription: String? {
        switch self {
        case .executableMissing(let path):
            return "找不到可执行文件：\(path)"
        case .commandFailed(let message):
            return message.isEmpty ? "系统命令执行失败。" : message
        case .commandTimedOut(let executable, let seconds):
            return "命令超时（\(seconds) 秒）：\(executable)"
        case .invalidDiskUtilityOutput:
            return "无法解析系统磁盘信息。"
        }
    }
}

struct SystemCommandRunner: CommandRunning {
    static let defaultTimeout: TimeInterval = 30

    func run(
        _ executable: String,
        _ arguments: [String] = [],
        timeout: TimeInterval = defaultTimeout
    ) throws -> ShellResult {
        guard FileManager.default.isExecutableFile(atPath: executable) else {
            throw AppShellError.executableMissing(executable)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        let outputBuffer = LockedDataBuffer()
        let errorBuffer = LockedDataBuffer()
        outputPipe.fileHandleForReading.readabilityHandler = { handle in
            outputBuffer.append(handle.availableData)
        }
        errorPipe.fileHandleForReading.readabilityHandler = { handle in
            errorBuffer.append(handle.availableData)
        }

        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }

        do {
            try process.run()
        } catch {
            outputPipe.fileHandleForReading.readabilityHandler = nil
            errorPipe.fileHandleForReading.readabilityHandler = nil
            throw error
        }

        let deadline = DispatchTime.now() + timeout
        let timedOut = finished.wait(timeout: deadline) == .timedOut
        if timedOut {
            process.terminate()
            if finished.wait(timeout: .now() + 2) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                _ = finished.wait(timeout: .now() + 2)
            }
        }

        outputPipe.fileHandleForReading.readabilityHandler = nil
        errorPipe.fileHandleForReading.readabilityHandler = nil
        outputBuffer.append(outputPipe.fileHandleForReading.readDataToEndOfFile())
        errorBuffer.append(errorPipe.fileHandleForReading.readDataToEndOfFile())

        if timedOut {
            throw AppShellError.commandTimedOut(
                executable: executable,
                seconds: Int(timeout.rounded())
            )
        }

        return ShellResult(
            terminationStatus: process.terminationStatus,
            standardOutput: outputBuffer.string,
            standardError: errorBuffer.string
        )
    }
}

private final class LockedDataBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func append(_ chunk: Data) {
        guard !chunk.isEmpty else { return }
        lock.lock()
        data.append(chunk)
        lock.unlock()
    }

    var string: String {
        lock.lock()
        defer { lock.unlock() }
        return String(data: data, encoding: .utf8) ?? ""
    }
}

extension String {
    var shellQuoted: String {
        "'\(replacingOccurrences(of: "'", with: "'\"'\"'"))'"
    }

    var appleScriptLiteral: String {
        "\"\(replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))\""
    }
}
