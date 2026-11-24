import DotHearCore
import SwiftUI

/// A transcript, read like a script: speaker and time in a fixed left column, the words
/// beside them. Used by the live window and by the meeting page.
struct TranscriptScroll<Header: View>: View {
    let lines: [TranscriptLine]
    let marked: Set<TranscriptLine.ID>
    var query = ""
    /// Goes up by one each time the person asks for the next match.
    var nextMatch = 0
    /// True while the meeting is still running: new lines pull the view down.
    var follows = false
    /// People the calendar said were invited, whose name is on no line yet.
    var invited: [String] = []
    let setMarked: (Bool, TranscriptLine.ID) -> Void
    /// A name for one of their lines, or nil for Them; true to name every line still Them.
    let setName: (String?, TranscriptLine.ID, Bool) -> Void
    /// Scrolls with the lines, above them.
    @ViewBuilder var header: Header

    @State private var picked: TranscriptLine.ID?
    @FocusState private var isFocused: Bool
    /// A transcript with names in it gives the left column room for them.
    private var hasNames: Bool { lines.contains { $0.name != nil } }
    private let keyboard = KeyboardUse.shared
    private var names: [String] {
        var seen: Set<String> = []
        return lines.compactMap(\.name).filter { seen.insert($0).inserted }
    }

    var body: some View {
        let names = names
        let unnamed = lines.count { $0.speaker == .them && $0.name == nil }
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    header
                    ForEach(lines) { line in
                        TranscriptRow(
                            line: line, query: query, hasNames: hasNames, isPicked: picked == line.id,
                            isMarked: marked.contains(line.id),
                            pick: {
                                picked = picked == line.id ? nil : line.id
                                isFocused = true
                            },
                            setMarked: { setMarked($0, line.id) },
                            names: names, invited: invited,
                            others: unnamed - (line.speaker == .them && line.name == nil ? 1 : 0),
                            setName: { setName($0, line.id, $1) }
                        )
                        .id(line.id)
                    }
                }
                .padding(.top, 10)
                .padding(.bottom, 18)
            }
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .overlay(
                Rectangle().strokeBorder(Tokens.ink, lineWidth: 1.5)
                    .opacity(isFocused && keyboard.isMoving ? 1 : 0)
                    .allowsHitTesting(false)
            )
            .onKeyPress(.downArrow) { step(1, proxy) }
            .onKeyPress(.upArrow) { step(-1, proxy) }
            .onKeyPress(.escape) {
                guard picked != nil else { return .ignored }
                picked = nil
                return .handled
            }
            .onCopyCommand {
                guard let line = lines.first(where: { $0.id == picked }) else { return [] }
                return [NSItemProvider(object: line.plainText as NSString)]
            }
            .onChange(of: lines.last) { _, last in
                // Someone reading back, or searching, should not be dragged to the end.
                guard follows, picked == nil, query.isEmpty, let last else { return }
                proxy.scrollTo(last.id, anchor: .bottom)
            }
            .onChange(of: query) { showMatch(after: nil, proxy) }
            .onChange(of: nextMatch) { showMatch(after: picked, proxy) }
            .onChange(of: lines.map(\.id)) { _, ids in
                if let picked, !ids.contains(picked) { self.picked = nil }
            }
            .accessibilityLabel("Transcript")
        }
        .background(Tokens.ground)
    }

    private func showMatch(after current: TranscriptLine.ID?, _ proxy: ScrollViewProxy) {
        let wanted = query.trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return }
        let hits = lines.filter { $0.text.range(of: wanted, options: Meeting.searchOptions) != nil }
        guard !hits.isEmpty else { return picked = nil }
        let now = hits.firstIndex { $0.id == current }
        let next = hits[now.map { ($0 + 1) % hits.count } ?? 0]
        picked = next.id
        proxy.scrollTo(next.id, anchor: .center)
    }

    private func step(_ by: Int, _ proxy: ScrollViewProxy) -> KeyPress.Result {
        guard !lines.isEmpty else { return .ignored }
        let now = lines.firstIndex { $0.id == picked }
        let next = now.map { min(max($0 + by, 0), lines.count - 1) } ?? (by > 0 ? 0 : lines.count - 1)
        picked = lines[next].id
        proxy.scrollTo(lines[next].id)
        return .handled
    }
}

