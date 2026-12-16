// Draws the app icon from the glove drawing.
// Usage (from the package root):
//   swiftc -o /tmp/icon Sources/Tapstick/Art.swift Sources/Tapstick/ArtData.swift scripts/icon/main.swift
//   /tmp/icon sheet out.png        all concepts at several sizes, for choosing
//   /tmp/icon iconset <concept> out.iconset   then: iconutil -c icns out.iconset -o Resources/AppIcon.icns
import AppKit

enum Concept: String, CaseIterable {
    case sunburst, comic, night, paper
}

/// Everything is drawn y-down on a 1024 canvas, like the icon template.
func drawIcon(_ concept: Concept, in ctx: CGContext) {
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // Soft drop shadow under the plate, as macOS icons have.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 24, color: NSColor(white: 0, alpha: 0.35).cgColor)
    ctx.addPath(shape)
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    background(concept, body, ctx)
    let tip = CGPoint(x: 445, y: 400)
    effect(concept, at: tip, ctx)
    glove(concept, tip: tip, ctx)
    ctx.restoreGState()
}

func gradient(_ ctx: CGContext, _ rect: CGRect, _ top: NSColor, _ bottom: NSColor) {
    let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [top.cgColor, bottom.cgColor] as CFArray,
                       locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
}

func background(_ concept: Concept, _ rect: CGRect, _ ctx: CGContext) {
    switch concept {
    case .sunburst:
        gradient(ctx, rect, NSColor(rgb: 0xFFB238), NSColor(rgb: 0xFF6A2B))
        // Rays from the fingertip.
        ctx.saveGState()
        ctx.setFillColor(NSColor(white: 1, alpha: 0.13).cgColor)
        let c = CGPoint(x: 445, y: 400)
        for i in 0..<16 where i.isMultiple(of: 2) {
            let a0 = CGFloat(i) * .pi / 8, a1 = a0 + .pi / 8
            ctx.move(to: c)
            ctx.addLine(to: CGPoint(x: c.x + cos(a0) * 1400, y: c.y + sin(a0) * 1400))
            ctx.addLine(to: CGPoint(x: c.x + cos(a1) * 1400, y: c.y + sin(a1) * 1400))
            ctx.closePath()
        }
        ctx.fillPath()
        ctx.restoreGState()
    case .comic:
        ctx.setFillColor(NSColor(rgb: 0xFFE14D).cgColor)
        ctx.fill(rect)
        // Halftone dots, bigger toward the lower right.
        ctx.setFillColor(NSColor(rgb: 0xFF9F1C).cgColor)
        let step: CGFloat = 34
        var y = rect.minY
        var row = 0
        while y < rect.maxY + step {
            var x = rect.minX + (row.isMultiple(of: 2) ? 0 : step / 2)
            while x < rect.maxX + step {
                let t = min(1, max(0, ((x - rect.minX) + (y - rect.minY)) / (rect.width + rect.height)))
                let r = step * 0.42 * (0.15 + 0.85 * t)
                ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
                x += step
            }
            y += step
            row += 1
        }
    case .night:
        gradient(ctx, rect, NSColor(rgb: 0x3A3FA8), NSColor(rgb: 0x16173A))
    case .paper:
        gradient(ctx, rect, NSColor(rgb: 0xFFFDF7), NSColor(rgb: 0xEDE7DA))
    }
}

func star(center c: CGPoint, outer: CGFloat, inner: CGFloat, points: Int, rotation: CGFloat = 0) -> CGPath {
    let p = CGMutablePath()
    for i in 0..<(points * 2) {
        let r = i.isMultiple(of: 2) ? outer : inner
        let a = rotation + CGFloat(i) * .pi / CGFloat(points)
        let pt = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
        i == 0 ? p.move(to: pt) : p.addLine(to: pt)
    }
    p.closeSubpath()
    return p
}

let ink = NSColor(rgb: 0x151517).cgColor

func effect(_ concept: Concept, at tip: CGPoint, _ ctx: CGContext) {
    // Impact sits up-left of the fingertip, away from the hand.
    let c = CGPoint(x: tip.x - 30, y: tip.y - 30)
    switch concept {
    case .sunburst:
        let burst = star(center: c, outer: 125, inner: 68, points: 10, rotation: 0.2)
        ctx.addPath(burst); ctx.setFillColor(NSColor(rgb: 0xFFF3B0).cgColor); ctx.fillPath()
        ctx.addPath(burst); ctx.setStrokeColor(ink); ctx.setLineWidth(14); ctx.setLineJoin(.round); ctx.strokePath()
    case .comic:
        let burst = star(center: c, outer: 150, inner: 92, points: 12, rotation: 0.1)
        ctx.addPath(burst); ctx.setFillColor(NSColor(rgb: 0xE8322E).cgColor); ctx.fillPath()
        ctx.addPath(burst); ctx.setStrokeColor(ink); ctx.setLineWidth(16); ctx.setLineJoin(.round); ctx.strokePath()
    case .night:
        ctx.setStrokeColor(NSColor(rgb: 0xFFC830).cgColor)
        ctx.setLineWidth(22)
        ctx.setLineCap(.round)
        ctx.strokeEllipse(in: CGRect(x: c.x - 58, y: c.y - 58, width: 116, height: 116))
        for i in 0..<8 {
            let a = CGFloat(i) * .pi / 4 + .pi / 8
            ctx.move(to: CGPoint(x: c.x + cos(a) * 95, y: c.y + sin(a) * 95))
            ctx.addLine(to: CGPoint(x: c.x + cos(a) * 145, y: c.y + sin(a) * 145))
        }
        ctx.strokePath()
    case .paper:
        let accent = NSColor(rgb: 0x2F7CF6).cgColor
        ctx.setStrokeColor(accent)
        for (i, r) in [58.0, 104, 150].enumerated() {
            ctx.setLineWidth(CGFloat(20 - i * 5))
            ctx.setAlpha(1 - CGFloat(i) * 0.28)
            ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        }
        ctx.setAlpha(1)
    }
}

