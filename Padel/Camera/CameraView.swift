import SwiftUI
import AVFoundation
import UIKit
import Vision
import CoreGraphics

struct CameraView: UIViewRepresentable {

    // MARK: - Coordinator holds long-lived objects (controller + preview layer + overlay)
    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        let controller = CameraController()
        let previewLayer = AVCaptureVideoPreviewLayer()
        let overlay = BoxOverlayView()
    }

    // MARK: - UIViewRepresentable
    func makeUIView(context: Context) -> PreviewHostView {
        #if targetEnvironment(simulator)
        let v = PreviewHostView()
        v.backgroundColor = .black
        return v
        #else
        let v = PreviewHostView()

        // 1) Preview layer setup
        let previewLayer = context.coordinator.previewLayer
        previewLayer.videoGravity = .resizeAspectFill

        // Make the preview layer available for rect conversion
        CameraOverlayContext.shared.previewLayer = previewLayer

        v.layer.addSublayer(previewLayer)

        // 2) Overlay view setup (draws detection boxes)
        let overlay = context.coordinator.overlay
        overlay.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(overlay)
        NSLayoutConstraint.activate([
            overlay.leadingAnchor.constraint(equalTo: v.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            overlay.topAnchor.constraint(equalTo: v.topAnchor),
            overlay.bottomAnchor.constraint(equalTo: v.bottomAnchor)
        ])

        // 3) Start camera (controller kept alive by coordinator)
        DispatchQueue.main.async {
            context.coordinator.controller.startIfAuthorized(previewLayer: previewLayer)
        }
        return v
        #endif
    }

    func updateUIView(_ uiView: PreviewHostView, context: Context) {
        // Keep preview layer filling the view
        context.coordinator.previewLayer.frame = uiView.bounds
        // Overlay is Auto-Layout pinned; its layer/frame updates automatically
    }

    // Host view that keeps sublayers sized with the view
    final class PreviewHostView: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            layer.sublayers?.forEach { $0.frame = bounds }
        }
    }
}

// MARK: - Overlay that draws rectangles + labels on .ballBoxesUpdated
final class BoxOverlayView: UIView {
    private var boxLayers: [CAShapeLayer] = []
    private var obs: NSObjectProtocol?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false

        obs = NotificationCenter.default.addObserver(
            forName: .ballBoxesUpdated, object: nil, queue: .main
        ) { [weak self] note in
            guard let self,
                  let detections = note.object as? [VNRecognizedObjectObservation],
                  let layer = CameraOverlayContext.shared.previewLayer else { return }

            // Clear old layers
            self.boxLayers.forEach { $0.removeFromSuperlayer() }
            self.boxLayers.removeAll()

            // Draw each detection
            for det in detections {
                // BL-normalized → TL-normalized
                let rTL = det.boundingBox.toTL()

                // TL-normalized → pixel rect in preview layer's coordinates
                let pixelRect = layer.layerRectConverted(fromMetadataOutputRect: rTL)

                // Box
                let box = CAShapeLayer()
                box.lineWidth = 3
                box.fillColor = UIColor.clear.cgColor
                box.strokeColor = UIColor.systemGreen.cgColor
                box.path = UIBezierPath(rect: pixelRect).cgPath

                // Label
                if let topLabel = det.labels.first {
                    let text = CATextLayer()
                    text.string = "\(topLabel.identifier) \(Int(topLabel.confidence * 100))%"
                    text.foregroundColor = UIColor.systemGreen.cgColor
                    text.backgroundColor = UIColor.clear.cgColor
                    text.alignmentMode = .left
                    text.fontSize = 12
                    text.contentsScale = UIScreen.main.scale
                    let labelHeight: CGFloat = 16
                    text.frame = CGRect(
                        x: pixelRect.minX,
                        y: max(pixelRect.minY - labelHeight - 2, 0),
                        width: max(pixelRect.width, 80),
                        height: labelHeight
                    )
                    box.addSublayer(text)
                }

                self.layer.addSublayer(box)
                self.boxLayers.append(box)
            }
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit {
        if let obs { NotificationCenter.default.removeObserver(obs) }
    }
}

// MARK: - Geometry helper (FILE SCOPE, not nested!)
extension CGRect {
    /// Convert a BL-normalized rect (Vision) to a TL-normalized rect (AV metadata space).
    func toTL() -> CGRect {
        CGRect(x: origin.x,
               y: 1 - origin.y - size.height,
               width: size.width,
               height: size.height)
    }
}
