import AVFoundation

/// Shared context so overlay views can convert YOLO/Vision boxes into screen coordinates.
final class CameraOverlayContext {
    static let shared = CameraOverlayContext()
    weak var previewLayer: AVCaptureVideoPreviewLayer?
    private init() {}
}
