import DotHearCore
import SwiftUI

/// The one drawing of the first run: your voice and the call go into the Mac, become text,
/// and stay there. It lights up as the steps are passed. Geometry from `onboarding.html`.
struct SignalPicture: View {
    let look: Look

    struct Look: Equatable {
        var mic = Look.mid
        var micAsking = false
        var them = Look.mid
        var themAsking = false
        var mac = Look.mid
        var wave = Look.mid
        var page = Look.mid
        var text = Look.dim
        var tagMe = Look.mid
        var tagThem = Look.mid
        var signLine = Look.mid
        var signWords = Look.mid
        var isListening = false
        var says = "Your voice and the call both go into dotHear, become text, and stay on this Mac"

        // The stage is dark in both appearances, so these do not follow the system setting.
        static let mid = Color(red: 0x90 / 255, green: 0x92 / 255, blue: 0x97 / 255)
        static let dim = Color(red: 0x45 / 255, green: 0x48 / 255, blue: 0x4C / 255)
        static let lit = Color(red: 0xF4 / 255, green: 0xF5 / 255, blue: 0xF7 / 255)
        static let me = Color(red: 0x59 / 255, green: 0xD3 / 255, blue: 0x8C / 255)
        static let lampGround = Color(red: 0x45 / 255, green: 0x19 / 255, blue: 0x14 / 255)
        static let lampWords = Color(red: 0xFF / 255, green: 0xB2 / 255, blue: 0xA5 / 255)
        static let lamp = Color(red: 0xED / 255, green: 0x4C / 255, blue: 0x3D / 255)

        init(_ run: FirstRun, isListening: Bool) {
            guard run.step != .welcome else { return }
            let asking = (mic: run.step == .microphone, them: run.step == .systemAudio)
            mic = Look.source(run.microphone, asking: asking.mic)
            micAsking = asking.mic
            them = Look.source(run.systemAudio, asking: asking.them)
            themAsking = asking.them
            wave = Look.dim
            page = Look.dim
            tagMe = Look.dim
            tagThem = Look.dim
            signLine = Look.dim

            switch run.step {
            case .welcome: break
            case .microphone:
                says = "Your microphone is being connected."
            case .systemAudio:
                says = "The call is being connected."
            case .speechModel:
                wave = Look.lit
                signLine = Look.mid
                says = "The part that turns sound into text is being installed."
            case .tryIt:
                mac = Look.lit
                wave = Look.lit
                page = Look.lit
                text = Look.mid
                tagMe = run.canHearMe ? Look.me : Look.dim
                tagThem = run.canHearThem ? Look.lit : Look.dim
                signLine = Look.mid
                self.isListening = isListening
                says = isListening ? "dotHear is listening" : "dotHear is not listening"
            }
        }

        private static func source(_ access: FirstRun.Access, asking: Bool) -> Color {
            if asking || access == .allowed { return lit }
            return access == .notAsked ? mid : dim
        }
    }

    var body: some View {
        Canvas { context, size in
            let scale = size.width / 360
            context.scaleBy(x: scale, y: scale)
            draw(in: &context)
        }
        .aspectRatio(360 / 520, contentMode: .fit)
        .frame(maxWidth: 336)
        .accessibilityElement()
        .accessibilityLabel(look.says)
        .accessibilityAddTraits(.isImage)
    }

