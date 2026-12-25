import XCTest
@testable import DRCore

/// Pictures in the voice, in One word and in "Where was I?".
final class PictureTextTests: XCTestCase {
    private let mark = TextModel.pictureWord
    private func blocks(_ s: String) -> [Block] { TextModel.blocks(from: s, markdown: false) }
    private func picture(_ alt: String, _ caption: String? = nil) -> DocumentPicture {
        DocumentPicture(file: "p.jpg", width: 4, height: 3, alt: alt, caption: caption)
    }

    // MARK: What the voice says

    func testARunWithoutPicturesIsTheDrawnText() {
        let b = blocks("# The boat\n\nA boy “sees” 😀 it.\n\nIt is l’été, he said.\n\nEnd")
        let text = ReadingText(blocks: b)
        for lo in 0..<text.total {
            for hi in (lo + 1)...text.total {
                let run = PictureText.run(lo..<hi, in: text)
                let drawn = TextModel.render(b, words: lo..<hi)
                XCTAssertEqual(run?.text, drawn.string)
                XCTAssertEqual(run?.wordOffsets, drawn.wordRanges.map(\.lowerBound))
                XCTAssertEqual(run?.words, text.tokens(lo..<hi))
                XCTAssertEqual(run?.firstWord, lo)
            }
        }
    }

    func testPicturesAreSilentOrDescribed() {
        let text = ReadingText(blocks: blocks("One two.\n\n\(mark)\n\nThree \(mark) four.\n\n\(mark)"), pictures: [picture("A red boat."), picture("")])
        let silent = PictureText.run(0..<7, in: text)!
        XCTAssertEqual(silent.text, "One two.\n\nThree  four.\n")
        XCTAssertEqual(silent.words, ["One", "two.", "", "Three", "", "four.", ""])
        let told = PictureText.run(0..<7, in: text, describing: true)!
        XCTAssertEqual(told.text, "One two.\nA red boat.\nThree  four.\n")
        XCTAssertEqual(told.words, ["One", "two.", "A red boat.", "Three", "", "four.", ""], "a mark inside a line is no picture")
        for run in [silent, told] {
            for (word, at) in zip(run.words, run.wordOffsets) { XCTAssertEqual(utf16Slice(run.text, at..<(at + word.utf16.count)), word) }
            XCTAssertFalse(run.text.contains(mark), "nobody should ever hear this character")
            XCTAssertFalse(run.isSilent)
        }
        XCTAssertTrue(PictureText.run(2..<3, in: text)!.isSilent)
        XCTAssertFalse(PictureText.run(2..<3, in: text, describing: true)!.isSilent)
        XCTAssertTrue(PictureText.run(6..<7, in: text, describing: true)!.isSilent, "no description, nothing to say")
    }

    func testAMarkWithoutAPictureIsSilentToo() {
        let text = ReadingText(blocks: blocks("One\n\n\(mark)\n\ntwo"), pictures: [picture("a"), picture("b")])
        XCTAssertEqual(PictureText.run(0..<3, in: text, describing: true)?.words, ["One", "", "two"])
    }

    func testRunsAtTheEdges() {
        let text = ReadingText(blocks: blocks("One two"))
        XCTAssertEqual(PictureText.run(-5..<99, in: text)?.text, "One two")
        XCTAssertEqual(PictureText.run(1..<99, in: text)?.firstWord, 1)
        XCTAssertNil(PictureText.run(2..<9, in: text))
        XCTAssertNil(PictureText.run(1..<1, in: text))
        XCTAssertNil(PictureText.run(0..<1, in: ReadingText(blocks: [])))
    }

    // MARK: Descriptions

    func testDescriptions() {
        XCTAssertEqual(PictureText.description(picture("A red boat")), "A red boat")
        XCTAssertEqual(PictureText.description(picture("A red boat", "By the sea")), "A red boat. By the sea")
        XCTAssertEqual(PictureText.description(picture("A red boat.", "By the sea")), "A red boat. By the sea")
        XCTAssertEqual(PictureText.description(picture("赤い舟。", "海")), "赤い舟。 海")
        XCTAssertEqual(PictureText.description(picture("", "By the sea")), "By the sea")
        XCTAssertEqual(PictureText.description(picture("The sea", "The sea")), "The sea", "the same words are not said twice")
        XCTAssertEqual(PictureText.description(picture("The sea at night", "The sea")), "The sea at night")
        XCTAssertEqual(PictureText.description(picture(" two\n\nlines\u{FFFC} ", "")), "two lines")
        XCTAssertEqual(PictureText.description(picture("")), "")
        XCTAssertEqual(PictureText.description(picture(" \n", " ")), "")
    }

    func testALongDescriptionIsCutForTheVoiceOnly() {
        let long = Array(repeating: "wave", count: 200).joined(separator: " ")
        XCTAssertEqual(PictureText.description(picture(long)), long)
        XCTAssertLessThanOrEqual(PictureText.spoken(picture(long)).count, PictureText.spokenLimit)
        XCTAssertTrue(PictureText.spoken(picture(long)).hasPrefix("wave wave"))
        XCTAssertLessThanOrEqual(PictureText.spoken(picture(String(repeating: "波", count: 900))).count, PictureText.spokenLimit)
        XCTAssertEqual(PictureText.spoken(picture("A red boat")), "A red boat")
    }

