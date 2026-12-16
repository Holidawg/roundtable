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

    override func layoutSubviews() {
        super.layoutSubviews()
        overlay.frame = bounds
    }

    func show(_ lens: CameraLens?, completion: @escaping @MainActor (AVCaptureDevice?) -> Void) {
        guard self.lens != lens else { return }
        self.lens = lens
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
        camera.detect(angle: angle, mirrored: mirrored) { [weak self, overlayRevision] faces, size in
            guard let self, self.overlayRevision == overlayRevision else { return }
            self.overlay.display(faces, imageSize: size)
        }
    }
}

// The preview layer attaches on the main thread before any session work begins.
// Serialize configuration and blocking start/stop calls off the main thread.
private nonisolated final class SpatialCameraSession: @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "Roundtable.SpatialCamera")
    private let output = AVCaptureVideoDataOutput()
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
            output.setSampleBufferDelegate(nil, queue: nil)
            detector = nil
            if session.isRunning {
                session.stopRunning()
            }
        }
    }
}
#endif
