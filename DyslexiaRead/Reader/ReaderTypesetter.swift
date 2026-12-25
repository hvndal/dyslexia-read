// ReaderTypesetter.swift
// TextKit 1 typesetting for the reader: one attribute recipe, the measured column, and the chain of
// page-sized text containers that cuts a window of words into pages. Scroll uses the same code with one very tall page.
// Pure arithmetic (which words a page owns, ruler bands, retention of the unfinished last page) lives in PageMath.swift
// and ReaderLogic.swift.
//
// This is a plain, non-isolated enum. Settings can call it from any screen:
//   ReaderTypesetter.measuredCharactersPerLine(settings:availableWidth:)
// `availableWidth` is the width left for the text AFTER the side margins (24 pt iPhone, 56 pt iPad), which
// is exactly what the reader itself passes, so both screens show the same number.
//
// Round 4 (CONTRACT-R4 section 1):
// - Matched letter heights. `sizePt` is the size of Atkinson Hyperlegible (the reference font). Every other font is
//   drawn at the point size that gives it the same x-height (`ReaderStyle.pointSize`, through DRCore's
//   `ReaderFont.matchedPointSize`). Bundled fonts use their measured `xHeightRatio`; the system font, or a bundled
//   font whose file failed to load (it falls back to the system font), uses `UIFont.xHeight / pointSize` measured at
//   runtime. Everything sized from the font (kerning, word spacing, line height, page height, the marker, the Word
//   card) uses that drawn size. Settings' preview and measured characters per line go through the same helpers, so
//   they pick the matching up by themselves (Settings must NOT scale again).
// - Paragraph spacing comes from `ReaderSettings.paragraphSpacing` (in line heights) instead of a fixed 0.8.
// - Labs "Bold word starts": the first ~40% of the letters of words longer than 3 letters in the bold face
//   (DRCore `BoldStart`). Part of the style, because it changes glyph widths.
//
// Pictures: the mark of a picture is one word in a paragraph of its own. Its line keeps the room of the picture and its
// caption, and nothing is drawn there; the picture itself is laid over the room by whoever shows the page. So a picture
// can arrive late, and the page colour can change under it, without moving a line.
//
// Pages are shown by text views built on the chain's own containers, so the lines on screen are the lines
// that were measured. The text storage is therefore never edited once it is laid out (colours are baked in
// at typesetting; the spoken-word marker is drawn behind the text).
//
// App-target code: written for the iOS 17 SDK, unverified until macOS CI.

import UIKit
import DRCore

// MARK: - Style

/// Everything about the look of a page that changes glyph widths or line breaks. Colours are not part of it.
///
/// `lineHeight` is the multiple the page is set with. `ReaderStyle(settings)` takes it from the settings as they are
/// (what Settings measures with). The reader itself builds the style with `ReaderLineHeight.drawn`, which adds the
/// Comfort filter's extra (through `settings.effective()`) and the floor the document's language needs for its accents.
struct ReaderStyle: Equatable {
    var fontId: String
    /// The reader size: how tall Atkinson Hyperlegible's letters would be. The font is drawn at `pointSize`.
    var sizePt: Int
    var letterEm: Double
    var lineHeight: Double
    /// Gap after a paragraph, in line heights (`ReaderSettings.paragraphSpacing`).
    var paragraphSpacing: Double = ReaderSettings.legacyParagraphSpacing
    /// Labs: the first part of longer words in the bold face.
    var boldStarts: Bool = false
    /// The letters most of the text is written in: joined letters get no gaps, Arabic and Hebrew begin on the right.
    var script: Script = .latin

    /// The style of these settings as they are. Bold word starts stay off here (the reader turns them on itself when
    /// the experiment is allowed); they hardly change the characters per line Settings measures with this.
    init(_ settings: ReaderSettings) {
        fontId = settings.fontId
        sizePt = settings.sizePt
        letterEm = settings.letterEm
        lineHeight = settings.lineHeight
        paragraphSpacing = settings.paragraphSpacing
    }

