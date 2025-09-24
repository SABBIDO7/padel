import Vision
import CoreVideo
import CoreMedia
import Foundation
import UIKit

/// Hybrid pipeline:
/// YOLO (sporadic) to (re)acquire  →  Vision tracker (per-frame) to follow.
/// Posts:
///   - .ballBoxUpdated (CGRect, normalized, origin BL)
///   - .ballTouch      (no payload)
final class BallHybridPipeline {

    // MARK: Tunables
    private let detectEvery = 3          // run YOLO every N frames (lower = more frequent)
    private let minTrackConfidence: Float = 0.20
    private let maxLostFrames = 12       // after this many misses, force YOLO
    private let smoothAlpha: CGFloat = 0.25  // 0=no smoothing, 0.25=light smoothing

    // MARK: Internals
    private lazy var detector = YOLODetector()   // built on first use (runs on video queue)
    private let tracker = VNSequenceRequestHandler()

    private var currentObs: VNDetectedObjectObservation?
    private var frameIndex = 0
    private var lostCounter = 0

    // for the demo "touch" heuristic
    private var lastCenter: CGPoint?
    private var lastVy: CGFloat = 0

    // throttled logging
    private let logEvery = 15

    // MARK: Entry
    func process(pixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation) {
        frameIndex &+= 1

        // If we don't have a lock, or it's time to refresh, try YOLO to (re)acquire.
        if currentObs == nil || frameIndex % detectEvery == 0 || lostCounter >= maxLostFrames {
            if seedFromDetector(pixelBuffer, orientation: orientation) {
                lostCounter = 0
                // Seeding succeeded; start tracking from this frame.
            }
        }

        // If we have a current observation, track it.
        guard let obs = currentObs else { return }

        let req = VNTrackObjectRequest(detectedObjectObservation: obs)
        req.trackingLevel = .fast

        do {
            try tracker.perform([req], on: pixelBuffer)
            if let res = req.results?.first as? VNDetectedObjectObservation,
               res.confidence > minTrackConfidence {

                // Optional smoothing to reduce jitter
                let smoothed = smooth(from: obs.boundingBox, to: res.boundingBox, alpha: smoothAlpha)

                // Update & publish
                currentObs = VNDetectedObjectObservation(boundingBox: smoothed)
                postBox(smoothed)

                // Simple touch heuristic (replace with your real logic later)
                simpleTouchHeuristic(on: smoothed)

                lostCounter = 0
            } else {
                // lost this frame → try to reacquire soon
                currentObs = nil
                lostCounter &+= 1
            }
        } catch {
            currentObs = nil
            lostCounter &+= 1
        }
    }

    // MARK: Detector seeding with ROI fallbacks
    /// Try full frame → center ROI → tiled ROIs. Returns true if seeded.
    @discardableResult
    private func seedFromDetector(_ pixelBuffer: CVPixelBuffer,
                                  orientation: CGImagePropertyOrientation) -> Bool {
        // 1) Full frame
        if let det = detector.detect(in: pixelBuffer, orientation: orientation) {
            currentObs = VNDetectedObjectObservation(boundingBox: det.boundingBox)
            postBox(det.boundingBox)
            // NEW: broadcast all detections with labels for overlay
            postAllDetections(from: pixelBuffer, orientation: orientation, roi: nil)
            resetKinematics()
            debugLog("Seeded from FULL frame.")
            return true
        }

        // 2) Center ROI (zoom-in) – makes small ball effectively larger
        // Normalized BL coordinates (x, y, w, h)
        let centerROI = CGRect(x: 0.2, y: 0.15, width: 0.6, height: 0.7)
        if let det = detector.detect(in: pixelBuffer, orientation: orientation, roi: centerROI) {
            currentObs = VNDetectedObjectObservation(boundingBox: det.boundingBox)
            postBox(det.boundingBox)
            resetKinematics()
            debugLog("Seeded from CENTER ROI.")
            return true
        }

        // 3) Quick 2×2 tile ROIs (cover edges quickly)
        let tiles: [CGRect] = [
            CGRect(x: 0.0, y: 0.5, width: 0.5, height: 0.5),
            CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5),
            CGRect(x: 0.0, y: 0.0, width: 0.5, height: 0.5),
            CGRect(x: 0.5, y: 0.0, width: 0.5, height: 0.5)
        ]
        for r in tiles {
            if let det = detector.detect(in: pixelBuffer, orientation: orientation, roi: r) {
                currentObs = VNDetectedObjectObservation(boundingBox: det.boundingBox)
                postBox(det.boundingBox)
                resetKinematics()
                debugLog("Seeded from TILE ROI \(r).")
                return true
            }
        }

        return false
    }

    // MARK: Helpers

    private func postBox(_ normBoxBL: CGRect) {
        // Vision boxes are normalized, origin bottom-left (matches AVCapture metadata space).
        NotificationCenter.default.post(name: .ballBoxUpdated, object: normBoxBL)
    }

    private func resetKinematics() {
        lastCenter = nil
        lastVy = 0
    }

    /// Light exponential smoothing on the bbox to reduce jitter.
    private func smooth(from old: CGRect, to new: CGRect, alpha: CGFloat) -> CGRect {
        guard alpha > 0, alpha < 1 else { return new }
        func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
        let x = lerp(old.origin.x, new.origin.x, alpha)
        let y = lerp(old.origin.y, new.origin.y, alpha)
        let w = lerp(old.size.width, new.size.width, alpha)
        let h = lerp(old.size.height, new.size.height, alpha)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    // MARK: Demo “touch” heuristic (placeholder)
    private func simpleTouchHeuristic(on bbox: CGRect) {
        let c = CGPoint(x: bbox.midX, y: bbox.midY)
        defer { lastCenter = c }

        guard let last = lastCenter else { return }
        let vy = c.y - last.y // vertical delta (normalized units/frame)

        // naive: trigger a "touch" when there's a vertical jerk sign change
        if (lastVy > 0 && vy < 0 || lastVy < 0 && vy > 0), abs(lastVy - vy) > 0.02 {
            NotificationCenter.default.post(name: .ballTouch, object: nil)
        }
        lastVy = vy
    }

    private func debugLog(_ msg: String) {
        if frameIndex % logEvery == 0 {
            print("[Hybrid] \(msg)")
        }
    }

    private func postAllDetections(from pb: CVPixelBuffer,
                                   orientation: CGImagePropertyOrientation,
                                   roi: CGRect?) {
        let obs = detector.detectAll(in: pb, orientation: orientation, roi: roi)
        guard let layer = CameraOverlayContext.shared.previewLayer else { return }

        // Build pixel-space payload
        let payload: [DetectionPixel] = obs.compactMap { o in
            guard let top = o.labels.first else { return nil }
            // Vision bboxes are BL-normalized; convert to TL for metadata space
            let rBL = o.boundingBox
            let rTL = CGRect(x: rBL.origin.x,
                             y: 1 - rBL.origin.y - rBL.size.height,
                             width: rBL.size.width,
                             height: rBL.size.height)
            let pixelRect = layer.layerRectConverted(fromMetadataOutputRect: rTL)
            return DetectionPixel(rect: pixelRect, label: top.identifier, conf: o.confidence)
        }

        NotificationCenter.default.post(name: .detectionsPixelsUpdated, object: payload)
    }
}
