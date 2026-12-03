import XCTest
@testable import DRCore

final class CalibrationTests: XCTestCase {
    private let fonts = ["atkinson", "lexend", "literata", "system"]

    private func passage(_ n: Int, words: Int = 100, answer: Int = 0) -> CalibrationPassage {
        CalibrationPassage(id: "p\(n)", text: Array(repeating: "word", count: words).joined(separator: " "),
                           question: "Q\(n)?", options: ["a", "b", "c"], answerIndex: answer)
    }
    private func passages(_ n: Int) -> [CalibrationPassage] { (0..<n).map { passage($0) } }

    // MARK: Passages and generator

    func testPassageWordCountSplitsOnAnyWhitespace() {
        let p = CalibrationPassage(id: "x", text: "  one two\nthree\t\tfour  \n\n five ", question: "q", options: ["a"], answerIndex: 0)
        XCTAssertEqual(p.wordCount, 5)
        XCTAssertEqual(p.id, "x")
        XCTAssertEqual(CalibrationPassage(id: "e", text: "", question: "q", options: [], answerIndex: 0).wordCount, 0)
    }

    func testSplitMix64MatchesTheReferenceSequence() {
        var g = SplitMix64(seed: 0)
        XCTAssertEqual(g.next(), 0xE220_A839_7B1D_CDAF)
        XCTAssertEqual(g.next(), 0x6E78_9E6A_A1B9_65F4)
        XCTAssertEqual(g.next(), 0x06C4_5D18_8009_454F)
        var h = SplitMix64(seed: 12345)
        XCTAssertEqual(h.next(), 0x2211_8258_A9D1_11A0)
        XCTAssertEqual(h.next(), 0x346E_DCE5_F713_F8ED)
    }

    func testBoundedStaysInRangeAndShuffleKeepsEveryElement() {
        var g = SplitMix64(seed: 99)
        for upper in [1, 2, 3, 7, 100] {
            for _ in 0..<200 { let v = g.bounded(upper); XCTAssertTrue((0..<upper).contains(v)) }
        }
        let items = Array(0..<50)
        let s = g.shuffled(items)
        XCTAssertEqual(s.sorted(), items)
        XCTAssertNotEqual(s, items)
        XCTAssertEqual(g.shuffled([Int]()), [])
        XCTAssertEqual(g.shuffled([5]), [5])
    }

    // MARK: Plan

    func testPlanIsDeterministicForASeed() {
        let ps = passages(8)
        XCTAssertEqual(Calibration.plan(fontIds: fonts, passages: ps, seed: 42), Calibration.plan(fontIds: fonts, passages: ps, seed: 42))
        XCTAssertEqual(Calibration.plan(fontIds: fonts, passages: ps, seed: 0), Calibration.plan(fontIds: fonts, passages: ps, seed: 0))
    }

    func testDifferentSeedsGiveDifferentPlans() {
        let ps = passages(8)
        let plans = (UInt64(1)...30).map { Calibration.plan(fontIds: fonts, passages: ps, seed: $0) }
        XCTAssertGreaterThan(Set(plans.map { $0.map { "\($0.fontId):\($0.passageId)" }.joined(separator: ",") }).count, 10)
    }

    func testEachFontExactlyOnceAndPassagesDistinct() {
        let ps = passages(6)
        for seed in UInt64(0)..<40 {
            let plan = Calibration.plan(fontIds: fonts, passages: ps, seed: seed)
            XCTAssertEqual(plan.count, fonts.count)
            XCTAssertEqual(plan.map(\.fontId).sorted(), fonts.sorted(), "seed \(seed)")
            XCTAssertEqual(Set(plan.map(\.passageId)).count, plan.count, "passages repeat at seed \(seed)")
            XCTAssertTrue(plan.allSatisfy { t in ps.contains { $0.id == t.passageId } })
        }
    }

    func testPassagesStayDistinctWhenCountsAreEqual() {
        let ps = passages(4)
        for seed in UInt64(0)..<20 {
            let plan = Calibration.plan(fontIds: fonts, passages: ps, seed: seed)
            XCTAssertEqual(Set(plan.map(\.passageId)), Set(ps.map(\.id)))
        }
    }

