#if os(iOS)
import AVFoundation
import Vision

nonisolated struct SpeakerFace: Sendable {
    let number: Int
    let box: CGRect
    let lips: LipMeasurement
    let id: UUID
    let visual: Double
    var activity: SpeakerActivity?
}

// Matches nearby rectangles only. No face images or biometric identifiers are retained.
nonisolated struct SpeakerTracker {
    private var tracks: [Int: (box: CGRect, time: Double, movement: MouthMovement, id: UUID)] = [:]

    mutating func update(_ observations: [VNFaceObservation], size: CGSize, at time: Double) -> [SpeakerFace] {
        let boxes = observations.map(\.boundingBox)
        let previous = tracks.filter { time - $0.value.time < 0.6 }
        tracks.removeAll(keepingCapacity: true)
        var candidates: [(distance: CGFloat, index: Int, number: Int)] = []
        for (index, box) in boxes.enumerated() {
            for (number, track) in previous {
                let old = track.box
                let dx = (box.midX - old.midX) / max(box.width, old.width, 0.001)
                let dy = (box.midY - old.midY) / max(box.height, old.height, 0.001)
                let distance = dx * dx + dy * dy
                if distance < 0.81 {
                    candidates.append((distance, index, number))
                }
            }
        }

        // Assign closest pairs first so two detections never share a label.
        var matches: [Int: Int] = [:]
        var used = Set<Int>()
        for pair in candidates.sorted(by: { $0.distance < $1.distance }) {
            guard matches[pair.index] == nil, used.insert(pair.number).inserted else { continue }
            matches[pair.index] = pair.number
        }

        // Keep valid matches, then fill gaps so visible labels always span 1...count.
        used = used.filter { $0 <= boxes.count }
        var nextFree = 1
        return boxes.enumerated().map { index, box in
            let number: Int
            if let matched = matches[index], matched <= boxes.count {
                number = matched
            } else {
                while used.contains(nextFree) { nextFree += 1 }
                number = nextFree
                nextFree += 1
            }
            let landmarks = observations[index].landmarks
            let lips = LipMeasurement(
                outer: landmarks?.outerLips?.normalizedPoints ?? [],
                inner: landmarks?.innerLips?.normalizedPoints ?? [],
                faceSize: CGSize(width: box.width * size.width, height: box.height * size.height)
            )
            // Carry motion with the matched face, even when its display number changes.
            var movement = matches[index].flatMap { previous[$0]?.movement } ?? MouthMovement()
            let face = observations[index]
            let pose = HeadPose(box: box, angles: [face.yaw?.doubleValue, face.pitch?.doubleValue, face.roll?.doubleValue])
            let state = movement.update(lips, pose: pose, at: time)
            let id = matches[index].flatMap { previous[$0]?.id } ?? UUID()
            tracks[number] = (box, time, movement, id)
            let visual = state == .unavailable || state == .sampling ? 0 : Double(movement.smoothed)
            return SpeakerFace(number: number, box: box, lips: lips, id: id, visual: visual)
        }
    }
}

#endif
