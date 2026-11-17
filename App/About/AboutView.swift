import AppKit
import SwiftUI

/// About dotHear: which version this is, where to read more, and who makes it.
struct AboutView: View {
    var body: some View {
        VStack(spacing: 0) {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(height: 34)
                .foregroundStyle(Tokens.ink)
                .accessibilityLabel("dotHear")
            Text("Your meetings, written down on your Mac.")
                .font(.system(size: 14))
                .foregroundStyle(Tokens.ink2)
                .padding(.top, 12)
            Text(version)
                .font(.system(size: 12.5))
                .monospacedDigit()
                .foregroundStyle(Tokens.ink2)
                .padding(.top, 8)
            HStack(spacing: 10) {
                AboutLink("Website") { open("https://dothear.com") }
                dot
                AboutLink("Privacy") { open("https://dothear.com/privacy") }
                dot
                AboutLink("Contact") { open("https://dotbrainhq.com/contact") }
                dot
                AboutLink("Acknowledgments") { openAcknowledgments() }
            }
            .padding(.top, 22)
            Text("Free and open source.\n\(copyright)")
                .font(.system(size: 12))
                .lineSpacing(3)
                .multilineTextAlignment(.center)
                .foregroundStyle(Tokens.ink2)
                .padding(.top, 20)
        }
        .padding(EdgeInsets(top: 30, leading: 28, bottom: 26, trailing: 28))
        .frame(width: 440)
        .background(Tokens.ground)
    }

    private var dot: some View {
        Text("·")
            .font(.system(size: 13))
            .foregroundStyle(Tokens.ink3)
            .accessibilityHidden(true)
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return "Version \(short) (\(build))"
    }

    private var copyright: String {
        Bundle.main.infoDictionary?["NSHumanReadableCopyright"] as? String ?? "© Dotbrain LLC"
    }

    private func open(_ address: String) {
        guard let url = URL(string: address) else { return }
        NSWorkspace.shared.open(url)
    }

    /// The open source work inside dotHear and its licenses, which ask to travel with the app.
    private func openAcknowledgments() {
        guard let url = Bundle.main.url(forResource: "Acknowledgments", withExtension: "txt") else { return }
        NSWorkspace.shared.open(url)
    }
}

/// A text link: ink, with a quiet line under it that turns ink under the pointer.
private struct AboutLink: View {
    let title: String
    let action: () -> Void
    @State private var isHovered = false

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Tokens.ink)
                .padding(.bottom, 3)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(isHovered ? Tokens.ink : Tokens.line)
                        .frame(height: 1)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(KeyboardRing(radius: 3))
        .onHover { isHovered = $0 }
    }
}

/// Puts About dotHear in the app menu, opening dotHear's own window.
struct AboutCommand: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("About dotHear") { openWindow(id: "about") }
    }
}
