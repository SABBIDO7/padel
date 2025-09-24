import Foundation
/// Posts live updates you can listen to from the UI.
extension Notification.Name {
    static let cameraToggle = Notification.Name("cameraToggle")
}

extension Notification.Name {
    static let ballTouch = Notification.Name("ballTouch")
}

extension Notification.Name {
    static let ballBoxUpdated = Notification.Name("ballBoxUpdated") // object: CGRect in metadata coords
}

extension Notification.Name {
    static let ballBoxPixelsUpdated = Notification.Name("ballBoxPixelsUpdated") // object: CGRect in layer pixels
}

extension Notification.Name {
    /// object: [DetectionPixel]  (array), where each item is:
    ///   rect: CGRect in pixel coords, label: String, conf: Float
    static let detectionsPixelsUpdated = Notification.Name("detectionsPixelsUpdated")
}

/// Small wrapper you can post through NotificationCenter
struct DetectionPixel {
    let rect: CGRect
    let label: String
    let conf: Float
}

extension Notification.Name {
    /// object: [VNRecognizedObjectObservation]
    static let ballBoxesUpdated = Notification.Name("ballBoxesUpdated")
}
