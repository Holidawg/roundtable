// System logic | Checks and requests microphone access for both modes
// and camera access for Spatial Mode. The system displays the permission prompts.

import AVFAudio
import AVFoundation

enum PermissionManager {
    enum Status {
        case notDetermined
        case granted
        case denied
        case restricted
    }

    static var cameraStatus: Status {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined: .notDetermined
        case .authorized: .granted
        case .denied: .denied
        case .restricted: .restricted
        @unknown default: .restricted
        }
    }

    static var microphoneStatus: Status {
        switch AVAudioApplication.shared.recordPermission {
        case .undetermined: .notDetermined
        case .granted: .granted
        case .denied: .denied
        @unknown default: .restricted
        }
    }

    static func missingAccess(for mode: ConversationMode) -> [Status] {
        let required = mode == .spatial ? [cameraStatus, microphoneStatus] : [microphoneStatus]
        return required.filter { $0 != .granted }
    }

    static func requestAccess(for mode: ConversationMode) async {
        // Ask for camera access first in Spatial Mode. Stop if access is declined.
        if mode == .spatial {
            if cameraStatus == .notDetermined {
                guard await AVCaptureDevice.requestAccess(for: .video) else { return }
            }
            guard cameraStatus == .granted else { return }
        }

        if microphoneStatus == .notDetermined {
            _ = await AVAudioApplication.requestRecordPermission()
        }
    }
}
