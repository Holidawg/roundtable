// handle everything you see on the camera screens for spatial mode

#if os(iOS)
import AVFoundation
import SwiftUI
import UIKit

nonisolated enum CameraLens {
    case front, rear, ultraWide

    static let supportsUltraWide = CameraLens.ultraWide.device != nil

    var device: AVCaptureDevice? {
        AVCaptureDevice.default(
            self == .ultraWide ? .builtInUltraWideCamera : .builtInWideAngleCamera,
            for: .video,
            position: self == .front ? .front : .back
        )
    }

    init(device: AVCaptureDevice) {
        if device.position == .front {
            self = .front
        } else {
            self = device.deviceType == .builtInUltraWideCamera ? .ultraWide : .rear
        }
    }
}

struct SpatialCameraPreview: UIViewRepresentable {
    let active: Bool
    @Binding var lens: CameraLens
    @Binding var unavailable: Bool

    func makeUIView(context: Context) -> CameraView {
        CameraView()
    }

    func updateUIView(_ view: CameraView, context: Context) {
        view.show(active ? lens : nil) { device in
            unavailable = device == nil
            if let device {
                lens = CameraLens(device: device)
            }
        }
    }

    static func dismantleUIView(_ view: CameraView, coordinator: ()) {
        view.show(nil) { _ in }
    }
}

final class CameraView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    private let camera = SpatialCameraSession()
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var observation: NSKeyValueObservation?
    private var lens: CameraLens?
    private var revision = 0
    private var overlayRevision = 0
    private let overlay = FaceOverlay()
    private var fusion = ActiveSpeakerDetector()
    private var attribution = CaptionAttribution()
    private var transcription: Task<Void, Never>?
    private let meter = MicrophoneWaveform()

    private func startMeter() {
        if meter.superview == nil {
            meter.translatesAutoresizingMaskIntoConstraints = false
            addSubview(meter)
            let preferred = meter.widthAnchor.constraint(equalToConstant: 460)
            preferred.priority = .defaultHigh
            NSLayoutConstraint.activate([
                meter.centerXAnchor.constraint(equalTo: safeAreaLayoutGuide.centerXAnchor),
                meter.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -16),
                meter.widthAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.widthAnchor, constant: -24),
                preferred,
                meter.heightAnchor.constraint(equalToConstant: 68)
            ])
        }
        meter.isHidden = false
        let (audio, input) = AsyncStream<SpeechAudio>.makeStream(bufferingPolicy: .bufferingNewest(32))
        let captions = LiveTranscription(audio: audio) { [weak self, revision] message in
            guard let self, self.revision == revision else { return }
            self.overlay.caption.show(message)
        } caption: { [weak self, revision] text, start, end in
            guard let self, self.revision == revision else { return }
            let source = self.attribution.source(from: start, to: end)
            self.overlay.caption.show(text, source: source, temporary: true)
        }
        transcription = Task { await captions.run() }
        camera.monitor(speech: input) { [weak self, revision] peak in
            guard let self, self.revision == revision else { return }
            self.meter.append(peak)
        } voice: { [weak self, revision] voice in
            guard let self, self.revision == revision else { return }
            self.fusion.observe(voice)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        overlay.frame = bounds
    }

    func show(_ lens: CameraLens?, completion: @escaping @MainActor (AVCaptureDevice?) -> Void) {
        guard self.lens != lens else { return }
        self.lens = lens
        transcription?.cancel()
        transcription = nil
        overlay.caption.show(nil)
        attribution = CaptionAttribution()
        fusion = ActiveSpeakerDetector()
        meter.reset()
        meter.isHidden = true
        revision += 1
        overlayRevision += 1
        overlay.clear()
        if overlay.superview == nil {
            overlay.frame = bounds
            addSubview(overlay)
        }
        observation = nil
        rotation = nil
        guard let lens, let preview = layer as? AVCaptureVideoPreviewLayer else {
            camera.stop()
            return
        }

        preview.videoGravity = .resizeAspectFill
        if preview.session == nil {
            preview.session = camera.session
        }
        camera.start(lens: lens) { [weak self, revision] device in
            // Ignore stale callbacks after rapid flips or backgrounding.
            guard let self, self.revision == revision else { return }
            self.lens = device.map(CameraLens.init(device:)) ?? lens
            completion(device)
            if device != nil { self.startMeter() }
            guard let device else { return }

            let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: preview)
            self.rotation = coordinator
            self.observation = coordinator.observe(
                \.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]
            ) { [weak self] coordinator, _ in
                // AVFoundation delivers preview rotation changes on the main queue.
                let angle = coordinator.videoRotationAngleForHorizonLevelPreview
                MainActor.assumeIsolated {
                    guard let preview = self?.layer as? AVCaptureVideoPreviewLayer,
                          let connection = preview.connection,
                          connection.isVideoRotationAngleSupported(angle) else { return }
                    connection.videoRotationAngle = angle
                    self?.trackFaces(angle: angle, mirrored: connection.isVideoMirrored)
                }
            }
        }
    }
    private func trackFaces(angle: CGFloat, mirrored: Bool) {
        overlayRevision += 1
        overlay.clear()
        camera.detect(angle: angle, mirrored: mirrored) { [weak self, overlayRevision] faces, size, time in
            guard let self, self.overlayRevision == overlayRevision else { return }
            let scores = Dictionary(uniqueKeysWithValues: faces.map { ($0.id, $0.visual) })
            let activities = self.fusion.evaluate(scores, at: time)
            self.attribution.record(activities, at: time)
            var annotated = faces
            for index in annotated.indices {
                annotated[index].activity = activities[faces[index].id]
            }
            self.overlay.display(annotated, imageSize: size)
        }
    }
}

