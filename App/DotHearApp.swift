import SwiftUI

@main
struct DotHearApp: App {
    var body: some Scene {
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
