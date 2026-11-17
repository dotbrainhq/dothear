import SwiftUI

/// The borderless button from the mockups: plain text that gains a soft ground under the pointer.
/// `square` is the icon-only size.
struct QuietButtonStyle: PrimitiveButtonStyle {
    var square = false

    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(Face(square: square))
            .modifier(KeyboardRing(radius: Tokens.controlRadius))
    }

    private struct Face: ButtonStyle {
        let square: Bool

        func makeBody(configuration: Configuration) -> some View {
            QuietButton(configuration: configuration, square: square)
        }
    }

    private struct QuietButton: View {
        let configuration: ButtonStyleConfiguration
        let square: Bool
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(Tokens.body)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(hovering ? Tokens.ink : Tokens.ink2)
                .padding(.horizontal, square ? 0 : 11)
                .frame(width: square ? Tokens.controlHeight : nil, height: Tokens.controlHeight)
                .background(
                    hovering || configuration.isPressed ? Tokens.shell : .clear,
                    in: RoundedRectangle(cornerRadius: Tokens.controlRadius)
                )
                .contentShape(RoundedRectangle(cornerRadius: Tokens.controlRadius))
                .onHover { hovering = $0 }
        }
    }
}