    init(fontId: String, sizePt: Int, letterEm: Double, lineHeight: Double,
         paragraphSpacing: Double = ReaderSettings.legacyParagraphSpacing, boldStarts: Bool = false, script: Script = .latin) {
        self.fontId = fontId
        self.sizePt = sizePt
        self.letterEm = letterEm
        self.lineHeight = lineHeight
        self.paragraphSpacing = paragraphSpacing
        self.boldStarts = boldStarts
        self.script = script
    }

    /// The point size the font is really drawn at: `sizePt` scaled so the x-height matches the reference font's.
    var pointSize: CGFloat { ReaderTypesetter.matchedSize(fontId: fontId, sizePt: sizePt) }
}

/// What the reader measured for the current settings on a screen of a given width.
struct ReaderMetrics: Equatable {
    /// Average width of one character of ordinary prose, in points.
    var averageCharWidth: Double
    /// Width of the text column, in points (`cpl * averageCharWidth`, clamped to the width available).
    var columnWidth: Double
    /// Characters on an average full line when real prose is laid out in that column.
    var measuredCpl: Int
    /// True when the screen was too narrow for the target characters per line.
    var clamped: Bool
}

// MARK: - Window

/// A run of words cut into pages. The text storage, the layout manager and one text container per page stay
/// alive together, so a page's text view can be built straight on that page's container and shows exactly the
/// lines (and the ruler bands) that were measured.
final class TypesetWindow {
    let rendered: RenderedText
    let storage: NSTextStorage
    let manager: NSLayoutManager
    /// One container per laid-out page, in order. May hold one more than `pages`: the unfinished last page of
    /// a window that stops before the end of the document is laid out but not kept.
    let containers: [NSTextContainer]
    /// Retained pages in reading order.
    let pages: [TypesetPage]
    /// First word of the window (first word of page 0).
    let firstWord: Int
    /// Where the next window starts (end of the last retained page).
    let endWord: Int
    let columnWidth: CGFloat
    let pageHeight: CGFloat
    /// Metrics of the body font, for the spoken-word marker.
    let ascent: CGFloat
    let descent: CGFloat

    init(rendered: RenderedText, storage: NSTextStorage, manager: NSLayoutManager, containers: [NSTextContainer],
         pages: [TypesetPage], firstWord: Int, endWord: Int, columnWidth: CGFloat, pageHeight: CGFloat,
         ascent: CGFloat, descent: CGFloat) {
        self.rendered = rendered
        self.storage = storage
        self.manager = manager
        self.containers = containers
        self.pages = pages
        self.firstWord = firstWord
        self.endWord = endWord
        self.columnWidth = columnWidth
        self.pageHeight = pageHeight
        self.ascent = ascent
        self.descent = descent
    }

    func container(forPage index: Int) -> NSTextContainer? {
        containers.indices.contains(index) && pages.indices.contains(index) ? containers[index] : nil
    }

    /// The gap TextKit leaves after the last paragraph, read back from the laid-out text: its formula differs from font to
    /// font, and a hidden picture has none.
    var lastParagraphGap: CGFloat {
        guard storage.length > 0 else { return 0 }
        let style = storage.attribute(.paragraphStyle, at: storage.length - 1, effectiveRange: nil) as? NSParagraphStyle
        return style?.paragraphSpacing ?? 0
    }

    /// Boxes (page coordinates, one per line the word touches) for the marker behind the spoken word.
    /// Empty when the word is not on that page. The marker covers the glyphs, not the whole line box.
    func markerRects(word: Int, page index: Int) -> [CGRect] {
        guard container(forPage: index) != nil else { return [] }
        let i = word - rendered.firstWord
        guard rendered.wordRanges.indices.contains(i) else { return [] }
        let r = rendered.wordRanges[i]
        let pageChars = pages[index].chars
        guard r.lowerBound >= pageChars.location, r.upperBound <= pageChars.location + pageChars.length else { return [] }
        return glyphBoxes(chars: NSRange(location: r.lowerBound, length: r.upperBound - r.lowerBound), page: index)
    }

