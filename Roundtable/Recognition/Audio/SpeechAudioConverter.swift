#if os(iOS)
import AVFoundation
import Speech
import os

// One converter per transcription stream preserves resampling state between buffers.
final class SpeechAudioConverter {
    private enum ConversionError: Error {
        case unsupportedFormat, allocationFailed, conversionFailed
    }

    private let outputFormat: AVAudioFormat
    private var converter: AVAudioConverter?
    private var nextFrame: Int64?
    private var expectedTime: Double?

    init(outputFormat: AVAudioFormat) {
        self.outputFormat = outputFormat
    }

    func convert(_ packet: SpeechAudio) throws -> AnalyzerInput? {
        let source = packet.buffer
        let rate = outputFormat.sampleRate
        let inputRate = source.format.sampleRate
        let capturedFrame = Int64((packet.time * rate).rounded())

        // Keep captions on the camera clock, including gaps from dropped audio packets.
        if let expectedTime, abs(packet.time - expectedTime) > 0.002 {
            converter?.reset()
            nextFrame = max(nextFrame ?? capturedFrame, capturedFrame)
        }
        expectedTime = packet.time + Double(source.frameLength) / inputRate
        let start = nextFrame ?? capturedFrame
        nextFrame = start
        let output = source.format == outputFormat ? source : try resample(packet)
        guard output.frameLength > 0 else { return nil }

        nextFrame = start + Int64(output.frameLength)
        let timestamp = CMTime(value: start, timescale: CMTimeScale(rate))
        return AnalyzerInput(buffer: output, bufferStartTime: timestamp)
    }

    private func resample(_ packet: SpeechAudio) throws -> AVAudioPCMBuffer {
        let source = packet.buffer
        if converter?.inputFormat != source.format {
            converter = AVAudioConverter(from: source.format, to: outputFormat)
        }
        guard let converter else { throw ConversionError.unsupportedFormat }
        let ratio = outputFormat.sampleRate / source.format.sampleRate
        let capacity = AVAudioFrameCount(ceil(Double(source.frameLength) * ratio))
        guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else {
            throw ConversionError.allocationFailed
        }

        // The converter may request more data. Supply this packet exactly once.
        let supplied = OSAllocatedUnfairLock(initialState: false)
        var error: NSError?
        let result = converter.convert(to: output, error: &error) { _, status in
            let firstRequest = supplied.withLock { sent in
                defer { sent = true }
                return !sent
            }
            status.pointee = firstRequest ? .haveData : .noDataNow
            return firstRequest ? packet.buffer : nil
        }
        if let error { throw error }
        guard result != .error else { throw ConversionError.conversionFailed }
        return output
    }
}
#endif
