import SwiftUI

/// The top of a page that is a list: its name, a line about it, and what can be done
/// with the whole list. The name sits at the same height on every such page.
struct PageHead<Actions: View>: View {
    let title: String
    var about: String?
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 20, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(Tokens.ink)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                actions
            }
            .frame(height: 28)
            if let about {
                Text(about)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Tokens.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 26)
        .padding(.bottom, 14)
    }
}

struct PageRule: View {
    var soft = false

    var body: some View {
        Rectangle().fill(soft ? Tokens.lineSoft : Tokens.line).frame(height: 1)
    }
}

/// The name of a group of rows, with the line under it.
struct ListHeading: View {
    let words: String
    /// Off over rows that are blocks of their own and need no line to hang from.
    let hasRule: Bool

    init(_ words: String, hasRule: Bool = true) {
        self.words = words
        self.hasRule = hasRule
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(words)
                .font(Tokens.label)
                .foregroundStyle(Tokens.ink2)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 26)
                .padding(.bottom, 8)
            if hasRule { PageRule() }
        }
    }
}

/// The way back from a page one step in. It names the list it goes to.
struct BackLink: View {
    let words: String
    let help: String
    let action: () -> Void

    init(_ words: String, help: String, action: @escaping () -> Void) {
        self.words = words
        self.help = help
        self.action = action
    }

    var body: some View {
        HStack {
            Button(action: action) {
                Labeled(words, icon: "chevron.left")
            }
            .buttonStyle(QuietButtonStyle())
            .keyboardShortcut("[", modifiers: .command)
            .help(help)
            Spacer(minLength: 0)
        }
        .padding(.leading, Tokens.pageSide - 11)
        .padding(.top, 12)
    }
}
