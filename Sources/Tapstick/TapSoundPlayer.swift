import AVFoundation

/// Tap sounds, synthesized per tap so pitch and level can vary a little each time.
enum TapSound: String, CaseIterable {
    case knock, boing, punch, tok, slap, thock, boop, snap

    static let sampleRate = 44_100.0

    var length: Double {
        switch self {
        case .knock: 0.11
        case .tok: 0.10
        case .punch: 0.18
        case .boing: 0.2
        case .slap: 0.09
        case .thock: 0.07
        case .boop: 0.12
        case .snap: 0.06
        }
    }

    /// Mono samples peaking at -6 dBFS. `pitch` scales every frequency.
    func samples(pitch: Double) -> [Float] {
        let rate = Self.sampleRate
        let n = Int(rate * length)
        var out = [Float](repeating: 0, count: n)
        var noise = Noise()
        var band = Biquad.bandpass(low: 1200 * pitch, high: 3500 * pitch)
        var phase = [Double](repeating: 0, count: 4)

        func osc(_ i: Int, _ hz: Double) -> Double {
            phase[i] += 2 * .pi * hz * pitch / rate
            return sin(phase[i])
        }

        switch self {
        case .knock, .tok:
            // Modal synthesis: damped wood modes plus a short filtered click.
            let modes: [(Double, Double, Double)] = self == .knock
                ? [(180, 0.40, 0.022), (410, 0.28, 0.016), (930, 0.14, 0.008), (1750, 0.06, 0.004)]
                : [(880, 0.5, 0.014), (2433, 0.22, 0.007), (4756, 0.08, 0.003)]
            if self == .tok { band = .bandpass(low: 2000 * pitch, high: 6000 * pitch) }
            let (clickGain, clickTau) = self == .knock ? (0.12, 0.0025) : (0.15, 0.0015)
            for i in 0..<n {
                let t = Double(i) / rate
                var v = 0.0
                for (k, mode) in modes.enumerated() { v += osc(k, mode.0) * mode.1 * exp(-t / mode.2) }
                v += band.process(noise.next()) * clickGain * 8 * exp(-t / clickTau)
                out[i] = Float(v)
            }
        case .boing:
            // A twangy spring: rising pitch with a fast, fading wobble.
            for i in 0..<n {
                let t = Double(i) / rate
                let wobble = 1 + 0.16 * sin(2 * .pi * 24 * t) * exp(-t / 0.15)
                let hz = 210 * (1 + 0.35 * t / length) * wobble
                let tone = osc(0, hz) + 0.35 * osc(1, hz * 2) + 0.12 * osc(2, hz * 3)
                out[i] = Float(tone * exp(-t / 0.09) + noise.next() * 0.1 * exp(-t / 0.002))
            }
        case .punch:
            // Low thump with a dull body and a short crack on top.
            var body = Biquad.lowpass(900 * pitch)
            band = .bandpass(low: 2000 * pitch, high: 5000 * pitch)
            for i in 0..<n {
                let t = Double(i) / rate
                let thump = osc(0, 55 + 95 * exp(-t / 0.025)) * exp(-t / 0.06)
                let hit = body.process(noise.next()) * 2.5 * exp(-t / 0.03)
                let crack = band.process(noise.next()) * 3 * exp(-t / 0.004)
                out[i] = Float(thump + 0.7 * hit + 0.35 * crack)
            }
        case .slap:
            // Glove on glass: a broadband smack, a noisy slap and a short body that sags in pitch.
            var smack = Biquad.bandpass(low: 2500 * pitch, high: 7000 * pitch)
            var flesh = Biquad.bandpass(low: 350 * pitch, high: 1100 * pitch)
            band = .bandpass(low: 1400 * pitch, high: 3200 * pitch)
            for i in 0..<n {
                let t = Double(i) / rate
                let sag = 1 + 0.3 * exp(-t / 0.006)
                let body = osc(0, 215 * sag) * exp(-t / 0.015) + 0.6 * osc(1, 330 * sag) * exp(-t / 0.009)
                let hiss = noise.next()
                let slap = flesh.process(hiss) * 2 * exp(-t / 0.009) + band.process(hiss) * 3.2 * exp(-t / 0.006)
                out[i] = Float(tanh(0.8 * (0.8 * body + slap + smack.process(noise.next()) * 0.8 * exp(-t / 0.0012))))
            }
        case .thock:
            // A lubed key bottoming out: a short thump that drops in pitch under a dull click, nothing bright.
            var click = Biquad.lowpass(1200 * pitch)
            band = .bandpass(low: 500 * pitch, high: 1200 * pitch)
            for i in 0..<n {
                let t = Double(i) / rate
                let body = osc(0, 170 * (1 + 0.8 * exp(-t / 0.007))) * exp(-t / 0.010) + 0.3 * osc(1, 420) * exp(-t / 0.005)
                let hiss = noise.next()
                out[i] = Float(tanh(0.9 * (0.8 * body + click.process(hiss) * 0.8 * exp(-t / 0.0025) + band.process(hiss) * 4.5 * exp(-t / 0.004))))
            }
        case .boop:
            // Toy bonk: a round tone that drops an octave in a blink.
            for i in 0..<n {
                let t = Double(i) / rate
                let hz = 300 * (1 + exp(-t / 0.018))
                let tone = osc(0, hz) + 0.22 * osc(1, hz * 2) + 0.06 * osc(2, hz * 3)
                out[i] = Float(tone * exp(-t / 0.022) + band.process(noise.next()) * 0.8 * exp(-t / 0.002))
            }
        case .snap:
            // A tiny woodblock tick: two quick high modes, an airy click and a hint of body.
            var click = Biquad.highpass(5000 * pitch)
            for i in 0..<n {
                let t = Double(i) / rate
                let wood = 0.5 * osc(0, 1480) * exp(-t / 0.009) + 0.3 * osc(1, 2290) * exp(-t / 0.004)
                    + 0.1 * osc(2, 5600) * exp(-t / 0.0015) + 0.3 * osc(3, 430) * exp(-t / 0.007)
                out[i] = Float(wood + click.process(noise.next()) * 1.1 * exp(-t / 0.0008))
            }
        }

        // Short raised-cosine fade in and fade out.
        let fadeIn = Int(rate * 0.001), fadeOut = Int(rate * 0.01)
        for i in 0..<min(fadeIn, n) { out[i] *= Float(0.5 - 0.5 * cos(.pi * Double(i) / Double(fadeIn))) }
        for i in 0..<min(fadeOut, n) { out[n - 1 - i] *= Float(0.5 - 0.5 * cos(.pi * Double(i) / Double(fadeOut))) }
        // Match loudness (the loudest 20 ms at -16 dBFS RMS), not peaks, so sounds compare
        // fairly; peaks stay below -1 dBFS.
        let window = max(1, min(Int(rate * 0.02), n))
        var sum: Float = 0, loudest: Float = 1e-12
        for i in 0..<n {
            sum += out[i] * out[i]
            if i >= window { sum -= out[i - window] * out[i - window] }
            loudest = max(loudest, sum)
        }
        let rms = (loudest / Float(window)).squareRoot()
        let peak = max(out.map(abs).max() ?? 1, 1e-6)
        let gain = min(0.158 / rms, 0.89 / peak)
        return out.map { $0 * gain }
    }
}

