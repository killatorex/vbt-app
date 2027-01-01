import ARKit
import SwiftUI

/// Immagine della fotocamera, tocco sul disco e cerchio di controllo della scala.
struct CameraView: UIViewRepresentable {
    let controller: CaptureController
    let ringCentre: CGPoint?
    let ringRadius: Double?

    func makeUIView(context: Context) -> CameraUIView { CameraUIView(controller: controller) }

    func updateUIView(_ view: CameraUIView, context: Context) {
        view.showRing(centre: ringCentre, radius: ringRadius)
    }
}

final class CameraUIView: UIView {
    private let camera = ARSCNView()
    private let ring = CAShapeLayer()
    private let controller: CaptureController

    init(controller: CaptureController) {
        self.controller = controller
        super.init(frame: .zero)
        camera.session = controller.session
        camera.preferredFramesPerSecond = 30
        camera.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(camera)
        #if targetEnvironment(simulator)
        // Caso peggiore per la leggibilità: parete chiara.
        camera.isHidden = true
        backgroundColor = .lightGray
        #endif
        ring.fillColor = nil
        ring.strokeColor = UIColor.systemYellow.cgColor
        ring.lineWidth = 2
        // Contorno scuro: il giallo resta visibile anche su una parete chiara.
        ring.shadowColor = UIColor.black.cgColor
        ring.shadowOpacity = 0.9
        ring.shadowRadius = 1.5
        ring.shadowOffset = .zero
        layer.addSublayer(ring)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    override func layoutSubviews() {
        super.layoutSubviews()
        controller.setViewSize(bounds.size)
    }

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        guard !controller.isRecording else { return }
        let point = gesture.location(in: self)
        showRing(centre: point, radius: nil)
        controller.selectDisc(at: point, in: bounds.size)
    }

    /// Senza misura valida mostra solo un punto; senza disco niente.
    func showRing(centre: CGPoint?, radius: Double?) {
        guard let centre else {
            ring.path = nil
            return
        }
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