private struct TranscriptRow: View {
    let line: TranscriptLine
    let query: String
    let hasNames: Bool
    let isPicked: Bool
    let isMarked: Bool
    let pick: () -> Void
    let setMarked: (Bool) -> Void
    /// The names already in this transcript.
    let names: [String]
    /// Invited by the calendar and on no line yet: offered, never put on a line unasked.
    let invited: [String]
    /// How many other lines are still Them.
    let others: Int
    let setName: (String?, Bool) -> Void

    @State private var hovering = false
    @State private var isNaming = false
    @State private var hasRoomBelow = true

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Who(line)
                Spacer(minLength: 8)
                Text(line.isFinal ? line.timestamp : "Hearing")
                    .font(.system(size: 12, weight: line.isFinal ? .regular : .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Tokens.ink2)
                    .fixedSize()
            }
            .frame(width: hasNames ? 172 : 96)

            VStack(alignment: .leading, spacing: 4) {
                Text(words)
                    .font(.system(size: 15))
                    .lineSpacing(5)
                    .foregroundStyle(line.isFinal ? Tokens.ink : Tokens.ink3)
                    .frame(maxWidth: 620, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                if isMarked {
                    Labeled("Marked moment", icon: "flag.fill")
                        .font(Tokens.label)
                        .foregroundStyle(Tokens.ink)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Hung from the words, not the name, so the field stays inside the window.
            .overlay(alignment: .leading) {
                Color.clear
                    .frame(width: NameField.width)
                    .allowsHitTesting(false)
                    .popover(isPresented: $isNaming, arrowEdge: hasRoomBelow ? .bottom : .top) {
                        NameField(others: others) { name, all in
                            setName(name, all)
                            isNaming = false
                        } cancel: {
                            isNaming = false
                        }
                    }
            }

            Button {
                Clipboard.copy(line.plainText)
            } label: {
                Image(systemName: "doc.on.doc").font(.system(size: 12))
            }
            .buttonStyle(QuietButtonStyle(square: true))
            // Reached with the arrow keys and ⌘C, so Tab does not stop on every line.
            .focusable(false)
            .opacity(line.isFinal && (hovering || isPicked) ? 1 : 0)
            .accessibilityLabel("Copy this line")
            .frame(width: 30)
        }
        .padding(.vertical, 9)
        .padding(.horizontal, Tokens.pageSide)
        .background(ground)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onGeometryChange(for: Bool.self) { row in
            guard let shown = row.bounds(of: .scrollView) else { return true }
            return shown.maxY - row.size.height >= NameField.height
        } action: {
            hasRoomBelow = $0
        }
        .onTapGesture(perform: pick)
        .overlay { RowMenu(build: menu) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityAction(named: isMarked ? "Remove mark" : "Mark moment") {
            setMarked(!isMarked)
        }
        .accessibilityAction(named: "Copy line") { Clipboard.copy(line.plainText) }
    }

    /// A tick on who the line says now; choosing another puts that name on this line.
    private func menu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(MenuChoice.item("Copy line") { Clipboard.copy(line.plainText) })
        menu.addItem(MenuChoice.item(isMarked ? "Remove mark" : "Mark moment") { setMarked(!isMarked) })
        guard line.speaker == .them, line.isFinal else { return menu }
        let speakers = NSMenu()
        for name in names {
            speakers.addItem(MenuChoice.item(name, isOn: line.name == name) { setName(name, false) })
        }
        if !invited.isEmpty {
            speakers.addItem(.sectionHeader(title: "Invited"))
            for name in invited {
                speakers.addItem(MenuChoice.item(name) { setName(name, false) })
            }
        }
        speakers.addItem(MenuChoice.item("Someone else…") { isNaming = true })
        speakers.addItem(.separator())
        speakers.addItem(MenuChoice.item(Speaker.them.rawValue, isOn: line.name == nil) { setName(nil, false) })
        let speaker = NSMenuItem(title: "Speaker", action: nil, keyEquivalent: "")
        speaker.submenu = speakers
        menu.addItem(.separator())
        menu.addItem(speaker)
        return menu
    }

    private var ground: Color {
        if isPicked { return Tokens.accentSoft }
        if isMarked { return Tokens.markBackground }
        return hovering ? Tokens.shell : .clear
    }

    /// The line with every match of the search painted, as the mockup's `mark` does.
    private var words: AttributedString {
        var words = AttributedString(line.text)
        let wanted = query.trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return words }
        var from = words.startIndex
        while from < words.endIndex,
            let hit = words[from...].range(of: wanted, options: Meeting.searchOptions)
        {
            words[hit].backgroundColor = Tokens.hit
            from = hit.upperBound
        }
        return words
    }
}

