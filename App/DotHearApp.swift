import SwiftUI

@main
struct DotHearApp: App {
    var body: some Scene {
        // The waveform symbol stands in until the logo is settled.
        MenuBarExtra("dotHear", systemImage: "waveform") {
            PanelView()
        }
        .menuBarExtraStyle(.window)

        #if DEBUG
            Window("Listening check", id: "listening-check") {
                ListeningCheckView()
            }
        #endif
    }
}
