import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(model: model)
            VolumeDetailView(model: model)
        }
        .frame(minWidth: 1080, minHeight: 720)
        .background(
            ZStack {
                Theme.window
                RadialGradient(
                    colors: [Theme.accent.opacity(0.08), .clear],
                    center: .topTrailing,
                    startRadius: 40,
                    endRadius: 600
                )
            }
        )
    }
}
