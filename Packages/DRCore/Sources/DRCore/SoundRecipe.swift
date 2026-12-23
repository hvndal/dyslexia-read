import Foundation

// Quiet sounds for study (CONTRACT-R5 section 2.8), worked out from noise and simple tones: no recordings, no licences.
// A loop is seamless by construction: the noise bed is made a little too long and its tail is crossfaded into its
// head with equal power; drops, beats and chirps wrap around the end; every slow swell repeats exactly once a loop.

/// The sounds, in the order they are offered. Raw values are stored, so they never change.
public enum StudySound: String, CaseIterable, Codable, Identifiable, Sendable {
    case white, pink, brown, green, rain, stream, waves, wind, fan, train, night, pulse

    public var id: String { rawValue }

    /// The four plain noises are free.
    public var isPlus: Bool {
        switch self {
        case .white, .pink, .brown, .green: return false
        case .rain, .stream, .waves, .wind, .fan, .train, .night, .pulse: return true
        }
    }
}

public enum SoundRecipe {
    public static let defaultSampleRate: Double = 44_100
    public static let sampleRateRange: ClosedRange<Double> = 8_000...96_000
    /// Loudness every loop is brought to.
    static let targetRMS = 0.11
    static let peakLimit = 0.9
    /// Length of the crossfade at the join, in seconds.
    static let fadeSeconds = 1.0

    /// False for the free noises, and for an id that names no sound.
    public static func isPlus(_ id: String) -> Bool { StudySound(rawValue: id)?.isPlus ?? false }

    public static func seconds(for sound: StudySound) -> Double {
        switch sound {
        case .white, .pink, .brown, .green, .fan, .pulse: return 20
        case .rain, .stream, .train, .night: return 30
        case .waves: return 36
        case .wind: return 40
        }
    }

    /// One mono loop, to be played over and over. The same sound, rate and seed give the same samples. A rate outside
    /// `sampleRateRange` is pulled into it. Takes well under 2 s when optimised; make it off the main thread.
    public static func loop(_ sound: StudySound, sampleRate: Double = defaultSampleRate, seed: UInt64 = 1) -> [Float] {
        let rate = safe(sampleRate)
        var maker = Maker(rate: rate, count: Int(seconds(for: sound) * rate), seed: seed)
        return finish(maker.make(sound))
    }

    /// `loop` for a stored id; nil when the id names no sound.
    public static func loop(id: String, sampleRate: Double = defaultSampleRate, seed: UInt64 = 1) -> [Float]? {
        StudySound(rawValue: id).map { loop($0, sampleRate: sampleRate, seed: seed) }
    }

    /// One soft tone of 1.2 seconds that starts and ends in silence.
    public static func chime(sampleRate: Double = defaultSampleRate) -> [Float] {
        let rate = safe(sampleRate)
        let count = Int(1.2 * rate)
        return (0..<count).map { i in
            let t = Double(i) / rate
            let attack = t < 0.04 ? 0.5 - 0.5 * cos(.pi * t / 0.04) : 1
            let release = t > 0.9 ? 0.5 + 0.5 * cos(.pi * min(1, (t - 0.9) / (Double(count - 1) / rate - 0.9))) : 1
            let tone = sin(2 * .pi * 523.25 * t) + 0.3 * sin(2 * .pi * 784.88 * t) * exp(-t * 2)
                + 0.12 * sin(2 * .pi * 1046.5 * t) * exp(-t * 4)
            return Float(0.3 * attack * release * exp(-t * 2.6) * tone)
        }
    }

    /// How long each of the four waves of a loop lasts: all different, between 7 and 11 seconds for the 36 s loop.
    static func wavePeriods(seconds: Double, random: inout SeededRandom) -> [Double] {
        var offsets = [-1.6, -0.6, 0.7, 1.5]
        offsets.shuffle(using: &random)
        return offsets.map { seconds / 4 + $0 }
    }

    private static func safe(_ rate: Double) -> Double {
        guard rate.isFinite else { return defaultSampleRate }
        return min(max(rate, sampleRateRange.lowerBound), sampleRateRange.upperBound)
    }

