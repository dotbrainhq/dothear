import SwiftUI

/// What Home shows at the foot of a day that leaves room for it: four people and a dog
/// in a plain room, and the one who is talking says the dotHear mark. The lines draw
/// once. After that the tail, the mark, the steam and a blink move, and with Reduce
/// Motion on it is a still picture. A click on a person makes them the one talking, and
/// a click on the dog wags its tail. From `mockups/home-space.html`.
struct QuietDay: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var began = Date.now
    @State private var talker = QuietDrawing.firstTalker
    @State private var wagged: Date?

    private static let widest: CGFloat = 860
    private static let floor: CGFloat = 28

    /// How tall it stands in a page this wide, floor included.
    static func height(in width: CGFloat) -> CGFloat {
        min(width, widest) * QuietDrawing.size.height / QuietDrawing.size.width + floor
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { space in
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { line in
                    let time = still ? nil : line.date.timeIntervalSince(began)
                    let wag = wagged.map { line.date.timeIntervalSince($0) }
                    Canvas { context, size in
                        QuietDrawing.draw(in: &context, size: size, at: time, talker: talker, wagged: wag)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    SpatialTapGesture().onEnded { tap in
                        let scale = QuietDrawing.size.width / space.size.width
                        switch QuietDrawing.hit(CGPoint(x: tap.location.x * scale, y: tap.location.y * scale)) {
                        case .person(let who): talker = who
                        case .dog: wagged = .now
                        case nil: break
                        }
                    })
            }
            .aspectRatio(QuietDrawing.size, contentMode: .fit)
            .frame(maxWidth: Self.widest)
            .frame(maxWidth: .infinity, alignment: .leading)
            Rectangle()
                .fill(Tokens.shell)
                .frame(height: Self.floor)
                .overlay(alignment: .top) { Rectangle().fill(Tokens.line).frame(height: 1) }
        }
        .accessibilityHidden(true)
    }
}

// MARK: The drawing

private enum Paint {
    case ink, ground, faint, soft, rule, stripe, dots, check

    var color: Color {
        switch self {
        case .ink: Tokens.ink
        case .faint: Tokens.ink3
        case .soft: Tokens.lineSoft
        case .rule: Tokens.hit
        case .ground, .stripe, .dots, .check: Tokens.ground
        }
    }
}

/// What a piece does after the lines are drawn.
private enum Part: Equatable {
    case still, room, mark, tail
    case bar(Int), eyes(Int), steam(Int)
}

private struct Piece {
    var path: Path
    var fill: Paint?
    var stroke: Paint?
    var width: CGFloat
    /// Where its figure stands. The path is in the figure's own coordinates, feet at zero.
    var place: CGAffineTransform
    var part: Part
    /// Its turn in the drawing order, or nil when it is not drawn line by line.
    var turn: Int?
}

private enum QuietDrawing {
    static let size = CGSize(width: 700, height: 304)
    static let pieces = Sketch.all()

    enum Hit { case person(Int), dog }

    /// Where each person stands, left to right, and where the mark sits when they talk.
    private static let people: [(x: CGFloat, mark: CGPoint)] = [
        (104, CGPoint(x: 166, y: 34)), (214, CGPoint(x: 272, y: 46)),
        (432, CGPoint(x: 494, y: 34)), (580, CGPoint(x: 640, y: 40)),
    ]
    static let firstTalker = 2
    private static let dogAt: CGFloat = 316
    /// How long one wag lasts after a click.
    private static let wagLength = 0.9

    /// What stands at a point of the drawing.
    static func hit(_ point: CGPoint) -> Hit? {
        if abs(point.x - dogAt - 4) < 48, point.y > 200 { return .dog }
        guard point.y > 40, let who = people.firstIndex(where: { abs(point.x - $0.x) < 50 }) else { return nil }
        return .person(who)
    }

