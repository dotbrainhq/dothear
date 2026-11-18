import SwiftUI

extension Path {
    /// A path from SVG path data, the way the mockup writes its shapes. It reads the
    /// commands the drawing uses: M, L, H, V, C, Q, T, A and Z, absolute or relative.
    init(svg data: String) {
        var path = Path()
        var numbers: [CGFloat] = []
        var command: Character = "M"
        var current = CGPoint.zero
        var start = CGPoint.zero
        var bend: CGPoint?

        func run() {
            let relative = command.isLowercase
            var next = 0
            func take() -> CGFloat {
                defer { next += 1 }
                return next < numbers.count ? numbers[next] : 0
            }
            var kind = Character(command.lowercased())
            if kind == "z" {
                path.closeSubpath()
                current = start
                return
            }
            let each = ["m": 2, "l": 2, "h": 1, "v": 1, "c": 6, "q": 4, "t": 2, "a": 7][kind] ?? 0
            guard each > 0 else { return }
            while next + each <= numbers.count {
                let base = relative ? current : .zero
                func here() -> CGPoint {
                    let x = take()
                    return CGPoint(x: base.x + x, y: base.y + take())
                }
                var curve: CGPoint?
                switch kind {
                case "m":
                    current = here()
                    start = current
                    path.move(to: current)
                    kind = "l"
                case "l":
                    current = here()
                    path.addLine(to: current)
                case "h":
                    current.x = base.x + take()
                    path.addLine(to: current)
                case "v":
                    current.y = base.y + take()
                    path.addLine(to: current)
                case "c":
                    let first = here()
                    let second = here()
                    current = here()
                    path.addCurve(to: current, control1: first, control2: second)
                case "q":
                    let control = here()
                    current = here()
                    path.addQuadCurve(to: current, control: control)
                    curve = control
                case "t":
                    let last = bend ?? current
                    let control = CGPoint(x: current.x * 2 - last.x, y: current.y * 2 - last.y)
                    current = here()
                    path.addQuadCurve(to: current, control: control)
                    curve = control
                default:
                    let radius = CGSize(width: take(), height: take())
                    let tilt = take() * .pi / 180
                    let large = take() != 0
                    let sweep = take() != 0
                    let from = current
                    current = here()
                    path.addSVGArc(from: from, to: current, radius: radius, tilt: tilt, large: large, sweep: sweep)
                }
                bend = curve
            }
        }

        var number = ""
        func close() {
            if let value = Double(number) { numbers.append(value) }
            number = ""
        }
        for character in data {
            if character.isLetter {
                close()
                run()
                numbers = []
                command = character
            } else if character == "-" {
                close()
                number = "-"
            } else if character == "." && number.contains(".") {
                close()
                number = "."
            } else if character.isNumber || character == "." {
                number.append(character)
            } else {
                close()
            }
        }
        close()
        run()
        self = path
    }

    /// An SVG elliptical arc, as cubic curves of a quarter turn at most.
    mutating func addSVGArc(
        from: CGPoint, to: CGPoint, radius: CGSize, tilt: CGFloat, large: Bool, sweep: Bool
    ) {
        var rx = abs(radius.width)
        var ry = abs(radius.height)
        guard rx > 0, ry > 0, from != to else {
            addLine(to: to)
            return
        }
        let cosine = cos(tilt)
        let sine = sin(tilt)
        let dx = (from.x - to.x) / 2
        let dy = (from.y - to.y) / 2
        let x = cosine * dx + sine * dy
        let y = -sine * dx + cosine * dy
        let stretch = x * x / (rx * rx) + y * y / (ry * ry)
        if stretch > 1 {
            rx *= stretch.squareRoot()
            ry *= stretch.squareRoot()
        }
        let above = rx * rx * ry * ry - rx * rx * y * y - ry * ry * x * x
        let below = rx * rx * y * y + ry * ry * x * x
        let side: CGFloat = large == sweep ? -1 : 1
        let factor = side * (max(0, above) / below).squareRoot()
        let cx = factor * rx * y / ry
        let cy = -factor * ry * x / rx
        let center = CGPoint(
            x: cosine * cx - sine * cy + (from.x + to.x) / 2,
            y: sine * cx + cosine * cy + (from.y + to.y) / 2)
        let first = atan2((y - cy) / ry, (x - cx) / rx)
        var turn = atan2((-y - cy) / ry, (-x - cx) / rx) - first
        if sweep, turn < 0 { turn += 2 * .pi }
        if !sweep, turn > 0 { turn -= 2 * .pi }

        func point(_ angle: CGFloat) -> CGPoint {
            CGPoint(
                x: center.x + rx * cosine * cos(angle) - ry * sine * sin(angle),
                y: center.y + rx * sine * cos(angle) + ry * cosine * sin(angle))
        }
        func slope(_ angle: CGFloat) -> CGPoint {
            CGPoint(
                x: -rx * cosine * sin(angle) - ry * sine * cos(angle),
                y: -rx * sine * sin(angle) + ry * cosine * cos(angle))
        }
        let steps = max(1, Int((abs(turn) / (.pi / 2)).rounded(.up)))
        let step = turn / CGFloat(steps)
        let reach = 4 / 3 * tan(step / 4)
        for index in 0..<steps {
            let begin = first + step * CGFloat(index)
            let end = begin + step
            let a = point(begin)
            let b = point(end)
            let da = slope(begin)
            let db = slope(end)
            addCurve(
                to: index == steps - 1 ? to : b,
                control1: CGPoint(x: a.x + reach * da.x, y: a.y + reach * da.y),
                control2: CGPoint(x: b.x - reach * db.x, y: b.y - reach * db.y))
        }
    }
}
