import SwiftUI

/// The borderless button from the mockups: plain text that gains a soft ground under the pointer.
struct QuietButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(Face())
            .modifier(KeyboardRing(radius: Tokens.controlRadius))
    }

    private struct Face: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            QuietButton(configuration: configuration)
        }
    }

    private struct QuietButton: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(Tokens.body)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(hovering ? Tokens.ink : Tokens.ink2)
                .padding(.horizontal, 11)
                .frame(height: Tokens.controlHeight)
                .background(
                    hovering || configuration.isPressed ? Tokens.shell : .clear,
                    in: RoundedRectangle(cornerRadius: Tokens.controlRadius)
                )
                .contentShape(RoundedRectangle(cornerRadius: Tokens.controlRadius))
                .onHover { hovering = $0 }
        }
    }
}
