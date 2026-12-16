import AppKit
import Combine
import QuartzCore

/// Swaps the system cursor for the drawn pointer: one click-through overlay
/// window per display, display-link-driven tracking, and a hidden system cursor.
/// The background cursor-hiding approach follows Quiet Pointer (MIT, quietapps).
final class CursorController {
    static let shared = CursorController()

    private(set) var isEnabled = false { didSet { onChange?() } }
    var onChange: (() -> Void)?

    private let prefs = Prefs.shared
    private let pointer = PointerLayer()
    private let sound = TapSoundPlayer()
    private let rate = TapRate()
    private let motion = TapMotion(preset: MotionPreset.preset(Prefs.shared.motion))
    private var grip = StickGrip()
    /// Clicks whose pointer has not hit the screen yet, oldest first.
    private var pendingTaps: [PendingTap] = []
    private var lastTick: CFTimeInterval = 0
    private var effects: [CALayer] = []
    private var appearanceObserver: NSKeyValueObservation?
    private var overlays: [OverlayWindow] = []
    private weak var activeOverlay: OverlayWindow?
    private var monitors: [Any] = []
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var cancellable: AnyCancellable?
    private var displayLink: CADisplayLink?
    private var maintenance: Timer?
    private var lastMouse = NSPoint(x: CGFloat.infinity, y: .infinity)
    private var lastActivity: TimeInterval = 0

