import DiskArbitration
import Foundation

@MainActor
final class DiskMonitor {
    private var session: DASession?
    private var onChange: ((String) -> Void)?
    private var debounceWorkItem: DispatchWorkItem?

    func start(onChange: @escaping (String) -> Void) -> Bool {
        guard session == nil else { return true }
        guard let newSession = DASessionCreate(kCFAllocatorDefault) else { return false }

        self.onChange = onChange
        session = newSession

        let context = Unmanaged.passUnretained(self).toOpaque()

        DARegisterDiskAppearedCallback(newSession, nil, { _, context in
            DiskMonitor.handleEvent(context: context, reason: "检测到磁盘接入。")
        }, context)

        DARegisterDiskDisappearedCallback(newSession, nil, { _, context in
            DiskMonitor.handleEvent(context: context, reason: "检测到磁盘移除。")
        }, context)

        DARegisterDiskDescriptionChangedCallback(newSession, nil, nil, { _, _, context in
            DiskMonitor.handleEvent(context: context, reason: "检测到磁盘状态变化。")
        }, context)

        DASessionScheduleWithRunLoop(newSession, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        return true
    }

    func stop() {
        debounceWorkItem?.cancel()
        debounceWorkItem = nil

        if let session {
            DASessionUnscheduleFromRunLoop(session, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        }

        session = nil
        onChange = nil
    }

    nonisolated private static func handleEvent(context: UnsafeMutableRawPointer?, reason: String) {
        guard let context else { return }
        let monitor = Unmanaged<DiskMonitor>.fromOpaque(context).takeUnretainedValue()
        DispatchQueue.main.async {
            monitor.scheduleRefresh(reason: reason)
        }
    }

    private func scheduleRefresh(reason: String) {
        debounceWorkItem?.cancel()

        let item = DispatchWorkItem { [weak self] in
            self?.onChange?(reason)
        }

        debounceWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: item)
    }
}
