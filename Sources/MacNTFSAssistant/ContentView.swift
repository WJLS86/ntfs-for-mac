import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(model: model)
            Group {
                switch model.selectedSection {
                case .volumes:
                    VolumeDetailView(model: model)
                case .settings:
                    SettingsView(model: model)
                case .diagnostics:
                    DiagnosticsView(model: model)
                }
            }
        }
        .frame(minWidth: 760, minHeight: 600)
        .background(Theme.window)
        .preferredColorScheme(settings.appearance == .light ? .light : nil)
        .alert(
            "写入前需要确认",
            isPresented: Binding(
                get: { model.healthConfirmation != nil },
                set: { _ in }
            ),
            presenting: model.healthConfirmation
        ) { _ in
            Button("取消", role: .cancel) { model.cancelReadWriteMount() }
            Button("继续读写挂载", role: .destructive) { model.confirmReadWriteMount() }
        } message: { report in
            Text("\(report.detail)\n\n检查方式：\(report.tool)")
        }
    }
}