    static func draw(
        in context: inout GraphicsContext, size: CGSize, at time: TimeInterval?, talker: Int = firstTalker,
        wagged: TimeInterval? = nil
    ) {
        context.scaleBy(x: size.width / Self.size.width, y: size.height / Self.size.height)
        let said = people[talker].mark
        for piece in pieces {
            var layer = context
            switch piece.part {
            case .mark, .bar: layer.concatenate(CGAffineTransform(translationX: said.x, y: said.y).scaledBy(x: 3.1, y: 3.1))
            default: layer.concatenate(piece.place)
            }
            var line = 1.0
            var body = 1.0
            if let time {
                if piece.part == .tail, let wagged, wagged < wagLength {
                    let wag = key(
                        wagged / wagLength,
                        [(0, 0), (0.15, 18), (0.3, -9), (0.45, 18), (0.6, -9), (0.75, 18), (1, 0)])
                    layer.translateBy(x: -27, y: -10)
                    layer.rotate(by: .degrees(wag))
                    layer.translateBy(x: 27, y: 10)
                } else {
                    move(&layer, piece, at: time)
                }
                switch piece.part {
                case .room: layer.opacity = ramp(time, from: 0.2, over: 0.6)
                case .mark, .bar: layer.opacity = ramp(time, from: 2, over: 0.5)
                case .steam: layer.opacity = ramp(time, from: 2.2, over: 0.6)
                default: break
                }
                if let turn = piece.turn {
                    let start = Double(turn) * 0.014
                    let along = 1 - ramp(time, from: start, over: 0.9)
                    line = 1 - along * along * along
                    body = ramp(time, from: start + 0.5, over: 0.5)
                }
            }
            if let fill = piece.fill, body > 0 {
                var inside = layer
                inside.opacity *= body
                paint(&inside, piece.path, with: fill)
            }
            if let stroke = piece.stroke, line > 0 {
                var style = StrokeStyle(lineWidth: piece.width, lineCap: .round, lineJoin: .round)
                if case .steam(let which) = piece.part, let time {
                    let turn = (time + Double(which) * 1.5).truncatingRemainder(dividingBy: 3.6) / 3.6
                    style.dash = [13, 13]
                    style.dashPhase = 26 * turn
                }
                let drawn = line < 1 ? piece.path.trimmedPath(from: 0, to: line) : piece.path
                layer.stroke(drawn, with: .color(stroke.color), style: style)
            }
        }
    }

    private static func paint(_ context: inout GraphicsContext, _ path: Path, with fill: Paint) {
        context.fill(path, with: .color(fill.color))
        let box = path.boundingRect
        var marks = Path()
        var weight: CGFloat = 0
        switch fill {
        case .stripe:
            weight = 3.2
            for y in stride(from: (box.minY / 11).rounded(.down) * 11 + 3, through: box.maxY, by: 11) {
                marks.move(to: CGPoint(x: box.minX, y: y))
                marks.addLine(to: CGPoint(x: box.maxX, y: y))
            }
        case .check:
            weight = 1.1
            for y in stride(from: (box.minY / 9).rounded(.down) * 9 + 4.5, through: box.maxY, by: 9) {
                marks.move(to: CGPoint(x: box.minX, y: y))
                marks.addLine(to: CGPoint(x: box.maxX, y: y))
            }
            for x in stride(from: (box.minX / 9).rounded(.down) * 9 + 4.5, through: box.maxX, by: 9) {
                marks.move(to: CGPoint(x: x, y: box.minY))
                marks.addLine(to: CGPoint(x: x, y: box.maxY))
            }
        case .dots:
            for y in stride(from: (box.minY / 13).rounded(.down) * 13, through: box.maxY, by: 13) {
                for x in stride(from: (box.minX / 13).rounded(.down) * 13, through: box.maxX, by: 13) {
                    marks.addEllipse(in: CGRect(x: x + 1.8, y: y + 1.8, width: 3.4, height: 3.4))
                    marks.addEllipse(in: CGRect(x: x + 8.3, y: y + 8.3, width: 3.4, height: 3.4))
                }
            }
        default:
            return
        }
        var inside = context
        inside.clip(to: path)
        if weight > 0 {
            inside.stroke(marks, with: .color(Tokens.ink), lineWidth: weight)
        } else {
            inside.fill(marks, with: .color(Tokens.ink))
        }
    }

