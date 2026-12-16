import AppKit
import CoreText

/// One tap effect at a click point. `make` builds it at its peak frame (the layers'
/// model state), so a still render shows it; `play` animates it and removes it.
struct TapEffect {
    struct Input {
        var style: TapStyle
        /// Pointer size in points (the size setting).
        var size: CGFloat
        /// 0…1, rises with sustained fast clicking.
        var energy: CGFloat
        /// 0…1, polite to wild.
        var mood: CGFloat
        /// Clicks in the current streak.
        var count: Int
        var scale: CGFloat
        /// Direction away from the hand, in radians; effects that sit to one side go there.
        var away: CGFloat = 115 * .pi / 180
    }

    let layer: CALayer
    fileprivate let animations: [(CALayer, CAAnimation, CFTimeInterval)]
    let duration: CFTimeInterval

    static func make(_ input: Input) -> TapEffect {
        let b = Builder(input)
        switch input.style {
        case .toon: b.toon()
        case .classic: b.classic()
        case .comic: b.comic()
        case .ripple: b.ripple()
        case .splat: b.splat()
        }
        return TapEffect(layer: b.root, animations: b.animations, duration: b.duration)
    }

    func play() {
        let now = layer.convertTime(CACurrentMediaTime(), from: nil)
        for (target, animation, delay) in animations {
            animation.beginTime = now + delay
            animation.fillMode = .both
            animation.isRemovedOnCompletion = false
            target.add(animation, forKey: nil)
        }
        let layer = layer
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.05) { layer.removeFromSuperlayer() }
    }
}

private enum Palette {
    static let ink = NSColor(rgb: 0x151517)
    static let yellow = NSColor(rgb: 0xFFC830)
    static let star = NSColor(rgb: 0xFFD43B)
    /// Comic colour sets: burst, halftone dots, word.
    static let comic: [(fill: UInt32, dots: UInt32, word: UInt32)] = [
        (0xFFE14D, 0xFF8A00, 0xE8322E),
        (0x45CBFF, 0x1D7FE6, 0xFFF06A),
        (0xF0372F, 0xB3141F, 0xFFE14D),
        (0xFFFFFF, 0xFF8FC0, 0xE0218A),
        (0x8FE352, 0x3DB04B, 0xFFFFFF),
    ]
}

private final class Builder {
    /// Advances with every new streak, so single taps rotate through the variants too.
    private static var streak = 0

    let root = CALayer()
    var animations: [(CALayer, CAAnimation, CFTimeInterval)] = []
    var duration: CFTimeInterval = 0.3
    let s, e, m, away: CGFloat
    /// Picks the shape variant: one step per tap in a streak.
    let variant: Int
    let scale: CGFloat
    var ink: CGFloat { max(1.5, s * 0.04) }

    init(_ input: TapEffect.Input) {
        s = input.size
        e = min(1, max(0, input.energy))
        m = input.mood
        away = input.away
        if input.count <= 1 { Self.streak += 1 }
        variant = Self.streak + max(1, input.count) - 1
        scale = input.scale
        root.contentsScale = scale
    }

    // MARK: Helpers