    /// Boxes (page coordinates, one per line) for the sentence band behind the global words `words` (CONTRACT-R4
    /// section 3): from the first word's first glyph to the last word's last glyph on each line, cut to the part of
    /// the sentence that is on page `index`. Empty when none of it is on that page.
    func bandRects(words: Range<Int>, page index: Int) -> [CGRect] {
        guard container(forPage: index) != nil, !words.isEmpty else { return [] }
        let pageWords = pages[index].words
        let lo = max(words.lowerBound, pageWords.lowerBound) - rendered.firstWord
        let hi = min(words.upperBound, pageWords.upperBound) - 1 - rendered.firstWord
        guard lo <= hi, rendered.wordRanges.indices.contains(lo), rendered.wordRanges.indices.contains(hi) else { return [] }
        let start = rendered.wordRanges[lo].lowerBound
        let end = rendered.wordRanges[hi].upperBound
        let pageChars = pages[index].chars
        let a = max(start, pageChars.location)
        let b = min(end, pageChars.location + pageChars.length)
        guard b > a else { return [] }
        return glyphBoxes(chars: NSRange(location: a, length: b - a), page: index)
    }

    /// One box per line fragment of page `index` that the characters `chars` touch, around their glyphs.
    private func glyphBoxes(chars: NSRange, page index: Int) -> [CGRect] {
        guard let container = container(forPage: index) else { return [] }
        let glyphs = manager.glyphRange(forCharacterRange: chars, actualCharacterRange: nil)
        var out: [CGRect] = []
        let up = ascent + 2
        let tall = ascent + descent + 4
        manager.enumerateLineFragments(forGlyphRange: glyphs) { [manager] rect, _, lineContainer, lineGlyphs, _ in
            guard lineContainer === container else { return }
            let part = NSIntersectionRange(glyphs, lineGlyphs)
            guard part.length > 0 else { return }
            let box = manager.boundingRect(forGlyphRange: part, in: container)
            let baseline = rect.minY + manager.location(forGlyphAt: part.location).y
            out.append(CGRect(x: box.minX - 2, y: baseline - up, width: box.width + 4, height: tall))
        }
        return out
    }
}

// MARK: - Typesetter

enum ReaderTypesetter {

    /// A run of ordinary prose used to measure the average character width. The same sentence the Settings
    /// preview uses, so the two screens agree. Public-domain text. No line breaks.
    static let measureSample =
        "Alice was beginning to get very tired of sitting by her sister on the bank, and of having nothing to do: once or twice she had peeped into the book her sister was reading, but it had no pictures or conversations in it, \u{2018}and what is the use of a book,\u{2019} thought Alice, \u{2018}without pictures or conversations?\u{2019}"

    // MARK: Fonts

    /// The point size to draw `fontId` at for the reader size `sizePt`, so its x-height equals the reference font's
    /// at `sizePt` (CONTRACT-R4 section 1).
    static func matchedSize(fontId: String, sizePt: Int) -> CGFloat {
        ReaderFace.matchedSize(ReaderFont.byId(fontId), sizePt: sizePt)
    }

    /// The face for `fontId`, or the device's own font when it is missing.
    static func font(fontId: String, size: CGFloat, bold: Bool) -> UIFont {
        ReaderFace.uiFont(ReaderFont.byId(fontId), size: size, bold: bold)
    }

    /// Space above and below the baseline for the spoken-word marker and the ruler, and the distance between lines.
    /// The four fonts of version 1.1 use their own measures. Every later font uses Atkinson's, so nothing jumps.
    static func lineBox(style: ReaderStyle, body: UIFont) -> (ascent: CGFloat, descent: CGFloat, pitch: Double) {
        let size = Double(style.sizePt)
        guard let pitch = ReaderFont.byId(style.fontId).linePitch(sizePt: size, lineHeight: style.lineHeight) else {
            return (body.ascender, abs(body.descender), Double(body.lineHeight) * style.lineHeight)
        }
        return (CGFloat(ReaderFont.referenceAscentEm * size), CGFloat(ReaderFont.referenceDescentEm * size), pitch)
    }

