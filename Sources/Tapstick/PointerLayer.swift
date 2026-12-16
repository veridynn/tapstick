import AppKit
import QuartzCore

/// The drawn pointer. Its `position` is the hotspot. It leans by `tilt`, hangs the fading
/// stick off the wrist and shows a `TapPose`: swung back around a point down the stick,
/// scaled up when lifted toward the viewer, with a shadow that grows with the lift.
final class PointerLayer: CALayer {
    /// Swings around the pivot; holds the stick and the hand.
    private let swingLayer = CALayer()
    /// The drawing; scales around the fingertip.
    private let handLayer = CALayer()
    private var pivot = CGPoint.zero
    /// Outline of the drawing without the stick, at rest tilt, relative to the hotspot.
    private(set) var drawnBounds = CGRect.zero

    override init() {
        super.init()
        addSublayer(swingLayer)
        shadowColor = NSColor.black.cgColor
        apply(.rest)
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Moving the pointer must never lag behind the mouse.
    override class func defaultAction(forKey event: String) -> CAAction? { NSNull() }

    /// `stick` is the stick colour; `stickLength` is a multiple of `size`.
    /// Both are ignored for pointers without a stick.
    func rebuild(pointer: PointerKind, size: CGFloat, color: NSColor, stick: NSColor, stickLength: CGFloat,
                 scale: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let art = pointer.art
        let height = size * pointer.sizeFactor
        let unit = height / art.height
        contentsScale = scale
        swingLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        handLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        drawnBounds = .null
        tilt = pointer.tilt

        let wrist = art.wrist?.applying(art.transform(unit: unit)) ?? CGPoint(x: 0, y: -height)
        // The tap swings the pointer around a point about two hand lengths down the stick.
        pivot = CGPoint(x: wrist.x, y: wrist.y - 1.4 * height)
        if pointer.hasStick {
            swingLayer.addSublayer(stickLayer(at: wrist, size: size, length: size * stickLength, color: stick,
                                              scale: scale))
        }
        swingLayer.addSublayer(handLayer)
        for part in art.parts {
            let shape = CAShapeLayer()
            shape.contentsScale = scale
            shape.path = art.path(part, unit: unit)
            shape.fillColor = part.tint ? color.cgColor : part.fill.map { NSColor(rgb: $0).cgColor }
            shape.strokeColor = part.stroke.map { NSColor(rgb: $0).cgColor }
            shape.lineWidth = max(1, part.width * unit)
            shape.lineJoin = .round
            shape.lineCap = .round
            handLayer.addSublayer(shape)
            drawnBounds = drawnBounds.union(shape.path!.boundingBoxOfPath)
        }
        drawnBounds = drawnBounds.applying(CGAffineTransform(rotationAngle: pointer.tilt))
        CATransaction.commit()
    }

    /// Lean in radians; positive leans the pointer left, as when held from the lower right.
    var tilt: CGFloat = 0 {
        didSet { transform = CATransform3DMakeRotation(tilt, 0, 0, 1) }
    }

    func apply(_ pose: TapPose) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        // Negative turns clockwise: the pointer winds back toward the holding hand, then strikes.
        var swing = CATransform3DMakeTranslation(pivot.x, pivot.y, 0)
        swing = CATransform3DRotate(swing, -pose.swing, 0, 0, 1)
        swingLayer.transform = CATransform3DTranslate(swing, -pivot.x, -pivot.y, 0)
        handLayer.transform = CATransform3DMakeScale(pose.scale, pose.scale, 1)
        shadowOpacity = Float(0.3 - 0.1 * pose.lift)
        shadowRadius = 2.5 + 5 * pose.lift
        shadowOffset = CGSize(width: 1.5 + 7 * pose.lift, height: -2.5 - 9 * pose.lift)
    }

    /// Where the fingertip is for `pose`, relative to the hotspot at rest (for checks).
    func tipOffset(for pose: TapPose) -> CGPoint {
        let t = CGAffineTransform(translationX: pivot.x, y: pivot.y).rotated(by: -pose.swing)
            .translatedBy(x: -pivot.x, y: -pivot.y)
        return CGPoint.zero.applying(t).applying(CGAffineTransform(rotationAngle: tilt))
    }

    /// A stick that hangs from the wrist and fades out toward its end.
    private func stickLayer(at top: CGPoint, size: CGFloat, length: CGFloat, color: NSColor,
                            scale: CGFloat) -> CALayer {
        // Not tied to hand size alone, so a small hand still gets a sturdy stick.
        let width = 4 + size * 0.08
        let overlap = width   // tucks the top under the cuff
        let stick = CAGradientLayer()
        stick.contentsScale = scale
        stick.frame = CGRect(x: top.x - width / 2, y: top.y + overlap - length, width: width, height: length)
        stick.colors = [color.cgColor, color.withAlphaComponent(0.85).cgColor, color.withAlphaComponent(0).cgColor]
        stick.locations = [0, 0.3, 1]
        stick.startPoint = CGPoint(x: 0.5, y: 1)
        stick.endPoint = CGPoint(x: 0.5, y: 0)
        stick.cornerRadius = width / 2
        stick.masksToBounds = true
        return stick
    }
}
