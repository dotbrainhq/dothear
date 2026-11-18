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
    let setMarked: (Bool, TranscriptLine.ID) -> Void
    /// Scrolls with the lines, above them.
    @ViewBuilder var header: Header

    @State private var picked: TranscriptLine.ID?
    @FocusState private var isFocused: Bool
    /// A transcript with names in it gives the left column room for them.
    private var hasNames: Bool { lines.contains { $0.name != nil } }
    private let keyboard = KeyboardUse.shared

    var body: some View {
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
                            setMarked: { setMarked($0, line.id) }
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

    @State private var hovering = false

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
        .onTapGesture(perform: pick)
        .contextMenu {
            Button("Copy line") { Clipboard.copy(line.plainText) }
            Button(isMarked ? "Remove mark" : "Mark moment") { setMarked(!isMarked) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityAction(named: isMarked ? "Remove mark" : "Mark moment") {
            setMarked(!isMarked)
        }
        .accessibilityAction(named: "Copy line") { Clipboard.copy(line.plainText) }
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

extension TranscriptScroll where Header == EmptyView {
    init(
        lines: [TranscriptLine], marked: Set<TranscriptLine.ID>, query: String = "",
        nextMatch: Int = 0, follows: Bool = false,
        setMarked: @escaping (Bool, TranscriptLine.ID) -> Void
    ) {
        self.init(
            lines: lines, marked: marked, query: query, nextMatch: nextMatch, follows: follows,
            setMarked: setMarked
        ) { EmptyView() }
    }
}
