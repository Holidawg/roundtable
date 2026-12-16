#if os(iOS)
import AVFoundation
import Vision

nonisolated struct SpeakerFace: Sendable {
    let number: Int
    let box: CGRect
    let lips: LipMeasurement
    let state: MouthMovement.State
}

// Matches nearby rectangles only. No face images or biometric identifiers are retained.
nonisolated struct SpeakerTracker {
    private var tracks: [Int: (box: CGRect, time: Double, movement: MouthMovement)] = [:]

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
            let state = movement.update(lips, at: time)
            tracks[number] = (box, time, movement)
            return SpeakerFace(number: number, box: box, lips: lips, state: state)
        }
    }
}

// All mutable detection state is confined to the serial video delegate queue.
nonisolated final class FaceDetector: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    typealias Handler = @MainActor @Sendable ([SpeakerFace], CGSize) -> Void
    private let report: Handler
    private var tracker = SpeakerTracker()
    private var lastTime = -Double.infinity
    private let request = VNDetectFaceLandmarksRequest()

    init(report: @escaping Handler) {
        self.report = report
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        let time = sampleBuffer.presentationTimeStamp.seconds
        guard time - lastTime >= 1.0 / 15, let buffer = sampleBuffer.imageBuffer else { return }
        lastTime = time
        let size = CGSize(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
        let faces: [SpeakerFace]
        do {
            try VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up).perform([request])
            let observations = (request.results ?? []).sorted { $0.boundingBox.midX < $1.boundingBox.midX }
            faces = tracker.update(observations, size: size, at: time)
        } catch {
            faces = []
        }
        DispatchQueue.main.async { [report] in report(faces, size) }
    }
}
#endif