    func testTrialOrderIsShuffled() {
        let ps = passages(6)
        var sameAsInput = 0
        var firstFonts = Set<String>()
        for seed in UInt64(0)..<60 {
            let plan = Calibration.plan(fontIds: fonts, passages: ps, seed: seed)
            if plan.map(\.fontId) == fonts { sameAsInput += 1 }
            firstFonts.insert(plan[0].fontId)
        }
        XCTAssertLessThan(sameAsInput, 20, "order should not simply follow the font list")
        XCTAssertEqual(firstFonts.count, fonts.count, "every font can come first")
    }

    func testPassageIsNotConfoundedWithFont() {
        // Across many seeds every font should meet every passage, and none should be stuck with one passage.
        let ps = passages(4)
        var seen: [String: Set<String>] = [:]
        for seed in UInt64(0)..<200 {
            for t in Calibration.plan(fontIds: fonts, passages: ps, seed: seed) {
                seen[t.fontId, default: []].insert(t.passageId)
            }
        }
        for f in fonts { XCTAssertEqual(seen[f]?.count, 4, "\(f) met \(seen[f]?.count ?? 0) passages") }
    }

    func testFewerPassagesThanFontsReusesPassagesButKeepsEachFontOnce() {
        let plan = Calibration.plan(fontIds: fonts, passages: passages(2), seed: 7)
        XCTAssertEqual(plan.map(\.fontId).sorted(), fonts.sorted())
        XCTAssertEqual(Set(plan.map(\.passageId)).count, 2)
        // reuse is balanced: two passages, four fonts -> two each
        XCTAssertEqual(plan.filter { $0.passageId == "p0" }.count, 2)
    }

    func testDegenerateInputs() {
        XCTAssertEqual(Calibration.plan(fontIds: fonts, passages: [], seed: 1), [])
        XCTAssertEqual(Calibration.plan(fontIds: [], passages: passages(3), seed: 1), [])
        let dupFonts = Calibration.plan(fontIds: ["a", "b", "a", "b", "c"], passages: passages(5), seed: 3)
        XCTAssertEqual(dupFonts.map(\.fontId).sorted(), ["a", "b", "c"])
        let dupPassages = Calibration.plan(fontIds: ["a", "b", "c"], passages: [passage(1), passage(1), passage(2), passage(2), passage(3)], seed: 3)
        XCTAssertEqual(Set(dupPassages.map(\.passageId)).count, 3)
    }

    func testPlanDoesNotUseSystemRandomness() {
        // Same seed in separate calls with unrelated work in between must still match.
        let ps = passages(8)
        let a = Calibration.plan(fontIds: fonts, passages: ps, seed: 2026)
        _ = (0..<100).map { _ in Int.random(in: 0..<1000) }
        XCTAssertEqual(Calibration.plan(fontIds: fonts, passages: ps, seed: 2026), a)
    }

    // MARK: wpm and rank

    func testWPM() {
        XCTAssertEqual(Calibration.wpm(words: 120, seconds: 30), 240, accuracy: 1e-9)
        XCTAssertEqual(Calibration.wpm(words: 100, seconds: 60), 100, accuracy: 1e-9)
        XCTAssertEqual(Calibration.wpm(words: 90, seconds: 45), 120, accuracy: 1e-9)
        XCTAssertEqual(Calibration.wpm(words: 100, seconds: 0), 0)
        XCTAssertEqual(Calibration.wpm(words: 100, seconds: -5), 0)
        XCTAssertEqual(Calibration.wpm(words: 0, seconds: 30), 0)
        XCTAssertEqual(Calibration.wpm(words: 100, seconds: .nan), 0)
    }

    func testRankPutsFastestCorrectFirstAndWrongLastWithoutWPM() {
        let ps = [passage(0, words: 100), passage(1, words: 100), passage(2, words: 200), passage(3, words: 100)]
        let results = [
            TrialResult(fontId: "atkinson", passageId: "p0", seconds: 40, correct: true),     // 150 wpm
            TrialResult(fontId: "lexend", passageId: "p1", seconds: 20, correct: false),      // wrong, ignored
            TrialResult(fontId: "literata", passageId: "p2", seconds: 60, correct: true),     // 200 wpm
            TrialResult(fontId: "system", passageId: "p3", seconds: 30, correct: true),       // 200 wpm (tie)
        ]
        let ranked = Calibration.rank(results, passages: ps)
        XCTAssertEqual(ranked.map(\.fontId), ["literata", "system", "atkinson", "lexend"], "tie keeps input order")
        XCTAssertEqual(ranked[0].wpm ?? 0, 200, accuracy: 1e-9)
        XCTAssertEqual(ranked[2].wpm ?? 0, 150, accuracy: 1e-9)
        XCTAssertTrue(ranked[0].correct && ranked[1].correct && ranked[2].correct)
        XCTAssertNil(ranked[3].wpm)
        XCTAssertFalse(ranked[3].correct)
    }

