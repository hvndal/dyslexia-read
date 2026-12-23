import XCTest
@testable import DRCore

final class CompareTests: XCTestCase {
    private let texts = ["a", "b", "c", "d", "e"]

    func testPlanIsBalancedAndSeeded() {
        var firsts = Set<Int>()
        for seed in 0..<300 as Range<UInt64> {
            let plan = ComparePlan.make(texts: texts, seed: seed)
            XCTAssertEqual(plan.count, 5)
            let a = plan.filter(\.firstIsA).count
            XCTAssertTrue(a == 2 || a == 3)
            firsts.insert(a)
            XCTAssertEqual(plan, ComparePlan.make(texts: texts, seed: seed))
            XCTAssertEqual(Set(plan.map(\.text)).count, 5, "all five texts used")
        }
        XCTAssertEqual(firsts, [2, 3])
        XCTAssertNotEqual(ComparePlan.make(texts: texts, seed: 1), ComparePlan.make(texts: texts, seed: 2))
    }

    func testNeverTheSameTextTwiceInARow() {
        for seed in 0..<300 as Range<UInt64> {
            for list in [["a", "b"], ["a", "b", "c"], ["a", "a", "b"]] {
                let plan = ComparePlan.make(texts: list, rounds: 12, seed: seed)
                XCTAssertFalse(zip(plan, plan.dropFirst()).contains { $0.text == $1.text })
            }
        }
    }

    func testEdges() {
        XCTAssertEqual(ComparePlan.make(texts: [], seed: 1), [])
        XCTAssertEqual(ComparePlan.make(texts: ["", ""], seed: 1), [])
        XCTAssertEqual(ComparePlan.make(texts: ["x"], seed: 1).map(\.text), ["x", "x", "x", "x", "x"])
        XCTAssertEqual(ComparePlan.make(texts: texts, rounds: 0, seed: 1), [])
        XCTAssertEqual(ComparePlan.make(texts: texts, rounds: -3, seed: 1), [])
        XCTAssertEqual(ComparePlan.make(texts: texts, rounds: .max, seed: .max).count, 100)
        XCTAssertEqual(ComparePlan.make(texts: ["\u{1F600}", String(repeating: "é ", count: 10_000)], seed: 0).count, 5)
    }

    func testCountingAnswersAndWinner() {
        let rounds = [true, false, true, false, true].map { CompareRound(text: "t", firstIsA: $0) }
        let r = CompareResult(topic: .letters, a: "atkinson", b: "lexend", rounds: rounds,
                              answers: [.first, .second, .second, .same, .first], date: Date(timeIntervalSince1970: 1))
        XCTAssertEqual([r.forA, r.forB, r.same], [3, 1, 1])
        XCTAssertEqual(r.winner, "a")
        func winner(_ a: Int, _ b: Int) -> String? {
            CompareResult(topic: .guide, a: "", b: "", forA: a, forB: b, same: 0, date: .distantPast).winner
        }
        XCTAssertNil(winner(2, 2))
        XCTAssertNil(winner(3, 2))
        XCTAssertNil(winner(0, 0))
        XCTAssertEqual(winner(0, 2), "b")
        XCTAssertEqual(winner(.max, .min), "a")
    }

    func testSaveAndLoadSkipsOnlyWhatCannotBeRead() throws {
        let d = UserDefaults(suiteName: "try-\(UUID().uuidString)")!
        XCTAssertEqual(CompareResult.load(d), [])
        let r = CompareResult(topic: .pageColor, a: "cream", b: "softDark", forA: 1, forB: 4, same: 0, date: Date(timeIntervalSince1970: 9))
        CompareResult.save([r], d)
        XCTAssertEqual(CompareResult.load(d), [r])
        let one = String(decoding: try JSONEncoder().encode(r), as: UTF8.self)
        d.set(Data("[{\"topic\":\"later\"},\(one)]".utf8), forKey: CompareResult.storageKey)
        XCTAssertEqual(CompareResult.load(d), [r])
        XCTAssertEqual(CompareTopic.allCases.map(\.rawValue), ["letters", "spacing", "pageColor", "guide", "listening"])
    }
}
