#if os(iOS)
import AVFoundation
import SoundAnalysis
import OSLog

// Owned by the serial microphone queue. Classification runs locally without transcription.
nonisolated final class VoiceActivityDetector {
    typealias Handler = @MainActor @Sendable (VoiceEvidence) -> Void
    private let receive: Handler
    private var analyzer: SNAudioStreamAnalyzer?
    private var observer: SpeechObserver?
    private var format: AVAudioFormat?
    private var origin = 0.0
    private var nextTime = 0.0

    init(receive: @escaping Handler) {
        self.receive = receive
    }

    func process(_ packet: SpeechAudio) {
        let buffer = packet.buffer
        let stream = buffer.format
        let time = packet.time
        if format != stream || abs(time - nextTime) > 0.1 {
            configure(stream, at: time)
        }
        nextTime = time + Double(buffer.frameLength) / stream.sampleRate
        guard let analyzer else { return }
        let position = AVAudioFramePosition(((time - origin) * stream.sampleRate).rounded())
        analyzer.analyze(buffer, atAudioFramePosition: position)
    }

    private func configure(_ stream: AVAudioFormat, at time: Double) {
        analyzer?.removeAllRequests()
        analyzer = nil
        format = stream
        origin = time
        do {
            let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
            request.windowDuration = CMTime(seconds: DetectionSettings.window, preferredTimescale: 16000)
            request.overlapFactor = 0.8
            let analyzer = SNAudioStreamAnalyzer(format: stream)
            let observer = SpeechObserver(origin: time, receive: receive)
            try analyzer.add(request, withObserver: observer)
            self.observer = observer
            self.analyzer = analyzer
        } catch {
            Logger().error("Could not start voice detection: \(error.localizedDescription)")
        }
    }
}

private nonisolated final class SpeechObserver: NSObject, SNResultsObserving {
    let origin: Double
    let receive: VoiceActivityDetector.Handler

    init(origin: Double, receive: @escaping VoiceActivityDetector.Handler) {
        self.origin = origin
        self.receive = receive
    }

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let result = result as? SNClassificationResult else { return }
        let voice = VoiceEvidence(
            endTime: origin + result.timeRange.end.seconds,
            confidence: result.classification(forIdentifier: "speech")?.confidence ?? 0
        )
        DispatchQueue.main.async { [receive] in receive(voice) }
    }

    func request(_ request: SNRequest, didFailWithError error: Error) {
        Logger().error("Voice detection failed: \(error.localizedDescription)")
    }
}
#endif