    // MARK: Attributes

    /// Font, kerning, paragraph style and the wider space, applied to a whole string. The window and the
    /// measuring sample both go through here, so what is measured is what is read.
    ///
    /// - kerning on every character = letterEm * size (an accented character made of several scalars gets it once,
    ///   after its last scalar: `ReaderText.kernlessRanges`)
    /// - the space character also carries the coupled word spacing (Typo.wordSpacingEm)
    /// - line height multiple = lineHeight, paragraph spacing = `paragraphSpacing` lines
    /// - left aligned, greedy word wrapping (an overlong word wraps by character as a last resort), no hyphens
    /// - sizes are the drawn size (`style.pointSize`, matched letter heights)
    static func baseAttributed(_ string: String, style: ReaderStyle) -> NSMutableAttributedString {
        let size = style.pointSize
        let body = font(fontId: style.fontId, size: size, bold: false)
        let face = ReaderFont.byId(style.fontId)
        let rules = ScriptProfile.of(style.script)
        let letters = rules.keepsLettersTogether ? 0 : face.addedLetterEm(style.letterEm)
        let letterKern = CGFloat(letters) * size
        let spaceKern = CGFloat(letters + face.addedWordEm(style.letterEm)) * size

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = rules.isRightToLeft ? .right : .left
        if rules.isRightToLeft { paragraph.baseWritingDirection = .rightToLeft }
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineBreakStrategy = []
        paragraph.hyphenationFactor = 0
        let gap = style.paragraphSpacing.isFinite ? max(0, style.paragraphSpacing) : ReaderSettings.legacyParagraphSpacing
        if let pitch = face.linePitch(sizePt: Double(style.sizePt), lineHeight: style.lineHeight) {
            paragraph.minimumLineHeight = CGFloat(pitch)
            paragraph.maximumLineHeight = CGFloat(pitch)
            paragraph.paragraphSpacing = CGFloat(gap * pitch)
        } else {
            paragraph.lineHeightMultiple = CGFloat(style.lineHeight)
            paragraph.paragraphSpacing = CGFloat(gap) * body.lineHeight * CGFloat(style.lineHeight)
        }

        let out = NSMutableAttributedString(string: string, attributes: [
            .font: body,
            .kern: letterKern,
            .paragraphStyle: paragraph,
        ])
        // A letter and its accent (two scalars) must not be pulled apart by the letter spacing.
        for range in ReaderText.kernlessRanges(in: string) {
            out.addAttribute(.kern, value: CGFloat(0), range: NSRange(location: range.lowerBound, length: range.count))
        }
        var index = 0
        for unit in string.utf16 {
            if unit == 0x20 {
                out.addAttribute(.kern, value: spaceKern, range: NSRange(location: index, length: 1))
            }
            index += 1
        }
        return out
    }

    /// The window as styled text: body font everywhere, bold on whole headings, one text colour.
    static func attributedString(for rendered: RenderedText, style: ReaderStyle, textColor: UIColor) -> NSMutableAttributedString {
        let out = baseAttributed(rendered.string, style: style)
        out.addAttribute(.foregroundColor, value: textColor, range: NSRange(location: 0, length: out.length))
        let face = ReaderFont.byId(style.fontId)
        let bold = ReaderFace.boldAttributes(face, size: style.pointSize)
        let ranges = rendered.wordRanges
        if style.boldStarts, ScriptProfile.of(style.script).allowsBoldStarts {
            // Labs: the start of each longer word in the bold face (DRCore `BoldStart`). Headings are bold already
            // (set below, over this).
            // Semibold where the font has it (the device's own fonts); the other families have Regular and Bold only.
            let start = ReaderFace.boldStartAttributes(face, size: style.pointSize)
            let length = out.length
            for r in BoldStart.ranges(in: rendered) where r.lowerBound >= 0 && r.upperBound <= length && !r.isEmpty {
                out.addAttributes(start, range: NSRange(location: r.lowerBound, length: r.count))
            }
        }
        for run in PageMath.headingRuns(rendered.headingWords) {
            let a = run.lowerBound - rendered.firstWord
            let b = run.upperBound - rendered.firstWord
            guard a >= 0, b < ranges.count else { continue }
            let from = ranges[a].lowerBound
            let to = ranges[b].upperBound
            guard to > from else { continue }
            out.addAttributes(bold, range: NSRange(location: from, length: to - from))
        }
        return out
    }