    /// No offset, the common loudness, and no peak above the limit (rare peaks are rounded off softly).
    private static func finish(_ input: [Double]) -> [Float] {
        var x = input
        let knee = 0.55
        let room = 0.33
        for _ in 0..<4 {
            level(&x)
            var peaked = false
            for i in x.indices {
                let v = x[i]
                let m = abs(v)
                if m > knee {
                    peaked = true
                    let soft = knee + room * tanh((m - knee) / room)
                    x[i] = v < 0 ? -soft : soft
                }
            }
            if !peaked { break }
        }
        level(&x)
        return x.map { Float(min(max($0, -peakLimit), peakLimit)) }
    }

    private static func level(_ x: inout [Double]) {
        guard !x.isEmpty else { return }
        var sum = 0.0
        for v in x { sum += v }
        let mean = sum / Double(x.count)
        var squares = 0.0
        for i in x.indices {
            x[i] -= mean
            squares += x[i] * x[i]
        }
        let rms = (squares / Double(x.count)).squareRoot()
        guard rms > 0 else { return }
        let gain = targetRMS / rms
        for i in x.indices { x[i] *= gain }
    }
}

// MARK: - Building blocks

/// Second-order filter (the usual cookbook shapes).
private struct Biquad {
    var b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
    var z1 = 0.0, z2 = 0.0

    enum Shape { case low, high, band }

    init(_ shape: Shape, _ frequency: Double, _ q: Double, rate: Double) {
        set(shape, frequency, q, rate: rate)
    }

    mutating func set(_ shape: Shape, _ frequency: Double, _ q: Double, rate: Double) {
        let w = 2 * .pi * min(frequency, rate * 0.45) / rate
        let alpha = sin(w) / (2 * q)
        let c = cos(w)
        let a0 = 1 + alpha
        switch shape {
        case .low: (b0, b1, b2) = ((1 - c) / 2 / a0, (1 - c) / a0, (1 - c) / 2 / a0)
        case .high: (b0, b1, b2) = ((1 + c) / 2 / a0, -(1 + c) / a0, (1 + c) / 2 / a0)
        case .band: (b0, b1, b2) = (alpha / a0, 0, -alpha / a0)
        }
        a1 = -2 * c / a0
        a2 = (1 - alpha) / a0
    }

    @inline(__always) mutating func run(_ x: Double) -> Double {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }
}

/// A slow random curve that comes back to where it started after one loop.
private struct Swell {
    let points: [Double]
    let count: Int

    init(_ steps: Int, _ low: Double, _ high: Double, count: Int, random: inout SeededRandom) {
        points = (0..<max(steps, 2)).map { _ in random.between(low, high) }
        self.count = count
    }

    func callAsFunction(_ i: Int) -> Double {
        let p = Double(i % count) / Double(count) * Double(points.count)
        let k = Int(p)
        let f = 0.5 - 0.5 * cos(.pi * (p - Double(k)))
        let a = points[k % points.count]
        return a + (points[(k + 1) % points.count] - a) * f
    }
}

private struct Noise {
    var random: SeededRandom
    var p0 = 0.0, p1 = 0.0, p2 = 0.0, p3 = 0.0, p4 = 0.0, p5 = 0.0, p6 = 0.0
    var walk = 0.0

    init(_ seed: UInt64) { random = SeededRandom(seed: seed) }

    /// Close to a bell curve with a spread of 1; three draws from one random number.
    @inline(__always) mutating func white() -> Double {
        let r = random.next()
        let sum = Int(r & 0x1F_FFFF) + Int((r >> 21) & 0x1F_FFFF) + Int((r >> 42) & 0x1F_FFFF)
        return Double(sum) * (2.0 / 2_097_152) - 3
    }

    /// Paul Kellet's pink filter.
    @inline(__always) mutating func pink() -> Double {
        let w = white()
        p0 = 0.99886 * p0 + w * 0.0555179
        p1 = 0.99332 * p1 + w * 0.0750759
        p2 = 0.96900 * p2 + w * 0.1538520
        p3 = 0.86650 * p3 + w * 0.3104856
        p4 = 0.55000 * p4 + w * 0.5329522
        p5 = -0.7616 * p5 - w * 0.0168980
        let out = p0 + p1 + p2 + p3 + p4 + p5 + p6 + w * 0.5362
        p6 = w * 0.115926
        return out * 0.3
    }

    /// Brown: a leaky running sum. `leak` near 1 keeps more of the deep end.
    @inline(__always) mutating func brown(_ leak: Double) -> Double {
        walk = walk * leak + white() * (1 - leak * leak).squareRoot()
        return walk
    }
}

