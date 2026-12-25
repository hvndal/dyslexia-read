import XCTest
@testable import DRCore

final class BookStructureTests: XCTestCase {
    /// contents, references or bibliography, about the author, acknowledgements, copyright: one line for each language of the app.
    private let names: [(language: String, contents: String, references: String, author: String, thanks: String, copyright: String)] = [
        ("en", "Table of Contents", "Bibliography", "About the Author", "Acknowledgements", "Copyright"),
        ("es", "Contenido", "Bibliografía", "Sobre el autor", "Agradecimientos", "Derechos de autor"),
        ("fr", "Table des matières", "Bibliographie", "À propos de l’auteur", "Remerciements", "Droits d’auteur"),
        ("de", "Inhaltsverzeichnis", "Literaturverzeichnis", "Über den Autor", "Danksagung", "Impressum"),
        ("it", "Sommario", "Bibliografia", "L’autore", "Ringraziamenti", "Copyright"),
        ("pt", "Sumário", "Referências", "Sobre o autor", "Agradecimentos", "Direitos autorais"),
        ("nl", "Inhoudsopgave", "Literatuurlijst", "Over de auteur", "Dankwoord", "Colofon"),
        ("sv", "Innehållsförteckning", "Referenser", "Om författaren", "Tack", "Copyright"),
        ("da", "Indholdsfortegnelse", "Litteraturliste", "Om forfatteren", "Tak", "Kolofon"),
        ("nb", "Innholdsfortegnelse", "Litteraturliste", "Om forfatteren", "Takk", "Copyright"),
        ("fi", "Sisällysluettelo", "Lähdeluettelo", "Kirjoittajasta", "Kiitokset", "Copyright"),
        ("pl", "Spis treści", "Bibliografia", "O autorze", "Podziękowania", "Prawa autorskie"),
        ("cs", "Obsah", "Literatura", "O autorovi", "Poděkování", "Tiráž"),
        ("sk", "Obsah", "Literatúra", "O autorovi", "Poďakovanie", "Tiráž"),
        ("hu", "Tartalomjegyzék", "Irodalomjegyzék", "A szerzőről", "Köszönetnyilvánítás", "Impresszum"),
        ("ro", "Cuprins", "Bibliografie", "Despre autor", "Mulțumiri", "Drepturi de autor"),
        ("hr", "Sadržaj", "Literatura", "O autoru", "Zahvale", "Impresum"),
        ("ca", "Taula de continguts", "Bibliografia", "Sobre l’autor", "Agraïments", "Drets d’autor"),
        ("tr", "İçindekiler", "Kaynakça", "Yazar hakkında", "Teşekkür", "Telif hakkı"),
        ("id", "Daftar isi", "Daftar pustaka", "Tentang penulis", "Ucapan terima kasih", "Hak cipta"),
        ("ms", "Kandungan", "Rujukan", "Tentang pengarang", "Penghargaan", "Hak cipta"),
        ("vi", "Mục lục", "Tài liệu tham khảo", "Về tác giả", "Lời cảm ơn", "Bản quyền"),
        ("et", "Sisukord", "Kasutatud kirjandus", "Autorist", "Tänusõnad", "Autoriõigus"),
        ("lv", "Saturs", "Literatūras saraksts", "Par autoru", "Pateicības", "Autortiesības"),
        ("lt", "Turinys", "Literatūros sąrašas", "Apie autorių", "Padėkos", "Autorių teisės"),
    ]

    func testSectionTitlesInAllLanguages() {
        for n in names {
            XCTAssertEqual(BookStructure.section(of: n.contents), .contents, n.language)
            XCTAssertEqual(BookStructure.section(of: n.references), .references, n.language)
            XCTAssertEqual(BookStructure.section(of: n.author), .aboutAuthor, n.language)
            XCTAssertEqual(BookStructure.section(of: n.thanks), .acknowledgements, n.language)
            XCTAssertEqual(BookStructure.section(of: n.copyright), .copyright, n.language)
            for s in [n.contents, n.references] {
                XCTAssertNotNil(BookStructure.section(of: s.uppercased()), s)
                XCTAssertNotNil(BookStructure.section(of: "  " + s + " :"), s)
                XCTAssertNotNil(BookStructure.section(of: "7. " + s), s)
            }
        }
        for s in ["Index", "Índice", "Register", "Sachregister", "Hakemisto", "Rejstřík"] { XCTAssertNotNil(BookStructure.section(of: s), s) }
        XCTAssertEqual(BookStructure.section(of: "Also by A. Writer"), .alsoBy)
    }

    func testOrdinaryLinesAreNoSections() {
        for s in ["", " ", "12", "The index finger", "He read the contents of the letter.", "References to the king were not allowed in the house", "Chapter One", "Contents may be hot when opened",
                  "\u{FFFC}", "\u{1F600}", String(repeating: "Contents ", count: 60)] {
            XCTAssertNil(BookStructure.section(of: s), s)
        }
    }

    func testCopyrightPageNeedsMoreThanAWord() {
        XCTAssertTrue(BookStructure.copyrightSigns("Copyright \u{A9} 2019 A. Writer\nAll rights reserved.\nISBN 978-0-00-000000-2\nFirst published 2019").isCopyrightPage)
        XCTAssertTrue(BookStructure.copyrightSigns("Copyright 1917 by Kurt Wolff Verlag, Leipzig.\nAlle Rechte vorbehalten.\nGedruckt in Weimar").isCopyrightPage)
        for story in ["\u{201C}The copyright is mine,\u{201D} said the old man in 1984.", "She was first published at the age of nine.", "In 1912 the rights of women were discussed in every house.", ""] {
            XCTAssertFalse(BookStructure.copyrightSigns(story).isCopyrightPage, story)
        }
    }

