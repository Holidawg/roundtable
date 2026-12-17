#if os(iOS)
import AVFoundation
import Speech

// The capture queue makes one immutable copy of each microphone buffer.
nonisolated struct SpeechAudio: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer
    let time: Double
}

struct LiveTranscription {
    let audio: AsyncStream<SpeechAudio>
    let status: (String?) -> Void
    let caption: (String, Double, Double) -> Void

    func run() async {
        status("Preparing English captions…")
        let region = Locale.current.region?.identifier ?? "US"
        let preferred = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-\(region)"))
        guard SpeechTranscriber.isAvailable else {
            status("On-device captions unavailable on this device")
            return
        }
        let transcriber = SpeechTranscriber(locale: preferred ?? Locale(identifier: "en-US"),
                                           preset: .timeIndexedProgressiveTranscription)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        do {
            if let install = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                status("Downloading English speech model…")
                try await install.downloadAndInstall()
            }
            try Task.checkCancellation()
            // AnalyzerInput expects mono 16-bit PCM, even when the microphone supplies floats.
            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]),
                  format.commonFormat == .pcmFormatInt16, format.channelCount == 1 else {
                status("No compatible speech audio format available")
                return
            }
            let converter = SpeechAudioConverter(outputFormat: format)
            let (inputs, continuation) = AsyncStream<AnalyzerInput>.makeStream(bufferingPolicy: .bufferingNewest(64))
            try await analyzer.start(inputSequence: inputs)
            status(nil)

            let producer = Task {
                defer { continuation.finish() }
                for await packet in audio {
                    do {
                        if let input = try converter.convert(packet) {
                            continuation.yield(input)
                        }
                    } catch {
                        status("Couldn’t convert microphone audio")
                        return
                    }
                }
            }
            defer { producer.cancel() }
            for try await result in transcriber.results {
                try Task.checkCancellation()
                let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { continue }
                caption(text, result.range.start.seconds, result.range.end.seconds)
            }
        } catch {
            if !Task.isCancelled {
                status("English captions unavailable. Check the speech model download and reopen Spatial Mode.")
            }
        }
        await analyzer.cancelAndFinishNow()
    }
}
#endif
