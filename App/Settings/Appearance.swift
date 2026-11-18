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
            // Drawn here, not a segmented `Picker`: that one fills the chosen part with
            // the Mac's accent color, whatever tint it is given.
            let picked = picked
            let track = RoundedRectangle(cornerRadius: Tokens.controlRadius)
            HStack(spacing: 2) {
                ForEach(Appearance.allCases) { choice in
                    Button(choice.name) { self.picked = choice }
                        .buttonStyle(PartStyle(isOn: choice == picked))
                        .accessibilityAddTraits(choice == picked ? .isSelected : [])
                }
            }
            .padding(2)
            .background(Tokens.raised, in: track)
            .overlay(track.strokeBorder(Tokens.line, lineWidth: 1))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Appearance")
            .onChange(of: picked) { picked.apply() }
        }
    }
}

/// One part of the appearance control. The chosen one is filled with ink.
private struct PartStyle: PrimitiveButtonStyle {
    let isOn: Bool

    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(Face(isOn: isOn))
            .modifier(KeyboardRing(radius: Tokens.controlRadius - 2))
    }

    private struct Face: ButtonStyle {
        let isOn: Bool

        func makeBody(configuration: Configuration) -> some View {
            let shape = RoundedRectangle(cornerRadius: Tokens.controlRadius - 2)
            configuration.label
                .font(Tokens.body)
                .foregroundStyle(isOn ? Tokens.accentInk : Tokens.ink)
                .frame(width: 68, height: Tokens.controlHeight - 4)
                .background(isOn ? Tokens.ink : configuration.isPressed ? Tokens.shell : .clear, in: shape)
                .contentShape(shape)
        }
    }
}
