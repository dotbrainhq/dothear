import SwiftUI

/// The dotHear mark: a dot on the baseline, then three sound bars. Same geometry as
/// `dothear-mark.svg`, on an 18 point grid.
nonisolated struct Mark: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / 18
        var path = Path()
        path.addEllipse(in: CGRect(x: 1, y: 10, width: 5, height: 5))
        for bar in [
            CGRect(x: 7.5, y: 5, width: 2.5, height: 8),
            CGRect(x: 11, y: 2, width: 2.5, height: 14),
            CGRect(x: 14.5, y: 6, width: 2.5, height: 6),
        ] {
            path.addRoundedRect(in: bar, cornerSize: CGSize(width: 1.25, height: 1.25))
        }
        return path.applying(
            CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: unit, y: unit))
    }
}