    /// The four small things that keep moving once the drawing is done.
    private static func move(_ context: inout GraphicsContext, _ piece: Piece, at time: TimeInterval) {
        switch piece.part {
        case .tail:
            let wag = key(
                loop(time, after: 2.4, every: 5.5),
                [(0, 0), (0.05, 16), (0.1, -8), (0.15, 16), (0.2, -8), (0.25, 16), (0.3, 0), (1, 0)])
            context.translateBy(x: -27, y: -10)
            context.rotate(by: .degrees(wag))
            context.translateBy(x: 27, y: 10)
        case .bar(let which):
            let tall = key(
                loop(time, after: 2.6 + Double(which) * 0.12, every: 4.4),
                [(0, 1), (0.06, 0.45), (0.12, 1.1), (0.2, 0.6), (0.28, 1), (0.36, 0.5), (0.46, 1), (1, 1)])
            squash(&context, to: tall, around: piece.path.boundingRect.midY)
        case .eyes(let which):
            let open = key(
                loop(time, after: 3 + Double(which) * 1.3, every: 6), [(0, 1), (0.96, 1), (0.98, 0.1), (1, 1)])
            squash(&context, to: open, around: piece.path.boundingRect.midY)
        default:
            break
        }
    }

    private static func squash(_ context: inout GraphicsContext, to scale: Double, around y: CGFloat) {
        context.translateBy(x: 0, y: y)
        context.scaleBy(x: 1, y: scale)
        context.translateBy(x: 0, y: -y)
    }

    private static func ramp(_ time: TimeInterval, from start: Double, over length: Double) -> Double {
        min(max((time - start) / length, 0), 1)
    }

    /// How far through its loop a motion is, from 0 to 1, and 0 until it starts.
    private static func loop(_ time: TimeInterval, after start: Double, every length: Double) -> Double {
        time < start ? 0 : (time - start).truncatingRemainder(dividingBy: length) / length
    }

    private static func key(_ at: Double, _ stops: [(at: Double, value: Double)]) -> Double {
        guard let next = stops.firstIndex(where: { $0.at >= at }), next > 0 else { return stops[0].value }
        let from = stops[next - 1]
        let to = stops[next]
        let part = (at - from.at) / (to.at - from.at)
        let eased = part * part * (3 - 2 * part)
        return from.value + (to.value - from.value) * eased
    }
}

// MARK: The figures

/// Builds the drawing from a few shared parts, so every figure is in one hand.
private struct Sketch {
    private var pieces: [Piece] = []
    private var place = CGAffineTransform.identity
    private var part = Part.still
    private var turn = 0

    private static let torso =
        "M-10 -190C-26 -188-34 -180-35 -166L-33 -100H33L35 -166C34 -180 26 -188 10 -190Q0 -182-10 -190Z"
    private static let legs = "M-31 -108H31L30 -13H5L0 -80L-5 -13H-30Z"
    private static let arm = "M-33 -176C-43 -150-43 -122-41 -100"

    static func all() -> [Piece] {
        var sketch = Sketch()
        sketch.room()
        sketch.withCoat()
        sketch.withCap()
        sketch.dog()
        sketch.talking()
        sketch.withNotebook()
        sketch.mark()
        return sketch.pieces
    }

    // MARK: Pens

    private mutating func add(_ path: Path, fill: Paint? = nil, stroke: Paint? = .ink, width: CGFloat = 2.2) {
        let drawn = part == .still || part == .tail || isEyes
        pieces.append(
            Piece(
                path: path, fill: fill, stroke: stroke, width: width, place: place, part: part,
                turn: drawn ? turn : nil))
        if drawn { turn += 1 }
    }

    private var isEyes: Bool {
        if case .eyes = part { true } else { false }
    }

    /// Paper with an ink line round it.
    private mutating func paper(_ d: String, fill: Paint = .ground) { add(Path(svg: d), fill: fill) }
    private mutating func paper(_ path: Path) { add(path, fill: .ground) }
    private mutating func black(_ d: String) { add(Path(svg: d), fill: .ink) }
    private mutating func black(_ path: Path) { add(path, fill: .ink) }
    private mutating func line(_ d: String, width: CGFloat = 2.2) { add(Path(svg: d), width: width) }
    private mutating func line(_ path: Path) { add(path) }

    /// A limb: a thick ink line with a thinner paper line down the middle of it.
    private mutating func tube(_ d: String, _ width: CGFloat) {
        add(Path(svg: d), width: width)
        add(Path(svg: d), stroke: .ground, width: width - 4.4)
    }

