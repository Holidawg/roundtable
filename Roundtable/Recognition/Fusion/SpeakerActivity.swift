import Foundation

nonisolated struct VoiceEvidence: Sendable {
    let endTime: Double
    let confidence: Double
}

nonisolated struct SpeakerActivity: Sendable {
    enum Role { case primary, additional, inactive }

    let visual: Double
    let audio: Double?
    let combined: Double
    var role: Role = .inactive
}