    // MARK: One word at a time

    func testPicturesArePassedOverInBothDirections() {
        let text = ReadingText(blocks: blocks("\(mark)\n\none\n\n\(mark)\n\n\(mark)\n\ntwo\n\n\(mark)"), pictures: Array(repeating: picture(""), count: 4))
        XCTAssertEqual((-1...6).map { PictureText.readable(from: $0, forward: true, in: text) }, [1, 1, 1, 4, 4, 4, nil, nil])
        XCTAssertEqual((-1...6).map { PictureText.readable(from: $0, forward: false, in: text) }, [nil, nil, 1, 1, 1, 4, 4, 4])
        XCTAssertNil(PictureText.readable(from: 0, forward: true, in: ReadingText(blocks: [])))
        let only = ReadingText(blocks: blocks(mark), pictures: [picture("")])
        XCTAssertNil(PictureText.readable(from: 0, forward: true, in: only))
        XCTAssertNil(PictureText.readable(from: 0, forward: false, in: only))
    }

    // MARK: How long a voice takes

    func testAPictureTakesTheTimeOfItsDescription() {
        let rate = 1.2
        let said = SpeechPlan.estimatedDurations(words: ["One", "A red boat.", "two.", ""], rate: rate)
        let flat = SpeechPlan.estimatedDurations(words: ["One", "A", "red", "boat.", "two."], rate: rate)
        XCTAssertEqual(said.count, 4)
        XCTAssertEqual(said[0], flat[0], accuracy: 1e-9)
        XCTAssertEqual(said[1], flat[1] + flat[2] + flat[3], accuracy: 1e-9)
        XCTAssertEqual(said[2], flat[4], accuracy: 1e-9)
        XCTAssertEqual(said[3], 0)
        XCTAssertEqual(SpeechPlan.estimatedDurations(words: ["", " ", ""], rate: rate), [0, 0, 0])
    }

    // MARK: Where was I?

    /// Without pictures the recap is the one version 1.1 shows, at every place.
    func testTheRecapIsTheOldOneInTextsWithoutPictures() {
        var texts = Samples.all.map { blocks($0.text) } + ["es", "de", "pl"].map { blocks(LocalizedContent.samples(for: $0)[0].text) }
        texts.append(blocks("One."))
        texts.append(blocks(""))
        // One paragraph of 9,000 words with sentences of every length up to 300 words.
        let long = (0..<9_000).map { $0 % 37 == 0 || $0 % 901 > 600 && $0 % 5 == 0 ? "End." : ($0 % 3 == 0 ? "Word" : "word") }
        texts.append([Block(heading: false, start: 0, words: long)])
        texts.append([Block(heading: false, start: 0, words: Array(repeating: "word", count: 5_000))])
        for b in texts {
            let text = ReadingText(blocks: b)
            for at in stride(from: -1, through: text.total + 1, by: text.total > 3_000 ? 41 : 1) {
                XCTAssertEqual(ResumeRecap.recapRange(text, before: at), ResumeRecap.recapRange(blocks: b, before: at), "at \(at) of \(text.total)")
                XCTAssertEqual(ResumeRecap.recapText(text, before: at), ResumeRecap.recapText(blocks: b, before: at))
            }
        }
    }

    func testTheRecapPassesOverPictures() {
        let text = ReadingText(blocks: blocks("\(mark)\n\nOne two.\n\nThree four.\n\n\(mark)\n\nFive six."), pictures: [picture("a"), picture("b")])
        // 0 picture, 1-2 One two., 3-4 Three four., 5 picture, 6-7 Five six.
        XCTAssertNil(ResumeRecap.recapText(text, before: 0))
        XCTAssertNil(ResumeRecap.recapText(text, before: 1), "only a picture was seen")
        XCTAssertEqual(ResumeRecap.recapText(text, before: 3), "One two.")
        XCTAssertEqual(ResumeRecap.recapText(text, before: 5), "One two.\nThree four.")
        XCTAssertEqual(ResumeRecap.recapText(text, before: 6), "One two.\nThree four.", "right after a picture")
        XCTAssertEqual(ResumeRecap.recapText(text, before: 8), "Three four.\nFive six.", "a picture between the two sentences")
        XCTAssertEqual(ResumeRecap.recapRange(text, before: 8), 3..<8)
        XCTAssertEqual(ResumeRecap.recapText(text, before: .max), "Three four.\nFive six.")
        XCTAssertNil(ResumeRecap.recapText(text, before: .min + 1))
        XCTAssertNil(ResumeRecap.recapRange(ReadingText(blocks: []), before: 4))
    }

    func testTheMarkIsNeverInARecapEvenWhenItIsNoPicture() {
        let text = ReadingText(blocks: blocks("One two.\n\n\(mark)\n\nFive six."))
        XCTAssertEqual(ResumeRecap.recapText(text, before: 5), "Five six.")
        XCTAssertNil(ResumeRecap.recapText(ReadingText(blocks: blocks(mark)), before: 1))
    }
}
