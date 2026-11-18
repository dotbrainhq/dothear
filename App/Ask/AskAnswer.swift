import DotHearCore
import SwiftUI

extension Ask.Trouble.Way: Hashable {}

struct AskAnswer: View {
    let answer: Asker.Answer
    let open: (URL) -> Void
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(Self.blocks(answer.pieces).enumerated()), id: \.offset) { _, block in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if block.isItem {
                        Text("–").foregroundStyle(Tokens.ink3).accessibilityHidden(true)
                    }
                    Self.text(block.pieces)
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .accessibilityLabel(Self.plain(block.pieces))
                }
            }
            .font(.system(size: 15))
            // The second style is the square behind a number.
            .foregroundStyle(Tokens.ink, Tokens.accentSoft)
        }
        if !answer.sources.isEmpty {
            VStack(spacing: 0) {
                PageRule(soft: true)
                ForEach(answer.sources) { source in
                    Button {
                        open(source.url)
                    } label: {
                        AskSourceRow(source: source)
                    }
                    .buttonStyle(RowButtonStyle(roomy: true))
                    .padding(.horizontal, -8)
                    .help("Open \(source.title)")
                    PageRule(soft: true)
                }
            }
            .padding(.top, 4)
        }
        HStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if answer.sentTo == nil {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Tokens.ok)
                        .accessibilityHidden(true)
                }
                Text(by)
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if answer.found {
                Button(copied ? "Copied" : "Copy answer") {
                    Clipboard.copy(copy)
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.6))
                        copied = false
                    }
                }
                .buttonStyle(QuietButtonStyle())
            }
        }
        .frame(minHeight: Tokens.controlHeight)
    }

    /// Who answered, and what left this Mac for it.
    private var by: String {
        guard let company = answer.sentTo else {
            let looked = answer.searched == 1 ? "1 meeting" : "\(answer.searched) meetings"
            return "Answered by the local model, on this Mac." + (answer.found ? "" : " It looked in \(looked).")
        }
        let parts = answer.read == 1 ? "Parts of one meeting were" : "Parts of \(answer.read) meetings were"
        return "Answered by \(answer.writer). \(parts) sent to \(company)."
    }

    private var copy: String {
        let rows = answer.sources.map { source in
            "\(source.number.map { "[\($0)] " } ?? "")\(source.title), \(AskSourceRow.day(source.started))"
        }
        return ([answer.text] + (rows.isEmpty ? [] : [rows.joined(separator: "\n")])).joined(separator: "\n\n")
    }

    // MARK: Words and numbers

    struct Block {
        var isItem = false
        var pieces: [Asker.Answer.Piece] = []
    }

    /// The answer by line: a paragraph, or one item of a list.
    static func blocks(_ pieces: [Asker.Answer.Piece]) -> [Block] {
        var lines: [[Asker.Answer.Piece]] = [[]]
        for piece in pieces {
            guard case .words(let words) = piece else {
                lines[lines.count - 1].append(piece)
                continue
            }
            for (index, part) in words.replacing("**", with: "").split(separator: "\n", omittingEmptySubsequences: false)
                .enumerated()
            {
                if index > 0 { lines.append([]) }
                if !part.isEmpty { lines[lines.count - 1].append(.words(String(part))) }
            }
        }
        return lines.compactMap { line in
            var block = Block(pieces: line)
            guard case .words(let first) = line.first else { return line.isEmpty ? nil : block }
            var words = first.drop { $0 == " " }
            for mark in ["- ", "* ", "• "] where words.hasPrefix(mark) {
                words = words.dropFirst(mark.count)
                block.isItem = true
            }
            block.pieces[0] = .words(String(words))
            if words.isEmpty { block.pieces.removeFirst() }
            return block.pieces.isEmpty ? nil : block
        }
    }

    static func text(_ pieces: [Asker.Answer.Piece]) -> Text {
        var text = Text(verbatim: "")
        for piece in pieces {
            switch piece {
            case .words(let words): text = Text("\(text)\(Text(verbatim: words))")
            case .number(let number): text = Text("\(text)\u{2009}\(AskNumber.text(number))")
            }
        }
        return text
    }

    static func plain(_ pieces: [Asker.Answer.Piece]) -> String {
        pieces.map { piece in
            switch piece {
            case .words(let words): words
            case .number(let number): ", from meeting \(number)"
            }
        }
        .joined()
    }
}

/// The small number that ties a sentence to the meeting it came from.
enum AskNumber {
    static func image(_ number: Int) -> Image {
        Image(systemName: "\(min(max(number, 0), 50)).square.fill").symbolRenderingMode(.palette)
    }

    static func text(_ number: Int) -> Text {
        Text(image(number)).font(.system(size: 14))
    }
}

struct AskSourceRow: View {
    let source: Asker.Source

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let number = source.number {
                AskNumber.text(number)
                    .foregroundStyle(Tokens.ink, Tokens.accentSoft)
                    .frame(width: 16)
                    .accessibilityLabel("Meeting \(number)")
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(source.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Tokens.ink)
                    Spacer(minLength: 8)
                    Text(Self.day(source.started))
                        .font(Tokens.small)
                        .monospacedDigit()
                        .foregroundStyle(Tokens.ink2)
                        .fixedSize()
                }
                if let basis = source.basis {
                    quote(basis)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Tokens.ink2)
                        .truncationMode(.tail)
                }
            }
        }
        .lineLimit(1)
    }

    private func quote(_ basis: Asker.Source.Basis) -> Text {
        switch basis {
        case .line(let line):
            Text(
                "\(Text(verbatim: line.timestamp).monospacedDigit().foregroundStyle(Tokens.ink3))  \(Text(verbatim: "\(line.label): \(line.text)"))"
            )
        case .action(let item):
            Text(verbatim: "Action item\(item.owner.map { ", \($0.rawValue)" } ?? ""): \(item.text)")
        case .summary(let words): Text(verbatim: words)
        }
    }

    /// "Today, 11:40", or the day.
    static func day(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "Today, \(date.formatted(date: .omitted, time: .shortened))"
        }
        return calendar.isDate(date, equalTo: .now, toGranularity: .year)
            ? date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
            : date.formatted(.dateTime.day().month(.abbreviated).year())
    }
}