    // MARK: Measuring

    /// Average width of one character of ordinary prose at these settings, in points. Characters are counted as the
    /// reader sees them (a letter with its accent is one), not as UTF-16 units.
    static func averageCharWidth(style: ReaderStyle) -> CGFloat {
        let sample = baseAttributed(measureSample, style: style)
        let count = max(1, measureSample.count)
        return sample.size().width / CGFloat(count)
    }

    /// Column width for `cpl` characters, clamped to `availableWidth`.
    static func column(style: ReaderStyle, cpl: Int, availableWidth: CGFloat) -> PageMath.Column {
        PageMath.column(cpl: cpl, averageCharWidth: Double(averageCharWidth(style: style)), available: Double(availableWidth))
    }

    /// Everything the reader measured for these settings. `availableWidth` is after the side margins.
    static func metrics(settings: ReaderSettings, availableWidth: CGFloat) -> ReaderMetrics {
        let style = ReaderStyle(settings)
        let average = Double(averageCharWidth(style: style))
        let col = PageMath.column(cpl: settings.cpl, averageCharWidth: average, available: Double(availableWidth))
        let measured = measuredCharactersPerLine(style: style, columnWidth: CGFloat(col.width), fallback: col.measuredCpl)
        return ReaderMetrics(averageCharWidth: average, columnWidth: col.width, measuredCpl: measured, clamped: col.clamped)
    }

    /// The number Settings shows as "measured": characters on an average full line when real prose is set in
    /// the reader's column at these settings. `availableWidth` is the width left after the 24 / 56 pt side margins.
    static func measuredCharactersPerLine(settings: ReaderSettings, availableWidth: CGFloat) -> Int {
        metrics(settings: settings, availableWidth: availableWidth).measuredCpl
    }

    /// Lays the sample out in a column `columnWidth` wide and averages the characters of the full lines
    /// (the last line of a paragraph is short, so it is left out when there are others).
    static func measuredCharactersPerLine(style: ReaderStyle, columnWidth: CGFloat, fallback: Int) -> Int {
        let sample = baseAttributed(measureSample, style: style)
        let storage = NSTextStorage(attributedString: sample)
        let manager = NSLayoutManager()
        storage.addLayoutManager(manager)
        let container = NSTextContainer(size: CGSize(width: max(1, columnWidth), height: 100_000))
        container.lineFragmentPadding = 0
        container.lineBreakMode = .byWordWrapping
        manager.addTextContainer(container)

        var counts: [Int] = []
        withExtendedLifetime(storage) {
            let glyphs = manager.glyphRange(for: container)
            manager.enumerateLineFragments(forGlyphRange: glyphs) { _, _, _, lineGlyphs, _ in
                let chars = manager.characterRange(forGlyphRange: lineGlyphs, actualGlyphRange: nil)
                // Characters on the line, without the spaces at its end. Counted as characters, not UTF-16 units,
                // so a sample with accents (even decomposed ones) gives the same answer as one without.
                counts.append(ReaderText.characterCount(of: measureSample, utf16: chars))
            }
        }
        guard !counts.isEmpty else { return fallback }
        let full = counts.count > 1 ? Array(counts.dropLast()) : counts
        return Int((Double(full.reduce(0, +)) / Double(full.count)).rounded())
    }