    func testRankUsesEachPassagesOwnWordCount() {
        let ps = [passage(0, words: 50), passage(1, words: 300)]
        let r = Calibration.rank([
            TrialResult(fontId: "a", passageId: "p0", seconds: 30, correct: true),   // 100 wpm
            TrialResult(fontId: "b", passageId: "p1", seconds: 90, correct: true),   // 200 wpm
        ], passages: ps)
        XCTAssertEqual(r.map(\.fontId), ["b", "a"])
        XCTAssertEqual(r[1].wpm ?? 0, 100, accuracy: 1e-9)
    }

    func testRankWithAllWrongOrNothing() {
        XCTAssertEqual(Calibration.rank([], passages: passages(2)), [])
        let wrong = Calibration.rank([TrialResult(fontId: "a", passageId: "p0", seconds: 10, correct: false),
                                      TrialResult(fontId: "b", passageId: "p1", seconds: 10, correct: false)], passages: passages(2))
        XCTAssertEqual(wrong.map(\.fontId), ["a", "b"])
        XCTAssertTrue(wrong.allSatisfy { $0.wpm == nil && !$0.correct })
    }

    func testRankHandlesUnknownPassagesAndBadTimes() {
        let r = Calibration.rank([
            TrialResult(fontId: "ghost", passageId: "nope", seconds: 10, correct: true),
            TrialResult(fontId: "zero", passageId: "p0", seconds: 0, correct: true),
            TrialResult(fontId: "ok", passageId: "p0", seconds: 30, correct: true),
        ], passages: passages(1))
        XCTAssertEqual(r.map(\.fontId), ["ok", "zero", "ghost"])
        XCTAssertNil(r[2].wpm)
        XCTAssertFalse(r[2].correct, "an unknown passage cannot count as a timed correct answer")
        XCTAssertEqual(r[1].wpm, 0)
    }

    func testRankDoesNotMutateOrDropResults() {
        let ps = passages(4)
        let results = (0..<4).map { TrialResult(fontId: fonts[$0], passageId: "p\($0)", seconds: Double(20 + $0 * 7), correct: $0 != 2) }
        XCTAssertEqual(Calibration.rank(results, passages: ps).count, 4)
    }

    func testEndToEndPlanThenRank() {
        let ps = passages(6)
        let plan = Calibration.plan(fontIds: fonts, passages: ps, seed: 11)
        let results = plan.enumerated().map { i, t in TrialResult(fontId: t.fontId, passageId: t.passageId, seconds: 30 + Double(i) * 5, correct: true) }
        let ranked = Calibration.rank(results, passages: ps)
        XCTAssertEqual(ranked.count, 4)
        XCTAssertEqual(ranked.first?.fontId, plan.first?.fontId, "shortest time wins")
        XCTAssertEqual(ranked.compactMap(\.wpm), ranked.compactMap(\.wpm).sorted(by: >))
    }

    // MARK: Caveat

    func testCaveatIsOneHonestSentence() {
        let c = Calibration.caveat
        XCTAssertFalse(c.isEmpty)
        XCTAssertTrue(c.hasSuffix("."))
        XCTAssertFalse(c.contains("\n"))
        for sep in [". ", "! ", "? "] { XCTAssertFalse(c.contains(sep), "more than one sentence: \(c)") }
        XCTAssertEqual(c.filter { ".!?".contains($0) }.count, 1)
        XCTAssertTrue(c.lowercased().contains("noisy"))
        XCTAssertTrue(c.lowercased().contains("again"))
        let lower = c.lowercased()
        for banned in ["cure", "treat", "diagnos", "prove", "best font"] { XCTAssertFalse(lower.contains(banned), banned) }
    }
}
