import SwiftUI

@main
struct DotHearApp: App {
    var body: some Scene {
        Window("dotHear", id: "main") {
            MainView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        #if DEBUG
            .commands {
                CommandMenu("Debug") { ListeningCheckCommand() }
            }
        #endif

        MenuBarExtra {
            PanelView()
        } label: {
            Image("MenuBarIdle").accessibilityLabel("dotHear")
        }
        .menuBarExtraStyle(.window)

        #if DEBUG
            Window("Listening check", id: "listening-check") {
                ListeningCheckView()
            }
        #endif
    }
}

#if DEBUG
    private struct ListeningCheckCommand: View {
        @Environment(\.openWindow) private var openWindow

        var body: some View {
            Button("Listening check") { openWindow(id: "listening-check") }
        }
    }
#endif
