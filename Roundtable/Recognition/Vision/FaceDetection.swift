#if os(iOS)
import AVFoundation
import Vision

// All mutable detection state is confined to the serial video delegate queue.
nonisolated final class FaceDetector: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    typealias Handler = @MainActor @Sendable ([SpeakerFace], CGSize, Double) -> Void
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
        DispatchQueue.main.async { [report] in report(faces, size, time) }
    }
}
#endif
