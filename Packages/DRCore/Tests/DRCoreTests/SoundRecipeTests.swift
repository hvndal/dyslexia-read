import XCTest
@testable import DRCore

final class SoundRecipeTests: XCTestCase {
    /// A lower rate keeps the debug build quick; the shapes are the same.
    private let rate = 16_000.0

    private func rms<S: Sequence>(_ x: S) -> Double where S.Element == Float {
        var sum = 0.0, n = 0
        for v in x { sum += Double(v) * Double(v); n += 1 }
        return (sum / Double(max(n, 1))).squareRoot()
    }

    func testIdsAndPlus() {
        XCTAssertEqual(StudySound.allCases.map(\.rawValue),
                       ["white", "pink", "brown", "green", "rain", "stream", "waves", "wind", "fan", "train", "night", "pulse"])
        XCTAssertEqual(StudySound.allCases.filter { !$0.isPlus }.map(\.rawValue), ["white", "pink", "brown", "green"])
        XCTAssertTrue(SoundRecipe.isPlus("rain"))
        XCTAssertFalse(SoundRecipe.isPlus("brown"))
        XCTAssertFalse(SoundRecipe.isPlus(""))
        XCTAssertNil(SoundRecipe.loop(id: "thunder", sampleRate: 8_000))
        XCTAssertEqual(SoundRecipe.loop(id: "white", sampleRate: 8_000), SoundRecipe.loop(.white, sampleRate: 8_000))
    }

    func testEveryLoopIsLevelCentredAndJoinsWithoutAClick() {
        var levels: [Double] = []
        for sound in StudySound.allCases {
            let x = SoundRecipe.loop(sound, sampleRate: rate, seed: 7)
            let name = sound.rawValue
            XCTAssertEqual(x.count, Int(SoundRecipe.seconds(for: sound) * rate), name)
            XCTAssertTrue((20...40).contains(SoundRecipe.seconds(for: sound)), name)
            XCTAssertTrue(x.allSatisfy { $0.isFinite && abs($0) <= 0.9 }, name)
            XCTAssertLessThan(abs(x.reduce(0.0) { $0 + Double($1) } / Double(x.count)), 0.001, name)
            levels.append(20 * log10(rms(x)))

            var steps = (1..<x.count).map { abs(x[$0] - x[$0 - 1]) }
            steps.sort()
            XCTAssertLessThanOrEqual(abs(x[0] - x[x.count - 1]), steps[steps.count * 999 / 1000], name)
            // No bump or hole in loudness at the join either (waves and wind swell by design, so compare loosely).
            let edge = Int(rate / 10)
            let ratio = rms(x.suffix(edge)) / rms(x.prefix(edge))
            XCTAssertTrue((0.5...2).contains(ratio), "\(name) \(ratio)")
        }
        XCTAssertLessThan(levels.max()! - levels.min()!, 1, "within 1 dB of each other")
    }

    func testTheSameSeedGivesTheSameSoundAndAnotherSeedDoesNot() {
        for sound in StudySound.allCases {
            let a = SoundRecipe.loop(sound, sampleRate: 8_000, seed: 3)
            XCTAssertEqual(a, SoundRecipe.loop(sound, sampleRate: 8_000, seed: 3), sound.rawValue)
            XCTAssertNotEqual(a, SoundRecipe.loop(sound, sampleRate: 8_000, seed: .max), sound.rawValue)
        }
    }

    /// Share of the energy that changes fast from one sample to the next is a plain measure of sharpness.
    func testOnlyWhiteNoiseIsSharp() {
        func sharpness(_ x: [Float]) -> Double {
            rms((1..<x.count).map { x[$0] - x[$0 - 1] }) / rms(x)
        }
        XCTAssertGreaterThan(sharpness(SoundRecipe.loop(.white, sampleRate: 44_100)), 1.3)
        for sound in [StudySound.brown, .rain, .stream, .waves, .wind, .fan, .train, .night, .pulse] {
            XCTAssertLessThan(sharpness(SoundRecipe.loop(sound, sampleRate: 44_100)), 0.55, sound.rawValue)
        }
    }

    func testWavesLastBetweenSevenAndElevenSecondsAndDiffer() {
        var random = SeededRandom(seed: 9)
        let periods = SoundRecipe.wavePeriods(seconds: SoundRecipe.seconds(for: .waves), random: &random)
        XCTAssertEqual(periods.reduce(0, +), 36, accuracy: 0.001)
        XCTAssertTrue(periods.allSatisfy { (7...11).contains($0) })
        XCTAssertEqual(Set(periods).count, periods.count)
    }

    func testAbsurdSampleRates() {
        XCTAssertEqual(SoundRecipe.loop(.white, sampleRate: -5).count, 20 * 8_000)
        XCTAssertEqual(SoundRecipe.loop(.white, sampleRate: 0).count, 20 * 8_000)
        XCTAssertEqual(SoundRecipe.loop(.white, sampleRate: 1e12).count, 20 * 96_000)
        XCTAssertEqual(SoundRecipe.loop(.white, sampleRate: .nan).count, 20 * 44_100)
        XCTAssertEqual(SoundRecipe.chime(sampleRate: .infinity).count, Int(1.2 * 44_100))
    }

    func testChimeIsOneSoftTone() {
        let x = SoundRecipe.chime()
        XCTAssertEqual(x.count, 52_920)
        XCTAssertEqual(x.first, 0)
        XCTAssertLessThan(abs(x.last!), 0.0001)
        XCTAssertTrue(x.allSatisfy { abs($0) <= 0.5 })
        XCTAssertGreaterThan(rms(x), 0.03)
    }
}
