import CoreGraphics
import Foundation

/// How a tap moves: the pointer lifts off the screen, smacks down, then settles.
struct MotionPreset: Identifiable {
    let id: Int
    let name: String
    /// Phase lengths in seconds. Lift plus strike is how long a click waits for its hit.
    var lift, strike, settle: Double
    /// Radians a soft tap swings back around a point down the stick at the top of the lift.
    var swing: CGFloat
    /// Extra scale of a soft tap at the top of the lift, as if closer to the viewer.
    var grow: CGFloat
    /// Scale at a medium tap's impact; below 1 squashes into the screen. Harder taps squash more.
    var press: CGFloat
    /// How far the settle springs past rest scale.
    var overshoot: CGFloat
    /// Hard taps hop off the screen once more during the settle.
    var rebound: Bool
    /// How much bigger the hardest tap is than a soft one (0.5 = half again as big).
    var boost: CGFloat

    static let all: [MotionPreset] = [
        MotionPreset(id: 1, name: "Flick", lift: 0.05, strike: 0.035, settle: 0.15,
                     swing: 0.1, grow: 0.08, press: 0.95, overshoot: 0.04, rebound: false, boost: 0.9),
        MotionPreset(id: 2, name: "Smack", lift: 0.065, strike: 0.045, settle: 0.21,
                     swing: 0.11, grow: 0.18, press: 0.9, overshoot: 0.07, rebound: false, boost: 0.7),
        MotionPreset(id: 3, name: "Peck", lift: 0.04, strike: 0.03, settle: 0.12,
                     swing: 0.02, grow: 0.07, press: 0.96, overshoot: 0.01, rebound: false, boost: 1),
        MotionPreset(id: 4, name: "Whack", lift: 0.1, strike: 0.05, settle: 0.28,
                     swing: 0.19, grow: 0.23, press: 0.86, overshoot: 0.08, rebound: true, boost: 0.6),
    ]

    static func preset(_ id: Int) -> MotionPreset { all.first { $0.id == id } ?? all[0] }
}

/// The pointer's pose during a tap. `lift` (0…1) drives the shadow.
struct TapPose: Equatable {
    var swing: CGFloat = 0
    var scale: CGFloat = 1
    var lift: CGFloat = 0
    static let rest = TapPose()
}

/// Steps a tap through lift, strike and settle. Times are in seconds; the pose is a pure
/// function of the time passed to `step`, so a filmstrip can be rendered offline.
final class TapMotion {
    enum Phase { case idle, lift, strike, settle }

    var preset: MotionPreset
    /// 0 = polite, 1 = wild.
    var mood: CGFloat = 0.5
    private(set) var phase = Phase.idle
    private var phaseStart: Double = 0
    private var from = TapPose.rest
    private var top = TapPose.rest
    private var intensity: CGFloat = 0
    private var queued: [CGFloat] = []
    /// Hits found while handling a click, reported by the next `step`.
    private var carried: [CGFloat] = []
    private var pose = TapPose.rest

    init(preset: MotionPreset) { self.preset = preset }

    var isIdle: Bool { phase == .idle && queued.isEmpty }

    /// Starts a tap. `intensity` (0…1) grows with click speed or count.
    /// A click while lifting smacks down at once, so fast clicking never lags.
    func trigger(intensity: CGFloat, at time: Double) {
        // A hit that lands between the last frame and this click must still be reported.
        carried += step(to: time).strikes
        switch phase {
        case .idle, .settle: begin(intensity, at: time)
        case .lift: enterStrike(at: time); queued.append(intensity)
        case .strike: queued.append(intensity)
        }
    }

    /// Advances to `time`. Returns the pose and the intensities of taps that hit the screen.
    func step(to time: Double) -> (pose: TapPose, strikes: [CGFloat]) {
        var strikes = carried
        carried = []
        while true {
            let t = time - phaseStart
            switch phase {
            case .idle:
                pose = .rest
                return (pose, strikes)
            case .lift:
                let u = t / preset.lift
                if u >= 1 { enterStrike(at: phaseStart + preset.lift, reachedTop: true); continue }
                pose = mix(from, top, easeOut(u))
                return (pose, strikes)
            case .strike:
                let u = t / preset.strike
                if u >= 1 {
                    let end = phaseStart + preset.strike
                    strikes.append(intensity)
                    pose = impact
                    if queued.isEmpty {
                        phase = .settle
                        phaseStart = end
                    } else {
                        begin(queued.removeFirst(), at: end)
                    }
                    continue
                }
                pose = mix(from, impact, easeIn(u))
                return (pose, strikes)
            case .settle:
                let u = t / preset.settle
                if u >= 1 { phase = .idle; continue }
                let scale = settleScale(u)
                // Past rest scale the hand is off the screen again, so the shadow follows.
                pose = TapPose(swing: 0, scale: scale, lift: min(1, max(0, scale - 1) * 4))
                return (pose, strikes)
            }
        }
    }

