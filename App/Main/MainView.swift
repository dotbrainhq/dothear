import DotHearCore
import SwiftUI

/// The main window. It holds the first run until dotHear is set up, then the sidebar and its pages.
struct MainView: View {
    @AppStorage(FirstRunModel.doneKey) private var isSetUp = false
    @State private var firstRun = MainView.makeFirstRun()

    var body: some View {
        Group {
            if let firstRun, !firstRun.run.isFinished {
                FirstRunView(model: firstRun)
            } else {
                FrameView()
            }
        }
        // dotHear's buttons draw their own ink ring (`KeyboardRing`), not the accent one.
        .focusEffectDisabled()
        .background(WindowButtons())
        .onChange(of: isSetUp) { _, done in
            if !done { firstRun = FirstRunModel() }
        }
    }

    private static func makeFirstRun() -> FirstRunModel? {
        let defaults = UserDefaults.standard
        #if DEBUG
            // `-firstRunStep 0` to `4` shows one screen without asking macOS for anything;
            // add `-firstRunRefused YES` for the refused state of a permission screen.
            if let step = defaults.string(forKey: "firstRunStep").flatMap(Int.init)
                .flatMap(FirstRun.Step.init)
            {
                return FirstRunModel(showing: step, refused: defaults.bool(forKey: "firstRunRefused"))
            }
        #endif
        return defaults.bool(forKey: FirstRunModel.doneKey) ? nil : FirstRunModel()
    }
}
