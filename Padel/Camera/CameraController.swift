import AVFoundation
import UIKit

final class CameraController: NSObject {
    private let session = AVCaptureSession()
    private let videoOutput = AVCaptureVideoDataOutput()

    // Run all capture work off the main thread
    private let sessionQueue = DispatchQueue(label: "camera.session.queue")
    private let videoQueue   = DispatchQueue(label: "camera.video.queue")

    private let pipeline = BallHybridPipeline()
    private weak var previewLayerRef: AVCaptureVideoPreviewLayer?

    // Keep observer tokens so we can remove them
    private var obsBox: NSObjectProtocol?
    private var obsToggle: NSObjectProtocol?

    override init() {
        super.init()

        // 1) Convert normalized BL boxes -> pixel rects for the overlay
        obsBox = NotificationCenter.default.addObserver(
            forName: .ballBoxUpdated, object: nil, queue: .main
        ) { [weak self] note in
            guard
                let self,
                let layer = self.previewLayerRef,
                let rBL = note.object as? CGRect
            else { return }

            // Convert BL-normalized -> TL-normalized (AV metadata space)
            let rTL = CGRect(x: rBL.origin.x,
                             y: 1 - rBL.origin.y - rBL.size.height,
                             width: rBL.size.width,
                             height: rBL.size.height)

            // Then TL-normalized -> layer pixel space
            let pixelRect = layer.layerRectConverted(fromMetadataOutputRect: rTL)

            NotificationCenter.default.post(name: .ballBoxPixelsUpdated, object: pixelRect)
        }

        // 2) Start/stop session when UI posts .cameraToggle
        obsToggle = NotificationCenter.default.addObserver(
            forName: .cameraToggle, object: nil, queue: .main
        ) { [weak self] note in
            guard let self, let run = note.object as? Bool else { return }
            guard let layer = self.previewLayerRef else { return }
            if run {
                self.sessionQueue.async { try? self.start(previewLayer: layer) }
            } else {
                self.sessionQueue.async { self.stop() }
            }
        }
    }

    deinit {
        if let obsBox { NotificationCenter.default.removeObserver(obsBox) }
        if let obsToggle { NotificationCenter.default.removeObserver(obsToggle) }
    }

    func startIfAuthorized(previewLayer: AVCaptureVideoPreviewLayer) {
        previewLayerRef = previewLayer
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            sessionQueue.async { try? self.start(previewLayer: previewLayer) }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted {
                    self.sessionQueue.async { try? self.start(previewLayer: previewLayer) }
                }
            }
        default:
            break
        }
    }

    private func start(previewLayer: AVCaptureVideoPreviewLayer) throws {
        guard !session.isRunning else { return }

        session.beginConfiguration()
        session.sessionPreset = .high

        // Inputs
        session.inputs.forEach { session.removeInput($0) }
        guard
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
            let input  = try? AVCaptureDeviceInput(device: device),
            session.canAddInput(input)
        else {
            session.commitConfiguration()
            throw NSError(domain: "camera", code: -1)
        }
        session.addInput(input)

        // Prefer 60 fps if available
        do {
            try device.lockForConfiguration()
            if let r = device.activeFormat.videoSupportedFrameRateRanges.first, r.maxFrameRate >= 60 {
                device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 60)
                device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 60)
            }
            device.unlockForConfiguration()
        } catch {
            // Non-fatal: run at default fps
        }

        // Outputs
        session.outputs.forEach { session.removeOutput($0) }
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)

        guard session.canAddOutput(videoOutput) else {
            session.commitConfiguration()
            throw NSError(domain: "camera", code: -2)
        }
        session.addOutput(videoOutput)

        if let c = videoOutput.connection(with: .video) {
            // Portrait: use rotation angle if supported (avoids mismatch with preview)
            if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        }

        session.commitConfiguration()

        // Attach preview layer on main thread
        DispatchQueue.main.async {
            previewLayer.session = self.session
            previewLayer.videoGravity = .resizeAspectFill
            CameraOverlayContext.shared.previewLayer = previewLayer   // <-- add this line
        }
        session.startRunning()
    }

    private func stop() {
        if session.isRunning { session.stopRunning() }
    }
}

extension CameraController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        // Match the rotation we applied in start()
        let orientation: CGImagePropertyOrientation =
            (connection.isVideoRotationAngleSupported(90) && connection.videoRotationAngle == 90)
            ? .right : .up

        pipeline.process(pixelBuffer: pb, orientation: orientation)
    }
}
