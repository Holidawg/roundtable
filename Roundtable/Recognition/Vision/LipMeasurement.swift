#if os(iOS)
import CoreGraphics
import Foundation

nonisolated struct LipMeasurement: Sendable {
    // Vision points are normalized within the face, with the origin at bottom left.
    let outer: [CGPoint]
    let inner: [CGPoint]
    let ratio: CGFloat?
    private(set) var width: CGFloat = 0
    private(set) var shape: [CGPoint] = []

    init(outer: [CGPoint], inner: [CGPoint], faceSize: CGSize) {
        self.outer = outer
        self.inner = inner
        func pixels(_ point: CGPoint) -> CGPoint {
            CGPoint(x: point.x * faceSize.width, y: point.y * faceSize.height)
        }

        // The widest pair defines the mouth axis without relying on Vision point indices.
        let contour = outer.map(pixels)
        var axis = CGPoint.zero
        var widthSquared: CGFloat = 0
        for (index, a) in contour.enumerated() {
            for b in contour.dropFirst(index + 1) {
                let dx = b.x - a.x
                let dy = b.y - a.y
                let squared = dx * dx + dy * dy
                if squared > widthSquared {
                    widthSquared = squared
                    axis = CGPoint(x: dx, y: dy)
                }
            }
        }

        // Perpendicular inner opening divided by outer width, corrected for head roll.
        guard outer.count >= 4, inner.count >= 4, widthSquared >= 100 else {
            ratio = nil
            return
        }
        let projections = inner.map(pixels).map { axis.x * $0.y - axis.y * $0.x }
        guard let high = projections.max(), let low = projections.min() else {
            ratio = nil
            return
        }
        ratio = (high - low) / widthSquared

        // Remove translation and in-plane roll before comparing corresponding points.
        let length = sqrt(widthSquared)
        let scale = max(faceSize.width, 1)
        width = length / scale
        let center = CGPoint(
            x: contour.map(\.x).reduce(0, +) / CGFloat(contour.count),
            y: contour.map(\.y).reduce(0, +) / CGFloat(contour.count)
        )
        shape = (contour + inner.map(pixels)).map { point in
            let x = point.x - center.x
            let y = point.y - center.y
            return CGPoint(x: (x * axis.x + y * axis.y) / (length * scale),
                           y: (y * axis.x - x * axis.y) / (length * scale))
        }
    }
}

#endif
