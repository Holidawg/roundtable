import Foundation

nonisolated enum CaptionSource: Equatable {
    case confirmed(UUID)
    case probable(UUID)
    case unidentified
}

// Retain only recent scores and ephemeral IDs, never face images.
nonisolated struct CaptionAttribution {
    private struct Frame {
        let time: Double
        let scores: [UUID: SpeakerActivity]
    }

    private var frames: [Frame] = []

    mutating func record(_ scores: [UUID: SpeakerActivity], at time: Double) {
        frames.removeAll { time - $0.time > 15 }
        frames.append(Frame(time: time, scores: scores))
    }

    func source(from start: Double, to end: Double) -> CaptionSource {
        let interval = frames.filter { $0.time >= start - 0.1 && $0.time <= end + 0.1 }
        guard !interval.isEmpty else { return .unidentified }
        var confirmed: [UUID: Double] = [:]
        var visual: [UUID: Double] = [:]
        for frame in interval {
            for (id, score) in frame.scores {
                visual[id, default: 0] += score.visual
                if score.role != .inactive && score.combined > 0 {
                    confirmed[id, default: 0] += score.combined
                }
            }
        }
        if let best = confirmed.max(by: { $0.value < $1.value }) {
            return .confirmed(best.key)
        }

        // Shared microphone confidence cannot break a tie between faces.
        let ranked = visual.sorted { $0.value > $1.value }
        guard let first = ranked.first else { return .unidentified }
        let count = Double(interval.count)
        let runnerUp = ranked.dropFirst().first?.value ?? 0
        guard first.value / count >= 0.25, (first.value - runnerUp) / count >= 0.12 else {
            return .unidentified
        }
        return .probable(first.key)
    }
}