// The preview layer attaches on the main thread before any session work begins.
// Serialize configuration and blocking start/stop calls off the main thread.
private nonisolated final class SpatialCameraSession: @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "Roundtable.SpatialCamera")
    private let output = AVCaptureVideoDataOutput()
    private let audioOutput = AVCaptureAudioDataOutput()

    private func configureMicrophone() {
        guard !session.outputs.contains(audioOutput),
              AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
              let microphone = AVCaptureDevice.default(for: .audio),
              let source = try? AVCaptureDeviceInput(device: microphone),
              session.canAddInput(source) else { return }
        session.addInput(source)
        guard session.canAddOutput(audioOutput) else {
            session.removeInput(source)
            return
        }
        session.addOutput(audioOutput)
    }
    // waveform for testing
    private let audioQueue = DispatchQueue(label: "Roundtable.Waveform")
    private var monitorDelegate: MicrophoneMonitor?

    func monitor(speech: AsyncStream<SpeechAudio>.Continuation,
                 _ receive: @escaping MicrophoneMonitor.Handler, voice: @escaping VoiceActivityDetector.Handler) {
        queue.async { [self] in
            let monitor = MicrophoneMonitor(receive: receive, voice: voice, speech: speech)
            monitorDelegate = monitor
            audioOutput.setSampleBufferDelegate(monitor, queue: audioQueue)
        }
    }

    private let detectionQueue = DispatchQueue(label: "Roundtable.FaceDetection")
    private var detector: FaceDetector?
    private var input: AVCaptureDeviceInput?

    private func selectCamera(_ lens: CameraLens) {
        guard let camera = lens.device, input?.device.uniqueID != camera.uniqueID,
              AVCaptureDevice.authorizationStatus(for: .video) == .authorized,
              let replacement = try? AVCaptureDeviceInput(device: camera) else { return }

        session.beginConfiguration()
        defer { session.commitConfiguration() }

        if !session.outputs.contains(output), session.canAddOutput(output) {
            output.alwaysDiscardsLateVideoFrames = true
            session.addOutput(output)
        }

        configureMicrophone()

        // Only one video input can be attached. Restore it if switching fails.
        let previous = input
        if let previous {
            session.removeInput(previous)
        }
        if session.canAddInput(replacement) {
            session.addInput(replacement)
            input = replacement
        } else if let previous, session.canAddInput(previous) {
            session.addInput(previous)
        } else {
            input = nil
        }
    }

    func start(lens: CameraLens, completion: @escaping @MainActor @Sendable (AVCaptureDevice?) -> Void) {
        queue.async { [self] in
            output.setSampleBufferDelegate(nil, queue: nil)
            detector = nil
            selectCamera(lens)
            if input != nil && !session.isRunning {
                session.startRunning()
            }
            let result = session.isRunning ? input?.device : nil
            DispatchQueue.main.async { completion(result) }
        }
    }

    // Give Vision the same upright, mirrored pixels as the preview.
    func detect(angle: CGFloat, mirrored: Bool, report: @escaping FaceDetector.Handler) {
        queue.async { [self] in
            guard let connection = output.connection(with: .video),
                  connection.isVideoRotationAngleSupported(angle) else { return }
            output.setSampleBufferDelegate(nil, queue: nil)
            connection.videoRotationAngle = angle
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = mirrored
            }
            detector = FaceDetector(report: report)
            output.setSampleBufferDelegate(detector, queue: detectionQueue)
        }
    }

    func stop() {
        queue.async { [self] in
            audioOutput.setSampleBufferDelegate(nil, queue: nil)
            monitorDelegate = nil
            output.setSampleBufferDelegate(nil, queue: nil)
            detector = nil
            if session.isRunning {
                session.stopRunning()
            }
        }
    }
}
#endif
