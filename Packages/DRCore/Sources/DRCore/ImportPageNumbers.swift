import Foundation

/// A page number as it is printed: "12", "- 12 -", "xiv", "Page 12 of 214", "3-12".
struct ImportPageMark: Equatable {
    var value: Int
    /// "" for plain figures, "r" for roman ones, "3-" for page 12 of chapter 3. Numbers of different styles count separately.
    var style: String
    var total: Int?
    /// The word for "page" stands next to it.
    var named: Bool
}

/// Finds page numbers and other things that are printed on a page but are not part of its text.
enum ImportPageNumbers {
    private static let pageWords: Set<String> = Set("""
    page pages pg p página pagina pág pag seite s side sida sivu strona str strana stránka oldal pagină sayfa halaman hal muka surat trang tr lk lehekülg lpp psl puslapis \
    stranica pàgina blatt folio
    """.split(separator: " ").map { BookStructure.fold(String($0)) })
    private static let ofWords: Set<String> = Set("of von de di van af av z sur din od dari daripada iš no no. from aus za".split(separator: " ").map { BookStructure.fold(String($0)) })

    /// Dates stand on top of the pages of a diary: "January 12" is a heading, not page 12.
    private static let months: Set<String> = Set("""
    january february march april may june july august september october november december enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre \
    diciembre janvier février mars avril mai juin juillet août septembre octobre novembre décembre januar februar märz juni juli oktober dezember gennaio febbraio aprile \
    maggio giugno luglio settembre ottobre dicembre janeiro fevereiro março maio junho julho setembro outubro dezembro januari februari maart mei augustus marts maj \
    tammikuu helmikuu maaliskuu huhtikuu toukokuu kesäkuu heinäkuu elokuu syyskuu lokakuu marraskuu joulukuu styczeń stycznia luty lutego kwietnia lipca sierpnia ledna \
    února března dubna května června července srpna září října listopadu prosince január február március április május június július augusztus szeptember ianuarie iulie \
    ocak şubat mart nisan mayıs haziran temmuz ağustos eylül ekim kasım aralık januarie tháng
    """.split(separator: " ").map { BookStructure.fold(String($0)) })

    private struct Token { var text: Substring; var isNumber: Bool; var gap: String }

    /// Figures and words of a short line with what stands between them; nil when it holds a sign no page number has.
    private static func tokens(_ line: Substring) -> (list: [Token], tail: String)? {
        var list: [Token] = []
        var gap = ""
        var i = line.startIndex
        while i < line.endIndex {
            let u = line.unicodeScalars[i]
            let digit = u.value >= 0x30 && u.value <= 0x39
            if digit || u.properties.isAlphabetic {
                var j = i
                while j < line.endIndex {
                    let v = line.unicodeScalars[j]
                    guard (v.value >= 0x30 && v.value <= 0x39) == digit, digit || v.properties.isAlphabetic || v.properties.generalCategory == .nonspacingMark else { break }
                    j = line.unicodeScalars.index(after: j)
                }
                list.append(Token(text: line[i..<j], isNumber: digit, gap: gap))
                if list.count > 6 { return nil }
                gap = ""
                i = j
                continue
            }
            switch u.value {
            case 0x20, 0xA0, 0x2D, 0x2013, 0x2014, 0x2E, 0x7C, 0x5B, 0x5D, 0x28, 0x29, 0x7B, 0x7D, 0x2022, 0xB7, 0x7E, 0x2A, 0x5F, 0x2F, 0x2C, 0x3C, 0x3E, 0x2212: gap.unicodeScalars.append(u)
            default: return nil
            }
            i = line.unicodeScalars.index(after: i)
        }
        return (list, gap)
    }

    private static func isPageWord(_ t: Token) -> Bool { !t.isNumber && pageWords.contains(BookStructure.fold(String(t.text))) }

    /// The page number a whole line consists of.
    static func whole(_ line: Substring) -> ImportPageMark? {
        guard line.utf8.count <= 48, let (list, _) = tokens(line), !list.isEmpty else { return nil }
        var i = 0
        var named = false
        if list.count > 1, isPageWord(list[0]) { named = true; i = 1; if list.count > 2, isPageWord(list[1]) { i = 2 } }
        guard i < list.count else { return nil }
        var mark: ImportPageMark
        if list[i].isNumber {
            guard list[i].text.count <= 5, let v = Int(list[i].text) else { return nil }
            mark = ImportPageMark(value: v, style: "", total: nil, named: named)
            i += 1
            // "3-12": page 12 of chapter 3.
            if i < list.count, list[i].isNumber, ["-", "\u{2013}", "."].contains(list[i].gap), list[i].text.count <= 3, let w = Int(list[i].text) {
                mark = ImportPageMark(value: w, style: "\(v)-", total: nil, named: named)
                i += 1
            }
        } else if let v = BookStructure.roman(list[i].text), v <= 400 {
            mark = ImportPageMark(value: v, style: "r", total: nil, named: named)
            i += 1
        } else if list[i].text.count == 1, i + 1 < list.count, list[i + 1].isNumber, ["-", "\u{2013}", "."].contains(list[i + 1].gap), let w = Int(list[i + 1].text) {
            mark = ImportPageMark(value: w, style: BookStructure.fold(String(list[i].text)) + "-", total: nil, named: named)
            i += 2
        } else { return nil }
        if i < list.count, isPageWord(list[i]) { mark.named = true; i += 1 }
        if i < list.count {
            if list[i].isNumber, list[i].gap.contains("/") || list[i].gap.contains("|") {
                mark.total = Int(list[i].text)
                i += 1
            } else if !list[i].isNumber, i + 1 < list.count, list[i + 1].isNumber, ofWords.contains(BookStructure.fold(String(list[i].text))) {
                mark.total = Int(list[i + 1].text)
                i += 2
            }
            if let t = mark.total, t < mark.value { return nil }
        }
        return i == list.count ? mark : nil
    }

