#if os(iOS)
import CoreGraphics
import Foundation

nonisolated struct HeadPose {
    let box: CGRect
    let angles: [Double?]

    func moved(from previous: HeadPose) -> Bool {
        let width = max(box.width, previous.box.width, 0.001)
        let height = max(box.height, previous.box.height, 0.001)
        let shift = hypot((box.midX - previous.box.midX) / width,
                          (box.midY - previous.box.midY) / height)
        if shift > 0.09 || abs(box.width - previous.box.width) / width > 0.09 {
            return true
        }
        return zip(angles, previous.angles).contains { current, old in
            guard let current, let old else { return false }
            return abs(current - old) > 0.12
        }
    }
}

nonisolated struct MouthMovement {
    enum State: Sendable {
        case unavailable, sampling, still, open
    }

    private struct Sample {
        let time: Double
        let ratio: CGFloat
        let width: CGFloat
        let displacement: CGFloat
        let pose: HeadPose
    }

    private var samples: [Sample] = []
    private var previousShape: [CGPoint] = []
    private var resting: CGFloat?
    private var openingStarted: Double?
    private var lastArticulation: Double?
    private(set) var smoothed: CGFloat = 0

    mutating func update(_ lips: LipMeasurement, pose: HeadPose, at time: Double) -> State {
        let elapsed = time - (samples.last?.time ?? time)
        if elapsed > 0.6 || elapsed < 0 {
            self = MouthMovement()
        }
        guard let ratio = lips.ratio, ratio.isFinite else {
            openingStarted = nil
            return .unavailable
        }

        samples.removeAll { time - $0.time > DetectionSettings.window }
        let displacement = shapeChange(lips.shape)
        previousShape = lips.shape
        samples.append(Sample(time: time, ratio: ratio, width: lips.width, displacement: displacement, pose: pose))
        let moving = samples.contains { pose.moved(from: $0.pose) }

        // Learn the lower end of this face's range. Follow closures faster than openings.
        let values = samples.map(\.ratio).sorted()
        let quiet = values[values.count / 5]
        let baseline = resting ?? quiet
        let rate = moving ? 0 : quiet < baseline ? 0.4 : (openingStarted == nil ? 0.008 : 0)
        resting = baseline + (quiet - baseline) * rate
        let scale = max(resting ?? quiet, 0.035)
        let relative = ratio / scale
        let opened = relative > 1.4
        guard samples.count >= 3 else { return .sampling }

        let motion = activity(scale: scale, moving: moving)
        let previous = samples.dropLast().map(\.ratio).min() ?? ratio
        let rise = ratio - previous

        // A vowel can start with one opening from rest. Require a recent transition
        // so a face entering the frame with its mouth open gets no automatic vote.
        if moving || !opened {
            openingStarted = nil
        } else if openingStarted == nil && rise >= DetectionSettings.openingRise {
            openingStarted = time
        }
        if motion >= 0.45 || openingStarted == time {
            lastArticulation = time
        }

        let sinceMotion = time - (lastArticulation ?? -.infinity)
        let sustained = openingStarted != nil && sinceMotion < DetectionSettings.vowelHold
        let vowelScore: CGFloat = sustained ? min(0.79, 0.58 + (relative - 1.4) * 0.2) : 0
        // Keep some evidence through brief lip closures in sounds like “umm”.
        let closure: CGFloat = !moving && sinceMotion < 0.32 ? 0.38 : 0
        let score = max(motion, vowelScore, closure)
        let smoothing = score > smoothed ? 0.045 : 0.12
        let weight = CGFloat(1 - exp(-min(elapsed, 0.5) / smoothing))
        smoothed += (score - smoothed) * weight

        // Only the fusion layer decides when speech starts and stops.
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

    private func activity(scale: CGFloat, moving: Bool) -> CGFloat {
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
        let vertical = min(1, sqrt(variance) / 0.18) * min(1, repeatedTravel(ratios) / 0.60)
        let horizontal = min(1, repeatedTravel(widths) / 0.06)
        let shape = min(1, max(0, motion - 0.002) / 0.008)
        // Head turns can distort the lip outline even after roll correction.
        // Require repeated opening changes in raw MAR units before scaling by rest.
        let excursion: CGFloat = moving ? 0.065 : 0.015
        guard hasRepeatedMotion(samples.map(\.ratio), minimum: excursion) else { return 0 }
        let support = moving ? 0 : 0.48 * horizontal + 0.3 * shape
        return min(1, 0.82 * vertical + support)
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