    /// A page is never shorter than one line, or nothing would fit on it. (Up to version 1.1 this was three lines, and on a
    /// phone on its side large text ran under the bar.)
    static func minimumPageHeight(style: ReaderStyle) -> CGFloat {
        let body = font(fontId: style.fontId, size: style.pointSize, bold: false)
        guard ReaderFont.byId(style.fontId).evensLines else { return ceil(body.lineHeight * CGFloat(style.lineHeight)) }
        return ceil(CGFloat(lineBox(style: style, body: body).pitch))
    }

    // MARK: Pictures

    /// The line of a picture's mark: the room it keeps, or next to nothing when the picture is not shown.
    private struct PictureLine {
        var height: CGFloat
        var isShown: Bool
    }

    /// The lines of the pictures in the window, by the UTF-16 offset of their marks. A mark inside an ordinary paragraph is no
    /// picture and gets no line of its own.
    private static func pictureLines(in rendered: RenderedText, room: (Int) -> CGFloat?) -> [Int: PictureLine] {
        var out: [Int: PictureLine] = [:]
        let text = rendered.string as NSString
        guard text.range(of: TextModel.pictureWord, options: .literal).location != NSNotFound else { return out }
        for (i, r) in rendered.wordRanges.enumerated() where r.count == 1 {
            guard text.character(at: r.lowerBound) == 0xFFFC else { continue }
            let alone = (r.lowerBound == 0 || text.character(at: r.lowerBound - 1) == 0x0A)
                && (r.upperBound == text.length || text.character(at: r.upperBound) == 0x0A)
            guard alone else { continue }
            let height = room(rendered.firstWord + i)
            out[r.lowerBound] = PictureLine(height: height ?? 1, isShown: height != nil)
        }
        return out
    }

    /// Gives the lines of the pictures their height. All three heights are set: some fonts set lines with a multiple, which
    /// would stretch the room, others with a fixed height, which would squash it. Nothing is drawn in any mark's place.
    private static func keepRoom(for lines: [Int: PictureLine], in text: NSMutableAttributedString) {
        let string = text.string as NSString
        var from = 0
        while from < string.length {
            let mark = string.range(of: TextModel.pictureWord, options: .literal,
                                    range: NSRange(location: from, length: string.length - from))
            guard mark.location != NSNotFound else { return }
            from = NSMaxRange(mark)
            text.addAttributes([.foregroundColor: UIColor.clear, .kern: CGFloat(0)], range: mark)
            guard let line = lines[mark.location] else { continue }
            let paragraph = NSMutableParagraphStyle()
            if let body = text.attribute(.paragraphStyle, at: mark.location, effectiveRange: nil) as? NSParagraphStyle {
                paragraph.setParagraphStyle(body)
            }
            paragraph.lineHeightMultiple = 1
            paragraph.minimumLineHeight = line.height
            paragraph.maximumLineHeight = line.height
            if !line.isShown { paragraph.paragraphSpacing = 0 }
            text.addAttribute(.paragraphStyle, value: paragraph, range: string.paragraphRange(for: mark))
        }
    }

    // MARK: Typesetting

