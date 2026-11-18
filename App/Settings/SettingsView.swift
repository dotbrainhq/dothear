import DotHearCore
import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, speech, words, summaries, privacy

    /// Where the window opens. A button elsewhere in the app sets it before opening Settings.
    static let key = "settingsPane"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .general: "General"
        case .speech: "Speech model"
        case .words: "Word list"
        case .summaries: "Summaries"
        case .privacy: "Privacy"
        }
    }

    var icon: String {
        switch self {
        case .general: "gearshape"
        case .speech: "waveform"
        case .words: "character.book.closed"
        case .summaries: "text.alignleft"
        case .privacy: "lock"
        }
    }
}

/// The Settings window: the panes on the left, the chosen one on the right.
struct SettingsView: View {
    @AppStorage(SettingsPane.key) private var chosen = SettingsPane.general.rawValue

    private var pane: SettingsPane { SettingsPane(rawValue: chosen) ?? .general }

    /// `-settingsEnd YES` opens a pane scrolled to its last group, and `-settingsAt 0.5`
    /// halfway down, for a check of what is there.
    private static var opensAt: UnitPoint {
        #if DEBUG
            if UserDefaults.standard.bool(forKey: "settingsEnd") { return .bottom }
            return UnitPoint(x: 0.5, y: UserDefaults.standard.double(forKey: "settingsAt"))
        #else
            .top
        #endif
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(SettingsPane.allCases) { item in
                    Button {
                        chosen = item.rawValue
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: item.icon)
                                .font(.system(size: 12, weight: .medium))
                                .frame(width: 18)
                                .accessibilityHidden(true)
                            Text(item.name)
                        }
                        .foregroundStyle(item == pane ? Tokens.accentInk : Tokens.ink)
                    }
                    .buttonStyle(RowButtonStyle(selected: item == pane, roomy: true))
                    .accessibilityAddTraits(item == pane ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(width: 184)
            .frame(maxHeight: .infinity)
            .background(Tokens.shell.ignoresSafeArea())
            Divider().overlay(Tokens.line).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(pane.name)
                        .font(.system(size: 20, weight: .semibold))
                        .tracking(-0.2)
                        .foregroundStyle(Tokens.ink)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, 18)
                    switch pane {
                    case .general: GeneralPane()
                    case .speech: SpeechPane()
                    case .words: WordsPane()
                    case .summaries: SummariesPane()
                    case .privacy: PrivacyPane()
                    }
                }
                .padding(EdgeInsets(top: 12, leading: 24, bottom: 24, trailing: 24))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .defaultScrollAnchor(Self.opensAt)
            .modifier(NoEdgeBand())
            .background(Tokens.ground.ignoresSafeArea())
        }
        .frame(width: 740, height: 560)
        .toolbarBackground(.hidden, for: .windowToolbar)
        .background(NoTitleStrip())
        .focusEffectDisabled()
    }
}

/// Takes the title strip off the Settings window, so the sidebar and its rule run to the
/// top as they do in the main window. The pane's own heading names what is open. A
/// Settings scene ignores `windowStyle`, so the window is told directly.
private struct NoTitleStrip: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Finder() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Finder: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
            window.styleMask.insert(.fullSizeContentView)
        }
    }
}

/// macOS 26 draws a band where a scrolling page meets the title bar. This window has no
/// title strip, so the band would be the only thing left of it.
private struct NoEdgeBand: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.scrollEdgeEffectHidden(true, for: .top)
        } else {
            content
        }
    }
}

// MARK: Parts the panes share

/// A titled group inside a pane.
struct SettingsGroup<Content: View>: View {
    let title: String
    var about: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Tokens.ink)
                .accessibilityAddTraits(.isHeader)
            if let about {
                Text(about)
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink2)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)
            }
            VStack(alignment: .leading, spacing: 8) { content }
                .padding(.top, 10)
        }
        .padding(.bottom, 26)
    }
}

/// One of several answers to a question; exactly one is on. `isOff` means it cannot be
/// picked right now, and `note` says why or adds what the person should know.
struct Choice<Extra: View>: View {
    let title: String
    let about: String
    var note: String?
    let isOn: Bool
    var isOff = false
    let pick: () -> Void
    @ViewBuilder var extra: Extra

    var body: some View {
        Button(action: pick) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    Circle().strokeBorder(isOff ? Tokens.line : Tokens.ink, lineWidth: 1.5)
                    if isOn { Circle().fill(Tokens.ink).padding(4.5) }
                }
                .frame(width: 16, height: 16)
                .padding(.top, 1)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isOff ? Tokens.ink3 : Tokens.ink)
                    Text(about)
                        .font(Tokens.small)
                        .foregroundStyle(isOff ? Tokens.ink3 : Tokens.ink2)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if let note {
                        Text(note)
                            .font(Tokens.small)
                            .foregroundStyle(Tokens.ink)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                    }
                    extra
                }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
        }
        .buttonStyle(ChoiceStyle(isOn: isOn))
        .disabled(isOff)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension Choice where Extra == EmptyView {
    init(
        title: String, about: String, note: String? = nil, isOn: Bool, isOff: Bool = false,
        pick: @escaping () -> Void
    ) {
        self.init(title: title, about: about, note: note, isOn: isOn, isOff: isOff, pick: pick) {
            EmptyView()
        }
    }
}

private struct ChoiceStyle: PrimitiveButtonStyle {
    let isOn: Bool

    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(Face(isOn: isOn))
            .modifier(KeyboardRing(radius: 9))
    }

    private struct Face: ButtonStyle {
        let isOn: Bool

        func makeBody(configuration: Configuration) -> some View {
            let shape = RoundedRectangle(cornerRadius: 9)
            configuration.label
                .padding(EdgeInsets(top: 10, leading: 12, bottom: 11, trailing: 12))
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(configuration.isPressed ? Tokens.shell : Tokens.raised, in: shape)
                .overlay(
                    shape.strokeBorder(isOn ? Tokens.ink : Tokens.line, lineWidth: isOn ? 1.5 : 1)
                )
                .contentShape(shape)
        }
    }
}

/// A line of small print under a control.
struct SettingsNote: View {
    let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(words)
            .font(Tokens.small)
            .foregroundStyle(Tokens.ink2)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A fact with its value on the right, as the connections list and the shortcuts draw it.
struct SettingsLine<Trailing: View>: View {
    let title: String
    var about: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Tokens.body).foregroundStyle(Tokens.ink)
                if let about {
                    Text(about)
                        .font(Tokens.small)
                        .foregroundStyle(Tokens.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.vertical, 9)
        .overlay(alignment: .bottom) { Rectangle().fill(Tokens.lineSoft).frame(height: 1) }
    }
}