/// The right-click menu of a line, made once when it opens.
///
/// A menu SwiftUI makes is made again each time the transcript changes. In a running meeting
/// that is several times a second, and the list of speakers shut as often.
private struct RowMenu: NSViewRepresentable {
    let build: () -> NSMenu

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.build = build }

    final class Catcher: NSView {
        var build: () -> NSMenu = { NSMenu() }

        override func menu(for event: NSEvent) -> NSMenu? { build() }

        /// Only a click that asks for the menu lands here. Every other click, and the pointer
        /// passing over, goes to the line underneath.
        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent else { return nil }
            let asksForMenu =
                event.type == .rightMouseDown
                || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
            return asksForMenu ? super.hitTest(point) : nil
        }
    }
}

/// What one item of the menu does when chosen.
private final class MenuChoice: NSObject {
    private let run: () -> Void

    private init(run: @escaping () -> Void) { self.run = run }

    @objc private func choose() { run() }

    static func item(_ title: String, isOn: Bool = false, run: @escaping () -> Void) -> NSMenuItem {
        let choice = MenuChoice(run: run)
        let item = NSMenuItem(title: title, action: #selector(choose), keyEquivalent: "")
        item.target = choice
        // An item does not keep its target, so it keeps this one here.
        item.representedObject = choice
        item.state = isOn ? .on : .off
        return item
    }
}

/// The one field for a name that is not in the list yet.
private struct NameField: View {
    let others: Int
    let save: (String, Bool) -> Void
    let cancel: () -> Void

    static let width: CGFloat = 284
    /// The most it takes, arrow included, when it opens under a line.
    static let height: CGFloat = 170

    @State private var name = ""
    @State private var all = false
    @FocusState private var isFocused: Bool

    private var isReady: Bool { TranscriptLine.name(from: name) != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Who said this?")
                    .font(Tokens.label)
                    .foregroundStyle(Tokens.ink)
                TextField("Name", text: $name)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(Tokens.ink)
                    .focused($isFocused)
                    .onSubmit { if isReady { save(name, all) } }
                    .padding(.horizontal, 8)
                    .frame(height: Tokens.controlHeight)
                    .background(Tokens.ground, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Tokens.ink, lineWidth: 1.5))
                    .accessibilityLabel("Who said this?")
            }
            if others > 0 {
                Toggle(
                    others == 1 ? "Use for the other Them line too" : "Use for the other \(others) Them lines too",
                    isOn: $all
                )
                .toggleStyle(.checkbox)
                .font(.system(size: 12.5))
                .foregroundStyle(Tokens.ink2)
            }
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel", action: cancel)
                    .buttonStyle(LineButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Save") { save(name, all) }
                    .buttonStyle(InkButtonStyle(big: false))
                    .keyboardShortcut(.defaultAction)
                    .disabled(!isReady)
            }
        }
        .padding(14)
        .frame(width: Self.width)
        .onAppear { isFocused = true }
        // A field left open would float over whichever app comes to the front.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            cancel()
        }
    }
}

extension TranscriptScroll where Header == EmptyView {
    init(
        lines: [TranscriptLine], marked: Set<TranscriptLine.ID>, query: String = "",
        nextMatch: Int = 0, follows: Bool = false, invited: [String] = [],
        setMarked: @escaping (Bool, TranscriptLine.ID) -> Void,
        setName: @escaping (String?, TranscriptLine.ID, Bool) -> Void
    ) {
        self.init(
            lines: lines, marked: marked, query: query, nextMatch: nextMatch, follows: follows,
            invited: invited, setMarked: setMarked, setName: setName
        ) { EmptyView() }
    }
}
