import Vision
import CoreML
import CoreVideo
import CoreMedia
import UIKit

/// Runs the Core ML YOLO model through Vision.
/// - Accepts optional ROI in **normalized bottom-left** coordinates (x,y,w,h).
/// - Internally converts ROI to Vision's **top-left** regionOfInterest and clamps it.
final class YOLODetector {
    private let visionModel: VNCoreMLModel
    private let mlModel: MLModel

    // Optional label list parsed from metadata (if Ultralytics embedded it)
    private(set) var classLabels: [String] = []

    // Input tensor size (if known)
    private let inputSize: (w: Int, h: Int)?

    /// Minimum model confidence to accept during early bring-up.
    var minConfidence: Float = 0.10

    /// Keep only classes we care about. Leave empty to accept all (useful for debugging).
    /// COCO "sports ball" is 32, but when Vision returns labels we receive **names** not indices.
    // Only keep person + ball
    var targetLabels: Set<String> = ["person", "sports ball"]
    
    init() {
        // Replace `yolo11n()` with your generated CoreML class name if different.
        let coreml = try! yolo11n(configuration: MLModelConfiguration())
        mlModel = coreml.model

        // Build VNCoreMLModel
        let vn = try! VNCoreMLModel(for: mlModel)

        // Feed default thresholds through Vision → Core ML
        if let prov = try? MLDictionaryFeatureProvider(dictionary: [
            "confidenceThreshold": MLFeatureValue(double: 0.10),
            "iouThreshold":       MLFeatureValue(double: 0.35)
        ]) {
            vn.featureProvider = prov
        }
        visionModel = vn

        // Inspect model IO for debugging
        let md = mlModel.modelDescription
        if let imgDesc = md.inputDescriptionsByName["image"], let constraint = imgDesc.imageConstraint {
            inputSize = (w: Int(constraint.pixelsWide), h: Int(constraint.pixelsHigh))
        } else {
            inputSize = nil
        }

        // Parse embedded class list if present
        if let ud = md.metadata[.creatorDefinedKey] as? [String: String],
           let classes = ud["classes"] {
            classLabels = classes
                .split(whereSeparator: { $0 == "," || $0 == "\n" || $0 == "\r" })
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
    }

    /// Main detect call.
    /// - Parameters:
    ///   - pixelBuffer: camera frame
    ///   - orientation: CGImagePropertyOrientation for the buffer as fed to Vision
    ///   - roi: optional normalized **bottom-left** ROI. We convert to **top-left** for Vision.
    func detect(
        in pixelBuffer: CVPixelBuffer,
        orientation: CGImagePropertyOrientation = .up,
        roi: CGRect? = nil
    ) -> VNRecognizedObjectObservation? {

        let request = VNCoreMLRequest(model: visionModel)
        request.imageCropAndScaleOption = .scaleFit
        if let roiBL = roi { request.regionOfInterest = blToTLClamped(roiBL) }

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: orientation)
        do {
            try handler.perform([request])
        } catch {
            return nil
        }

        guard let objects = request.results as? [VNRecognizedObjectObservation], !objects.isEmpty else {
            // also clear the overlay when nothing found
            NotificationCenter.default.post(name: .ballBoxesUpdated, object: [VNRecognizedObjectObservation]())
            return nil
        }

        // keep only person + sports ball (or whatever you set in targetLabels)
        let filtered = objects.filter { obs in
            guard let top = obs.labels.first else { return false }
            return targetLabels.isEmpty ? true : targetLabels.contains(top.identifier)
        }

        let used = filtered.isEmpty ? objects : filtered

        // 🔔 tell the overlay about ALL current detections
        NotificationCenter.default.post(name: .ballBoxesUpdated, object: used)

        // and still return the single best for seeding/tracking
        return used.max(by: { $0.confidence < $1.confidence })
    }

    // MARK: - Helpers

    /// Convert BL-normalized rect → TL-normalized rect and clamp to [0,1] to avoid crop errors.
    private func blToTLClamped(_ rBL: CGRect) -> CGRect {
        var r = CGRect(x: rBL.origin.x,
                       y: 1 - rBL.origin.y - rBL.size.height,
                       width: rBL.size.width,
                       height: rBL.size.height)
        // Clamp
        r.origin.x = max(0, min(1, r.origin.x))
        r.origin.y = max(0, min(1, r.origin.y))
        r.size.width  = max(0, min(1 - r.origin.x, r.size.width))
        r.size.height = max(0, min(1 - r.origin.y, r.size.height))
        return r
    }
}

extension YOLODetector {
    /// Return ALL filtered detections (Vision objects) from a frame/ROI.
    func detectAll(in pixelBuffer: CVPixelBuffer,
                   orientation: CGImagePropertyOrientation = .up,
                   roi: CGRect? = nil) -> [VNRecognizedObjectObservation] {
        let request = VNCoreMLRequest(model: visionModel)
        request.imageCropAndScaleOption = .scaleFit
        if let roiBL = roi { request.regionOfInterest = blToTLClamped(roiBL) }

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: orientation)
        do { try handler.perform([request]) } catch { return [] }

        guard let objects = request.results as? [VNRecognizedObjectObservation], !objects.isEmpty else { return [] }
        let filtered = objects.filter { obs in
            guard let top = obs.labels.first else { return false }
            return targetLabels.isEmpty ? true : targetLabels.contains(top.identifier)
        }
        return filtered.isEmpty ? [] : filtered
    }
}
