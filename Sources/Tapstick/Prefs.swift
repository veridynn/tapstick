import AppKit
import Combine

enum StickColor: String, CaseIterable, Identifiable {
    case auto, black, white
    var id: String { rawValue }
    var title: String { self == .auto ? "Match system" : rawValue.capitalized }

    /// Light stick in dark mode, dark stick in light mode.
    var resolved: NSColor {
        switch self {
        case .black: .black
        case .white: .white
        case .auto: NSApplication.shared.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .white : .black
        }
    }
}

/// What makes taps bigger: how many come in a row, or how fast they come.
enum Escalation: String, CaseIterable, Identifiable {
    case count, speed
    var id: String { rawValue }
    var title: String { self == .count ? "Taps in a row" : "Click speed" }
}

final class Prefs: ObservableObject {
    static let shared = Prefs()
    private let defaults = UserDefaults.standard

    @Published var pointer: PointerKind { didSet { defaults.set(pointer.rawValue, forKey: "pointer") } }
    /// The glove's tap style; the arrow always ripples.
    @Published var gloveStyle: TapStyle { didSet { defaults.set(gloveStyle.rawValue, forKey: "gloveStyle") } }
    /// Height of the pointer (without stick) in points, before the pointer's own size factor.
    @Published var size: Double { didSet { defaults.set(size, forKey: "handSize") } }
    /// Stick length as a multiple of `size`.
    @Published var stickLength: Double { didSet { defaults.set(stickLength, forKey: "stickLength") } }
    // Try-out choices for comparing variants; removed once picked.
    @Published var motion: Int { didSet { defaults.set(motion, forKey: "motion") } }
    /// A `TapSound` raw value, or empty for the tap style's own sound.
    @Published var soundOverride: String { didSet { defaults.set(soundOverride, forKey: "soundOverride") } }
    @Published var escalation: Escalation { didSet { defaults.set(escalation.rawValue, forKey: "escalation") } }
    /// Per-pointer colour overrides as hex, keyed by pointer.
    @Published var colors: [String: String] { didSet { defaults.set(colors, forKey: "colors") } }
    @Published var stickColor: StickColor { didSet { defaults.set(stickColor.rawValue, forKey: "stickColor") } }
    /// 0 = polite, 1 = wild.
    @Published var mood: Double { didSet { defaults.set(mood, forKey: "mood") } }
    @Published var flashes: Bool { didSet { defaults.set(flashes, forKey: "flashes") } }
    @Published var soundOn: Bool { didSet { defaults.set(soundOn, forKey: "soundOn") } }
    @Published var volume: Double { didSet { defaults.set(volume, forKey: "volume") } }
    @Published var lastEnabled: Bool { didSet { defaults.set(lastEnabled, forKey: "lastEnabled") } }
    /// Shows or hides the pointer.
    @Published var shortcut: HotKeys.Shortcut {
        didSet { defaults.set(try? JSONEncoder().encode(shortcut), forKey: "shortcut") }
    }

    private init() {
        // Settings saved before the bundle ID changed from local.tapstick.app come along once.
        if let id = Bundle.main.bundleIdentifier, defaults.persistentDomain(forName: id) == nil,
           let old = defaults.persistentDomain(forName: "local.tapstick.app") {
            defaults.setPersistentDomain(old, forName: id)
        }
        defaults.register(defaults: [
            "pointer": PointerKind.glove.rawValue,
            "gloveStyle": TapStyle.toon.rawValue,
            "handSize": 48.0,
            "stickLength": 3.0,
            "motion": 2,
            "soundOverride": "",
            "escalation": Escalation.count.rawValue,
            "stickColor": StickColor.auto.rawValue,
            "mood": 0.5,
            "flashes": true,
            "soundOn": true,
            "volume": 0.6,
            "lastEnabled": false,
        ])
        pointer = PointerKind(rawValue: defaults.string(forKey: "pointer") ?? "") ?? .glove
        gloveStyle = TapStyle(rawValue: defaults.string(forKey: "gloveStyle") ?? "") ?? .toon
        size = defaults.double(forKey: "handSize")
        stickLength = defaults.double(forKey: "stickLength")
        motion = defaults.integer(forKey: "motion")
        soundOverride = defaults.string(forKey: "soundOverride") ?? ""
        escalation = Escalation(rawValue: defaults.string(forKey: "escalation") ?? "") ?? .count
        colors = defaults.dictionary(forKey: "colors") as? [String: String] ?? [:]
        stickColor = StickColor(rawValue: defaults.string(forKey: "stickColor") ?? "") ?? .auto
        mood = defaults.double(forKey: "mood")
        flashes = defaults.bool(forKey: "flashes")
        soundOn = defaults.bool(forKey: "soundOn")
        volume = defaults.double(forKey: "volume")
        lastEnabled = defaults.bool(forKey: "lastEnabled")
        shortcut = defaults.data(forKey: "shortcut")
            .flatMap { try? JSONDecoder().decode(HotKeys.Shortcut.self, from: $0) } ?? .standard
    }

    var style: TapStyle { pointer.styles.isEmpty ? .ripple : gloveStyle }

    var sound: TapSound { TapSound(rawValue: soundOverride) ?? style.sound }

    func color(for pointer: PointerKind) -> NSColor {
        colors[pointer.rawValue].flatMap(NSColor.init(hex:)) ?? pointer.defaultColor
    }
}

extension NSColor {
    convenience init?(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(rgb: v)
    }

    var hexString: String {
        let c = usingColorSpace(.sRGB) ?? .white
        return String(format: "#%02X%02X%02X",
                      Int(round(c.redComponent * 255)),
                      Int(round(c.greenComponent * 255)),
                      Int(round(c.blueComponent * 255)))
    }
}