private struct Noise {
    mutating func next() -> Double { Double.random(in: -1...1) }
}

/// RBJ biquad filter.
private struct Biquad {
    var b0, b1, b2, a1, a2: Double
    var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

    static func bandpass(low: Double, high: Double) -> Biquad {
        let f0 = sqrt(low * high), q = f0 / (high - low)
        let w = 2 * .pi * f0 / TapSound.sampleRate, alpha = sin(w) / (2 * q), a0 = 1 + alpha
        return Biquad(b0: alpha / a0, b1: 0, b2: -alpha / a0, a1: -2 * cos(w) / a0, a2: (1 - alpha) / a0)
    }

    static func highpass(_ f0: Double) -> Biquad {
        let w = 2 * .pi * f0 / TapSound.sampleRate, alpha = sin(w) / (2 * 0.707), a0 = 1 + alpha, c = cos(w)
        return Biquad(b0: (1 + c) / 2 / a0, b1: -(1 + c) / a0, b2: (1 + c) / 2 / a0, a1: -2 * c / a0, a2: (1 - alpha) / a0)
    }

    static func lowpass(_ f0: Double) -> Biquad {
        let w = 2 * .pi * f0 / TapSound.sampleRate, alpha = sin(w) / (2 * 0.707), a0 = 1 + alpha, c = cos(w)
        return Biquad(b0: (1 - c) / 2 / a0, b1: (1 - c) / a0, b2: (1 - c) / 2 / a0, a1: -2 * c / a0, a2: (1 - alpha) / a0)
    }

    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1; x1 = x; y2 = y1; y1 = y
        return y
    }
}

