import SwiftUI

@main
struct MacNTFSAssistantApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appDelegate.model)
                .environmentObject(appDelegate.model.settings)
                .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { notification in
                    // Closing the window hides it instead of quitting so the
                    // menu bar extra keeps running.
                    if let window = notification.object as? NSWindow,
                       window.title.contains("Mac NTFS") {
                        window.orderOut(nil)
                    }
                }
        }
        .windowStyle(.titleBar)
        .commands {
            CommandGroup(replacing: .newItem) { }
        }

        MenuBarExtra {
            MenuBarView(model: appDelegate.model)
        } label: {
            let mounted = appDelegate.model.volumes.first { $0.isMounted }
            if let vol = mounted {
                Image(systemName: "externaldrive.fill")
                Text(vol.displayName)
                    .lineLimit(1)
            } else if !appDelegate.model.volumes.isEmpty {
                Image(systemName: "externaldrive")
                Text("\(appDelegate.model.volumes.count)")
            } else {
                Image(systemName: "externaldrive.badge.questionmark")
            }
        }
        .menuBarExtraStyle(.menu)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Start auto-detection so the menu bar is useful immediately.
        model.startAutoDetection()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep running when the user closes the window — the menu bar extra
        // stays alive for quick access.
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stopAutoDetection()
    }
}