    private init() {
        rebuildPointer()
        // DispatchQueue.main also runs while a menu is tracking, unlike RunLoop.main.
        cancellable = prefs.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.rebuildPointer() }
        // The stick follows light and dark mode when set to match the system.
        appearanceObserver = NSApplication.shared.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { self?.rebuildPointer() }
        }
    }

    func toggle() { isEnabled ? disable() : enable() }

    func enable() {
        guard !isEnabled else { return }
        isEnabled = true
        prefs.lastEnabled = true
        rebuildOverlays()
        installMonitors()
        observe()
        startMaintenance()
        moveToMouse()
        CursorVisibility.hide()
    }

    func disable() {
        prefs.lastEnabled = false
        shutdown()
    }

    /// Removes the pointer without remembering it as the user's choice (app quit).
    func shutdown() {
        guard isEnabled else { return }
        isEnabled = false
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        observers.forEach { $0.0.removeObserver($0.1) }
        observers.removeAll()
        maintenance?.invalidate()
        maintenance = nil
        pendingTaps.removeAll()
        sound.cancel()
        pointer.apply(.rest)
        displayLink?.invalidate()
        displayLink = nil
        pointer.removeFromSuperlayer()
        activeOverlay = nil
        overlays.forEach { $0.orderOut(nil) }
        overlays.removeAll()
        CursorVisibility.show()
    }

    private struct PendingTap {
        let point: CGPoint
        weak var host: CALayer?
        let count: Int
        let intensity: CGFloat
        let hasSound: Bool
    }

    /// Starts a tap at the current mouse position. The pointer lifts first; the effect
    /// and the sound come when it hits the screen (`strike`).
    func poke() {
        guard isEnabled else { return }
        moveToMouse()
        CursorVisibility.reassert(force: true)  // apps reset their cursor on click
        let (count, energy) = rate.register()
        let intensity = prefs.escalation == .count ? min(1, CGFloat(count - 1) / 3) : energy
        if prefs.soundOn { sound.prime(prefs.sound, volume: Float(prefs.volume), intensity: intensity) }
        pendingTaps.append(PendingTap(point: pointer.position, host: pointer.superlayer, count: count,
                                      intensity: intensity, hasSound: prefs.soundOn))
        motion.preset = MotionPreset.preset(prefs.motion)
        motion.mood = CGFloat(prefs.mood)
        motion.trigger(intensity: intensity, at: CACurrentMediaTime())
        wake()
    }

    private func strike() {
        guard !pendingTaps.isEmpty else { return }
        let tap = pendingTaps.removeFirst()
        if tap.hasSound { sound.fire() }
        if prefs.flashes, let host = tap.host { showEffect(tap, in: host) }
    }

    /// Effects stay where the click landed, below the pointer.
    private func showEffect(_ tap: PendingTap, in host: CALayer) {
        let effect = TapEffect.make(.init(style: prefs.style, size: prefs.size, energy: tap.intensity,
                                          mood: CGFloat(prefs.mood), count: tap.count, scale: pointer.contentsScale,
                                          away: pointer.tilt + .pi / 2))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        effect.layer.position = tap.point
        if pointer.superlayer === host { host.insertSublayer(effect.layer, below: pointer) } else { host.addSublayer(effect.layer) }
        CATransaction.commit()
        effect.play()
        effects.removeAll { $0.superlayer == nil }
        effects.append(effect.layer)
        while effects.count > 8 { effects.removeFirst().removeFromSuperlayer() }
    }

    // MARK: - Pointer and windows

    private func rebuildPointer() {
        let scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        pointer.rebuild(pointer: prefs.pointer, size: prefs.size, color: prefs.color(for: prefs.pointer),
                        stick: prefs.stickColor.resolved, stickLength: prefs.stickLength, scale: scale)
    }

    private func rebuildOverlays() {
        pointer.removeFromSuperlayer()
        activeOverlay = nil
        overlays.forEach { $0.orderOut(nil) }
        overlays = NSScreen.screens.map { screen in
            let window = OverlayWindow(frame: screen.frame)
            window.orderFrontRegardless()
            return window
        }
    }

    private func moveToMouse() {
        lastMouse = NSEvent.mouseLocation
        move(to: lastMouse)
    }

    private func move(to mouse: NSPoint) {
        guard let window = overlays.first(where: { NSPointInRect(mouse, $0.frame) }) ?? overlays.first,
              let host = window.contentView?.layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if window !== activeOverlay {
            activeOverlay = window
            grip.reset()
            host.addSublayer(pointer)
            retargetDisplayLink(to: window)
        }
        pointer.position = CGPoint(x: mouse.x - window.frame.minX, y: mouse.y - window.frame.minY)
        CATransaction.commit()
    }

    // MARK: - Tracking

    private func installMonitors() {
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        let wake: (NSEvent) -> Void = { [weak self] _ in self?.wake() }
        let tap: (NSEvent) -> Void = { [weak self] _ in self?.poke() }
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: moves, handler: wake),
            NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: tap),
            NSEvent.addLocalMonitorForEvents(matching: moves) { wake($0); return $0 },
            NSEvent.addLocalMonitorForEvents(matching: clicks) { tap($0); return $0 },
        ].compactMap { $0 }
    }

    private func wake() {
        lastActivity = ProcessInfo.processInfo.systemUptime
        displayLink?.isPaused = false
    }

    /// Once per screen refresh: follow the mouse, lean the stick, play the tap.
    /// Pauses after a second of stillness once the tap and the lean have settled.
    @objc private func tick(_ link: CADisplayLink) {
        let mouse = NSEvent.mouseLocation
        let now = ProcessInfo.processInfo.systemUptime
        let time = CACurrentMediaTime()
        let dt = lastTick == 0 ? 0 : time - lastTick
        lastTick = time
        let moved = mouse != lastMouse
        if moved {
            lastMouse = mouse
            lastActivity = now
            move(to: mouse)
            CursorVisibility.reassert()
        }
        let leanSettled = lean(dt: dt)
        let (pose, strikes) = motion.step(to: time)
        pointer.apply(pose)
        strikes.forEach { _ in strike() }
        if motion.isIdle, !pendingTaps.isEmpty {
            // Every click has hit by now; anything left would pin later effects to old spots.
            pendingTaps.removeAll()
            sound.cancel()
        }
        if !moved, now - lastActivity > 1, motion.isIdle, leanSettled {
            link.isPaused = true
            lastTick = 0
        }
    }

    /// Leans a pointer on a stick as if held from below the screen. Returns whether it has settled.
    private func lean(dt: CFTimeInterval) -> Bool {
        guard prefs.pointer.hasStick, let frame = activeOverlay?.frame else { return true }
        let local = CGPoint(x: lastMouse.x - frame.minX, y: lastMouse.y - frame.minY)
        pointer.tilt = grip.tilt(for: local, in: frame.size, dt: dt)
        return grip.isSettled(for: local, in: frame.size)
    }

    private func retargetDisplayLink(to window: NSWindow) {
        displayLink?.invalidate()
        guard let screen = window.screen ?? NSScreen.main else { return }
        let link = screen.displayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func observe() {
        let center = NotificationCenter.default
        observers.append((center, center.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, self.isEnabled else { return }
            self.rebuildOverlays()
            self.rebuildPointer()
            self.moveToMouse()
            CursorVisibility.reassert(force: true)
        }))
        let workspace = NSWorkspace.shared.notificationCenter
        observers.append((workspace, workspace.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { _ in CursorVisibility.reassert(force: true) }))
    }

    /// Backstop: re-hide a cursor some app re-showed while the mouse was idle.
    private func startMaintenance() {
        var ticks = 0
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self, self.isEnabled else { return }
            if self.displayLink?.isPaused == true, NSEvent.mouseLocation != self.lastMouse { self.wake() }
            ticks += 1
            CursorVisibility.reassert(force: ticks % 16 == 0)
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        maintenance = timer
    }
}

