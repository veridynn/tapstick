import AppKit

/// Pictures drawn by the app's own pointer and effect code: the check sheet and the Settings tiles.
enum PreviewRenderer {
    static let energies: [CGFloat] = [0, 0.5, 1]

    /// Every pointer and tap style at three click speeds, on light and dark.
    static func render(to path: String) -> Bool {
        let rows: [(PointerKind, TapStyle)] = PointerKind.allCases.flatMap { pointer in
            pointer.styles.isEmpty ? [(pointer, .ripple)] : pointer.styles.map { (pointer, $0) }
        }
        let cell = CGSize(width: 250, height: 272)
        let scale: CGFloat = 2
        let columns = energies.count * 2
        let size = CGSize(width: cell.width * CGFloat(columns), height: cell.height * CGFloat(rows.count))
        guard let ctx = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                                  bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        ctx.scaleBy(x: scale, y: scale)

        let root = CALayer()
        root.frame = CGRect(origin: .zero, size: size)
        for (row, (pointer, style)) in rows.enumerated() {
            for column in 0..<columns {
                let dark = column >= energies.count
                let energy = energies[column % energies.count]
                let frame = CGRect(x: CGFloat(column) * cell.width, y: size.height - CGFloat(row + 1) * cell.height,
                                   width: cell.width, height: cell.height)
                let background = CALayer()
                background.frame = frame
                background.backgroundColor = NSColor(white: dark ? 0.12 : 0.95, alpha: 1).cgColor
                root.addSublayer(background)

                let text = CATextLayer()
                text.string = "\(pointer.title) · \(style.title)  speed \(Int(energy * 100)) %"
                text.fontSize = 12
                text.foregroundColor = NSColor(white: dark ? 0.7 : 0.35, alpha: 1).cgColor
                text.contentsScale = scale
                text.frame = CGRect(x: 8, y: cell.height - 19, width: cell.width - 16, height: 16)
                background.addSublayer(text)

                add(pointer, style, size: 72, energy: energy, dark: dark, scale: scale,
                    at: CGPoint(x: cell.width * 0.42, y: cell.height * 0.6), to: background)
            }
        }
        root.render(in: ctx)

        guard let image = ctx.makeImage(),
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return false }
        return (try? data.write(to: URL(fileURLWithPath: path))) != nil
    }

    private static func add(_ pointer: PointerKind, _ style: TapStyle?, size: CGFloat, energy: CGFloat, dark: Bool,
                            scale: CGFloat, at tip: CGPoint, to parent: CALayer) {
        if let style {
            let effect = TapEffect.make(.init(style: style, size: size, energy: energy, mood: 0.5,
                                              count: 1 + Int(energy * 8), scale: scale))
            effect.layer.position = tip
            parent.addSublayer(effect.layer)
        }
        let layer = PointerLayer()
        layer.rebuild(pointer: pointer, size: size, color: Prefs.shared.color(for: pointer),
                      stick: dark ? .white : .black, stickLength: Prefs.shared.stickLength, scale: scale)
        layer.shadowOpacity = 0
        layer.position = tip
        parent.addSublayer(layer)
    }

    /// One tap per motion preset, soft and hard, as a strip of frames 1/30 s apart.
    /// The red dot is the click point; the fingertip must sit on it at rest and at impact.
    static func renderMotion(to path: String) -> Bool {
        let frames = 14
        let cell = CGSize(width: 130, height: 170)
        let rows = MotionPreset.all.flatMap { preset in [(preset, CGFloat(0)), (preset, CGFloat(1))] }
        let scale: CGFloat = 2
        let size = CGSize(width: cell.width * CGFloat(frames), height: cell.height * CGFloat(rows.count))
        guard let ctx = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                                  bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        ctx.scaleBy(x: scale, y: scale)
        ctx.setFillColor(NSColor(white: 0.95, alpha: 1).cgColor)
        ctx.fill(CGRect(origin: .zero, size: size))
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        defer { NSGraphicsContext.current = previous }
        var worstTip: CGFloat = 0

        for (row, (preset, intensity)) in rows.enumerated() {
            let motion = TapMotion(preset: preset)
            motion.trigger(intensity: intensity, at: 0)
            for frame in 0..<frames {
                let (pose, strikes) = motion.step(to: Double(frame) / 30)
                let origin = CGPoint(x: CGFloat(frame) * cell.width, y: size.height - CGFloat(row + 1) * cell.height)
                let tip = CGPoint(x: origin.x + cell.width * 0.4, y: origin.y + cell.height * 0.72)
                let pointer = PointerLayer()
                pointer.rebuild(pointer: .glove, size: 48, color: .white, stick: .black, stickLength: 2, scale: scale)
                pointer.apply(pose)
                if pose.swing == 0 { worstTip = max(worstTip, hypot(pointer.tipOffset(for: pose).x, pointer.tipOffset(for: pose).y)) }
                ctx.saveGState()
                ctx.clip(to: CGRect(origin: origin, size: cell))
                if !strikes.isEmpty {
                    ctx.setFillColor(NSColor.systemYellow.withAlphaComponent(0.35).cgColor)
                    ctx.fill(CGRect(origin: origin, size: cell))
                }
                ctx.translateBy(x: tip.x, y: tip.y)
                ctx.concatenate(CGAffineTransform(rotationAngle: pointer.tilt))
                pointer.render(in: ctx)
                ctx.restoreGState()
                ctx.setFillColor(NSColor.systemRed.cgColor)
                ctx.fillEllipse(in: CGRect(x: tip.x - 2, y: tip.y - 2, width: 4, height: 4))
                let label = frame == 0 ? "\(preset.id) \(preset.name) \(intensity == 0 ? "soft" : "hard")" : "\(frame * 33) ms"
                (label as NSString).draw(at: CGPoint(x: origin.x + 6, y: origin.y + cell.height - 18),
                                         withAttributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.darkGray])
            }
        }
        print("largest fingertip offset at rest or impact: \(String(format: "%.2f", worstTip)) pt")
        guard let image = ctx.makeImage(),
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return false }
        return (try? data.write(to: URL(fileURLWithPath: path))) != nil
    }

    private static var cache: [String: NSImage] = [:]

    /// A Settings tile picture: the pointer alone, or the glove with a style's effect.
    /// Cached, since effects are partly random and must not change on every redraw.
    static func tile(_ pointer: PointerKind, style: TapStyle? = nil, dark: Bool) -> NSImage {
        let key = "\(pointer.rawValue)-\(style?.rawValue ?? "")-\(dark)-\(Prefs.shared.color(for: pointer).hexString)"
        if let image = cache[key] { return image }
        let side: CGFloat = 76
        let image = NSImage(size: CGSize(width: side, height: side), flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let root = CALayer()
            root.frame = CGRect(x: 0, y: 0, width: side, height: side)
            let size: CGFloat = style == nil ? 40 : 30
            let probe = PointerLayer()
            probe.rebuild(pointer: pointer, size: size, color: .white, stick: .white, stickLength: 1, scale: 2)
            // Centre the drawing without its stick; with an effect, leave room up-left for it.
            let box = probe.drawnBounds
            let tip = style == nil
                ? CGPoint(x: side / 2 - box.midX, y: side * 0.56 - box.midY)
                : CGPoint(x: side * 0.56, y: side * 0.55)
            add(pointer, style, size: size, energy: 0.6, dark: dark, scale: 2, at: tip, to: root)
            root.render(in: ctx)
            return true
        }
        cache[key] = image
        return image
    }
}
