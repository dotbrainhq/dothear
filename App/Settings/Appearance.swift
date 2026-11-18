import AppKit
import SwiftUI

/// Light, dark, or whatever the Mac is set to. One choice for every dotHear window.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    static let key = "appearance"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// What was picked in Settings. In a debug build `-dark YES` wins over it for that
    /// launch, so a dark check does not depend on what is saved.
    static var chosen: Appearance {
        #if DEBUG
            if UserDefaults.standard.bool(forKey: "dark") { return .dark }
        #endif
        return UserDefaults.standard.string(forKey: key).flatMap(Appearance.init) ?? .system
    }

    /// The colors in `Tokens` follow the app's appearance, so this is all it takes.
    func apply() {
        NSApplication.shared.appearance =
            switch self {
            case .system: nil
            case .light: NSAppearance(named: .aqua)
            case .dark: NSAppearance(named: .darkAqua)
            }
    }
}

struct AppearanceGroup: View {
    @AppStorage(Appearance.key) private var picked = Appearance.system

    var body: some View {
        SettingsGroup(title: "Appearance", about: "System follows your Mac.") {
            Picker("Appearance", selection: $picked) {
                ForEach(Appearance.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .onChange(of: picked) { picked.apply() }
        }
    }
}