    /// Caps for the wildest mood and hardest tap, so the pointer never leaves its place.
    private static let maxSwing: CGFloat = 25 * .pi / 180
    private static let maxGrow: CGFloat = 0.5
    /// The grow at which the shadow is fully lifted.
    private static let fullLift: CGFloat = 0.45

    private var impact: TapPose {
        TapPose(swing: 0, scale: 1 - (1 - preset.press) * (0.8 + 0.4 * intensity), lift: 0)
    }

    private func begin(_ intensity: CGFloat, at time: Double) {
        self.intensity = min(max(intensity, 0), 1)
        let amount = (0.8 + 0.4 * min(max(mood, 0), 1)) * (1 + preset.boost * self.intensity)
        let grow = min(preset.grow * amount, Self.maxGrow)
        from = pose
        top = TapPose(swing: min(preset.swing * amount, Self.maxSwing), scale: 1 + grow, lift: min(1, grow / Self.fullLift))
        phase = .lift
        phaseStart = time
    }

    private func enterStrike(at time: Double, reachedTop: Bool = false) {
        from = reachedTop ? top : pose
        phase = .strike
        phaseStart = time
    }

    /// The squash sticks for a moment, then lets go; on top rides a damped ring that pops
    /// past rest, dips once and is gone. A rebound makes the pop a hop and the dip a second pat.
    private func settleScale(_ u: Double) -> CGFloat {
        let hopping = preset.rebound && intensity > 0.6
        let decay = hopping ? 2.0 : 3.0
        // Warped time starts the ring slowly, so the pop peaks about a third of the way in.
        let w = u * u.squareRoot()
        let ring = sin(3 * .pi * w) * exp(-decay * w) * (1 - u) / (exp(-decay / 6) * 0.7)
        let r = min(u / 0.3, 1)
        let release = r * r * (3 - 2 * r)
        let hop = preset.overshoot * (hopping ? 2.2 : 1)
        return 1 - (1 - impact.scale) * CGFloat(1 - release) + hop * CGFloat(ring)
    }

    private func mix(_ a: TapPose, _ b: TapPose, _ k: Double) -> TapPose {
        let k = CGFloat(k)
        return TapPose(swing: a.swing + (b.swing - a.swing) * k, scale: a.scale + (b.scale - a.scale) * k,
                       lift: a.lift + (b.lift - a.lift) * k)
    }

    private func easeOut(_ u: Double) -> Double { let c = 1 - min(max(u, 0), 1); return 1 - c * c }
    private func easeIn(_ u: Double) -> Double { let c = min(max(u, 0), 1); return c * c }
}

/// The stick is held from below the screen, to the lower right of the pointer, and that
/// hand lags a little behind the mouse, so the pointer leans as it moves.
struct StickGrip {
    private var gripX: CGFloat?
    /// How long the holding hand takes to catch up, in seconds.
    let lag: CGFloat = 0.12
    let maxTilt: CGFloat = 70 * .pi / 180

    mutating func reset() { gripX = nil }

    /// Tilt in radians (positive leans the pointer left) for a mouse at `point` inside `screen`,
    /// both in screen-local points with y up.
    mutating func tilt(for point: CGPoint, in screen: CGSize, dt: Double) -> CGFloat {
        let target = min(max(point.x + 0.25 * screen.width, 0.1 * screen.width), 1.05 * screen.width)
        let k = 1 - exp(-CGFloat(min(max(dt, 0), 1.0 / 30)) / lag)
        gripX = gripX.map { $0 + (target - $0) * k } ?? target
        let below = point.y + 0.15 * screen.height
        return min(max(atan2(gripX! - point.x, below), -maxTilt), maxTilt)
    }

    /// Whether the holding hand has caught up with a mouse at `point`.
    func isSettled(for point: CGPoint, in screen: CGSize) -> Bool {
        let target = min(max(point.x + 0.25 * screen.width, 0.1 * screen.width), 1.05 * screen.width)
        return gripX.map { abs($0 - target) < 0.5 } ?? true
    }
}