    @discardableResult
    func shape(_ path: CGPath, fill: NSColor? = nil, stroke: NSColor? = nil, width: CGFloat = 0,
               in parent: CALayer? = nil, at position: CGPoint = .zero) -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.contentsScale = scale
        layer.path = path
        layer.fillColor = fill?.cgColor
        layer.strokeColor = stroke?.cgColor
        layer.lineWidth = width
        layer.lineJoin = .round
        layer.lineCap = .round
        layer.position = position
        (parent ?? root).addSublayer(layer)
        return layer
    }

    /// A filled shape with an ink outline around the whole silhouette, so overlapping
    /// subpaths read as one form.
    @discardableResult
    func inked(_ path: CGPath, fill: NSColor, width: CGFloat? = nil, in parent: CALayer? = nil,
               at position: CGPoint = .zero) -> CALayer {
        let g = group(in: parent, at: position)
        shape(path, fill: Palette.ink, stroke: Palette.ink, width: 2 * (width ?? ink), in: g)
        shape(path, fill: fill, in: g)
        return g
    }

    /// A stroke with a soft dark edge, readable on any background.
    @discardableResult
    func line(_ path: CGPath, color: NSColor = Palette.yellow, width: CGFloat, in parent: CALayer? = nil) -> CALayer {
        let g = group(in: parent)
        shape(path, stroke: Palette.ink.withAlphaComponent(0.8), width: width + 2.2, in: g)
        shape(path, stroke: color, width: width, in: g)
        return g
    }

    /// White cartoon strokes with an ink edge.
    @discardableResult
    func chalk(_ path: CGPath, width: CGFloat, dash: [CGFloat]? = nil, in parent: CALayer? = nil) -> CALayer {
        let g = group(in: parent)
        for (color, w) in [(Palette.ink, width + 2 * ink), (NSColor.white, width)] {
            shape(path, stroke: color, width: w, in: g).lineDashPattern = dash?.map { NSNumber(value: $0) }
        }
        return g
    }

    func group(in parent: CALayer? = nil, at position: CGPoint = .zero) -> CALayer {
        let layer = CALayer()
        layer.contentsScale = scale
        layer.position = position
        (parent ?? root).addSublayer(layer)
        return layer
    }

    func animate(_ layer: CALayer, _ keyPath: String, _ values: [Any], times: [NSNumber]? = nil,
                 ease: [CAMediaTimingFunctionName]? = nil, duration: CFTimeInterval, delay: CFTimeInterval = 0) {
        let a = CAKeyframeAnimation(keyPath: keyPath)
        a.values = values
        a.keyTimes = times
        a.timingFunctions = ease?.map(CAMediaTimingFunction.init(name:))
        a.duration = duration
        animations.append((layer, a, delay))
        self.duration = max(self.duration, duration + delay)
    }

    /// The pop: starts small, shoots past full size, settles, then drifts and fades quickly.
    func pop(_ layer: CALayer, from: CGFloat = 0.2, over: CGFloat = 1.3, drift: CGFloat = 1.08, hold: Double = 0.5,
             duration: CFTimeInterval, delay: CFTimeInterval = 0) {
        animate(layer, "transform.scale", [from, over, 0.93, 1, drift], times: [0, 0.2, 0.34, 0.46, 1],
                ease: [.easeOut, .easeInEaseOut, .easeInEaseOut, .linear], duration: duration, delay: delay)
        animate(layer, "opacity", [1, 1, 0], times: [0, NSNumber(value: hold), 1], duration: duration, delay: delay)
    }

    /// Throws a piece from the click point to where it sits, overshooting, with a spin.
    func fly(_ layer: CALayer, spin: CGFloat = 0, duration: CFTimeInterval, delay: CFTimeInterval = 0) {
        let end = layer.position
        animate(layer, "position", [value(end * 0.15), value(end * 1.14), value(end), value(end * 1.08)],
                times: [0, 0.3, 0.48, 1], ease: [.easeOut, .easeInEaseOut, .linear], duration: duration, delay: delay)
        if spin != 0 { animate(layer, "transform.rotation.z", [-spin, 0, spin * 0.15], times: [0, 0.45, 1], duration: duration, delay: delay) }
        animate(layer, "transform.scale", [0.2, 1.35, 1, 0.85], times: [0, 0.28, 0.48, 1], duration: duration, delay: delay)
        animate(layer, "opacity", [1, 1, 0], times: [0, 0.6, 1], duration: duration, delay: delay)
    }

    func circle(_ r: CGFloat, at c: CGPoint = .zero) -> CGPath {
        CGPath(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r), transform: nil)
    }

    func polar(_ angle: CGFloat, _ r: CGFloat) -> CGPoint { CGPoint(x: cos(angle) * r, y: sin(angle) * r) }

    func value(_ p: CGPoint) -> NSValue { NSValue(point: p) }

    func jitter(_ range: CGFloat) -> CGFloat { .random(in: -range...range) }

    /// `n` angles fanned over `spread` radians, centred on the free side.
    func fan(_ n: Int, spread: CGFloat) -> [CGFloat] {
        (0..<n).map { away + spread * ((CGFloat($0) + 0.5) / CGFloat(n) - 0.5) }
    }

    /// A closed polygon whose corners alternate between the radii `outer(i)` and `inner`.
    /// `curved` bends the edges inward, like a comic flash.
    func burstPath(spikes: Int, inner: CGFloat, phase: CGFloat = 0, curved: Bool = false,
                   outer: (Int) -> CGFloat) -> CGPath {
        let path = CGMutablePath()
        let step = 2 * .pi / CGFloat(spikes)
        for i in 0...spikes {
            let tip = polar(phase + CGFloat(i) * step, outer(i % spikes))
            if i == 0 { path.move(to: tip); continue }
            let valley = polar(phase + (CGFloat(i) - 0.5) * step, inner)
            if curved {
                path.addQuadCurve(to: tip, control: valley * 0.82)
            } else {
                path.addLine(to: valley)
                path.addLine(to: tip)
            }
        }
        path.closeSubpath()
        return path
    }

    /// A cloud outline: overlapping bumps around a ring. `hollow` leaves the middle open.
    func cloudPath(_ r: CGFloat, bumps: Int, hollow: Bool) -> CGPath {
        let path = CGMutablePath()
        let phase = CGFloat.random(in: 0...(2 * .pi))
        for i in 0..<bumps {
            let a = phase + CGFloat(i) * 2 * .pi / CGFloat(bumps) + jitter(0.12)
            path.addPath(circle(r * .random(in: 0.34...0.46), at: polar(a, r * 0.72)))
        }
        if !hollow { path.addPath(circle(r * 0.78)) }
        return path
    }

    /// A streak pointed at both ends, fattest near its outer end.
    func streak(_ angle: CGFloat, from r0: CGFloat, to r1: CGFloat, width: CGFloat) -> CGPath {
        let a = polar(angle, r0), b = polar(angle, r1), mid = polar(angle, r0 + (r1 - r0) * 0.62)
        let n = polar(angle + .pi / 2, width)
        let path = CGMutablePath()
        path.move(to: a)
        path.addQuadCurve(to: b, control: mid + n)
        path.addQuadCurve(to: a, control: mid - n)
        path.closeSubpath()
        return path
    }

    func starPath(_ r: CGFloat) -> CGPath {
        burstPath(spikes: 5, inner: r * 0.47, phase: .pi / 2) { _ in r }
    }

    /// A four-point twinkle.
    func twinklePath(_ r: CGFloat) -> CGPath {
        burstPath(spikes: 4, inner: r * 0.3, phase: .pi / 2, curved: true) { $0.isMultiple(of: 2) ? r : r * 0.72 }
    }

    // MARK: Classic: clean impact rings and burst lines

    func classic() {
        let r = s * (0.16 + 0.07 * m) * (1 + 0.8 * e)
        let width = max(2, s * 0.05) * (1 + 0.25 * e)
        let rings = CGMutablePath(), rays = CGMutablePath()
        func ray(_ a: CGFloat, _ from: CGFloat, _ to: CGFloat) {
            rays.move(to: polar(a, r * from))
            rays.addLine(to: polar(a, r * to))
        }
        let reach = 2.0 + 0.6 * e

        switch variant % 5 {
        case 0:  // Ring with an even burst.
            rings.addPath(circle(r))
            let n = e > 0.6 ? 12 : 8
            for i in 0..<n { ray(away + (CGFloat(i) + 0.5) * 2 * .pi / CGFloat(n), 1.45, reach) }
        case 1:  // Double ring; four diagonal ticks once it gets fast.
            rings.addPath(circle(r * 0.8))
            rings.addPath(circle(r * (1.5 + 0.3 * e)))
            if e > 0.25 { for i in 0..<4 { ray(away + .pi / 4 + CGFloat(i) * .pi / 2, 1.95 + 0.3 * e, reach + 0.55) } }
        case 2:  // Burst only: long and short lines around a small dot ring.
            rings.addPath(circle(r * 0.32))
            let n = e > 0.5 ? 16 : 12
            for i in 0..<n {
                ray(away + CGFloat(i) * 2 * .pi / CGFloat(n), i.isMultiple(of: 2) ? 0.85 : 1.15,
                    i.isMultiple(of: 2) ? reach + 0.25 : reach - 0.45)
            }
        case 3:  // Ring in four arcs, lines through the gaps.
            for i in 0..<4 {
                let a = away + CGFloat(i) * .pi / 2
                rings.move(to: polar(a + 0.5, r * 1.1))
                rings.addArc(center: .zero, radius: r * 1.1, startAngle: a + 0.5, endAngle: a + .pi / 2 - 0.5, clockwise: false)
                ray(a, 1.0, reach + 0.1)
                if e > 0.55 { ray(a + .pi / 4, 1.6, reach) }
            }
        default:  // Compass flash: four long rays, four short ones, small ring.
            rings.addPath(circle(r * 0.6))
            for i in 0..<8 {
                ray(away + CGFloat(i) * .pi / 4, i.isMultiple(of: 2) ? 1.05 : 1.2, i.isMultiple(of: 2) ? reach + 0.5 : 1.5 + 0.5 * e)
            }
        }

        let d = 0.32 + 0.06 * Double(e)
        let rayLayer = line(rays, width: width)
        let ringLayer = line(rings, width: width)
        pop(ringLayer, from: 0.25, over: 1.28, drift: 1.12, hold: 0.45, duration: d)
        // The lines shoot out further than they settle.
        pop(rayLayer, from: 0.1, over: 1.4, drift: 1.22, hold: 0.4, duration: d)
    }

    // MARK: Toon: puffs, stars, whack lines and flashes

    func toon() {
        let r = s * (0.31 + 0.06 * m) * (1 + 0.75 * e)
        switch variant % 5 {
        case 0: toonPuff(r)
        case 1: toonStars(r)
        case 2: toonWhack(r)
        case 3: toonFlash(r)
        default: toonTwinkle(r)
        }
    }

    func stars(_ angles: [CGFloat], radius: (Int) -> CGFloat, distance: (Int) -> CGFloat, twinkle: Bool = false) {
        for (i, a) in angles.enumerated() {
            let size = radius(i)
            let star = inked(twinkle ? twinklePath(size) : starPath(size), fill: Palette.star,
                             width: max(1.2, size * 0.16), at: polar(a + jitter(0.08), distance(i)))
            star.transform = CATransform3DMakeRotation(jitter(0.35), 0, 0, 1)
            fly(star, spin: (i.isMultiple(of: 2) ? 1 : -1) * 1.6, duration: 0.42, delay: 0.012 * Double(i))
        }
    }

    /// A ring of smoke around the fingertip and a few stars thrown to the free side.
    func toonPuff(_ r: CGFloat) {
        let cloud = inked(cloudPath(r, bumps: 7, hollow: true), fill: .white)
        pop(cloud, from: 0.25, over: 1.25, drift: 1.18, duration: 0.4)
        let n = 2 + Int((2 * e).rounded())
        let size = s * 0.13 * (1 + 0.4 * e)
        stars(fan(n, spread: 1.7), radius: { _ in size }, distance: { _ in r * 1.5 + size })
    }

    /// A fan of stars, the big one straight away from the hand.
    func toonStars(_ r: CGFloat) {
        // Three short dust arcs hug the fingertip on the free side.
        let arcs = CGMutablePath()
        for a in fan(3, spread: 2.7) {
            arcs.move(to: polar(a - 0.3, r * 0.62))
            arcs.addArc(center: .zero, radius: r * 0.62, startAngle: a - 0.3, endAngle: a + 0.3, clockwise: false)
        }
        let dust = chalk(arcs, width: ink * 1.4)
        pop(dust, from: 0.3, over: 1.4, drift: 1.3, hold: 0.35, duration: 0.32)
        let n = 3 + 2 * Int((1.5 * e).rounded())
        let big = s * 0.2 * (1 + 0.4 * e)
        let middle = n / 2
        stars(fan(n, spread: 2.1 + 0.3 * CGFloat(n - 3)),
              radius: { big * max(0.5, 1 - 0.25 * CGFloat(abs($0 - middle))) },
              distance: { r * ($0 == middle ? 1.5 : abs($0 - middle) == 1 ? 1.25 : 1.7) + big * 0.5 })
    }

    /// Whack lines sprayed over the free side, with two dust puffs at the ends.
    func toonWhack(_ r: CGFloat) {
        let n = 5 + 2 * Int((2 * e).rounded())
        let long = CGMutablePath(), short = CGMutablePath()
        let spread: CGFloat = 3.0 + 0.7 * e
        for (i, a) in fan(n, spread: spread).enumerated() {
            let path = i.isMultiple(of: 2) ? long : short
            let angle = a + jitter(0.05)
            path.move(to: polar(angle, r * (i.isMultiple(of: 2) ? 0.95 : 1.15)))
            path.addLine(to: polar(angle, r * (i.isMultiple(of: 2) ? 1.85 : 1.5) * .random(in: 0.94...1.06)))
        }
        let burst = group()
        chalk(long, width: ink * 1.9, in: burst)
        chalk(short, width: ink * 1.2, in: burst)
        pop(burst, from: 0.15, over: 1.35, drift: 1.2, hold: 0.45, duration: 0.36)
        for side in [-1.0, 1.0] {
            let puff = inked(cloudPath(r * 0.42, bumps: 5, hollow: false), fill: .white,
                             at: polar(away + side * (spread / 2 + 0.35), r * 1.05))
            fly(puff, duration: 0.4)
        }
    }

    /// A jagged flash under the fingertip, with shards at speed.
    func toonFlash(_ r: CGFloat) {
        let spikes = 9 + Int((4 * e).rounded())
        let phase = CGFloat.random(in: 0...1)
        let g = group(at: polar(away, r * 0.3))
        inked(burstPath(spikes: spikes, inner: r * 0.78, phase: phase) { _ in r * .random(in: 1.2...1.5) }, fill: Palette.star, in: g)
        shape(burstPath(spikes: spikes, inner: r * 0.42, phase: phase) { _ in r * .random(in: 0.7...0.85) }, fill: .white, in: g)
        pop(g, from: 0.15, over: 1.35, drift: 1.1, hold: 0.5, duration: 0.38)
        let n = Int((4 * e).rounded())
        for a in fan(n, spread: 2.6) {
            let shard = inked(streak(a, from: 0, to: r * 0.5, width: r * 0.16), fill: .white, at: polar(a, r * 1.75))
            fly(shard, duration: 0.4)
        }
    }

    /// A dashed shock ring and twinkles.
    func toonTwinkle(_ r: CGFloat) {
        let ring = chalk(circle(r * 1.05), width: ink * 1.4, dash: [r * 0.36, r * 0.46])
        ring.transform = CATransform3DMakeRotation(.random(in: 0...1), 0, 0, 1)
        pop(ring, from: 0.2, over: 1.3, drift: 1.25, hold: 0.4, duration: 0.36)
        animate(ring, "transform.rotation.z", [0, 0.5], duration: 0.36)
        let n = 3 + Int((3 * e).rounded())
        let size = s * 0.18 * (1 + 0.4 * e)
        stars(fan(n, spread: 2.2 + 1.2 * e), radius: { size * ($0.isMultiple(of: 2) ? 1 : 0.62) },
              distance: { r * ($0.isMultiple(of: 2) ? 1.95 : 1.6) + size * 0.3 }, twinkle: true)
    }

    // MARK: Comic: halftone burst with a sound word

    static let words = [
        ["POW!", "BAM!", "BOP!", "ZOK!", "BIF!", "TAP!", "POK!"],
        ["WHAM!", "BOOM!", "SMACK!", "THWACK!", "ZONK!", "CRASH!", "SPLAT!"],
        ["KA-POW!", "KABOOM!", "WHAMMO!", "KRAKOOM!", "KA-BLAM!", "BADOOM!", "THWOKK!"],
    ]

    func comic() {
        let big = s * (0.46 + 0.16 * m) * (1 + 0.75 * e)
        let colors = Palette.comic[variant % Palette.comic.count]
        // Toward the free side, so the hand does not cover the word; an edge still touches the click.
        let burst = group(at: polar(away, big * 0.72))
        let tilted = group(in: burst)
        tilted.transform = CATransform3DMakeRotation((variant.isMultiple(of: 2) ? 1 : -1) * .random(in: 0.08...0.22), 0, 0, 1)

        let outline: CGPath
        switch variant % 4 {
        case 0:  // Starburst.
            outline = burstPath(spikes: 12 + Int(4 * e), inner: big * 0.66) { _ in big * .random(in: 0.9...1.08) }
        case 1:  // Cloud.
            outline = cloudPath(big * 0.98, bumps: 9 + Int(2 * e), hollow: false)
        case 2:  // Explosion: long and short spikes, wider than tall.
            var squash = CGAffineTransform(scaleX: 1.12, y: 0.9)
            let raw = burstPath(spikes: 14 + 2 * Int(2 * e), inner: big * 0.62) {
                big * ($0.isMultiple(of: 2) ? .random(in: 1.02...1.14) : .random(in: 0.78...0.86))
            }
            outline = raw.copy(using: &squash) ?? raw
        default:  // Flash with curved edges.
            outline = burstPath(spikes: 8 + Int(2 * e), inner: big * 0.64, phase: .random(in: 0...0.5), curved: true) { _ in
                big * .random(in: 1.0...1.16)
            }
        }

        let lineWidth = max(1.5, s * 0.04)
        let drop = CGPoint(x: big * 0.07, y: -big * 0.07)
        if e > 0.6 {
            // At full speed a second burst flares behind the first.
            var turn = CGAffineTransform(rotationAngle: 0.26).scaledBy(x: 1.17, y: 1.17)
            let back = inked(outline.copy(using: &turn) ?? outline, fill: NSColor(rgb: colors.dots), width: lineWidth, in: tilted)
            pop(back, from: 0.6, over: 1.12, drift: 1.1, hold: 0.62, duration: 0.46, delay: 0.02)
        }
        shape(outline, fill: Palette.ink, stroke: Palette.ink, width: 2 * lineWidth, in: tilted, at: drop)
        inked(outline, fill: NSColor(rgb: colors.fill), width: lineWidth, in: tilted)

        let dots = CGMutablePath()
        let step = big * 0.13
        let shade = polar(away + .pi, 1)
        var y = -big * 1.2
        var row = 0
        while y <= big * 1.2 {
            var x = -big * 1.3 + (row.isMultiple(of: 2) ? 0 : step / 2)
            while x <= big * 1.3 {
                // Dots grow toward the hand, like printed shading.
                let t = min(1, max(0, (x * shade.x + y * shade.y) / (1.6 * big) + 0.5))
                dots.addPath(circle(step * 0.44 * t, at: CGPoint(x: x, y: y)))
                x += step
            }
            y += step * 0.866
            row += 1
        }
        let halftone = shape(dots, fill: NSColor(rgb: colors.dots), in: tilted)
        let mask = CAShapeLayer()
        mask.path = outline
        halftone.mask = mask

        let tier = e < 0.34 ? 0 : e < 0.67 ? 1 : 2
        let word = Self.words[tier][variant % Self.words[tier].count]
        let text = textPath(word, fontSize: big * 0.62, maxWidth: big * 1.42)
        let wordLayer = group(in: tilted)
        shape(text, fill: Palette.ink, stroke: Palette.ink, width: big * 0.09, in: wordLayer, at: drop * 0.7)
        shape(text, fill: Palette.ink, stroke: Palette.ink, width: big * 0.09, in: wordLayer)
        shape(text, fill: NSColor(rgb: colors.word), in: wordLayer)

        pop(burst, from: 0.15, over: 1.22, drift: 1.05, hold: 0.7, duration: 0.46)
        // The word lands a beat after the burst and bounces harder.
        animate(wordLayer, "transform.scale", [0.1, 0.1, 1.4, 0.92, 1, 1], times: [0, 0.08, 0.3, 0.44, 0.56, 1], duration: 0.46)
    }

    // MARK: Splat: a blot of paint with flying drops

    static let paints: [UInt32] = [0xFF3D8B, 0x22C3F5, 0xFFC21A, 0x8A5CFF, 0x4CD964]

    func splat() {
        let r = s * (0.3 + 0.06 * m) * (1 + 0.75 * e)
        let paint = NSColor(rgb: Self.paints[variant % Self.paints.count])
        let centre = polar(away, r * 0.3)
        let blot = group(at: centre)
        let path = CGMutablePath()
        var drops: [(angle: CGFloat, distance: CGFloat, radius: CGFloat, tail: Bool)] = []

        /// A blobby body with uneven arms that end round.
        func body(_ radius: CGFloat, arms: Int, at c: CGPoint = .zero) {
            let n = arms * 2
            let phase = CGFloat.random(in: 0...(2 * .pi))
            let points = (0..<n).map { i -> CGPoint in
                let a = phase + CGFloat(i) * 2 * .pi / CGFloat(n) + jitter(0.16)
                return c + polar(a, radius * (i.isMultiple(of: 2) ? .random(in: 0.92...1.38) : .random(in: 0.6...0.74)))
            }
            let mid = { (i: Int) in (points[i % n] + points[(i + 1) % n]) * 0.5 }
            path.move(to: mid(n - 1))
            for i in 0..<n { path.addQuadCurve(to: mid(i), control: points[i]) }
            path.closeSubpath()
            for i in stride(from: 0, to: n, by: 2) { path.addPath(circle(radius * 0.15, at: c + (points[i] - c) * 0.82)) }
        }
        func scatter(_ n: Int, from start: CGFloat) {
            for i in 0..<n {
                drops.append((start + CGFloat(i) * 2.4 + jitter(0.3), r * .random(in: 1.55...1.95), r * .random(in: 0.1...0.18), false))
            }
        }

        switch variant % 4 {
        case 0:  // Round blot, drops all around.
            body(r, arms: 7 + Int(2 * e))
            scatter(3 + Int(3 * e), from: away)
        case 1:  // Blot with tailed drops thrown to the free side.
            body(r * 0.9, arms: 6)
            for (i, a) in fan(3 + Int((2 * e).rounded()), spread: 1.5 + 0.5 * e).enumerated() {
                drops.append((a + jitter(0.08), r * (i.isMultiple(of: 2) ? 2.1 : 1.65), r * (i.isMultiple(of: 2) ? 0.2 : 0.15), true))
            }
        case 2:  // Double hit: a second, smaller blot beside the first.
            body(r * 0.9, arms: 6)
            body(r * 0.5, arms: 5, at: polar(away + ((variant / 4).isMultiple(of: 2) ? 1.1 : -1.1), r * 1.25))
            scatter(2 + Int(3 * e), from: away + 0.8)
        default:  // Fresh paint that runs down.
            body(r * 0.95, arms: 7)
            let runs = 2 + Int((2 * e).rounded())
            for i in 0..<runs {
                let x = r * (CGFloat(i) + 0.5 - CGFloat(runs) / 2) * 0.48
                let length = r * (i.isMultiple(of: 2) ? 1.75 : 1.25) * .random(in: 0.9...1.1)
                let w = r * 0.13
                path.addPath(CGPath(roundedRect: CGRect(x: x - w, y: -length, width: 2 * w, height: length),
                                    cornerWidth: w, cornerHeight: w, transform: nil))
                path.addPath(circle(w * 1.35, at: CGPoint(x: x, y: -length + w)))
            }
            scatter(1 + Int(2 * e), from: away - 0.5)
        }

        inked(path, fill: paint, in: blot)
        // A wet glint on the side facing up.
        let glint = CGMutablePath()
        glint.addArc(center: .zero, radius: r * 0.42, startAngle: 2.6, endAngle: 1.75, clockwise: true)
        shape(glint, stroke: NSColor.white.withAlphaComponent(0.85), width: max(1.5, r * 0.11), in: blot)
        pop(blot, from: 0.15, over: 1.3, drift: 1.04, hold: 0.6, duration: 0.42)

        for (i, d) in drops.enumerated() {
            let drop = CGMutablePath()
            drop.addPath(circle(d.radius))
            if d.tail {
                // The tail points back at the blot.
                let side = polar(d.angle + .pi / 2, d.radius * 0.9)
                drop.move(to: polar(d.angle + .pi, d.radius * 3))
                drop.addLine(to: side * -1)
                drop.addLine(to: side)
                drop.closeSubpath()
            }
            let layer = inked(drop, fill: paint, width: ink * 0.8, at: centre + polar(d.angle, d.distance))
            fly(layer, duration: 0.4, delay: 0.01 * Double(i))
        }
    }

    /// Glyph outlines of `string`, centred on the origin and shrunk to `maxWidth`.
    func textPath(_ string: String, fontSize: CGFloat, maxWidth: CGFloat) -> CGPath {
        let font = CTFontCreateWithName("Impact" as CFString, fontSize, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [.font: font]))
        let path = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let runFont = unsafeBitCast(CFDictionaryGetValue(CTRunGetAttributes(run),
                Unmanaged.passUnretained(kCTFontAttributeName).toOpaque()), to: CTFont.self)
            let n = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: n)
            var positions = [CGPoint](repeating: .zero, count: n)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &positions)
            for i in 0..<n {
                guard let glyph = CTFontCreatePathForGlyph(runFont, glyphs[i], nil) else { continue }
                path.addPath(glyph, transform: CGAffineTransform(translationX: positions[i].x, y: positions[i].y))
            }
        }
        let box = path.boundingBoxOfPath
        let fit = min(1, maxWidth / max(box.width, 1))
        let t = CGAffineTransform(scaleX: fit, y: fit).translatedBy(x: -box.midX, y: -box.midY)
        return path.copy(using: [t]) ?? path
    }

    // MARK: Ripple: calm rings

    func ripple() {
        let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
        let rings = 1 + Int((3 * e).rounded())
        let r = s * (0.22 + 0.1 * m) * (1 + 0.8 * e)
        let dot = shape(circle(s * 0.06), fill: accent.withAlphaComponent(0.35))
        animate(dot, "opacity", [1, 0], duration: 0.35)
        for i in 0..<rings {
            let ring = shape(circle(r * (1 - 0.15 * CGFloat(i))), stroke: accent, width: max(2, s * 0.035))
            animate(ring, "transform.scale", [0.1, 1], duration: 0.45, delay: 0.07 * Double(i))
            animate(ring, "opacity", [0.95, 0], duration: 0.45, delay: 0.07 * Double(i))
        }
    }
}

private extension CGPath {
    func copy(using transforms: [CGAffineTransform]) -> CGPath? {
        var t = transforms.reduce(CGAffineTransform.identity) { $0.concatenating($1) }
        return copy(using: &t)
    }
}

private func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
private func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
private func * (p: CGPoint, k: CGFloat) -> CGPoint { CGPoint(x: p.x * k, y: p.y * k) }
