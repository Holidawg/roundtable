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

nonisolated struct MouthMovement {
    enum State: Sendable {
        case unavailable, sampling, still, open, likelySpeaking
    }

    private struct Sample {
        let time: Double
        let ratio: CGFloat
        let width: CGFloat
        let displacement: CGFloat
    }

    private var samples: [Sample] = []
    private var previousShape: [CGPoint] = []
    private var resting: CGFloat?
    private var candidateSince: Double?
    private var lastActivity: Double?
    private var lastMotion: Double?
    private var smoothed: CGFloat = 0

    mutating func update(_ lips: LipMeasurement, at time: Double) -> State {
        let elapsed = time - (samples.last?.time ?? time)
        if elapsed > 0.6 || elapsed < 0 {
            self = MouthMovement()
        }
        guard let ratio = lips.ratio, ratio.isFinite else {
            candidateSince = nil
            return lastActivity.map { time - $0 <= 0.6 } == true ? .likelySpeaking : .unavailable
        }

        samples.removeAll { time - $0.time > 0.5 }
        let displacement = shapeChange(lips.shape)
        previousShape = lips.shape
        samples.append(Sample(time: time, ratio: ratio, width: lips.width, displacement: displacement))

        // Learn the lower end of this face's range. Follow closures faster than openings.
        let values = samples.map(\.ratio).sorted()
        let quiet = values[values.count / 5]
        let baseline = resting ?? quiet
        let rate = quiet < baseline ? 0.4 : (lastActivity == nil ? 0.008 : 0)
        resting = baseline + (quiet - baseline) * rate
        let scale = max(resting ?? quiet, 0.035)
        let relative = ratio / scale
        let opened = relative > 1.4
        guard samples.count >= 3 else { return .sampling }

        let motion = activity(scale: scale)
        if motion >= 0.35 { lastMotion = time }
        // A held vowel can extend recent speech, but a static opening cannot start it.
        let sustained = opened && lastActivity != nil && time - (lastMotion ?? -.infinity) < 1.2
        let score = max(motion, sustained ? 0.42 : 0)
        let weight = CGFloat(1 - exp(-min(elapsed, 0.5) / 0.09))
        smoothed += (score - smoothed) * weight

        if let active = lastActivity {
            if smoothed >= 0.35 {
                lastActivity = time
            } else if time - active > 0.6 {
                lastActivity = nil
            }
        } else if smoothed >= 0.60 {
            let start = candidateSince ?? time
            candidateSince = start
            if time - start >= 0.15 {
                lastActivity = time
                candidateSince = nil
            }
        } else {
            candidateSince = nil
        }
        if lastActivity != nil { return .likelySpeaking }
        return opened ? .open : .still
    }

    private func shapeChange(_ shape: [CGPoint]) -> CGFloat {
        guard !shape.isEmpty, shape.count == previousShape.count else { return 0 }
        // The two endpoints of the mouth axis may exchange order.
        var direct: CGFloat = 0
        var reversed: CGFloat = 0
        for (a, b) in zip(shape, previousShape) {
            direct += hypot(a.x - b.x, a.y - b.y)
            reversed += hypot(a.x + b.x, a.y + b.y)
        }
        return min(direct, reversed) / CGFloat(shape.count)
    }

    private func activity(scale: CGFloat) -> CGFloat {
        let ratios = samples.map { $0.ratio / scale }
        let widths = samples.map(\.width)
        let count = CGFloat(samples.count)
        let mean = ratios.reduce(0, +) / count
        let variance = ratios.reduce(CGFloat.zero) { $0 + ($1 - mean) * ($1 - mean) } / count
        let motion = samples.dropFirst().reduce(CGFloat.zero) { $0 + min($1.displacement, 0.025) } / (count - 1)

        // Subtract the range from total travel to discount a single opening or smile.
        func repeatedTravel(_ values: [CGFloat]) -> CGFloat {
            let travel = zip(values, values.dropFirst()).reduce(CGFloat.zero) { $0 + abs($1.0 - $1.1) }
            return max(0, travel - ((values.max() ?? 0) - (values.min() ?? 0)))
        }
        let vertical = min(1, sqrt(variance) / 0.22) * min(1, repeatedTravel(ratios) / 0.75)
        let horizontal = min(1, repeatedTravel(widths) / 0.06)
        let shape = min(1, max(0, motion - 0.002) / 0.008)
        // Require two direction changes for onset. A single open-close has only one.
        let score = min(1, 0.82 * vertical + 0.48 * horizontal + 0.3 * shape)
        if lastActivity == nil && !hasRepeatedMotion(ratios, minimum: 0.16)
            && !hasRepeatedMotion(widths, minimum: 0.012) {
            return min(score, 0.3)
        }
        return score
    }

    private func hasRepeatedMotion(_ values: [CGFloat], minimum: CGFloat) -> Bool {
        guard var low = values.first else { return false }
        var high = low
        var rising: Bool?
        var excursions = 0
        for value in values.dropFirst() {
            low = min(low, value)
            high = max(high, value)
            if rising != true && value - low >= minimum {
                rising = true
                high = value
            } else if rising != false && high - value >= minimum {
                rising = false
                low = value
            } else {
                continue
            }
            excursions += 1
            if excursions >= 3 { return true }
        }
        return false
    }
}
#endif
