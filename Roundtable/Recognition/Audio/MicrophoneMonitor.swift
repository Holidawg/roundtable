#if os(iOS)
import AVFoundation

nonisolated struct MicrophonePeak: Sendable {
    let time: Double
    var low: Float = 0
    var high: Float = 0
    private var energy: Double = 0
    private var count = 0

    init(time: Double) {
        self.time = time
    }

    mutating func add(_ sample: Float) {
        low = min(low, sample)
        high = max(high, sample)
        energy += Double(sample * sample)
        count += 1
    }

    var decibels: Double? {
        guard count > 0 else { return nil }
        return 10 * log10(max(1e-16, energy / Double(count)))
    }
}

nonisolated final class MicrophoneMonitor: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate {
    typealias Handler = @MainActor @Sendable (MicrophonePeak) -> Void
    private let receive: Handler

    private let speech: AsyncStream<SpeechAudio>.Continuation
    private let voice: VoiceActivityDetector

    init(receive: @escaping Handler, voice: @escaping VoiceActivityDetector.Handler,
         speech: AsyncStream<SpeechAudio>.Continuation) {
        self.speech = speech
        self.voice = VoiceActivityDetector(receive: voice)
        self.receive = receive
    }

    private func distributeAudio(_ sample: CMSampleBuffer) {
        let time = sample.presentationTimeStamp.seconds
        guard time.isFinite, sample.numSamples > 0,
              var description = sample.formatDescription?.audioStreamBasicDescription,
              let stream = AVAudioFormat(streamDescription: &description),
              let buffer = AVAudioPCMBuffer(pcmFormat: stream, frameCapacity: AVAudioFrameCount(sample.numSamples))
        else { return }

        buffer.frameLength = buffer.frameCapacity
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sample, at: 0, frameCount: Int32(sample.numSamples), into: buffer.mutableAudioBufferList
        )
        guard status == noErr else { return }
        let packet = SpeechAudio(buffer: buffer, time: time)
        voice.process(packet)
        speech.yield(packet)
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let format = sampleBuffer.formatDescription?.audioStreamBasicDescription,
              format.mFormatID == kAudioFormatLinearPCM else { return }
        distributeAudio(sampleBuffer)
        var peak = MicrophonePeak(time: sampleBuffer.presentationTimeStamp.seconds)
        do {
            try sampleBuffer.withAudioBufferList { buffers, _ in
                for buffer in buffers {
                    guard let data = buffer.mData else { continue }
                    let bytes = UnsafeRawBufferPointer(start: data, count: Int(buffer.mDataByteSize))
                    if format.mFormatFlags & kAudioFormatFlagIsFloat != 0 && format.mBitsPerChannel == 32 {
                        for value in bytes.bindMemory(to: Float.self) { peak.add(value) }
                    } else if format.mFormatFlags & kAudioFormatFlagIsSignedInteger != 0 && format.mBitsPerChannel == 16 {
                        for value in bytes.bindMemory(to: Int16.self) { peak.add(Float(value) / 32768) }
                    }
                }
            }
        } catch {
            return
        }
        guard peak.time.isFinite, peak.decibels != nil else { return }
        DispatchQueue.main.async { [receive, peak] in receive(peak) }
    }
}

#endif