private struct Maker {
    let rate: Double
    let count: Int
    var random: SeededRandom
    var noise: Noise

    init(rate: Double, count: Int, seed: UInt64) {
        self.rate = rate
        self.count = count
        random = SeededRandom(seed: seed &+ 0x5EED)
        noise = Noise(seed)
    }

    mutating func make(_ sound: StudySound) -> [Double] {
        switch sound {
        case .white: return bed { n, _ in n.white() }
        case .pink:
            var high = Biquad(.high, 30, 0.7, rate: rate)
            return bed { n, _ in high.run(n.pink()) }
        case .brown:
            var high = Biquad(.high, 30, 0.7, rate: rate)
            var low = Biquad(.low, 3_000, 0.6, rate: rate)
            let leak = exp(-2 * .pi * 100 / rate)
            return bed { n, _ in low.run(high.run(n.brown(leak))) }
        case .green:
            var band = Biquad(.band, 500, 0.55, rate: rate)
            var low = Biquad(.low, 4_000, 0.7, rate: rate)
            return bed { n, _ in low.run(band.run(n.white()) + 0.12 * n.pink()) }
        case .rain: return rain()
        case .stream: return stream()
        case .waves: return waves()
        case .wind: return wind()
        case .fan: return fan()
        case .train: return train()
        case .night: return night()
        case .pulse: return pulse()
        }
    }

    /// Continuous noise, made `fade` samples too long; the extra tail is crossfaded into the head with equal power, so
    /// the sample after the last one is the one that would have come next. `shape` gets the position inside the loop.
    private mutating func bed(_ shape: (inout Noise, Int) -> Double) -> [Double] {
        let fade = Int(SoundRecipe.fadeSeconds * rate)
        // Let the filters settle before anything is kept.
        for i in 0..<Int(rate / 2) { _ = shape(&noise, i) }
        var out = [Double](repeating: 0, count: count)
        for i in 0..<count { out[i] = shape(&noise, i) }
        for i in 0..<fade {
            let angle = Double(i) / Double(fade) * .pi / 2
            out[i] = out[i] * sin(angle) + shape(&noise, i) * cos(angle)
        }
        return out
    }

    private func spread(_ x: [Double]) -> Double {
        var squares = 0.0
        for v in x { squares += v * v }
        return (squares / Double(max(x.count, 1))).squareRoot()
    }

    /// A short tone that fades in, dies away and may glide in pitch, written around the end of the loop.
    private func grain(into x: inout [Double], at start: Int, frequency: Double, glide: Double = 1,
                       attack: Double, decay: Double, level: Double) {
        let length = Int((attack + decay * 5) * rate)
        let rise = max(1, Int(attack * rate))
        let fall = exp(-1 / (decay * rate))
        let bend = pow(glide, 1 / Double(max(length, 1)))
        var phase = 0.0
        var step = 2 * .pi * min(frequency, rate * 0.45) / rate
        var envelope = level
        var k = (start % count + count) % count
        for i in 0..<length {
            var gain = envelope
            if i < rise { gain *= 0.5 - 0.5 * cos(.pi * Double(i) / Double(rise)) } else { envelope *= fall }
            // The last part goes to exactly nothing.
            if i > length * 3 / 4 { gain *= Double(length - 1 - i) / Double(length - length * 3 / 4) }
            x[k] += gain * sin(phase)
            phase += step
            step *= bend
            k += 1
            if k == count { k = 0 }
        }
    }

    private mutating func rain() -> [Double] {
        var high = Biquad(.high, 500, 0.7, rate: rate)
        var low = Biquad(.low, 3_800, 0.7, rate: rate)
        var low2 = Biquad(.low, 6_000, 0.7, rate: rate)
        let swell = Swell(9, 0.75, 1.15, count: count, random: &random)
        var x = bed { n, i in low2.run(low.run(high.run(n.pink()))) * swell(i) }
        let unit = spread(x)
        let seconds = Double(count) / rate
        // Many small drops close by and a few heavier ones.
        for _ in 0..<Int(seconds * 45) {
            let u = random.unit()
            grain(into: &x, at: Int(random.unit() * Double(count)), frequency: random.between(1_400, 3_800), glide: 0.7,
                  attack: 0.001, decay: random.between(0.0015, 0.006), level: unit * (0.35 + 2.4 * u * u * u))
        }
        for _ in 0..<Int(seconds * 5) {
            grain(into: &x, at: Int(random.unit() * Double(count)), frequency: random.between(550, 1_100), glide: 0.6,
                  attack: 0.002, decay: random.between(0.006, 0.014), level: unit * random.between(0.5, 1.8))
        }
        return x
    }

