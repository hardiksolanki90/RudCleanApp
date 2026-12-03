import AppKit
import SwiftUI

#if !SNAPSHOT
@main
#endif
struct RudCleanAppApp: App {
    var body: some Scene {
        WindowGroup("RudCleanApp", id: "main") {
            ContentView()
                .frame(minWidth: 1180, minHeight: 760)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)

        MenuBarExtra("RudCleanApp", systemImage: "r.circle.fill") {
            MenuMonitor()
        }
        .menuBarExtraStyle(.window)
    }
}

struct ContentView: View {
    @State private var tool = Tool.smartCare

    var body: some View {
        ZStack {
            Backdrop(tool: tool)
            HStack(spacing: 0) {
                Sidebar(tool: $tool)
                ZStack {
                    // All pages stay alive so results survive switching modules.
                    page(.smartCare) { SmartCareView(current: $tool) }
                    page(.cleanup) { CleanupView() }
                    page(.protection) { ProtectionView() }
                    page(.performance) { PerformanceView() }
                    page(.applications) { ApplicationsView() }
                    page(.clutter) { ClutterView() }
                    page(.lens) { SpaceLensView() }
                    page(.cloud) { CloudView() }
                    page(.tools) { ToolsView() }
                    page(.activity) { ActivityView() }
                }
            }
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.35), value: tool)
    }

    private func page<V: View>(_ t: Tool, @ViewBuilder _ v: () -> V) -> some View {
        v().opacity(tool == t ? 1 : 0).allowsHitTesting(tool == t)
    }
}
