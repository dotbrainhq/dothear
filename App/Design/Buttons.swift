import SwiftUI

/// The filled button from the mockups: one per screen, for the step forward.
/// `big` is the tall one; `wide` fills the row it sits in.
struct InkButtonStyle: PrimitiveButtonStyle {
    var big = true
    var wide = false

    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(Face(big: big, wide: wide))
            .modifier(KeyboardRing(radius: big ? 9 : Tokens.controlRadius))
    }

    private struct Face: ButtonStyle {
        let big: Bool
        let wide: Bool
        @Environment(\.isEnabled) private var isEnabled

        func makeBody(configuration: Configuration) -> some View {
            let shape = RoundedRectangle(cornerRadius: big ? 9 : Tokens.controlRadius)
            configuration.label
                .font(big ? .system(size: 14, weight: .semibold) : Tokens.body)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(Tokens.ground)
                .padding(.horizontal, big ? 18 : 11)
                .frame(maxWidth: wide ? .infinity : nil)
                .frame(height: big ? 38 : Tokens.controlHeight)
                .background(isEnabled ? Tokens.ink : Tokens.ink3, in: shape)
                .opacity(configuration.isPressed ? 0.86 : 1)
                .contentShape(shape)
        }
    }
}

/// The outlined button from the mockups. `big` matches the height of the filled one.
struct LineButtonStyle: PrimitiveButtonStyle {
    var big = false
    var wide = false

    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(Face(big: big, wide: wide))
            .modifier(KeyboardRing(radius: big ? 9 : Tokens.controlRadius))
    }

    private struct Face: ButtonStyle {
        let big: Bool
        let wide: Bool

        func makeBody(configuration: Configuration) -> some View {
            LineButton(configuration: configuration, big: big, wide: wide)
        }
    }

    private struct LineButton: View {
        let configuration: ButtonStyleConfiguration
        let big: Bool
        let wide: Bool
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: big ? 9 : Tokens.controlRadius)
            configuration.label
                .font(big ? .system(size: 14, weight: .semibold) : Tokens.body)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isEnabled ? Tokens.ink : Tokens.ink3)
                .padding(.horizontal, big ? 18 : 11)
                .frame(maxWidth: wide ? .infinity : nil)
                .frame(height: big ? 38 : Tokens.controlHeight)
                .background(fill, in: shape)
                .overlay(shape.strokeBorder(border, lineWidth: 1))
                .contentShape(shape)
                .onHover { hovering = $0 }
        }

        private var fill: Color {
            guard isEnabled else { return .clear }
            return configuration.isPressed ? Tokens.shell : Tokens.raised
        }

        private var border: Color {
            guard isEnabled else { return Tokens.lineSoft }
            return hovering ? Tokens.ink3 : Tokens.line
        }
    }
}

/// A row in a list that opens something. `selected` is the one being read: filled with ink.
struct RowButtonStyle: PrimitiveButtonStyle {
    var selected = false
    /// The taller row of the library's list.
    var roomy = false

    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(Face(selected: selected, roomy: roomy))
            .modifier(KeyboardRing(radius: 7))
    }

    private struct Face: ButtonStyle {
        let selected: Bool
        let roomy: Bool

        func makeBody(configuration: Configuration) -> some View {
            Row(configuration: configuration, selected: selected, roomy: roomy)
        }
    }

    private struct Row: View {
        let configuration: ButtonStyleConfiguration
        let selected: Bool
        let roomy: Bool
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(Tokens.body)
                .lineLimit(1)
                .padding(.horizontal, roomy ? 8 : 6)
                .padding(.vertical, roomy ? 6 : 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(fill, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(RoundedRectangle(cornerRadius: 7))
                .onHover { hovering = $0 }
        }

        private var fill: Color {
            if selected { return Tokens.accent }
            return hovering || configuration.isPressed ? Tokens.lineSoft : .clear
        }
    }
}