    private mutating func stream() -> [Double] {
        let rate = self.rate
        var body = Biquad(.band, 450, 0.8, rate: rate)
        var babble = Biquad(.band, 900, 2.5, rate: rate)
        var splash = Biquad(.band, 1_900, 2.0, rate: rate)
        var low = Biquad(.low, 4_000, 0.7, rate: rate)
        let a = Swell(95, 0.4, 1.5, count: count, random: &random)
        let b = Swell(131, 0.1, 1.2, count: count, random: &random)
        let pitch = Swell(61, 650, 1_250, count: count, random: &random)
        var x = bed { n, i in
            if i & 63 == 0 { babble.set(.band, pitch(i), 2.5, rate: rate) }
            let w = n.pink()
            return low.run(body.run(w) + a(i) * babble.run(w) + 0.6 * b(i) * splash.run(w))
        }
        let unit = spread(x)
        // Bubbles: short notes that rise.
        for _ in 0..<Int(Double(count) / rate * 22) {
            let u = random.unit()
            grain(into: &x, at: Int(random.unit() * Double(count)), frequency: random.between(350, 1_300),
                  glide: random.between(1.3, 2.1), attack: 0.004, decay: random.between(0.006, 0.022),
                  level: unit * (0.25 + 1.3 * u * u))
        }
        return x
    }

    private mutating func waves() -> [Double] {
        var envelope = [Double](repeating: 0, count: count)
        var start = Int(random.unit() * Double(count))
        for period in SoundRecipe.wavePeriods(seconds: Double(count) / rate, random: &random) {
            let length = Int((period * rate).rounded())
            let height = random.between(0.75, 1.0)
            let crest = random.between(0.38, 0.5)
            for i in 0..<length {
                let p = Double(i) / Double(length)
                // Builds slowly, breaks, and runs back more slowly still.
                let shape = p < crest ? 0.5 - 0.5 * cos(.pi * p / crest) : 0.5 + 0.5 * cos(.pi * (p - crest) / (1 - crest))
                envelope[(start + i) % count] = height * shape * shape
            }
            start += length
        }
        var deep = Biquad(.low, 450, 0.7, rate: rate)
        var foam = Biquad(.low, 2_600, 0.6, rate: rate)
        var foamHigh = Biquad(.high, 500, 0.7, rate: rate)
        var deepHigh = Biquad(.high, 40, 0.7, rate: rate)
        let leak = exp(-2 * .pi * 60 / rate)
        return bed { n, i in
            let e = envelope[i]
            let under = deepHigh.run(deep.run(n.brown(leak)))
            let top = foamHigh.run(foam.run(n.pink()))
            return under * (0.2 + 0.8 * e) + top * (0.06 + 1.5 * e * e)
        }
    }

    private mutating func wind() -> [Double] {
        let rate = self.rate
        let pitch = Swell(9, 220, 750, count: count, random: &random)
        let gust = Swell(13, 0.35, 1.2, count: count, random: &random)
        let whistle = Swell(17, 0.0, 0.5, count: count, random: &random)
        var body = Biquad(.low, 400, 1.4, rate: rate)
        var voice = Biquad(.band, 600, 6, rate: rate)
        var top = Biquad(.low, 2_500, 0.7, rate: rate)
        var high = Biquad(.high, 60, 0.7, rate: rate)
        return bed { n, i in
            if i & 63 == 0 {
                let f = pitch(i)
                body.set(.low, f, 1.4, rate: rate)
                voice.set(.band, f * 1.5, 6, rate: rate)
            }
            let w = n.pink()
            let g = gust(i)
            return top.run(high.run(body.run(w) + whistle(i) * g * voice.run(w))) * g
        }
    }

    private mutating func fan() -> [Double] {
        var low = Biquad(.low, 900, 0.6, rate: rate)
        var low2 = Biquad(.low, 2_500, 0.7, rate: rate)
        var high = Biquad(.high, 60, 0.7, rate: rate)
        var x = bed { n, _ in low2.run(low.run(high.run(n.pink()))) }
        let unit = spread(x)
        // Whole numbers of turns in a loop, so the hum and the blades join up too.
        let seconds = Double(count) / rate
        let blades = (17 * seconds).rounded()
        let hum = (110 * seconds).rounded()
        for i in 0..<count {
            let t = Double(i) / Double(count) * 2 * .pi
            x[i] = x[i] * (1 + 0.07 * sin(t * blades)) + unit * (0.22 * sin(t * hum) + 0.09 * sin(t * hum * 2))
        }
        return x
    }

