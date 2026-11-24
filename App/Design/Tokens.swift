import AppKit
import SwiftUI

/// Colors, sizes and type from the approved mockups (`mockups/dothear.css`).
/// Red (`lamp`) means listening and green (`ok`) means "on this Mac". Nothing else uses them.
enum Tokens {
    static let ground = Color(light: 0xFCFDFE, dark: 0x101214)
    static let shell = Color(light: 0xF2F4F6, dark: 0x0A0B0E)
    static let raised = Color(light: 0xFFFFFF, dark: 0x1A1C1F)
    static let ink = Color(light: 0x11141A, dark: 0xEFF0F3)
    static let ink2 = Color(light: 0x474A51, dark: 0xB5B7BD)
    static let ink3 = Color(light: 0x63666C, dark: 0x93959A)
    static let line = Color(light: 0xD7D9DD, dark: 0x2C2E32)
    static let lineSoft = Color(light: 0xE8E9EC, dark: 0x1F2024)
    static let accent = Color(light: 0x11141A, dark: 0xEFF0F3)
    static let accentInk = Color(light: 0xFBFCFD, dark: 0x0B0D13)
    static let accentSoft = Color(light: 0xE6E8EC, dark: 0x24262A)
    static let ok = Color(light: 0x006C35, dark: 0x52CD86)
    static let okSoft = Color(light: 0xDAF7E3, dark: 0x0C2B19)
    static let me = Color(light: 0x006630, dark: 0x63D18F)
    static let lamp = Color(light: 0xCB0606, dark: 0xE64537)
    static let lampSoft = Color(light: 0xFFEAE5, dark: 0x3C1712)
    static let lampText = Color(light: 0x9B120C, dark: 0xFFA99B)
    static let markBackground = Color(light: 0xF0F2F5, dark: 0x1A1C1F)
    static let hit = Color(light: 0xCED1D6, dark: 0x404248)
    static let stage = Color(light: 0x0C0F16, dark: 0x020204)

    /// What a meeting's row sits on, and the same a step deeper under the pointer. Soft
    /// enough that the words stay ink, and never red or green.
    static let rowTints: [(fill: Color, over: Color)] = [
        (Color(light: 0xEAF4FF, dark: 0x161F2A), Color(light: 0xE1EFFF, dark: 0x192533)),
        (Color(light: 0xF5F0FF, dark: 0x201B29), Color(light: 0xF0E9FD, dark: 0x262031)),
        (Color(light: 0xE5F7F9, dark: 0x0E2224), Color(light: 0xD9F3F6, dark: 0x0F282B)),
        (Color(light: 0xFEF0E7, dark: 0x281B12), Color(light: 0xFCE9DC, dark: 0x302015)),
    ]
    /// A row with nobody to take its color from.
    static let rowPlain = (fill: Color(light: 0xF2F4F6, dark: 0x191B1D), over: Color(light: 0xEBEDF1, dark: 0x1F2024))

    static let panelWidth: CGFloat = 340
    static let pad: CGFloat = 12
    /// The left and right edge of every page in the main window.
    static let pageSide: CGFloat = 32
    static let sidebarWidth: CGFloat = 216
    static let controlHeight: CGFloat = 28
    static let controlRadius: CGFloat = 7

    static let body = Font.system(size: 13, weight: .medium)
    static let small = Font.system(size: 12)
    static let label = Font.system(size: 12, weight: .semibold)
    static let sectionTitle = Font.system(size: 11, weight: .semibold)
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(
            nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                let hex = isDark ? dark : light
                return NSColor(
                    srgbRed: CGFloat(hex >> 16 & 0xFF) / 255,
                    green: CGFloat(hex >> 8 & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255,
                    alpha: 1)
            })
    }
}
