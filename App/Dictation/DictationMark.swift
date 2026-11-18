import SwiftUI

/// What the person sees while dictating: the red dot of dotHear's logo grown into a lamp,
/// with the logo's three bars moving inside it. The lamp is solid, so it reads over any app
/// without knowing what is behind the window. Red is listening, ink is writing, green is
/// pasted. A short square strip feeds out of the lamp only when there is something to say.
/// From `mockups/overlay-shapes.html`.
struct DictationMark: View {
    let session: DictationSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var motion = MarkMotion()

    var body: some View {
        ZStack(alignment: .leading) {
            if words != nil || under != nil {
                strip.padding(.leading, 28)
            }
            TimelineView(.animation(paused: !pose.moves || reduceMotion && pose == .writing)) { moment in
                lamp(at: moment.date)
            }
        }
        .fixedSize()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(session.phase) ?? words ?? "Dictation")
        .onChange(of: session.phase) { _, phase in
            guard let spoken = Self.spoken(phase) else { return }
            AccessibilityNotification.Announcement(spoken).post()
        }
    }

    private enum Tone { case lamp, ink, ok, off }

    private var tone: Tone {
        switch session.phase {
        case .idle, .listening: .lamp
        case .writing: .ink
        case .pasted, .copied: .ok
        case .nothingHeard, .stopped, .cannotListen: .off
        }
    }

    /// The lamp's color, and the color of what is drawn on it.
    private var paint: (disc: Color, on: Color) {
        switch tone {
        case .lamp: (Tokens.lamp, .white)
        case .ink: (Tokens.ink, Tokens.ground)
        case .ok: (Tokens.ok, Color(light: 0xFFFFFF, dark: 0x0B0D13))
        case .off: (Tokens.ink2, Tokens.ground)
        }
    }

    private var pose: MarkMotion.Pose {
        switch session.phase {
        case .idle, .listening(locked: false): .listening(locked: false)
        case .listening(locked: true): .listening(locked: true)
        case .writing: .writing
        case .pasted, .copied: .tick
        case .nothingHeard, .stopped, .cannotListen: .flat
        }
    }

    private var words: String? {
        switch session.phase {
        // Locked needs no words: the ring round the lamp says it stays on.
        case .idle, .listening, .writing: nil
        case .pasted: session.plainBecause == nil ? nil : "Your exact words"
        case .copied: "Copied  ⌘V"
        case .nothingHeard: "Nothing heard"
        case .stopped: "Stopped"
        case .cannotListen(let reason): reason
        }
    }

    /// The quiet second part: the skill while it matters, or why the words came out plain.
    private var under: String? {
        switch session.phase {
        case .listening:
            return session.skill.rewrites ? session.skill.name : nil
        case .writing:
            guard session.skill.rewrites else { return nil }
            return session.sentTo.map { "\(session.skill.name) · Sent to \($0)" } ?? session.skill.name
        case .pasted:
            return session.plainBecause
        default:
            return nil
        }
    }

    /// The strip that feeds out from behind the lamp, square cut like tape.
    private var strip: some View {
        HStack(spacing: 10) {
            if let words {
                Text(words).foregroundStyle(Tokens.ink)
            }
            if let under {
                Text(under).foregroundStyle(Tokens.ink2)
            }
        }
        .font(.system(size: 14, weight: .semibold))
        .lineLimit(1)
        .padding(.leading, 34)
        .padding(.trailing, 14)
        .frame(height: 34)
        .background(Tokens.raised)
        .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: 2, topTrailingRadius: 2))
        .overlay(
            UnevenRoundedRectangle(bottomTrailingRadius: 2, topTrailingRadius: 2)
                .strokeBorder(Tokens.line, lineWidth: 1))
    }

    private func lamp(at date: Date) -> some View {
        let pose = pose
        let paint = paint
        let heights = motion.step(to: date, pose: pose, levels: session.levels, still: reduceMotion)

        return ZStack {
            if pose == .listening(locked: true) {
                Circle().strokeBorder(paint.disc, lineWidth: 2)
            }
            Circle().fill(paint.disc).frame(width: 44, height: 44)
            if pose == .tick {
                Path { path in
                    path.move(to: CGPoint(x: 18, y: 29))
                    path.addLine(to: CGPoint(x: 25, y: 36))
                    path.addLine(to: CGPoint(x: 38, y: 21))
                }
                .stroke(paint.on, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            } else {
                HStack(spacing: 4) {
                    ForEach(heights.indices, id: \.self) { index in
                        Capsule().fill(paint.on).frame(width: 6, height: min(32, max(6, heights[index])))
                    }
                }
            }
        }
        .frame(width: 56, height: 56)
        .accessibilityHidden(true)
    }

    private static func spoken(_ phase: DictationSession.Phase) -> String? {
        switch phase {
        case .idle, .writing, .listening(locked: true): nil
        case .listening(locked: false): "Listening"
        case .pasted: "Pasted"
        case .copied: "Copied. Paste with Command V."
        case .nothingHeard: "Nothing heard"
        case .stopped: "Stopped. Nothing was pasted."
        case .cannotListen(let reason): reason
        }
    }
}

/// Where the three bars are from one frame to the next. Each bar follows a different
/// moment of the voice, rises fast and falls slowly, and settles on a spring, so the
/// mark glides instead of twitching. In silence a slow wave keeps it alive.
final class MarkMotion {
    enum Pose: Equatable {
        case listening(locked: Bool)
        case writing
        case tick
        case flat

        var moves: Bool {
            switch self {
            case .listening, .writing: true
            default: false
            }
        }
    }

    /// How tall each of the logo's bars is at rest, inside the lamp.
    static let logo: [Double] = [12, 22, 10]

    private var heights = MarkMotion.logo
    private var speeds = [0.0, 0, 0]
    private var heard = [0.0, 0, 0]
    private var last: Date?

    func step(to date: Date, pose: Pose, levels: [Float], still: Bool) -> [Double] {
        let passed = min(0.05, max(0, last.map { date.timeIntervalSince($0) } ?? 0))
        last = date
        let time = date.timeIntervalSinceReferenceDate

        guard pose.moves else {
            heights = pose == .flat ? [0, 0, 0] : Self.logo
            speeds = [0, 0, 0]
            heard = [0, 0, 0]
            return heights
        }

        let isListening = pose != .writing
        for index in heights.indices {
            let place = Double(index)
            var target = Self.logo[index]
            if isListening {
                // The newest reading drives the bar by the dot, older ones the bars after it.
                // Speech reads near 0.25 here, so the root lifts it to where the bars show it.
                let said = levels.isEmpty ? 0 : Double(levels[max(0, levels.count - 1 - index)]).squareRoot()
                let pace = still ? 1 : min(1, passed * (said > heard[index] ? 16 : 4.5))
                heard[index] += (said - heard[index]) * pace
                let idle = still ? 0 : 0.16 * sin(time * 2.3 - place)
                let talk = heard[index] * (still ? 0.9 : 0.62 + 0.3 * sin(time * 5.5 - place * 1.3))
                target *= 0.62 + idle + talk * 0.85
            } else if !still {
                target *= 0.6 + 0.4 * sin(time * 5 - place * 1.3)
            }
            if still {
                heights[index] = target
            } else {
                speeds[index] += ((target - heights[index]) * 210 - speeds[index] * 19) * passed
                heights[index] += speeds[index] * passed
            }
        }

        return heights
    }
}