    /// Cuts the words `words` into pages `columnWidth` x `pageHeight`.
    /// `total` is the word count of the whole document; `exactEnd` is true for a window rendered to end exactly
    /// where the window on screen begins (so every page is kept). `textColor` is baked into the text: the
    /// storage is shared with the page text views, so it is never edited once it is laid out.
    /// `pictureRoom` is the height the picture at a global word gets, nil when it is not shown. It has to lie below
    /// `pageHeight` (see `PictureRoom`).
    static func typeset(blocks: [Block], words: Range<Int>, total: Int, exactEnd: Bool,
                        style: ReaderStyle, textColor: UIColor,
                        columnWidth: CGFloat, pageHeight: CGFloat,
                        pictureRoom: (Int) -> CGFloat? = { _ in nil }) -> TypesetWindow {
        let rendered = TextModel.render(blocks, words: words)
        let attributed = attributedString(for: rendered, style: style, textColor: textColor)
        let pictures = pictureLines(in: rendered, room: pictureRoom)
        keepRoom(for: pictures, in: attributed)
        let body = font(fontId: style.fontId, size: style.pointSize, bold: false)

        let storage = NSTextStorage(attributedString: attributed)
        let manager = NSLayoutManager()
        storage.addLayoutManager(manager)
        let chain = layoutPages(storage: storage, manager: manager, width: columnWidth, height: pageHeight, pictures: pictures)

        let box = lineBox(style: style, body: body)
        let built = ReaderPaging.build(
            rawPages: chain.raw, rendered: rendered, total: total, exactEnd: exactEnd,
            ascent: Double(box.ascent), descent: Double(box.descent), fallbackPitch: box.pitch)
        return TypesetWindow(rendered: rendered, storage: storage, manager: manager, containers: chain.containers,
                             pages: built.pages, firstWord: rendered.firstWord, endWord: built.endWord,
                             columnWidth: columnWidth, pageHeight: pageHeight,
                             ascent: box.ascent, descent: box.descent)
    }

    /// One `NSTextContainer` per page, chained on one layout manager, until the glyph range is exhausted.
    /// Returns the containers and each page's character range and line fragments (baseline, first character). `pictures` are
    /// the lines that only keep room (`pictureLines`).
    private static func layoutPages(storage: NSTextStorage, manager: NSLayoutManager, width: CGFloat, height: CGFloat,
                                    pictures: [Int: PictureLine]) -> (raw: [ReaderPaging.RawPage], containers: [NSTextContainer]) {
        let length = storage.length
        guard length > 0, width > 1, height > 1 else { return ([], []) }

        func makeContainer(height: CGFloat) -> NSTextContainer {
            let container = NSTextContainer(size: CGSize(width: width, height: height))
            container.lineFragmentPadding = 0
            container.lineBreakMode = .byWordWrapping
            container.maximumNumberOfLines = 0
            container.widthTracksTextView = false
            container.heightTracksTextView = false
            manager.addTextContainer(container)
            return container
        }

        var raw: [ReaderPaging.RawPage] = []
        var containers: [NSTextContainer] = []
        var covered = 0
        let pageLimit = length + 1
        while covered < length, raw.count < pageLimit {
            var container = makeContainer(height: height)
            var glyphs = manager.glyphRange(for: container)
            if glyphs.length == 0 {
                // A line taller than the page (should not happen: a page has room for a line, and pictures stay below
                // its height). Put the rest on one tall page rather than loop or lose words.
                manager.removeTextContainer(at: containers.count)
                container = makeContainer(height: max(height, 100_000))
                glyphs = manager.glyphRange(for: container)
                if glyphs.length == 0 { break }
            }
            let laid = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            let end = min(length, laid.location + laid.length)
            guard end > covered else { break }
            var lines: [PageMath.RawLine] = []
            manager.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, lineGlyphs, _ in
                let chars = manager.characterRange(forGlyphRange: lineGlyphs, actualGlyphRange: nil)
                if let picture = pictures[chars.location] {
                    // `rect` may hold the gap after the paragraph as well, so the height is the one that was asked for.
                    lines.append(PageMath.RawLine(baseline: Double(rect.minY + picture.height), firstChar: chars.location,
                                                  top: Double(rect.minY), pictureHeight: Double(picture.height),
                                                  isShown: picture.isShown))
                    return
                }
                let baseline = rect.minY + manager.location(forGlyphAt: lineGlyphs.location).y
                lines.append(PageMath.RawLine(baseline: Double(baseline), firstChar: chars.location, top: Double(rect.minY)))
            }
            raw.append(ReaderPaging.RawPage(chars: NSRange(location: covered, length: end - covered), lines: lines))
            containers.append(container)
            covered = end
        }
        return (raw, containers)
    }
}
