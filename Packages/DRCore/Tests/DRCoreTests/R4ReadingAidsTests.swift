import XCTest
@testable import DRCore

/// CONTRACT-R4 sections 4-6: "Where was I?", rest reminder, one word at a time, bold word starts, Lagom Plus.
final class R4ReadingAidsTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: Where was I?

    func testRecapShowsOnlyAfterFifteenMinutesAway() {
        XCTAssertFalse(ResumeRecap.shouldShow(lastRead: t0, now: t0 + 899, position: 10, enabled: true))
        XCTAssertTrue(ResumeRecap.shouldShow(lastRead: t0, now: t0 + 900, position: 10, enabled: true))
        XCTAssertTrue(ResumeRecap.shouldShow(lastRead: t0, now: t0 + 86_400, position: 10, enabled: true))
        XCTAssertFalse(ResumeRecap.shouldShow(lastRead: t0, now: t0 + 3600, position: 10, enabled: false), "setting off")
        XCTAssertFalse(ResumeRecap.shouldShow(lastRead: t0, now: t0 + 3600, position: 0, enabled: true), "nothing read yet")
        XCTAssertFalse(ResumeRecap.shouldShow(lastRead: nil, now: t0, position: 10, enabled: true))
        XCTAssertFalse(ResumeRecap.shouldShow(lastRead: t0 + 3600, now: t0, position: 10, enabled: true), "clock went back")
    }

    private let story = "The rain stopped. Mia opened the door. The street was quiet.\n\nShe walked to the bridge. A boat passed below."

    func testRecapIsTheLastTwoSentencesBeforeTheStopPoint() {
        let blocks = TextModel.blocks(from: story, markdown: false)
        // Words: The(0) rain stopped.(2) Mia(3) opened the door.(6) The(7) street was quiet.(10) | She(11) ...
        XCTAssertEqual(ResumeRecap.recapText(blocks: blocks, before: 11), "Mia opened the door. The street was quiet.")
        XCTAssertEqual(ResumeRecap.recapRange(blocks: blocks, before: 11), 3..<11)
        // Across a paragraph break: paragraphs are joined with a newline.
        XCTAssertEqual(ResumeRecap.recapText(blocks: blocks, before: 16), "The street was quiet.\nShe walked to the bridge.")
    }

    func testRecapStopsAtTheStopPointWhenItIsMidSentence() {
        let blocks = TextModel.blocks(from: story, markdown: false)
        // Stopped after "Mia opened": the part already read plus the sentence before.
        XCTAssertEqual(ResumeRecap.recapText(blocks: blocks, before: 5), "The rain stopped. Mia opened")
        XCTAssertEqual(ResumeRecap.recapText(blocks: blocks, before: 2), "The rain")
    }

    func testRecapEdgeCases() {
        let blocks = TextModel.blocks(from: story, markdown: false)
        XCTAssertNil(ResumeRecap.recapRange(blocks: blocks, before: 0))
        XCTAssertNil(ResumeRecap.recapRange(blocks: blocks, before: -5))
        XCTAssertNil(ResumeRecap.recapRange(blocks: [], before: 3))
        XCTAssertEqual(ResumeRecap.recapText(blocks: blocks, before: 999), "She walked to the bridge. A boat passed below.")
    }

    func testRecapIsCappedForRunOnText() {
        let long = (0..<300).map { "w\($0)" }.joined(separator: " ")
        let blocks = TextModel.blocks(from: long, markdown: false)
        let r = ResumeRecap.recapRange(blocks: blocks, before: 250)
        XCTAssertEqual(r, 170..<250)
        XCTAssertEqual(r?.count, ResumeRecap.maxWords)
    }

    // MARK: Rest reminder

    /// Turns a page every `every` seconds for `minutes`, returning the prompts in order with their minute.
    private func read(_ r: inout RestReminder, from start: Date, minutes: Int, every: TimeInterval = 60,
                      enabled: Bool = true, boundary: (Int) -> Bool = { _ in true }) -> [(Int, RestReminder.Prompt)] {
        var out: [(Int, RestReminder.Prompt)] = []
        var turn = 0
        var t: TimeInterval = 0
        while t <= Double(minutes) * 60 {
            if let p = r.pageTurned(now: start + t, enabled: enabled, atSentenceBoundary: boundary(turn)) {
                out.append((Int(t / 60), p))
                r.done(p, now: start + t)
            }
            turn += 1
            t += every
        }
        return out
    }

    func testShortReminderAtTwentyMinutesAndLongAtFortyFive() {
        var r = RestReminder()
        let prompts = read(&r, from: t0, minutes: 50)
        XCTAssertEqual(prompts.map(\.0), [20, 40, 45])
        XCTAssertEqual(prompts.map(\.1), [.lookAway, .lookAway, .longBreak])
    }

    func testReminderWaitsForASentenceBoundary() {
        var r = RestReminder()
        // Pages 20 and 21 end mid-sentence; page 22 starts a sentence.
        let prompts = read(&r, from: t0, minutes: 25, boundary: { $0 != 20 && $0 != 21 })
        XCTAssertEqual(prompts.map(\.0), [22])
    }

    func testDisabledReminderNeverFires() {
        var r = RestReminder()
        XCTAssertTrue(read(&r, from: t0, minutes: 60, enabled: false).isEmpty)
    }

    func testALongGapCountsAsABreakAndShortGapsAreCapped() {
        var r = RestReminder()
        _ = r.pageTurned(now: t0, enabled: true, atSentenceBoundary: true)
        _ = r.pageTurned(now: t0 + 8 * 60, enabled: true, atSentenceBoundary: true)      // one 8-minute page
        XCTAssertEqual(r.sinceShort, RestReminder.countCap, "a very slow page counts as 5 minutes, not 8")
        var s = RestReminder()
        _ = read(&s, from: t0, minutes: 19)
        XCTAssertEqual(s.sinceShort, 19 * 60, accuracy: 1e-9)
        _ = s.pageTurned(now: t0 + 19 * 60 + 600, enabled: true, atSentenceBoundary: true)   // 10 minutes away
        XCTAssertEqual(s.sinceShort, 0)
        XCTAssertEqual(s.sinceLong, 0)
        XCTAssertNil(s.due)
        s.noteActivity(now: t0)       // clock went backwards: nothing counted
        XCTAssertEqual(s.sinceShort, 0)
        s.reset()
        XCTAssertEqual(s, RestReminder())
    }

    // MARK: One word at a time

    func testRSVPDurationsWithPunctuationHolds() {
        let words = ["Hello,", "world.", "Fine", "“done.”", "a;", "Why?"]
        let d = RSVPPlan.durations(words: words, wpm: 220)
        let base = 60.0 / 220
        XCTAssertEqual(d[0], base + 0.15, accuracy: 1e-12)
        XCTAssertEqual(d[1], base + 0.30, accuracy: 1e-12)
        XCTAssertEqual(d[2], base, accuracy: 1e-12)
        XCTAssertEqual(d[3], base + 0.30, accuracy: 1e-12, "closing quote looked through")
        XCTAssertEqual(d[4], base + 0.15, accuracy: 1e-12)
        XCTAssertEqual(d[5], base + 0.30, accuracy: 1e-12)
        XCTAssertEqual(RSVPPlan.durations(words: ["x"], wpm: 1000)[0], 60.0 / 280, accuracy: 1e-12, "clamped to 280")
        XCTAssertEqual(RSVPPlan.durations(words: ["x"], wpm: 5)[0], 60.0 / 180, accuracy: 1e-12, "clamped to 180")
        XCTAssertEqual(RSVPPlan.wpmRange, 180...280)
        XCTAssertEqual(RSVPPlan.defaultWPM, 220)
    }

    func testRSVPTimelineAndLookup() {
        let starts = RSVPPlan.startTimes(durations: [0.3, 0.5, 0.2])
        XCTAssertEqual(starts, [0, 0.3, 0.8])
        XCTAssertEqual(RSVPPlan.wordIndex(at: 0, startTimes: starts), 0)
        XCTAssertEqual(RSVPPlan.wordIndex(at: 0.29, startTimes: starts), 0)
        XCTAssertEqual(RSVPPlan.wordIndex(at: 0.3, startTimes: starts), 1)
        XCTAssertEqual(RSVPPlan.wordIndex(at: 5, startTimes: starts), 2)
        XCTAssertEqual(RSVPPlan.wordIndex(at: -1, startTimes: starts), 0)
        XCTAssertEqual(RSVPPlan.wordIndex(at: 1, startTimes: []), 0)
    }

    func testRSVPPacing220WPMForAPlainMinute() {
        let words = Array(repeating: "word", count: 220)
        let total = RSVPPlan.durations(words: words, wpm: 220).reduce(0, +)
        XCTAssertEqual(total, 60, accuracy: 1e-9)
    }

    func testBackSentence() {
        let blocks = TextModel.blocks(from: story, markdown: false)
        let sentences = TextModel.sentenceRanges(blocks, overlapping: 0..<TextModel.wordCount(blocks))
        XCTAssertEqual(RSVPPlan.backSentenceIndex(from: 5, sentences: sentences), 3, "to the start of this sentence")
        XCTAssertEqual(RSVPPlan.backSentenceIndex(from: 3, sentences: sentences), 0, "already at the start: previous")
        XCTAssertEqual(RSVPPlan.backSentenceIndex(from: 0, sentences: sentences), 0)
        XCTAssertEqual(RSVPPlan.backSentenceIndex(from: 500, sentences: sentences), 500)
    }

    func testRSVPPausePromptEveryTenMinutes() {
        XCTAssertFalse(RSVPPlan.pausePromptDue(secondsSinceLastPause: 599))
        XCTAssertTrue(RSVPPlan.pausePromptDue(secondsSinceLastPause: 600))
        XCTAssertFalse(RSVPPlan.pausePromptDue(secondsSinceLastPause: .nan))
    }

    // MARK: Bold word starts

    func testBoldLetterCounts() {
        XCTAssertEqual((0...10).map(BoldStart.boldLetterCount), [0, 0, 0, 0, 2, 2, 2, 3, 3, 4, 4])
    }

    func testBoldRangesInsideWords() {
        func bold(_ w: String) -> String? { BoldStart.range(in: w).map { utf16Slice(w, $0) } }
        XCTAssertEqual(bold("reading"), "rea")
        XCTAssertNil(bold("the"))
        XCTAssertNil(bold("it’s"), "3 letters")
        XCTAssertEqual(bold("«Bonjour»"), "Bon", "leading guillemet skipped")
        XCTAssertEqual(bold("¿Vienes?"), "Vi")
        XCTAssertEqual(bold("l’école"), "l’é", "apostrophe carried")
        XCTAssertEqual(bold("naïve"), "na")
        XCTAssertNil(bold("2024"), "numbers are not letters")
    }

    func testBoldRangesOverRenderedText() {
        let blocks = TextModel.blocks(from: "A quick test. Über straße!", markdown: false)
        let rendered = TextModel.render(blocks, words: 0..<TextModel.wordCount(blocks))
        let ranges = BoldStart.ranges(in: rendered)
        XCTAssertEqual(ranges.map { utf16Slice(rendered.string, $0) }, ["qu", "te", "Üb", "st"])
    }

    // MARK: Lagom Plus

    func testFeatureListsMatchTheContract() {
        XCTAssertEqual(Entitlement.freeFeatures.map(\.rawValue),
                       ["reader", "rulers", "pageColors", "spacing", "pasteAndTextImport", "readAloud", "hearWord", "lookUp", "recap",
                        "comfortFilter", "fontTest", "restReminder", "study", "scrolling", "freeBooks", "search", "compare"])
        // Raw values equal the app's PlusFeature cases (DyslexiaRead/App/PlusAccess.swift).
        XCTAssertEqual(Entitlement.plusFeatures.map(\.rawValue),
                       ["books", "shareSaves", "fetchLink", "lockScreenListening", "sleepTimer", "fastSpeech",
                        "personalVoice", "labs", "scan", "sounds"])
        XCTAssertEqual(Set(Entitlement.freeFeatures + Entitlement.plusFeatures), Set(LagomFeature.allCases))
        XCTAssertTrue(Set(Entitlement.freeFeatures).isDisjoint(with: Entitlement.plusFeatures))
        XCTAssertEqual(Entitlement.productID, "com.lagomreader.app.plus")
    }

    func testIsAllowed() {
        for f in LagomFeature.allCases {
            XCTAssertTrue(Entitlement.isAllowed(f, isPlus: true), f.rawValue)
            XCTAssertEqual(Entitlement.isAllowed(f, isPlus: false), !f.requiresPlus, f.rawValue)
        }
        XCTAssertTrue(Entitlement.isAllowed(.reader, isPlus: false), "reading the library is never blocked")
        XCTAssertTrue(Entitlement.isAllowed(.comfortFilter, isPlus: false), "eye comfort is free")
    }

    func testFreeSpeedLimit() {
        XCTAssertTrue(Entitlement.isAllowed(ttsRate: 1.25, isPlus: false))
        XCTAssertTrue(Entitlement.isAllowed(ttsRate: 0.7, isPlus: false))
        XCTAssertFalse(Entitlement.isAllowed(ttsRate: 1.3, isPlus: false))
        XCTAssertTrue(Entitlement.isAllowed(ttsRate: 2.0, isPlus: true))
        XCTAssertFalse(Entitlement.isAllowed(ttsRate: .nan, isPlus: false))
        XCTAssertEqual(Entitlement.allowedTTSRate(1.8, isPlus: false), 1.25)
        XCTAssertEqual(Entitlement.allowedTTSRate(1.8, isPlus: true), 1.8)
        XCTAssertEqual(Entitlement.allowedTTSRate(0.9, isPlus: false), 0.9)
        XCTAssertEqual(Entitlement.allowedTTSRate(.infinity, isPlus: false), 1.0)
    }

    func testFreeShareCounter() throws {
        var c = FreeShareCounter()
        XCTAssertEqual(c.remainingFree, 3)
        XCTAssertTrue(c.register("a", isPlus: false))
        XCTAssertTrue(c.register("b", isPlus: false))
        XCTAssertTrue(c.register("a", isPlus: false), "same item again does not use a slot")
        XCTAssertTrue(c.register("c", isPlus: false))
        XCTAssertEqual(c.remainingFree, 0)
        XCTAssertFalse(c.register("d", isPlus: false), "4th is saved but waits")
        XCTAssertFalse(c.canOpen("d", isPlus: false))
        XCTAssertTrue(c.canOpen("a", isPlus: false), "once free, always free")
        XCTAssertTrue(c.canOpen("d", isPlus: true), "Plus: nothing waits")
        XCTAssertTrue(c.register("d", isPlus: true))
        XCTAssertTrue(c.register("e", isPlus: true), "with Plus no slot is used")
        XCTAssertEqual(c.freeIDs, ["a", "b", "c"])
        XCTAssertTrue(c.canOpen("never-shared", isPlus: false), "library items are never gated")
        let back = try JSONDecoder().decode(FreeShareCounter.self, from: JSONEncoder().encode(c))
        XCTAssertEqual(back, c)
        c.forget("d")
        XCTAssertTrue(c.canOpen("d", isPlus: false))
        XCTAssertEqual(c.usedFree, 3, "deleting does not give a slot back")
        let damaged = try JSONDecoder().decode(FreeShareCounter.self, from: Data(#"{"freeIDs":7,"waitingIDs":["x"]}"#.utf8))
        XCTAssertEqual(damaged.freeIDs, [])
        XCTAssertEqual(damaged.waitingIDs, ["x"])
    }
}