    private func draw(in context: inout GraphicsContext) {
        let line = StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)
        let dotted = StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round, dash: [3, 7])
        let label = Font.system(size: 12, weight: .semibold)

        // You
        context.draw(
            Text("You").font(label).foregroundStyle(look.mic),
            at: CGPoint(x: 92, y: 26), anchor: .center)
        var mic = Path()
        mic.addEllipse(in: CGRect(x: 64, y: 46, width: 56, height: 56))
        mic.addRoundedRect(
            in: CGRect(x: 86, y: 60, width: 12, height: 19), cornerSize: CGSize(width: 6, height: 6))
        mic.move(to: CGPoint(x: 80, y: 74))
        mic.addArc(
            center: CGPoint(x: 92, y: 74), radius: 12, startAngle: .degrees(180), endAngle: .zero,
            clockwise: true)
        mic.move(to: CGPoint(x: 92, y: 86))
        mic.addLine(to: CGPoint(x: 92, y: 92))
        context.stroke(mic, with: .color(look.mic), style: line)
        var micWire = Path()
        micWire.move(to: CGPoint(x: 92, y: 102))
        micWire.addLine(to: CGPoint(x: 92, y: 146))
        micWire.addCurve(
            to: CGPoint(x: 142, y: 214), control1: CGPoint(x: 92, y: 186),
            control2: CGPoint(x: 142, y: 172))
        context.stroke(micWire, with: .color(look.mic), style: look.micAsking ? dotted : line)

        // Everyone else
        context.draw(
            Text("Everyone else").font(label).foregroundStyle(look.them),
            at: CGPoint(x: 268, y: 26), anchor: .center)
        var them = Path()
        them.addEllipse(in: CGRect(x: 240, y: 46, width: 56, height: 56))
        them.addLines([
            CGPoint(x: 255, y: 70), CGPoint(x: 260, y: 70), CGPoint(x: 267, y: 64),
            CGPoint(x: 267, y: 84), CGPoint(x: 260, y: 78), CGPoint(x: 255, y: 78),
        ])
        them.closeSubpath()
        them.move(to: CGPoint(x: 273, y: 68))
        them.addQuadCurve(to: CGPoint(x: 273, y: 80), control: CGPoint(x: 278.4, y: 74))
        them.move(to: CGPoint(x: 278, y: 63))
        them.addQuadCurve(to: CGPoint(x: 278, y: 85), control: CGPoint(x: 287.6, y: 74))
        context.stroke(them, with: .color(look.them), style: line)
        var themWire = Path()
        themWire.move(to: CGPoint(x: 268, y: 102))
        themWire.addLine(to: CGPoint(x: 268, y: 146))
        themWire.addCurve(
            to: CGPoint(x: 218, y: 214), control1: CGPoint(x: 268, y: 186),
            control2: CGPoint(x: 218, y: 172))
        context.stroke(themWire, with: .color(look.them), style: look.themAsking ? dotted : line)

        // The Mac
        let mac = Path(
            roundedRect: CGRect(x: 24, y: 176, width: 312, height: 322), cornerRadius: 24)
        context.stroke(mac, with: .color(look.mac), style: line)

        // The sign
        let sign = Path(roundedRect: CGRect(x: 112, y: 214, width: 136, height: 34), cornerRadius: 9)
        let dot = Path(ellipseIn: CGRect(x: 128.5, y: 226.5, width: 9, height: 9))
        let signFont = Font.system(size: 12.5, weight: .semibold)
        if look.isListening {
            context.fill(sign, with: .color(Look.lampGround))
            context.fill(dot, with: .color(Look.lamp))
            context.draw(
                Text("Listening").font(signFont).foregroundStyle(Look.lampWords),
                at: CGPoint(x: 146, y: 231), anchor: .leading)
        } else {
            context.stroke(sign, with: .color(look.signLine), style: line)
            context.stroke(dot, with: .color(look.signWords), style: line)
            context.draw(
                Text("Not listening").font(signFont).foregroundStyle(look.signWords),
                at: CGPoint(x: 146, y: 231), anchor: .leading)
        }

        // Sound, then the arrow down to the page
        let bars: [(x: CGFloat, top: CGFloat, height: CGFloat)] = [
            (72, 283, 6), (84, 280, 12), (96, 276, 20), (108, 271, 30), (120, 278, 16),
            (132, 274, 24), (144, 268, 36), (156, 275, 22), (168, 281, 10), (180, 272, 28),
            (192, 266, 40), (204, 273, 26), (216, 279, 14), (228, 270, 32), (240, 277, 18),
            (252, 273, 26), (264, 280, 12), (276, 282, 8), (288, 284, 4),
        ]
        var wave = Path()
        for bar in bars {
            wave.move(to: CGPoint(x: bar.x, y: bar.top))
            wave.addLine(to: CGPoint(x: bar.x, y: bar.top + bar.height))
        }
        context.stroke(
            wave, with: .color(look.wave), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        var arrow = Path()
        arrow.addLines([CGPoint(x: 173, y: 318), CGPoint(x: 180, y: 325), CGPoint(x: 187, y: 318)])
        context.stroke(arrow, with: .color(look.wave), style: line)

        // The page
        let page = Path(roundedRect: CGRect(x: 64, y: 338, width: 232, height: 112), cornerRadius: 12)
        context.stroke(page, with: .color(look.page), style: line)
        let rows: [(y: CGFloat, tag: Color?, width: CGFloat)] = [
            (358, look.tagMe, 150), (380, look.tagThem, 168), (398, nil, 96), (420, look.tagMe, 124),
        ]
        for row in rows {
            if let tag = row.tag {
                context.fill(
                    Path(roundedRect: CGRect(x: 80, y: row.y, width: 22, height: 6), cornerRadius: 3),
                    with: .color(tag))
            }
            context.fill(
                Path(roundedRect: CGRect(x: 112, y: row.y, width: row.width, height: 6), cornerRadius: 3),
                with: .color(look.text))
        }

        // Stays on this Mac
        var lock = Path()
        lock.addRoundedRect(
            in: CGRect(x: 118, y: 470, width: 10, height: 8), cornerSize: CGSize(width: 2, height: 2))
        lock.move(to: CGPoint(x: 120, y: 470))
        lock.addLine(to: CGPoint(x: 120, y: 467))
        lock.addArc(
            center: CGPoint(x: 123, y: 467), radius: 3, startAngle: .degrees(180), endAngle: .degrees(360),
            clockwise: false)
        lock.addLine(to: CGPoint(x: 126, y: 470))
        context.stroke(lock, with: .color(look.mac), style: line)
        context.draw(
            Text("Stays on this Mac").font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(look.mac),
            at: CGPoint(x: 136, y: 474), anchor: .leading)
    }
}