    /// A page number at the beginning or the end of a line that has more in it: "24 THE REPORT", "Chapter Two | 12", "Guidelines Page 3 of 10".
    static func edges(_ line: String) -> [(mark: ImportPageMark, rest: String, leading: Bool)] {
        guard line.utf8.count <= 220 else { return [] }
        let words = line.split(separator: " ")
        var out: [(mark: ImportPageMark, rest: String, leading: Bool)] = []
        // "Wonderland2", "11Zeitschrift": some files leave no space between the head and its number.
        let first = line.prefix { $0.isASCII && $0.isNumber }, last = line.reversed().prefix { $0.isASCII && $0.isNumber }.count
        if (1...4).contains(first.count), let v = Int(first), line.dropFirst(first.count).first?.isUppercase == true {
            out.append((ImportPageMark(value: v, style: "", total: nil, named: false), String(line.dropFirst(first.count)), true))
        }
        if (1...4).contains(last), let v = Int(line.suffix(last)), line.dropLast(last).last?.isLetter == true {
            out.append((ImportPageMark(value: v, style: "", total: nil, named: false), String(line.dropLast(last)), false))
        }
        guard words.count >= 2 else { return out }
        func tidy(_ s: Substring) -> String { s.trimmingCharacters(in: CharacterSet(charactersIn: " |/,-\u{2013}\u{2014}\u{2022}\u{00B7}\u{00A0}")) }
        for leading in [true, false] {
            for k in stride(from: min(5, words.count - 1), through: 1, by: -1) {
                let piece = leading ? line[words[0].startIndex..<words[k - 1].endIndex] : line[words[words.count - k].startIndex..<words[words.count - 1].endIndex]
                guard let mark = whole(piece) else { continue }
                // One word has to be the number itself; more words need "page", "of" or a slash.
                if k > 1, !mark.named, mark.total == nil, piece.contains(where: { $0.isLetter || $0.isNumber }) , piece.split(separator: " ").filter({ $0.contains { $0.isLetter || $0.isNumber } }).count > 1 { continue }
                // "12. Title" and "10.7 Title" are numbered headings.
                if leading, !mark.named, piece.last == "." || piece.last == ")" || piece.contains(".") { continue }
                let rest = tidy(leading ? line[words[k - 1].endIndex...] : line[..<words[words.count - k].startIndex])
                guard ImportText.letters(rest) > 0 else { continue }
                out.append((mark, rest, leading))
                break
            }
        }
        return out
    }

    /// The text next to the number is something that is counted itself: "Day 3", "March 4".
    static func isCounted(_ key: String) -> Bool {
        let words = key.split(separator: " ").map(String.init)
        guard let first = words.first, let last = words.last else { return true }
        if words.count == 1 { return BookStructure.isCounted(first) || months.contains(first) }
        return words.count <= 3 && (months.contains(last) || months.contains(first) || BookStructure.isCounted(last))
    }

    private static let stampStarts = [
        "downloaded from", "downloaded by", "downloaded on", "this content downloaded", "this document is downloaded", "descargado de", "descargado por", "telecharge depuis",
        "telecharge sur", "heruntergeladen von", "scaricato da", "baixado de", "gedownload van", "authorized licensed use limited to", "uncontrolled when printed",
        "printed by", "this publication is available free of charge"
    ]

    /// Lines a download site, a printer or a preprint server put on the page.
    static func isStamp(_ line: String) -> Bool {
        guard line.utf8.count <= 400 else { return false }
        let f = BookStructure.fold(line)
        if stampStarts.contains(where: { f.hasPrefix($0) }) { return true }
        if f.hasPrefix("arxiv "), f.dropFirst(6).first?.isNumber == true { return true }
        let lower = line.lowercased()
        // The slug line of a layout program and its time of printing.
        if lower.contains(".indd ") || lower.hasSuffix(".indd") || lower.contains(".qxd ") || lower.contains(".qxp ") { return line.utf8.count <= 120 }
        let words = f.split(separator: " ")
        if words.count >= 5, words.count <= 7, words.prefix(5).allSatisfy({ $0.allSatisfy { $0.isNumber } }), line.contains(":"), line.contains("/") || line.contains(".") || line.contains("-") { return true }
        return false
    }

    /// The number or year of a journal: "Quiet Journal, 12 (2019)", "Historia 1/2018", "ISSN 2336-680X", "Vol. 4". No title of an article.
    static func isIssue(_ line: String) -> Bool {
        let words = BookStructure.fold(line).split(separator: " ")
        func year(_ w: Substring) -> Bool { w.count == 4 && (w.hasPrefix("19") || w.hasPrefix("20")) && w.allSatisfy { $0.isNumber } }
        if words.contains("issn") || words.contains("doi") { return true }
        for (a, b) in zip(words, words.dropFirst()) {
            if a.allSatisfy({ $0.isNumber }), year(b) { return true }
            if ["vol", "volume", "no", "nr", "issue", "jg", "jahrgang", "heft", "band", "tome", "tomo", "num", "numero"].contains(String(a)), b.allSatisfy({ $0.isNumber }) { return true }
        }
        return false
    }

    /// Addresses, © and the like: on a page with little text they show that a line that comes back is not part of a story.
    static func hasSiteSign(_ line: String) -> Bool {
        let l = line.lowercased()
        return ["www.", "http", "\u{00A9}", "@", "doi:", "doi.org", ".com", ".org", "copyright", "all rights reserved", "isbn", "issn"].contains { l.contains($0) }
    }
}