    func testTitlePageSigns() {
        XCTAssertGreaterThanOrEqual(BookStructure.titlePageSigns(["On Liberty", "by John Stuart Mill", "The Walter Scott Publishing Co., Ltd."]), 2)
        XCTAssertEqual(BookStructure.titlePageSigns(["The rain", "To all these illustrations of kindness"]), 0, "English \u{201C}these\u{201D} is no French thesis")
        XCTAssertEqual(BookStructure.titlePageSigns(["Titre", "Th\u{E8}se de doctorat"]), 1)
        XCTAssertTrue(BookStructure.isTitlePageCredit("New York and Melbourne"))
        XCTAssertTrue(BookStructure.isTitlePageCredit("Illustrated by Hugh Thomson"))
        XCTAssertFalse(BookStructure.isTitlePageCredit("They went to London."))
        XCTAssertFalse(BookStructure.isTitlePageCredit("It was a cold morning in Paris"))
        XCTAssertFalse(BookStructure.isTitlePageCredit(""))
    }

    func testDedicationsAreRead() {
        for s in ["For my mother", "To the beloved and deplored memory of her", "\u{201C}Call me Ishmael.\u{201D}", "In memory of Anna", "F\u{FC}r Lisa"] { XCTAssertTrue(BookStructure.isDedication([s]), s) }
        for s in ["", "Penguin Books", "In the beginning"] { XCTAssertFalse(BookStructure.isDedication([s]), s) }
    }

    func testTranscriberNotes() {
        for s in ["Transcriber\u{2019}s Note:", "PREPARER\u{2019}S NOTE The text is based on translations", "[Transcriber's note: Spelling kept.]", "Anmerkungen zur Transkription"] {
            XCTAssertTrue(BookStructure.isTranscriberNote(s), s)
        }
        for s in ["", "The transcriber sat at the table and wrote a note to his wife", "Note", "A note from the author"] { XCTAssertFalse(BookStructure.isTranscriberNote(s), s) }
    }

    func testRomanNumbers() {
        for (s, v) in [("i", 1), ("IV", 4), ("xiv", 14), ("MCMLXXXIV", 1984)] { XCTAssertEqual(BookStructure.roman(s[...]), v, s) }
        for s in ["", "iiii", "vx", "abc", "ic", "\u{130}"] { XCTAssertNil(BookStructure.roman(s[...]), s) }
    }

    func testPageNumbers() {
        for (s, v) in [("12", 12), ("- 12 -", 12), ("\u{2014} 12 \u{2014}", 12), ("Page 12 of 214", 12), ("[12]", 12), ("xiv", 14), ("Seite 7", 7), ("p. 9", 9), ("12/214", 12)] {
            XCTAssertEqual(ImportPageNumbers.whole(s[...])?.value, v, s)
        }
        for s in ["", "12:30", "\u{20AC}12", "12%", "Chapter 12 begins", "123456", "1984 was cold", "+12", "a", "\u{663}\u{664}x"] { XCTAssertNil(ImportPageNumbers.whole(s[...]), s) }
        XCTAssertTrue(ImportPageNumbers.edges("12 | Chapter Two").contains { $0.mark.value == 12 && $0.leading })
        XCTAssertTrue(ImportPageNumbers.edges("The Long Way Home 13").contains { $0.mark.value == 13 && !$0.leading })
        XCTAssertTrue(ImportPageNumbers.edges("Wonderland2").contains { $0.mark.value == 2 && $0.rest == "Wonderland" })
        XCTAssertTrue(ImportPageNumbers.edges("").isEmpty)
    }

    func testReferenceAndIndexLines() {
        XCTAssertGreaterThanOrEqual(BookStructure.referenceSigns("Writer, A. (2008). A quiet book. Journal of Rest, 12(3), 45\u{2013}67. https://doi.org/10.1000/x"), 2)
        XCTAssertLessThan(BookStructure.referenceSigns("She walked home and thought about the letter."), 2)
        for s in ["absolute path, 139, 145", "bug, 6, 7, 13", "rabbits, 12\u{2013}14"] { XCTAssertTrue(BookStructure.isIndexLine(s), s) }
        for s in ["She was twelve.", "", "Yes, he said, and left"] { XCTAssertFalse(BookStructure.isIndexLine(s), s) }
    }

    func testGutenbergMarkers() {
        XCTAssertEqual(BookStructure.gutenbergMarker("*** START OF THE PROJECT GUTENBERG EBOOK ON LIBERTY ***"), .start)
        XCTAssertEqual(BookStructure.gutenbergMarker("***END OF THIS PROJECT GUTENBERG EBOOK ON LIBERTY***"), .end)
        for s in ["", "***", "* * *", "START OF THE PROJECT", "*** The start of a new day ***"] { XCTAssertNil(BookStructure.gutenbergMarker(s), s) }
    }

    func testOddInputNeverCrashes() {
        for s in ["\u{0}", "\u{200D}\u{200D}", "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}", "\u{202E}abc", "e\u{301}\u{301}\u{301}", "\u{5D0}\u{5D1}", "((((((", "........", String(repeating: "1 ", count: 3000)] {
            _ = BookStructure.section(of: s)
            _ = BookStructure.copyrightSigns(s)
            _ = BookStructure.titlePageSigns([s, s])
            _ = BookStructure.entryEnd(s)
            _ = BookStructure.isIndexLine(s)
            _ = BookStructure.referenceSigns(s)
            _ = BookStructure.leadingNumber(s)
            _ = ImportPageNumbers.whole(s[...])
            _ = ImportPageNumbers.edges(s)
            _ = ImportText.line(s)
        }
    }
}
