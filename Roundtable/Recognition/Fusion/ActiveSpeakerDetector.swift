import Foundation

// All tracks share one microphone. Only visual evidence distinguishes faces.
nonisolated struct ActiveSpeakerDetector {
    private typealias Settings = DetectionSettings
    private struct Timing {
        var candidateSince: Double?
        var lastEvidence: Double?
    }

    private var timing: [UUID: Timing] = [:]
    private var primary: UUID?
    private var voices: [VoiceEvidence] = []

    mutating func observe(_ voice: VoiceEvidence) {
        voices.append(voice)
        voices.removeAll { voice.endTime - $0.endTime > 1 }
    }

    mutating func evaluate(_ visual: [UUID: Double], at time: Double) -> [UUID: SpeakerActivity] {
        // Compare the rolling visual window with the nearest recent audio window.
        let audio = voices.filter {
            $0.endTime <= time + 0.1 && time - $0.endTime <= Settings.maximumAudioAge
        }.max { $0.endTime < $1.endTime }?.confidence

        timing = timing.filter { visual[$0.key] != nil }
        var results: [UUID: SpeakerActivity] = [:]
        var eligible: [UUID] = []
        for (id, score) in visual {
            var clock = timing[id] ?? Timing()
            let voice = audio ?? 0
            let supported = voice >= Settings.minimumVoice
            let combined = supported ? score * (1 - Settings.audioWeight) + voice * Settings.audioWeight : 0
            results[id] = SpeakerActivity(visual: score, audio: audio, combined: combined)

            if let last = clock.lastEvidence {
                if supported && score >= 0.25 && combined >= Settings.continuation {
                    clock.lastEvidence = time
                } else if time - last > Settings.silenceTolerance {
                    clock = Timing()
                }
            } else if score >= Settings.minimumVisual {
                // Overlap the visual activation interval with audio classification latency.
                let start = clock.candidateSince ?? time
                clock.candidateSince = start
                if supported && combined >= Settings.onset && time - start >= Settings.activation {
                    clock.lastEvidence = time
                }
            } else {
                clock.candidateSince = nil
            }
            timing[id] = clock
            if clock.lastEvidence != nil { eligible.append(id) }
        }

        // A small preference for the current speaker prevents swaps on near ties.
        func rank(_ id: UUID) -> Double {
            (results[id]?.combined ?? 0) + (id == primary ? 0.05 : 0)
        }
        let winner = eligible.max { rank($0) < rank($1) }
        primary = winner
        if let winner {
            results[winner]?.role = .primary
            if let first = results[winner], isStrong(first) {
                for id in eligible where id != winner {
                    if let other = results[id], isStrong(other) {
                        results[id]?.role = .additional
                    }
                }
            }
        }
        return results
    }

    private func isStrong(_ activity: SpeakerActivity) -> Bool {
        activity.visual >= Settings.strongVisual && activity.combined >= Settings.strongCombined
    }
}