func glove(_ concept: Concept, tip: CGPoint, _ ctx: CGContext) {
    let art = Art.handChunky
    let unit: CGFloat = 4.5
    ctx.saveGState()
    ctx.translateBy(x: tip.x, y: tip.y)
    ctx.rotate(by: -25 * .pi / 180)
    ctx.scaleBy(x: unit, y: unit)
    ctx.translateBy(x: -art.hotspot.x, y: -art.hotspot.y)

    // Stick from the wrist, fading out.
    if let wrist = art.wrist {
        let width: CGFloat = 12, length: CGFloat = 260
        let rect = CGRect(x: wrist.x - width / 2, y: wrist.y - 8, width: width, height: length)
        let stick = concept == .night ? NSColor.white : NSColor(rgb: 0x151517)
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: width / 2, cornerHeight: width / 2, transform: nil))
        ctx.clip()
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [stick.cgColor, stick.withAlphaComponent(0).cgColor] as CFArray, locations: [0.15, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
        ctx.restoreGState()
    }

    // Drop shadow under the glove so it lifts off the background.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 2, height: 3), blur: 4, color: NSColor(white: 0, alpha: 0.35).cgColor)
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    for part in art.parts {
        let path = Art.parse(part.d)
        if let fill = part.fill {
            ctx.addPath(path); ctx.setFillColor(NSColor(rgb: fill).cgColor); ctx.fillPath()
        }
        if let stroke = part.stroke {
            ctx.addPath(path)
            ctx.setStrokeColor(NSColor(rgb: stroke).cgColor)
            ctx.setLineWidth(part.width)
            ctx.setLineCap(.round); ctx.setLineJoin(.round)
            ctx.strokePath()
        }
    }
    ctx.endTransparencyLayer()
    ctx.restoreGState()
    ctx.restoreGState()
}

func render(_ concept: Concept, size: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let k = CGFloat(size) / 1024
    ctx.translateBy(x: 0, y: CGFloat(size))
    ctx.scaleBy(x: k, y: -k)   // y-down 1024 canvas
    ctx.interpolationQuality = .high
    drawIcon(concept, in: ctx)
    return ctx.makeImage()!
}

func write(_ image: CGImage, to path: String) {
    let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: path))
}

let args = CommandLine.arguments
if args.count == 3, args[1] == "sheet" {
    // Each concept at 512, then 128, 64 and 32 points, on light and dark.
    let w = 1300, h = 640 * Concept.allCases.count
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for (row, concept) in Concept.allCases.enumerated() {
        let y = h - (row + 1) * 640
        ctx.setFillColor(NSColor(white: 0.93, alpha: 1).cgColor)
        ctx.fill(CGRect(x: 0, y: y, width: 900, height: 640))
        ctx.setFillColor(NSColor(white: 0.12, alpha: 1).cgColor)
        ctx.fill(CGRect(x: 900, y: y, width: 400, height: 640))
        ctx.draw(render(concept, size: 512), in: CGRect(x: 40, y: y + 64, width: 512, height: 512))
        var x = 600
        for s in [128, 64, 32] {
            ctx.draw(render(concept, size: s * 2), in: CGRect(x: x, y: y + 400, width: s, height: s))
            ctx.draw(render(concept, size: s * 2), in: CGRect(x: x + 340, y: y + 400, width: s, height: s))
            x += s + 24
        }
    }
    write(ctx.makeImage()!, to: args[2])
} else if args.count == 4, args[1] == "iconset", let concept = Concept(rawValue: args[2]) {
    try? FileManager.default.createDirectory(atPath: args[3], withIntermediateDirectories: true)
    for s in [16, 32, 128, 256, 512] {
        write(render(concept, size: s), to: "\(args[3])/icon_\(s)x\(s).png")
        write(render(concept, size: s * 2), to: "\(args[3])/icon_\(s)x\(s)@2x.png")
    }
} else {
    print("usage: icon sheet out.png | icon iconset <\(Concept.allCases.map(\.rawValue).joined(separator: "|"))> out.iconset")
    exit(1)
}