    private mutating func train() -> [Double] {
        var low = Biquad(.low, 340, 0.7, rate: rate)
        var mid = Biquad(.low, 800, 0.7, rate: rate)
        var high = Biquad(.high, 35, 0.7, rate: rate)
        let sway = Swell(11, 0.8, 1.15, count: count, random: &random)
        let leak = exp(-2 * .pi * 90 / rate)
        var x = bed { n, i in (high.run(low.run(n.brown(leak))) + 0.35 * mid.run(n.pink())) * sway(i) }
        let unit = spread(x)
        // A soft double beat over the rail joints, evenly spaced around the loop.
        var click = [Double](repeating: 0, count: Int(0.09 * rate))
        var tone = Biquad(.band, 380, 1.2, rate: rate)
        var muffle = Biquad(.low, 900, 0.7, rate: rate)
        for i in click.indices {
            let t = Double(i) / rate
            let rise = t < 0.006 ? t / 0.006 : 1
            let end = Double(click.count - 1 - i) / Double(click.count)
            click[i] = muffle.run(tone.run(noise.white())) * rise * exp(-t / 0.022) * end
        }
        let clickPeak = click.reduce(0) { max($0, abs($1)) }
        let beats = Int((Double(count) / rate / 1.25).rounded())
        for b in 0..<beats {
            let at = Int((Double(b) + 0.3) / Double(beats) * Double(count))
            let strength = random.between(0.8, 1.1)
            for (delay, weight) in [(0.0, 1.0), (0.17, 0.75)] {
                let start = at + Int(delay * rate)
                grain(into: &x, at: start, frequency: 110, glide: 0.8, attack: 0.008, decay: 0.045,
                      level: unit * 2.0 * strength * weight)
                let gain = unit * 2.2 * strength * weight / max(clickPeak, 1e-9)
                for i in click.indices { x[(start + i) % count] += click[i] * gain }
            }
        }
        return x
    }

    private mutating func night() -> [Double] {
        var low = Biquad(.low, 500, 0.6, rate: rate)
        var high = Biquad(.high, 50, 0.7, rate: rate)
        let breeze = Swell(7, 0.7, 1.15, count: count, random: &random)
        var x = bed { n, i in low.run(high.run(n.pink())) * breeze(i) }
        let unit = spread(x)
        // Three crickets far off, each with its own pitch and pace; a chirp is three or four quick pulses.
        for (pitch, pace, loud) in [(4_300.0, 0.9, 0.16), (3_900.0, 1.4, 0.11), (4_750.0, 2.1, 0.07)] {
            let chirps = Int((Double(count) / rate / pace).rounded())
            let pulses = 3 + Int(random.next() % 2)
            let offset = random.unit()
            let near = Swell(5, 0.3, 1.0, count: count, random: &random)
            for c in 0..<chirps {
                let at = Int((Double(c) + offset + random.between(-0.06, 0.06)) / Double(chirps) * Double(count))
                let wrapped = (at % count + count) % count
                for p in 0..<pulses {
                    grain(into: &x, at: wrapped + Int(Double(p) * 0.034 * rate), frequency: pitch,
                          attack: 0.006, decay: 0.005, level: unit * loud * near(wrapped))
                }
            }
        }
        return x
    }

    private mutating func pulse() -> [Double] {
        var low = Biquad(.low, 600, 0.6, rate: rate)
        var high = Biquad(.high, 45, 0.7, rate: rate)
        var x = bed { n, _ in low.run(high.run(n.pink())) }
        let unit = spread(x)
        let seconds = Double(count) / rate
        // One breath of sound a second, with a low note under it; both fit the loop a whole number of times.
        let beats = seconds.rounded()
        let tone = (110 * seconds).rounded()
        for i in 0..<count {
            let t = Double(i) / Double(count) * 2 * .pi
            let lift = 0.5 - 0.5 * cos(t * beats)
            x[i] = x[i] * (0.45 + 0.75 * lift * lift) + unit * 0.55 * lift * lift * lift * sin(t * tone)
        }
        return x
    }
}
