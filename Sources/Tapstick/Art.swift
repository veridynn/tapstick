import AppKit

/// A pointer drawing from `Art/*.svg` (see `scripts/gen-art.swift`), in SVG canvas units, y down.
struct Art {
    struct Part {
        let d: String
        let fill: UInt32?
        let stroke: UInt32?
        let width: CGFloat
        /// The main fill, which the user may recolour.
        let tint: Bool
    }

    /// Fingertip, where clicks land.
    let hotspot: CGPoint
    /// Where a stick attaches, if the drawing has one.
    let wrist: CGPoint?
    let parts: [Part]

    /// Converts canvas points to y-up points with the hotspot at the origin, scaled by `unit`.
    func transform(unit: CGFloat) -> CGAffineTransform {
        CGAffineTransform(a: unit, b: 0, c: 0, d: -unit, tx: -hotspot.x * unit, ty: hotspot.y * unit)
    }

    func path(_ part: Part, unit: CGFloat) -> CGPath {
        var t = transform(unit: unit)
        return Art.parse(part.d).copy(using: &t) ?? CGMutablePath()
    }

    /// Distance from the hotspot to the lowest drawn point, in canvas units.
    var height: CGFloat {
        let bottom = parts.map { Art.parse($0.d).boundingBoxOfPath.maxY + $0.width / 2 }.max() ?? hotspot.y
        return bottom - hotspot.y
    }

    /// Parses absolute M, L, C and Z commands, which is all the art uses.
    static func parse(_ d: String) -> CGPath {
        let path = CGMutablePath()
        var numbers: [CGFloat] = []
        var command: Character = "M"

        func flush() {
            var i = 0
            func pt() -> CGPoint { defer { i += 2 }; return CGPoint(x: numbers[i], y: numbers[i + 1]) }
            switch command {
            case "M":
                guard numbers.count >= 2 else { break }
                path.move(to: pt())
                while i + 1 < numbers.count { path.addLine(to: pt()) }
            case "L":
                while i + 1 < numbers.count { path.addLine(to: pt()) }
            case "C":
                while i + 5 < numbers.count {
                    let c1 = pt(), c2 = pt()
                    path.addCurve(to: pt(), control1: c1, control2: c2)
                }
            default:
                break
            }
            numbers.removeAll()
        }

        var token = ""
        for ch in d + " " {
            if ch.isLetter {
                if !token.isEmpty { numbers.append(CGFloat(Double(token) ?? 0)); token = "" }
                flush()
                command = ch
                if ch == "Z" { path.closeSubpath() }
            } else if ch == " " || ch == "," || (ch == "-" && !token.isEmpty && token.last != "e") {
                if !token.isEmpty { numbers.append(CGFloat(Double(token) ?? 0)) }
                token = ch == "-" ? "-" : ""
            } else {
                token.append(ch)
            }
        }
        flush()
        return path
    }
}

extension NSColor {
    convenience init(rgb: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255, alpha: alpha)
    }
}
