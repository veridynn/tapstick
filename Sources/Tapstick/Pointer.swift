import AppKit

/// The two pointers. The glove offers several tap styles; the arrow has one.
enum PointerKind: String, CaseIterable, Identifiable {
    case glove, arrow
    var id: String { rawValue }

    var title: String { self == .glove ? "Glove" : "Big Arrow" }
    var art: Art { self == .glove ? .handChunky : .arrow }
    var hasStick: Bool { self == .glove }
    /// Rotation so the pointer aims up-left like a system cursor.
    var tilt: CGFloat { 25 * .pi / 180 }
    /// Relative to the size setting; the arrow is meant to be big.
    var sizeFactor: CGFloat { self == .arrow ? 1.3 : 1 }
    var styles: [TapStyle] { self == .glove ? [.toon, .classic, .comic, .splat] : [] }

    var defaultColor: NSColor {
        NSColor(rgb: art.parts.first(where: \.tint)?.fill ?? 0xFFFFFF)
    }
}

/// A tap effect and its sound, chosen together.
enum TapStyle: String, CaseIterable, Identifiable {
    case toon, classic, comic, splat, ripple
    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    var blurb: String {
        switch self {
        case .toon: "Puff of smoke, spinning stars, boing."
        case .classic: "Impact ring and speed lines, wooden knock."
        case .comic: "Halftone burst with POW!, BAM!, KA-POW!, punch."
        case .splat: "Paint blots and flying drops, punch."
        case .ripple: "Calm ripples, soft tok."
        }
    }

    var sound: TapSound {
        switch self {
        case .toon: .boing
        case .classic: .knock
        case .comic, .splat: .punch
        case .ripple: .tok
        }
    }
}