    private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    }

    private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r, style: .circular)
    }

    private func turned(_ path: Path, by degrees: CGFloat, around x: CGFloat, _ y: CGFloat) -> Path {
        path.applying(
            CGAffineTransform(translationX: x, y: y).rotated(by: degrees * .pi / 180).translatedBy(x: -x, y: -y))
    }

    private mutating func stand(at x: CGFloat, scale: CGFloat = 1) {
        place = CGAffineTransform(translationX: x, y: 300).scaledBy(x: scale, y: scale)
        part = .still
    }

    // MARK: Parts every figure shares

    private mutating func hand(_ x: CGFloat, _ y: CGFloat) { paper(circle(x, y, 7)) }

    private mutating func head() {
        tube("M0 -198V-186", 13)
        paper(circle(0, -213, 19))
    }

    private mutating func eyes(_ left: CGFloat, _ right: CGFloat, blink: Int) {
        part = .eyes(blink)
        black(circle(left, -212, 1.5))
        black(circle(right, -212, 1.5))
        part = .still
    }

    private mutating func face(looking: CGFloat, blink: Int) {
        let x = looking * 3.5
        eyes(x - 7, x + 7, blink: blink)
        line("M\(x - 5) -203q5 4.5 10 0")
    }

    private mutating func shoes(black dark: Bool) {
        for d in [
            "M-33 -14h29v8a6 6 0 0 1-6 6h-24a7 7 0 0 1-7-7a7 7 0 0 1 8-7z",
            "M33 -14h-29v8a6 6 0 0 0 6 6h24a7 7 0 0 0 7-7a7 7 0 0 0-8-7z",
        ] {
            if dark { black(d) } else { paper(d) }
        }
    }

    // MARK: Who is here

    /// A coat, a bun, and a mug.
    private mutating func withCoat() {
        stand(at: 104)
        tube(Self.arm, 16)
        hand(-41, -97)
        black(Self.legs)
        shoes(black: false)
        paper("M-10 -190C-26 -188-34 -180-35 -166L-39 -56H39L35 -166C34 -180 26 -188 10 -190Q0 -182-10 -190Z")
        line("M0 -184V-56M-10 -190L0 -168L10 -190")
        for y in [-140.0, -116, -92] { black(circle(7, y, 1.6)) }
        head()
        black(circle(3, -240, 9))
        black("M-19.5 -214C-23 -238-4 -238 2 -233C14 -237 23 -225 19.5 -212C13 -221 4 -225-6 -223C-12 -222-17 -219-19.5 -214Z")
        face(looking: 1, blink: 0)
        tube("M33 -176C46 -154 44 -138 31 -133", 16)
        hand(29, -133)
        for (which, x) in [38, 46].enumerated() {
            part = .steam(which)
            add(Path(svg: "M\(x) -158q-4 -6 0 -12t0 -12"), stroke: .faint, width: 1.8)
        }
        part = .still
        line("M52 -148h3a4.5 4.5 0 0 1 0 9h-3")
        paper(box(32, -153, 20, 22, 3))
    }

    /// A hoodie, a cap, headphones round the neck, hands in the pocket.
    private mutating func withCap() {
        stand(at: 214, scale: 0.93)
        paper(Self.legs, fill: .check)
        shoes(black: true)
        paper(Self.torso)
        tube("M-33 -176C-47 -150-42 -128-18 -117", 16)
        tube("M33 -176C47 -150 42 -128 18 -117", 16)
        paper("M-21 -128Q0 -136 21 -128L24 -104H-24Z")
        head()
        line("M-15 -193C-17 -176 17 -176 15 -193", width: 4.5)
        black(box(-21, -198, 8, 15, 4))
        black(box(13, -198, 8, 15, 4))
        black("M-20 -217C-21 -239 21 -239 20 -217Z")
        line("M16 -218H35", width: 4.5)
        face(looking: 1, blink: 1)
    }

    /// Sitting, and looking up at whoever is talking.
    private mutating func dog() {
        stand(at: 316)
        part = .tail
        tube("M-27 -10C-42 -14-46 -28-40 -40", 7)
        part = .still
        paper(circle(-14, -19, 18))
        tube("M-9 -22L8 -52", 34)
        black(turned(Path(ellipseIn: CGRect(x: -10, y: -45, width: 14, height: 18)), by: -28, around: -3, -36))
        tube("M13 -44L14 -7", 11.5)
        tube("M-12 -5.5H5", 10)
        tube("M24 -74L39 -83", 13)
        paper(circle(16, -74, 14.5))
        black(circle(42, -85, 3))
        black(circle(21, -79, 1.5))
        black("M9 -87C0 -85-4 -68 3 -61C10 -63 14 -78 9 -87Z")
        line("M4 -58L21 -55", width: 3.4)
    }

    /// A striped jumper, a beard, glasses. He is the one talking.
    private mutating func talking() {
        stand(at: 432)
        tube(Self.arm, 16)
        hand(-41, -97)
        black(Self.legs)
        shoes(black: false)
        paper(Self.torso, fill: .stripe)
        head()
        black("M-18.5 -208C-19 -184 19 -184 18.5 -208C12 -198-12 -198-18.5 -208Z")
        black("M-19.5 -216C-22 -238-2 -238 3 -234C14 -237 22 -226 19.5 -214C14 -224-12 -226-19.5 -216Z")
        eyes(-4, 11, blink: 2)
        line(circle(-4, -212, 6))
        line(circle(11, -212, 6))
        line("M2 -212h3")
        add(Path(ellipseIn: CGRect(x: 0.9, y: -201.4, width: 7.2, height: 4.8)), fill: .ground, stroke: nil)
        tube("M33 -176C54 -170 60 -188 57 -206", 16)
        hand(57, -209)
    }

    /// Long hair, a dotted skirt, a notebook held to the chest.
    private mutating func withNotebook() {
        stand(at: 580, scale: 0.96)
        black("M-23 -214C-26 -244 26 -244 23 -214L27 -170C14 -164-14 -164-27 -170Z")
        tube("M-12 -52V-12", 13)
        tube("M12 -52V-12", 13)
        black("M-22 -14h20v8a6 6 0 0 1-6 6h-14a6 6 0 0 1-6-6a8 8 0 0 1 6-8z")
        black("M2 -14h20a8 8 0 0 1 6 8a6 6 0 0 1-6 6h-14a6 6 0 0 1-6-6z")
        paper("M-30 -110L-47 -46Q0 -36 47 -46L30 -110Z", fill: .dots)
        paper("M-10 -190C-26 -188-34 -180-35 -166L-32 -106H32L35 -166C34 -180 26 -188 10 -190Q0 -182-10 -190Z")
        black(turned(box(-17, -164, 34, 42, 3), by: -6, around: 0, -143))
        tube("M-33 -176C-45 -150-32 -132-8 -136", 16)
        hand(-6, -137)
        tube("M33 -176C45 -150 32 -128 10 -128", 16)
        hand(8, -128)
        head()
        black("M-19.5 -214C-17 -236 17 -236 19.5 -214C12 -226-2 -228-19.5 -214Z")
        face(looking: -1, blink: 0)
    }

    // MARK: Around them

    /// A window, a lamp, a calendar and a plant, in a line lighter than the people.
    private mutating func room() {
        place = .identity
        part = .room
        func soft(_ path: Path) { add(path, fill: .soft, stroke: .rule, width: 2) }
        func rule(_ d: String) { add(Path(svg: d), stroke: .rule, width: 2) }
        soft(box(62, 40, 196, 170, 5))
        rule("M160 40v170M62 125h196M50 210h220")
        rule("M330 0v76")
        soft(Path(svg: "M300 96q30-40 60 0z"))
        soft(box(596, 52, 70, 80, 5))
        rule("M596 72h70M614 44v14M648 44v14")
        rule("M610 90h8M627 90h8M644 90h8M610 104h8M627 104h8M644 104h8M610 118h8M627 118h8")
        rule("M670 268c-2-30-14-46-26-54M670 268c0-36 6-58 18-72M670 268c4-22 14-34 26-40")
        soft(Path(svg: "M652 268h36l-5 32h-26z"))
    }

    /// The dotHear mark, as what is being said.
    private mutating func mark() {
        place = CGAffineTransform(translationX: 494, y: 34).scaledBy(x: 3.1, y: 3.1)
        part = .mark
        add(circle(3.5, 12.5, 2.5), fill: .ink, stroke: nil)
        for (which, bar) in [
            CGRect(x: 7.5, y: 5, width: 2.5, height: 8),
            CGRect(x: 11, y: 2, width: 2.5, height: 14),
            CGRect(x: 14.5, y: 6, width: 2.5, height: 6),
        ].enumerated() {
            part = .bar(which)
            add(Path(roundedRect: bar, cornerRadius: 1.25, style: .circular), fill: .ink, stroke: nil)
        }
    }
}
