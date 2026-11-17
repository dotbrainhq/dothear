import SwiftUI

/// The filled button from the mockups: one per screen, for the step forward.
struct InkButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(configuration).buttonStyle(Face()).modifier(KeyboardRing(radius: 9))
    }

    private struct Face: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(Tokens.ground)
                .padding(.horizontal, 18)
                .frame(height: 38)
                .background(Tokens.ink, in: RoundedRectangle(cornerRadius: 9))
                .opacity(configuration.isPressed ? 0.86 : 1)
                .contentShape(RoundedRectangle(cornerRadius: 9))
        }
    }
}

/// The outlined button from the mockups. `big` matches the height of the filled one.
struct LineButtonStyle: PrimitiveButtonStyle {
    var big = false

    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(Face(big: big))
            .modifier(KeyboardRing(radius: big ? 9 : Tokens.controlRadius))
    }

    private struct Face: ButtonStyle {
        let big: Bool

        func makeBody(configuration: Configuration) -> some View {
            LineButton(configuration: configuration, big: big)
        }
    }

    private struct LineButton: View {
        let configuration: ButtonStyleConfiguration
        let big: Bool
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