/// Plays tap sounds. The audio engine only runs while taps happen.
final class TapSoundPlayer {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: TapSound.sampleRate, channels: 1)!
    private var idleStop: DispatchWorkItem?

    init() {
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
    }

    private var primed: [(buffer: AVAudioPCMBuffer, gain: Float)] = []

    /// Prepares a tap sound at the click, so the engine already runs when the pointer hits.
    /// A harder tap (`intensity` 0…1) is a little higher and louder; every tap varies by
    /// about ±3 % in pitch and ±1.5 dB in level so repeats don't sound mechanical.
    func prime(_ sound: TapSound, volume: Float, intensity: CGFloat) {
        let pitch = (1 + 0.12 * Double(intensity)) * .random(in: 0.97...1.03)
        let gain = volume * pow(10, .random(in: -1.5...1.5) / 20) * Float(0.85 + 0.15 * intensity)
        let samples = sound.samples(pitch: pitch)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
        buffer.frameLength = buffer.frameCapacity
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        if !engine.isRunning {
            do { try engine.start() } catch { return }
        }
        primed.append((buffer, gain))
        keepAlive()
    }

    /// Plays the oldest primed sound, when the pointer hits the screen.
    func fire() {
        guard !primed.isEmpty else { return }
        let (buffer, gain) = primed.removeFirst()
        node.volume = min(1, gain)
        node.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !node.isPlaying { node.play() }
        keepAlive()
    }

    func cancel() { primed.removeAll() }

    private func keepAlive() {
        idleStop?.cancel()
        let stop = DispatchWorkItem { [weak self] in
            self?.node.stop()
            self?.engine.stop()
        }
        idleStop = stop
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: stop)
    }

    /// Writes one WAV per sound: four calm taps, then a fast escalating burst.
    static func export(to dir: String) -> Bool {
        let format = AVAudioFormat(standardFormatWithSampleRate: TapSound.sampleRate, channels: 1)!
        for sound in TapSound.allCases {
            var track: [Float] = []
            func tap(_ pitch: Double, gap: Double) {
                let s = sound.samples(pitch: pitch)
                track += s + [Float](repeating: 0, count: max(0, Int(TapSound.sampleRate * gap) - s.count))
            }
            for _ in 0..<4 { tap(.random(in: 0.97...1.03), gap: 0.5) }
            for k in 0..<8 { tap((1 + 0.12 * Double(k) / 7) * .random(in: 0.97...1.03), gap: 0.13) }
            let url = URL(fileURLWithPath: dir).appendingPathComponent("\(sound.rawValue).wav")
            guard let file = try? AVAudioFile(forWriting: url, settings: format.settings),
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(track.count)) else { return false }
            buffer.frameLength = buffer.frameCapacity
            track.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: track.count) }
            guard (try? file.write(from: buffer)) != nil else { return false }
            let peak = track.map(abs).max() ?? 0
            print("\(sound.rawValue): \(Int(sound.length * 1000)) ms per tap, peak \(String(format: "%.1f", 20 * log10(peak))) dBFS")
        }
        return true
    }
}
