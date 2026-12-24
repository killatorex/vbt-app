import ARKit
import SwiftUI

/// Immagine della fotocamera, tocco sul disco e cerchio di controllo della scala.
struct CameraView: UIViewRepresentable {
    let controller: CaptureController
    let ringRadius: Double?

    func makeUIView(context: Context) -> CameraUIView { CameraUIView(controller: controller) }

    func updateUIView(_ view: CameraUIView, context: Context) {
        view.showRing(radius: ringRadius)
    }
}

final class CameraUIView: UIView {
    private let camera = ARSCNView()
    private let ring = CAShapeLayer()
    private let controller: CaptureController
    private var centre: CGPoint?

    init(controller: CaptureController) {
        self.controller = controller
        super.init(frame: .zero)
        camera.session = controller.session
        camera.preferredFramesPerSecond = 30
        camera.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(camera)
        ring.fillColor = nil
        ring.strokeColor = UIColor.systemYellow.cgColor
        ring.lineWidth = 2
        layer.addSublayer(ring)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        guard !controller.isRecording else { return }
        let point = gesture.location(in: self)
        centre = point
        showRing(radius: nil)
        controller.selectDisc(at: point, in: bounds.size)
    }

    /// Senza misura valida mostra solo un punto.
    func showRing(radius: Double?) {
        guard let centre else { return }
        let path = UIBezierPath(arcCenter: centre, radius: 4, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
        if let radius {
            path.move(to: CGPoint(x: centre.x + radius, y: centre.y))
            path.addArc(withCenter: centre, radius: radius, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ring.path = path.cgPath
        CATransaction.commit()
    }
}