/// Transparent, click-through window above everything on one display.
final class OverlayWindow: NSWindow {
    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        contentView = NSView()
        contentView?.wantsLayer = true
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Turns click timing into an energy level: sustained fast clicking rises to 1,
/// a single double-click or slow steady clicking stays near 0.
final class TapRate {
    private var count = 0
    private var series = 0
    private var last: TimeInterval = -.infinity
    private var interval: TimeInterval = 0.9

    /// `count` is the number of taps in a row; a pause over half a second starts again.
    func register(at now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> (count: Int, energy: CGFloat) {
        let gap = now - last
        last = now
        series = gap < 0.5 ? series + 1 : 1
        guard gap < 0.9 else {
            count = 1
            interval = 0.9
            return (series, 0)
        }
        count += 1
        interval = interval * 0.5 + gap * 0.5
        let speed = min(1, max(0, (1 / interval - 1.5) / 4.5))   // 1.5 clicks/s → 0, 6 → 1
        let ramp = min(1, CGFloat(count - 1) / 4)
        return (series, CGFloat(speed) * ramp)
    }
}

/// Hides the system cursor even while another app is frontmost.
enum CursorVisibility {
    private static var hidden = false
    private static var hideCount = 0
    private static var backgroundAllowed = false
    private static let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)

    /// `CGCursorIsVisible` is deprecated without replacement; resolved at runtime.
    private static let isVisible: (() -> Bool)? = {
        guard let sym = dlsym(rtldDefault, "CGCursorIsVisible") else { return nil }
        let fn = unsafeBitCast(sym, to: (@convention(c) () -> boolean_t).self)
        return { fn() != 0 }
    }()

    static func hide() {
        allowBackgroundChanges()
        guard !hidden else { return }
        hidden = true
        reassert(force: true)
    }

    static func show() {
        guard hidden else { return }
        hidden = false
        for _ in 0..<(hideCount + 2) {
            CGDisplayShowCursor(CGMainDisplayID())
            if isVisible?() == true { break }
        }
        hideCount = 0
    }

    /// Hiding is reference-counted, so only hide again when the cursor is visible.
    static func reassert(force: Bool = false) {
        guard hidden else { return }
        if !force, let isVisible, !isVisible() { return }
        CGDisplayHideCursor(CGMainDisplayID())
        hideCount += 1
    }

    /// macOS ignores cursor changes from background apps unless the window-server
    /// connection sets the private `SetsCursorInBackground` property.
    private static func allowBackgroundChanges() {
        guard !backgroundAllowed,
              let main = dlsym(rtldDefault, "CGSMainConnectionID"),
              let set = dlsym(rtldDefault, "CGSSetConnectionProperty") else { return }
        typealias MainFn = @convention(c) () -> Int32
        typealias SetFn = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        let cid = unsafeBitCast(main, to: MainFn.self)()
        _ = unsafeBitCast(set, to: SetFn.self)(cid, cid, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
        backgroundAllowed = true
    }
}
