import Foundation

/// What books have in common around their text: the names of the pages in front and at the back, in every language of the app, and
/// the small signs that give such a page away. The PDF and the EPUB importer share it.
enum BookStructure {
    /// What a heading says about the pages after it.
    enum Section: Sendable {
        case contents
        /// "Index" and "Indice" are a list of contents in some languages and an index of words in others.
        case contentsOrIndex
        case copyright, references, index, notes, aboutAuthor, alsoBy, acknowledgements, appendix
        /// Part of what people read: introduction, preface, prologue, epilogue.
        case text
    }

    // MARK: Comparing names

    /// Lower case, without accents and punctuation, single spaces: "Índice general:" and "INDICE GENERAL" are the same name.
    static func fold(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        var space = false
        func add(_ u: Unicode.Scalar) {
            if space, !out.isEmpty { out.append(" ") }
            space = false
            out.append(u)
        }
        var plain = true
        for b in s.utf8 where b >= 0x80 { plain = false; break }
        if plain {
            for u in s.unicodeScalars {
                switch u.value {
                case 0x61...0x7A, 0x30...0x39: add(u)
                case 0x41...0x5A: add(Unicode.Scalar(u.value + 32)!)
                default: space = true
                }
            }
            return String(out)
        }
        for u in s.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars {
            switch u.value {
            case 0x142: add("l")
            case 0xF8: add("o")
            case 0x111, 0xF0: add("d")
            case 0x131: add("i")
            case 0xDF: add("s"); add("s")
            case 0xE6: add("a"); add("e")
            case 0x153: add("o"); add("e")
            case 0xAD, 0x200B...0x200D, 0x2060, 0xFEFF: continue
            default:
                switch u.properties.generalCategory {
                case .nonspacingMark, .enclosingMark: continue
                case .lowercaseLetter, .otherLetter, .modifierLetter, .decimalNumber, .uppercaseLetter, .titlecaseLetter, .spacingMark: add(u)
                default: space = true
                }
            }
        }
        return String(out)
    }

    /// `fold` without spaces, for titles that are broken or spaced differently in two places.
    static func squeeze(_ s: String) -> String { fold(s).replacingOccurrences(of: " ", with: "") }

    /// i to about mmm, only in the usual spelling.
    static func roman(_ s: Substring) -> Int? {
        guard !s.isEmpty, s.utf8.count <= 12 else { return nil }
        var total = 0, before = 0
        for c in s.lowercased().utf8.reversed() {
            let v: Int
            switch c {
            case 0x69: v = 1
            case 0x76: v = 5
            case 0x78: v = 10
            case 0x6C: v = 50
            case 0x63: v = 100
            case 0x64: v = 500
            case 0x6D: v = 1000
            default: return nil
            }
            if v < before { total -= v } else { total += v; before = v }
        }
        var rest = total, spelled = ""
        for (v, t) in [(1000, "m"), (900, "cm"), (500, "d"), (400, "cd"), (100, "c"), (90, "xc"), (50, "l"), (40, "xl"), (10, "x"),
                       (9, "ix"), (5, "v"), (4, "iv"), (1, "i")] {
            while rest >= v { spelled += t; rest -= v }
        }
        return spelled == s.lowercased() ? total : nil
    }

    // MARK: Names of sections

    /// What a whole line means as a heading, or nil. "7. References" and "REFERENCES:" count, a sentence with the word in it does not.
    static func section(of line: String) -> Section? {
        guard line.utf8.count <= 140 else { return nil }
        let key = fold(line)
        guard !key.isEmpty else { return nil }
        if let s = titles[key] { return s }
        var words = key.split(separator: " ")[...]
        guard words.count <= 14 else { return nil }
        for start in alsoByStarts where key.hasPrefix(start) && (key.utf8.count == start.utf8.count || key.dropFirst(start.count).first == " ") {
            return .alsoBy
        }
        // A number in front: "7 References", "VII. References", "A References".
        var dropped = 0
        while let w = words.first, words.count > 1, dropped < 3, w.count == 1 || w.allSatisfy({ $0.isNumber }) || roman(w) != nil {
            words.removeFirst()
            dropped += 1
        }
        return dropped > 0 ? titles[words.joined(separator: " ")] : nil
    }

    /// en es fr de it pt nl sv da nb fi pl cs sk hu ro hr ca tr id ms vi et lv lt, in this order; Canadian French, both Portuguese included.
    private static let titles: [String: Section] = {
        var table: [String: Section] = [:]
        func add(_ section: Section, _ names: String) {
            for name in names.split(separator: "|") {
                let key = fold(String(name))
                if !key.isEmpty, table[key] == nil { table[key] = section }
            }
        }
        add(.contentsOrIndex, "Index|Indice|Índice|Índex|Table")
        add(.contents, """
        Contents|Table of Contents|List of Contents|Brief Contents|Detailed Contents|Contents of This Book|Contenido|Contenidos|Tabla de contenido|\
        Tabla de contenidos|Tabla de materias|Índice general|Índice de contenidos|Sumario|Table des matières|Sommaire|Table des chapitres|\
        Table des contenus|Inhalt|Inhaltsverzeichnis|Inhaltsübersicht|Inhaltsangabe|Sommario|Indice generale|Indice dei contenuti|Indice dei capitoli|\
        Sumário|Conteúdo|Conteúdos|Índice geral|Inhoud|Inhoudsopgave|Inhoudstafel|Innehåll|Innehållsförteckning|Indhold|Indholdsfortegnelse|\
        Innhold|Innholdsfortegnelse|Sisällys|Sisällysluettelo|Sisältö|Spis treści|Spis rozdziałów|Zawartość|Obsah|Tartalom|Tartalomjegyzék|Cuprins|\
        Tabla de materii|Sadržaj|Contingut|Continguts|Taula de continguts|Sumari|Índex general|İçindekiler|Daftar Isi|Kandungan|Isi Kandungan|\
        Senarai Kandungan|Mục lục|Sisukord|Saturs|Satura rādītājs|Turinys
        """)
        add(.contents, """
        List of Figures|List of Tables|List of Illustrations|List of Figures and Tables|List of Illustrations and Tables|List of Tables and Figures|\
        List of Maps|List of Plates|Índice de figuras|Lista de figuras|Índice de tablas|Lista de tablas|Índice de ilustraciones|Lista de ilustraciones|\
        Table des figures|Liste des figures|Liste des tableaux|Table des illustrations|Liste des illustrations|Abbildungsverzeichnis|\
        Tabellenverzeichnis|Verzeichnis der Abbildungen|Elenco delle figure|Indice delle figure|Elenco delle tabelle|Indice delle illustrazioni|\
        Lista de ilustrações|Lista de tabelas|Índice de tabelas|Lijst van figuren|Lijst van tabellen|Lijst van afbeeldingen|Figurförteckning|\
        Tabellförteckning|Figurliste|Tabelliste|Figurfortegnelse|Tabeloversigt|Kuvaluettelo|Taulukkoluettelo|Spis rysunków|Spis tabel|Spis ilustracji|\
        Seznam obrázků|Seznam tabulek|Zoznam obrázkov|Zoznam tabuliek|Ábrajegyzék|Táblázatjegyzék|Lista figurilor|Lista tabelelor|Popis slika|\
        Popis tablica|Llista de figures|Índex de figures|Llista de taules|Şekiller listesi|Tablolar listesi|Daftar Gambar|Daftar Tabel|Senarai Rajah|\
        Senarai Jadual|Danh mục hình|Danh mục hình vẽ|Danh mục bảng|Danh mục bảng biểu|Jooniste loetelu|Tabelite loetelu|Attēlu saraksts|\
        Tabulu saraksts|Paveikslų sąrašas|Lentelių sąrašas
        """)
        add(.copyright, """
        Copyright|Copyright Page|Copyright Notice|Copyright Information|Imprint|Colophon|Uncopyright|Legal Notice|Derechos de autor|Página de créditos|\
        Página legal|Aviso legal|Créditos|Droits d'auteur|Mentions légales|Page de copyright|Impressum|Urheberrecht|Urheberrechtshinweis|\
        Diritti d'autore|Note legali|Direitos autorais|Direitos de autor|Ficha técnica|Ficha catalográfica|Auteursrecht|Colofon|Upphovsrätt|Kolofon|\
        Ophavsret|Opphavsrett|Tekijänoikeudet|Tekijänoikeus|Prawa autorskie|Stopka redakcyjna|Autorská práva|Tiráž|Autorské práva|Szerzői jog|\
        Szerzői jogok|Impresszum|Drepturi de autor|Caseta tehnică|Autorska prava|Impresum|Drets d'autor|Crèdits|Telif Hakkı|Telif Hakları|Künye|\
        Hak Cipta|Bản quyền|Autoriõigus|Autoriõigused|Autortiesības|Autorių teisės|Autoriaus teisės
        """)
        add(.references, """
        References|Reference List|List of References|References and Notes|Bibliography|Selected Bibliography|Select Bibliography|Works Cited|\
        Literature Cited|Cited Literature|Referencias|Referencias bibliográficas|Bibliografía|Obras citadas|Bibliografía citada|Références|\
        Références bibliographiques|Bibliographie|Ouvrages cités|Références citées|Literatur|Literaturverzeichnis|Literaturangaben|Bibliografie|\
        Quellenverzeichnis|Quellen|Quellen- und Literaturverzeichnis|Literatur- und Quellenverzeichnis|Verwendete Literatur|Referenzen|Bibliografia|\
        Riferimenti bibliografici|Riferimenti|Opere citate|Referências|Referências bibliográficas|Literatuur|Literatuurlijst|Literatuuropgave|\
        Referenties|Bronnen|Bronnenlijst|Bronvermelding|Referenser|Referenslista|Litteratur|Litteraturförteckning|Litteraturlista|Bibliografi|Källor|\
        Källförteckning|Referencer|Referenceliste|Litteraturliste|Litteraturfortegnelse|Kilder|Kildefortegnelse|Referanser|Referanseliste|Kildeliste|\
        Lähteet|Lähdeluettelo|Kirjallisuus|Kirjallisuusluettelo|Literatura|Literatura cytowana|Piśmiennictwo|Spis literatury|Wykaz literatury|Źródła|\
        Použitá literatura|Seznam literatury|Seznam použité literatury|Citovaná literatura|Zdroje|Reference|Literatúra|Použitá literatúra|\
        Zoznam literatúry|Zoznam použitej literatúry|Referencie|Irodalom|Irodalomjegyzék|Felhasznált irodalom|Hivatkozások|Bibliográfia|Források|\
        Referințe|Referințe bibliografice|Bibliografija|Popis literature|Izvori|Referències|Referències bibliogràfiques|Kaynakça|Kaynaklar|Bibliyografya|\
        Daftar Pustaka|Daftar Referensi|Referensi|Kepustakaan|Rujukan|Senarai Rujukan|Tài liệu tham khảo|Danh mục tài liệu tham khảo|Thư mục|\
        Kasutatud kirjandus|Viidatud kirjandus|Kasutatud allikad|Kirjandus|Allikad|Bibliograafia|Literatūra|Izmantotā literatūra|Literatūras saraksts|\
        Izmantotās literatūras saraksts|Atsauces|Bibliogrāfija|Literatūros sąrašas|Naudota literatūra|Šaltiniai
        """)
        add(.index, """
        Subject Index|Name Index|Author Index|General Index|Index of Names|Index of Subjects|Index of First Lines|Índice alfabético|Índice analítico|\
        Índice onomástico|Índice temático|Índice de nombres|Índice de materias|Index général|Index des noms|Index alphabétique|Index thématique|\
        Index des matières|Register|Sachregister|Stichwortverzeichnis|Personenregister|Namensregister|Namenregister|Sachverzeichnis|Personenverzeichnis|\
        Indice analitico|Indice dei nomi|Indice alfabetico|Índice remissivo|Trefwoordenregister|Zakenregister|Sakregister|Personregister|Namnregister|\
        Stikordsregister|Indeks|Sagregister|Navneregister|Stikkordregister|Stikkordsregister|Hakemisto|Asiahakemisto|Henkilöhakemisto|Nimihakemisto|\
        Skorowidz|Indeks nazwisk|Indeks rzeczowy|Indeks osób|Rejstřík|Věcný rejstřík|Jmenný rejstřík|Vecný register|Menný register|Tárgymutató|Névmutató|\
        Mutató|Név- és tárgymutató|Indice de nume|Kazalo|Kazalo pojmova|Kazalo imena|Índex alfabètic|Índex analític|Índex onomàstic|Dizin|İndeks|\
        Chỉ mục|Bảng chỉ dẫn|Bảng tra cứu|Aineregister|Nimeregister|Nimede register|Rādītājs|Alfabētiskais rādītājs|Personu rādītājs|\
        Priekšmetu rādītājs|Rodyklė|Dalykinė rodyklė|Asmenvardžių rodyklė|Vardų rodyklė
        """)
        add(.notes, """
        Notes|Endnotes|End Notes|Footnotes|Notas|Notas al pie|Notes de fin|Notes de bas de page|Anmerkungen|Endnoten|Fußnoten|Note|Note a piè di pagina|\
        Notas de rodapé|Noten|Voetnoten|Eindnoten|Noter|Fotnoter|Slutnoter|Fodnoter|Slutnoter|Sluttnoter|Viitteet|Alaviitteet|Loppuviitteet|Przypisy|\
        Przypisy końcowe|Poznámky|Poznámky pod čarou|Jegyzetek|Lábjegyzetek|Végjegyzetek|Note de subsol|Bilješke|Notes a peu de pàgina|Notlar|Dipnotlar|\
        Catatan|Catatan Kaki|Catatan Akhir|Nota|Nota Kaki|Chú thích|Ghi chú|Märkused|Viited|Piezīmes|Pastabos|Išnašos
        """)
        add(.aboutAuthor, """
        About the Author|About the Authors|About the Editor|About the Editors|About the Illustrator|About the Translator|About the Publisher|\
        Sobre el autor|Sobre la autora|Sobre los autores|Acerca del autor|Acerca de la autora|À propos de l'auteur|À propos de l'autrice|\
        À propos de l'auteure|À propos des auteurs|Über den Autor|Über die Autorin|Über die Autoren|Zum Autor|Zur Autorin|Zu den Autoren|L'autore|L'autrice|\
        Gli autori|Sull'autore|Sull'autrice|Informazioni sull'autore|Biografia dell'autore|Sobre o autor|Sobre a autora|Sobre os autores|Over de auteur|\
        Over de auteurs|Over de schrijver|Om författaren|Om författarna|Om forfatteren|Om forfatterne|Kirjailijasta|Kirjoittajasta|Tietoa kirjailijasta|\
        Tietoa kirjoittajasta|O autorze|O autorce|O autorach|O autorovi|O autorech|O autorke|O autoroch|A szerzőről|A szerzőkről|Despre autor|\
        Despre autoare|Despre autori|O autoru|O autorici|O autorima|Sobre l'autor|Sobre l'autora|Sobre els autors|Yazar hakkında|Yazarlar hakkında|\
        Tentang Penulis|Tentang Pengarang|Mengenai Penulis|Về tác giả|Đôi nét về tác giả|Autorist|Autoritest|Teave autori kohta|Par autoru|Par autori|\
        Par autoriem|Apie autorių|Apie autorę|Apie autorius
        """)
        add(.acknowledgements, """
        Acknowledgements|Acknowledgments|Acknowledgement|Acknowledgment|Agradecimientos|Remerciements|Danksagung|Danksagungen|Dank|Ringraziamenti|\
        Agradecimentos|Dankwoord|Dankbetuiging|Woord van dank|Tack|Författarens tack|Tak|Forfatterens tak|Takk|Forfatterens takk|Kiitokset|\
        Podziękowania|Podziękowanie|Poděkování|Poďakovanie|Köszönetnyilvánítás|Köszönet|Mulțumiri|Zahvale|Zahvala|Agraïments|Teşekkür|Teşekkürler|\
        Ucapan Terima Kasih|Penghargaan|Lời cảm ơn|Lời cám ơn|Tänusõnad|Tänuavaldused|Pateicības|Pateicība|Padėka|Padėkos
        """)
        add(.appendix, """
        Appendix|Appendices|Supplementary Material|Supplementary Materials|Supporting Information|Supplement|Anexo|Anexos|Apéndice|Apéndices|Annexe|\
        Annexes|Appendice|Anhang|Anhänge|Appendici|Allegato|Allegati|Bijlage|Bijlagen|Bilaga|Bilagor|Bilag|Vedlegg|Liite|Liitteet|Załącznik|Załączniki|\
        Aneks|Dodatek|Příloha|Přílohy|Príloha|Prílohy|Függelék|Melléklet|Anexă|Anexe|Prilog|Prilozi|Dodatak|Annex|Annexos|Apèndix|Ek|Ekler|Lampiran|\
        Phụ lục|Lisa|Lisad|Pielikums|Pielikumi|Priedas|Priedai
        """)
        add(.text, """
        Introduction|Preface|Foreword|Prologue|Epilogue|Afterword|Conclusion|Conclusions|Abstract|Summary|Introducción|Prefacio|Prólogo|Epílogo|\
        Conclusiones|Resumen|Avant-propos|Préface|Épilogue|Postface|Résumé|Einleitung|Einführung|Vorwort|Geleitwort|Prolog|Epilog|Nachwort|Schluss|Fazit|\
        Zusammenfassung|Introduzione|Prefazione|Premessa|Prologo|Epilogo|Postfazione|Conclusioni|Introdução|Prefácio|Posfácio|Conclusão|Conclusões|Resumo|\
        Inleiding|Voorwoord|Woord vooraf|Proloog|Epiloog|Nawoord|Conclusie|Samenvatting|Inledning|Förord|Efterord|Slutsats|Sammanfattning|Indledning|\
        Forord|Efterskrift|Konklusion|Resumé|Innledning|Etterord|Konklusjon|Sammendrag|Johdanto|Esipuhe|Alkusanat|Prologi|Epilogi|Jälkisanat|\
        Johtopäätökset|Tiivistelmä|Wstęp|Wprowadzenie|Przedmowa|Posłowie|Zakończenie|Wnioski|Streszczenie|Úvod|Předmluva|Doslov|Závěr|Shrnutí|Predslov|\
        Záver|Zhrnutie|Bevezetés|Bevezető|Előszó|Utószó|Prológus|Epilógus|Összefoglalás|Introducere|Prefață|Postfață|Concluzii|Rezumat|Uvod|Predgovor|\
        Pogovor|Zaključak|Sažetak|Introducció|Prefaci|Pròleg|Epíleg|Conclusions|Resum|Giriş|Önsöz|Sonsöz|Sonuç|Özet|Pendahuluan|Kata Pengantar|\
        Kesimpulan|Ringkasan|Abstrak|Pengenalan|Prakata|Lời nói đầu|Lời giới thiệu|Giới thiệu|Lời mở đầu|Kết luận|Tóm tắt|Sissejuhatus|Eessõna|Järelsõna|\
        Kokkuvõte|Ievads|Priekšvārds|Pēcvārds|Secinājumi|Kopsavilkums|Įvadas|Pratarmė|Prologas|Epilogas|Išvados|Santrauka
        """)
        return table
    }()

    /// Beginnings of the heading above a list of other books. The name of the author or publisher follows.
    private static let alsoByStarts: [String] = """
    also by|also available from|also available by|also from|other books by|other titles by|other works by|more books by|more from|books by the same author|\
    by the same author|by the same authors|praise for|advance praise for|del mismo autor|de la misma autora|otros libros de|otros títulos de|otras obras de|\
    du même auteur|de la même autrice|de la même auteure|autres livres de|autres ouvrages de|weitere bücher von|weitere titel von|weitere bücher der autorin|\
    weitere bücher des autors|vom selben autor|von derselben autorin|vom gleichen autor|außerdem erschienen|dello stesso autore|della stessa autrice|\
    altri libri di|altre opere di|do mesmo autor|da mesma autora|outros livros de|outras obras de|van dezelfde auteur|van dezelfde schrijver|\
    andere boeken van|eerder verschenen van|eerder verscheen van|av samma författare|andra böcker av|tidigare böcker av|af samme forfatter|andre bøger af|\
    av samme forfatter|andre bøker av|samalta tekijältä|samalta kirjailijalta|kirjailijan muut teokset|tego samego autora|tej samej autorki|\
    inne książki autora|inne książki autorki|od stejného autora|od stejné autorky|od téhož autora|další knihy autora|od toho istého autora|\
    od rovnakého autora|ďalšie knihy autora|a szerző további művei|a szerző más könyvei|ugyanattól a szerzőtől|de același autor|de aceeași autoare|\
    alte cărți de|od istog autora|od iste autorice|ostale knjige autora|del mateix autor|de la mateixa autora|altres llibres de|yazarın diğer kitapları|\
    yazarın diğer eserleri|aynı yazardan|karya lain dari|buku lain dari|buku lain karya|karya lain oleh|buku lain oleh|cùng tác giả|cùng một tác giả|\
    sách khác của|tác phẩm khác của|samalt autorilt|samalt kirjanikult|tā paša autora|citas grāmatas|to paties autoriaus|tos pačios autorės|kitos autoriaus knygos
    """.split(separator: "|").map { fold(String($0)) }

    // MARK: Chapters

    private static let chapterWords: Set<String> = Set("""
    chapter capítulo chapitre kapitel capitolo hoofdstuk kapittel luku rozdział kapitola fejezet capitolul poglavlje capítol bölüm bab chương peatükk nodaļa skyrius \
    part parte partie teil deel del osa część část časť rész partea dio kısım bagian bahagian phần daļa dalis \
    book libro livre buch boek bok bog kirja księga kniha könyv cartea knjiga llibre kitap buku quyển raamat grāmata knyga \
    letter act scene canto stave volume band tome tomo lesson lección leçon lektion lezione unit section
    """.split(separator: " ").map { fold(String($0)) })

    /// Things that are counted page by page: "Day 1", "Week 2", "Exercise 3". Their numbers are never page numbers.
    private static let countedWords: Set<String> = chapterWords.union(Set("""
    day week month year step exercise question problem sonnet poem psalm story tale slide figure table example activity worksheet number no nr song verse stanza \
    tag woche schritt aufgabe frage übung bild tabelle día semana paso ejercicio pregunta jour semaine étape exercice question giorno settimana esercizio domanda dia \
    semana exercício pergunta dag week stap oefening vraag
    """.split(separator: " ").map { fold(String($0)) }))

    static func isCounted(_ folded: String) -> Bool { countedWords.contains(folded) }

    private static let numberWords: Set<String> = Set("""
    one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty first second third \
    eins zwei drei vier fünf sechs sieben acht neun zehn elf zwölf erstes zweites drittes viertes fünftes erster zweiter dritter vierter \
    un deux trois quatre cinq six sept huit neuf dix premier première deuxième troisième uno dos tres cuatro cinco seis siete ocho nueve diez primero primera segundo segunda tercero \
    primo secondo terzo quarto quinto um dois três quatro primeiro primeira een twee drie vier vijf zes zeven acht negen tien eerste
    """.split(separator: " ").map { fold(String($0)) })

    private static func isNumber(_ w: Substring) -> Bool {
        (w.count <= 3 && w.allSatisfy { $0.isNumber }) || roman(w) != nil || numberWords.contains(String(w))
    }

    /// "Chapter 4", "CHAPTER IV. The Cyclone", "4. fejezet": the heading of a chapter or part.
    static func isChapterHeading(_ line: String) -> Bool {
        guard line.utf8.count <= 110, !ImportText.startsLowercase(line) else { return false }
        let words = fold(line).split(separator: " ")
        guard words.count >= 2 else { return false }
        if chapterWords.contains(String(words[0])) { return isNumber(words[1]) }
        return words[0].allSatisfy { $0.isNumber } && words[0].count <= 3 && chapterWords.contains(String(words[1])) && words.count <= 12
    }

    // MARK: Signs of a copyright page

    /// Signs that a page is about the edition and not part of the book. Two different ones are needed, one of them `strong`.
    struct CopyrightSigns: Equatable {
        /// © or "copyright" with a year, ISBN, "all rights reserved", "no part of this", printing numbers, a library's card, a licence.
        var strong = 0
        /// Edition and year, the publisher, "this is a work of fiction".
        var weak = 0
        var isCopyrightPage: Bool { strong >= 2 || (strong >= 1 && weak >= 1) }
    }

    private static func phrases(_ s: String) -> [[UInt8]] { s.split(separator: "|").map { Array((" " + fold(String($0)) + " ").utf8) } }

    private static let rights = phrases("""
    all rights reserved|todos los derechos reservados|reservados todos los derechos|tous droits réservés|alle rechte vorbehalten|tutti i diritti riservati|\
    todos os direitos reservados|alle rechten voorbehouden|alla rättigheter förbehållna|alla rättigheter förbehålles|alle rettigheder forbeholdes|\
    alle rettigheder forbeholdt|alle rettigheter forbeholdt|kaikki oikeudet pidätetään|wszelkie prawa zastrzeżone|wszystkie prawa zastrzeżone|\
    všechna práva vyhrazena|všetky práva vyhradené|minden jog fenntartva|toate drepturile rezervate|toate drepturile sunt rezervate|sva prava pridržana|\
    tots els drets reservats|reservats tots els drets|tüm hakları saklıdır|hak cipta dilindungi|hak cipta terpelihara|mọi quyền được bảo lưu|giữ bản quyền|\
    kõik õigused kaitstud|kõik õigused reserveeritud|visas tiesības aizsargātas|visas tiesības paturētas|visos teisės saugomos|visos teisės ginamos|some rights reserved
    """)
    private static let reproduction = phrases("""
    no part of this|may not be reproduced|may be reproduced|reproduced or transmitted|permission of the publisher|permission in writing|ninguna parte de esta|\
    queda prohibida|toute reproduction|toute représentation ou reproduction|sans autorisation|nachdruck|vervielfältigung|nessuna parte di|nenhuma parte|\
    niets uit deze uitgave|ingen del av|ingen del af|mitään osaa|żadna część|žádná část|žiadna časť|semmilyen része|nicio parte|nijedan dio|cap part d|\
    hiçbir bölümü|dilarang memperbanyak|tidak dibenarkan|không được sao chép|ühtegi osa|nevienu daļu|jokia šios
    """)
    private static let library = phrases("""
    library of congress|british library|cataloging in publication|cataloguing in publication|cip data|cip record|deutsche nationalbibliothek|\
    deutschen nationalbibliothek|depósito legal|dépôt légal|dipòsit legal|bibliothèque nationale|biblioteca nacional|koninklijke bibliotheek|\
    biblioteka narodowa|národní knihovna|ficha catalográfica|catalogação na publicação|superintendent of documents
    """)
    private static let licences = phrases("""
    creative commons|licensed under|open access article|gnu free documentation license|commons attribution|public domain dedication
    """)
    private static let editions = phrases("""
    first published|first edition|second edition|third edition|revised edition|this edition|printed in|printed and bound|reprinted|first printing|first impression|\
    published in|published by|publication date|official government edition|primera edición|segunda edición|impreso en|première édition|imprimé en|achevé d imprimer|\
    auflage|erstausgabe|gedruckt in|druck und bindung|prima edizione|seconda edizione|stampato in|finito di stampare|ristampa|primeira edição|segunda edição|\
    impresso em|impresso no|eerste druk|tweede druk|gedrukt in|tryckt i|första upplagan|tryck|trykt|udgave|oplag|utgave|opplag|painos|painettu|wydanie|druk|\
    vydání|vydal|vydává|vytiskl|vydanie|vytlačil|kiadás|nyomta|ediția|tipărit|izdanje|tisak|primera edició|imprès|baskı|basım|cetakan|dicetak|diterbitkan oleh|\
    nhà xuất bản|xuất bản|trükk|trükitud|izdevums|iespiests|leidimas|spausdino
    """)
    private static let publishers = phrases("""
    publisher|publishers|publishing|verlag|editorial|edizioni|éditions|éditeur|editora|uitgeverij|förlag|förlaget|forlag|forlaget|kustantamo|kustannus|\
    wydawnictwo|nakladatelství|vydavateľstvo|kiadó|editura|nakladnik|yayınevi|yayınları|penerbit|kirjastus|izdevniecība|leidykla|university press|press
    """)
    private static let fiction = phrases("""
    this is a work of fiction|works of fiction|any resemblance to|obra de ficción|œuvre de fiction|werk der fiktion|frei erfunden|opera di fantasia|obra de ficção|\
    toda semelhança|berust op toeval|är en ren tillfällighet|dzieło fikcji|dílo fikce
    """)
    private static let claims = phrases("""
    copyright|copyrighted|copr|hak cipta|telif hakkı|bản quyền|autoriõigus|autortiesības|autorių teisės
    """)

    private static func contains(_ text: [UInt8], _ list: [[UInt8]]) -> Bool { list.contains { find($0, in: text, from: 0) != nil } }

    private static func find(_ needle: [UInt8], in text: [UInt8], from start: Int) -> Int? {
        guard text.count >= needle.count, start >= 0 else { return nil }
        var i = start
        let last = text.count - needle.count, probe = needle[1]
        while i <= last {
            if text[i + 1] == probe, text[i] == needle[0] {
                var k = 2
                while k < needle.count, text[i + k] == needle[k] { k += 1 }
                if k == needle.count { return i }
            }
            i += 1
        }
        return nil
    }

    static func hasYear(_ folded: Substring) -> Bool {
        folded.split(separator: " ").contains { w in
            guard w.utf8.count >= 4, w.utf8.count <= 5, let v = Int(w.prefix(4)) else { return false }
            return (1450...2099).contains(v)
        }
    }

    static func copyrightSigns(_ text: String) -> CopyrightSigns {
        var signs = CopyrightSigns()
        let folded = " " + fold(text) + " "
        let bytes = Array(folded.utf8)
        // © or the word, with a year close by. The word alone is no sign: it may well be in a story.
        var claimed = false
        let lower = text.lowercased()
        for sign in ["\u{00A9}", "(c)", "\u{2117}"] {
            guard let r = lower.range(of: sign) else { continue }
            if hasYear(Substring(fold(String(lower[r.upperBound...].prefix(90))))) || hasYear(Substring(fold(String(lower[..<r.lowerBound].suffix(20))))) { claimed = true }
        }
        if !claimed {
            for needle in claims {
                var from = 0
                while let at = find(needle, in: bytes, from: from) {
                    let near = String(decoding: bytes[max(0, at - 20)..<min(bytes.count, at + needle.count + 80)], as: UTF8.self)
                    if hasYear(Substring(near)) { claimed = true; break }
                    from = at + 1
                }
                if claimed { break }
            }
        }
        if claimed { signs.strong += 1 }
        for name in ["isbn", "issn"] {
            if let at = find(Array((" " + name + " ").utf8), in: bytes, from: 0), bytes[at..<min(bytes.count, at + 24)].contains(where: { $0 >= 0x30 && $0 <= 0x39 }) {
                signs.strong += 1
                break
            }
        }
        if contains(bytes, rights) { signs.strong += 1 }
        if contains(bytes, reproduction) { signs.strong += 1 }
        if contains(bytes, library) { signs.strong += 1 }
        if contains(bytes, licences) { signs.strong += 1 }
        if hasPrintingNumbers(folded) { signs.strong += 1 }
        if contains(bytes, editions), hasYear(Substring(folded)) { signs.weak += 1 }
        if contains(bytes, publishers) { signs.weak += 1 }
        if contains(bytes, fiction) { signs.weak += 1 }
        return signs
    }

    /// "10 9 8 7 6 5 4 3 2 1" and "1 3 5 7 9 10 8 6 4 2".
    private static func hasPrintingNumbers(_ folded: String) -> Bool {
        var run: [Int] = []
        func isPrinting() -> Bool {
            guard run.count >= 5, run.count <= 20, run.allSatisfy({ $0 <= 99 }) else { return false }
            let steps = zip(run, run.dropFirst()).map { $1 - $0 }
            return steps.allSatisfy { $0 == -1 } || (run.count >= 8 && steps.allSatisfy { abs($0) <= 2 } && Set(run).count == run.count && run.contains(1))
        }
        for w in folded.split(separator: " ") {
            if let v = Int(w) { run.append(v) } else { if isPrinting() { return true }; run = [] }
        }
        return isPrinting()
    }

    /// Words that only stand on a title page: who wrote it, who published it, which edition, what kind of thesis.
    static func titlePageSigns(_ lines: [String]) -> Int {
        var by = false, publisher = false, edition = false, thesis = false, year = false
        for (i, line) in lines.enumerated() {
            let f = fold(line)
            let words = f.split(separator: " ")
            guard let first = words.first else { continue }
            if i > 0, words.count <= 12, ["by", "von", "par", "por", "di", "door", "av", "af", "autor", "auteur", "author", "autore", "penulis", "tac"].contains(String(first)) { by = true }
            let bytes = Array((" " + f + " ").utf8)
            if contains(bytes, publishers) || f.hasSuffix(" ltd") || f.hasSuffix(" limited") || f.contains(" and co ") || f.hasSuffix(" and co") { publisher = true }
            if contains(bytes, editions) || words.contains("edition") || words.contains("volume") { edition = true }
            if !Set(words.map(String.init)).isDisjoint(with: ["thesis", "dissertation", "tesis", "tesi", "proefschrift", "avhandling", "afhandling", "vaitoskirja", "skripsi", "submitted"]) { thesis = true }
            // French "thèse" would look like the English "these" without its accent.
            if line.utf8.count < 200, line.lowercased().contains("th\u{E8}se") { thesis = true }
            if words.count <= 6, hasYear(Substring(f)) { year = true }
        }
        return [by, publisher, edition, thesis, year].filter { $0 }.count
    }

    /// "Transcriber's Note", "PREPARER'S NOTE The text is based on ..."
    static func isTranscriberNote(_ line: String) -> Bool {
        let head = fold(String(line.prefix(80))).split(separator: " ").prefix(6)
        guard let k = head.firstIndex(where: { w in ["transcriber", "preparer", "transkription", "transcripteur", "transcriptor", "transcripcion", "trascrittore", "transcritor"].contains { w.hasPrefix($0) } }) else { return false }
        return k <= 3 && head.contains { ["note", "notes", "anmerkung", "anmerkungen", "nota", "notas"].contains(String($0)) }
    }

    private static let cities: Set<String> = [
        "london", "york", "paris", "leipzig", "berlin", "boston", "philadelphia", "chicago", "edinburgh", "glasgow", "dublin", "melbourne", "sydney", "toronto", "oxford",
        "cambridge", "madrid", "barcelona", "milano", "roma", "torino", "firenze", "amsterdam", "rotterdam", "antwerpen", "bruxelles", "brussel", "stockholm", "goteborg",
        "kobenhavn", "oslo", "kristiania", "helsinki", "munchen", "hamburg", "frankfurt", "stuttgart", "koln", "wien", "zurich", "bern", "basel", "geneve", "lausanne", "lyon",
        "warszawa", "krakow", "praha", "brno", "bratislava", "budapest", "bucuresti", "zagreb", "istanbul", "ankara", "lisboa", "porto", "rio", "mexico", "bogota",
        "jakarta", "hanoi", "tallinn", "tartu", "riga", "vilnius", "kaunas", "montreal", "quebec", "ottawa",
    ]
    private static let credits: Set<String> = [
        "translated", "translation", "translator", "illustrated", "illustrations", "illustrator", "edited", "editor", "introduction", "preface", "foreword", "ubersetzt",
        "ubersetzung", "ubersetzer", "illustriert", "herausgegeben", "vorwort", "traduit", "traduction", "traducteur", "illustre", "preface", "traduccion", "traducido",
        "ilustraciones", "ilustrado", "prologo", "tradotto", "traduzione", "illustrazioni", "prefazione", "traducao", "traduzido", "ilustracoes", "prefacio", "vertaald",
        "vertaling", "illustraties", "oversatt", "oversat", "oversattning", "suomentanut", "przelozyl", "przeklad", "prelozil", "preklad", "forditotta", "traducere", "preveo", "ceviren",
    ]

    /// "New York and Melbourne", "London: George Allen", "Illustrated by Hugh Thomson": a line that belongs to a title page when it stands
    /// under a title. A sentence with a city in it does not.
    static func isTitlePageCredit(_ line: String) -> Bool {
        let folded = fold(line).split(separator: " ")
        guard (1...14).contains(folded.count) else { return false }
        if folded.contains(where: { credits.contains(String($0)) }) { return !ImportText.endsSentence(line) || folded.count <= 10 }
        let isName = line.split(separator: " ").allSatisfy { w in w.count <= 3 || w.first.map { !$0.isLowercase } == true }
        return isName && folded.contains { cities.contains(String($0)) }
    }

    /// A dedication or a motto is a page of its own too, and people do read it.
    static func isDedication(_ lines: [String]) -> Bool {
        guard let first = lines.first else { return false }
        if let u = first.unicodeScalars.first, [0x22, 0x201C, 0x201E, 0xAB, 0x2018].contains(u.value) { return true }
        let words = fold(first).split(separator: " ")
        guard let w = words.first.map(String.init) else { return false }
        if words.count > 1, w == "in", words[1] == "memory" || words[1] == "memoriam" || words[1] == "loving" { return true }
        return ["for", "to", "fur", "pour", "para", "per", "voor", "till", "til", "dedicated", "dedicado", "gewidmet", "a", "dla", "pro"].contains(w) && lines.count <= 6
    }

    // MARK: Lists

    /// The page number at the end of an entry in a list of contents, and whether dots lead to it.
    struct EntryEnd { var value: Int; var roman: Bool; var leader: Bool; var hasText: Bool }

    static func entryEnd(_ line: String) -> EntryEnd? {
        let s = Array(line.unicodeScalars)
        var i = s.count
        while i > 0, s[i - 1] == " " || s[i - 1] == "." { i -= 1 }
        let end = i
        while i > 0, s[i - 1].properties.isAlphabetic || (s[i - 1].value >= 0x30 && s[i - 1].value <= 0x39) { i -= 1 }
        guard i < end, end - i <= 7 else { return nil }
        let token = Substring(String(String.UnicodeScalarView(s[i..<end])))
        let value: Int, isRoman: Bool
        if let v = Int(token), v >= 0, token.count <= 4 { value = v; isRoman = false }
        else if let v = roman(token), v <= 400 { value = v; isRoman = true } else { return nil }
        guard i == 0 || s[i - 1] == " " || s[i - 1] == "." || s[i - 1].value == 0x2026 || s[i - 1].value == 0x2013 || s[i - 1].value == 0xB7 || s[i - 1].value == 0xA0 else { return nil }
        var dots = 0, k = i
        while k > 0, s[k - 1] == " " || s[k - 1] == "." || s[k - 1].value == 0x2026 || s[k - 1].value == 0xB7 || s[k - 1] == "_" {
            if s[k - 1] != " " { dots += s[k - 1].value == 0x2026 ? 3 : 1 }
            k -= 1
        }
        let hasText = s[..<k].contains { $0.properties.isAlphabetic }
        // "I" at the end of a sentence is a word.
        if isRoman, dots < 3, hasText, token.count == 1 || token.first!.isUppercase { return nil }
        return EntryEnd(value: value, roman: isRoman, leader: dots >= 3, hasText: hasText)
    }

    /// Only dots, as they stand between a title and its page.
    static func isLeader(_ line: String) -> Bool {
        var dots = 0
        for u in line.unicodeScalars {
            if u == "." || u.value == 0x2026 || u.value == 0xB7 || u == "_" { dots += 1 } else if u != " " { return false }
        }
        return dots > 0
    }

    /// "defaultdict, 206" or "Obama, Barack, 201–203": a line of an index.
    static func isIndexLine(_ line: String) -> Bool {
        let s = Array(line.unicodeScalars)
        guard let last = s.last, s.count <= 120 else { return false }
        guard last.value >= 0x30 && last.value <= 0x39 || last == "f" || last == "n" || last == "," else {
            let f = fold(line)
            return f.hasPrefix("see ") || f.hasPrefix("see also ") || f.hasPrefix("siehe ") || f.hasPrefix("voir ") || f.hasPrefix("vease ")
        }
        // A number after a comma or a space, and no sentence.
        var digits = 0
        for i in s.indices where s[i].value >= 0x30 && s[i].value <= 0x39 { if i == 0 || s[i - 1] == " " || s[i - 1] == "," || s[i - 1].value == 0x2013 || s[i - 1] == "-" { digits += 1 } }
        return digits > 0 && !ImportText.endsSentence(line)
    }

    /// How many marks of a list of references an entry has: year, pages, volume, link, initials, a publisher or a journal.
    static func referenceSigns(_ entry: String) -> Int {
        var n = 0
        let f = " " + fold(entry) + " "
        if hasYear(Substring(f)) || f.contains(" in press ") || f.contains(" forthcoming ") || f.contains(" n d ") { n += 1 }
        let lower = entry.lowercased()
        if lower.contains("http") || lower.contains("doi") || lower.contains("www.") { n += 1 }
        if [" pp ", " pages ", " vol ", " no ", " ed ", " eds ", " isbn ", " p ", " s ", " v ", " n ", " nr ", " num "].contains(where: { f.contains($0) }) { n += 1 }
        if [" press ", " university ", " proceedings ", " journal ", " conference ", " arxiv ", " verlag ", " editorial ", " editions ", " edizioni ", " preprint ",
            " review ", " report ", " universidad ", " universitat ", " universite ", " revista ", " revue ", " zeitschrift ", " trans ", " available "].contains(where: { f.contains($0) }) || entry.contains(". In ") || entry.contains(" In: ") || entry.contains(" En: ") { n += 1 }
        let s = Array(entry.unicodeScalars)
        for i in s.indices.dropLast() where s[i].properties.isUppercase && s[i + 1] == "." && (i == 0 || !s[i - 1].properties.isAlphabetic) { n += 1; break }
        return n
    }

    /// The year where an entry of a list of references has it: "(2008).", ". 2017. ", "A., 2015, ".
    static func hasEntryYear(_ entry: String) -> Bool {
        let s = Array(entry.unicodeScalars)
        func digit(_ i: Int) -> Bool { s.indices.contains(i) && s[i].value >= 0x30 && s[i].value <= 0x39 }
        for i in s.indices where digit(i) && digit(i + 1) && digit(i + 2) && digit(i + 3) && !digit(i + 4) && (i == 0 || !digit(i - 1)) && (s[i] == "1" || s[i] == "2") {
            var e = i + 4
            if e < s.count, s[e].properties.isLowercase { e += 1 }          // 2018a
            guard i >= 2, e < s.count else { continue }
            if s[i - 1] == "(", s[e] == ")", e + 1 < s.count, s[e + 1] == "." || s[e + 1] == ":" || s[e + 1] == "," || (s[e + 1] == " " && e + 2 < s.count && !s[e + 2].properties.isLowercase) { return true }
            if s[i - 1] == " ", s[i - 2] == "." || s[i - 2] == ",", s[e] == "." || s[e] == ",", s[i - 2] == s[e] || s[i - 2] == "," { return true }
        }
        return false
    }

    /// The number an entry or a note begins with: "[12] ", "12. ", "12) ", "12 ". `rest` is where its text starts.
    static func leadingNumber(_ line: String) -> (value: Int, bracket: Bool, dotted: Bool, rest: Substring)? {
        var s = Substring(line)
        var bracket = false
        if let f = s.first, f == "[" || f == "(" { bracket = true; s.removeFirst() }
        let digits = s.prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, digits.count <= 4, let value = Int(digits) else { return nil }
        s = s.dropFirst(digits.count)
        var dotted = false
        if bracket {
            guard let c = s.first, c == "]" || c == ")" else { return nil }
            s.removeFirst()
            if s.first == "." || s.first == ":" { s.removeFirst() }
        } else if let c = s.first, c == "." || c == ")" || c == ":" {
            dotted = true
            s.removeFirst()
            if let next = s.first, next.isNumber { return nil }        // 1.2 is a section or a decimal
        }
        let rest = s.drop { $0 == " " || $0 == "\u{00A0}" || $0 == "\t" }
        return (value, bracket, dotted, rest)
    }

    // MARK: Blank pages

    private static let blankPhrases = phrases("""
    intentionally left blank|intentionally blank|left blank intentionally|intencionadamente en blanco|intencionalmente en blanco|laissée intentionnellement|\
    laissée blanche intentionnellement|laissée en blanc|absichtlich leer|absichtlich frei|lasciata intenzionalmente|lasciata bianca|intencionalmente em branco|\
    deixada em branco|opzettelijk leeg|opzettelijk blanco|avsiktligt tom|avsiktligt blank|avsiktligt lämnats|med vilje tom|bevidst tom|bevisst tom|tarkoituksella tyhjä|\
    tarkoituksellisesti tyhjä|celowo pozostawiona|celowo pusta|úmyslně ponechána|záměrně prázdná|zámerne prázdna|zámerne ponechaná|szándékosan üres|\
    szándékosan üresen|lăsată intenționat|intenționat goală|namjerno ostavljena|namjerno prazna|deixada en blanc|intencionadament en blanc|bilerek boş|\
    kasıtlı olarak boş|sengaja dikosongkan|sengaja dibiarkan kosong|cố ý để trống|tahtlikult tühi|tahtlikult tühjaks|apzināti atstāta tukša|tyčia palikta tuščia|\
    specialiai palikta tuščia
    """)

    static func isBlankNotice(_ text: String) -> Bool {
        ImportText.words(text) <= 16 && contains(Array((" " + fold(text) + " ").utf8), blankPhrases)
    }

    // MARK: Project Gutenberg

    enum Marker { case start, end }

    /// "*** START OF THE PROJECT GUTENBERG EBOOK ... ***" and its counterpart at the end, in the spellings used since the 1990s.
    static func gutenbergMarker(_ line: String) -> Marker? {
        guard line.utf8.count <= 400, line.trimmingCharacters(in: .whitespaces).hasPrefix("*") else { return nil }
        let f = " " + fold(line) + " "
        guard f.contains(" project gutenberg ") else { return nil }
        if f.contains(" start of the ") || f.contains(" start of this ") || f.contains(" start of project ") { return .start }
        if f.contains(" end of the ") || f.contains(" end of this ") || f.contains(" end of project ") { return .end }
        return nil
    }

    /// The line before the end marker in older files: "End of the Project Gutenberg EBook of ...".
    static func isGutenbergFarewell(_ line: String) -> Bool {
        let f = fold(line)
        return (f.hasPrefix("end of the project gutenberg") || f.hasPrefix("end of project gutenberg") || f.hasPrefix("end of this project gutenberg")) && f.utf8.count <= 300
    }

    /// The volunteers' line under the start marker: "Produced by ...".
    static func isGutenbergCredit(_ paragraph: String) -> Bool {
        guard ImportText.words(paragraph) <= 60 else { return false }
        let f = fold(paragraph)
        return ["produced by", "e text prepared by", "etext prepared by", "this etext was produced by", "this ebook was produced by", "this etext was prepared by",
                "transcribed from", "prepared by"].contains { f.hasPrefix($0) }
    }

    /// The book between Project Gutenberg's header and licence, or nil when one of the two marker lines is missing.
    /// Looks only at lines that begin with a star, so a text of many megabytes takes no time.
    static func gutenbergBody(of text: String) -> Range<String.Index>? {
        var copy = text
        struct Line { var start: Int; var end: Int; var marker: Marker }
        var found: [Line] = []
        let bounds: (Int, Int)? = copy.withUTF8 { b -> (Int, Int)? in
            func lineEnd(_ i: Int) -> Int { var j = i; while j < b.count, b[j] != 0x0A { j += 1 }; return j }
            func string(_ r: Range<Int>) -> String { String(decoding: b[r], as: UTF8.self) }
            var i = 0
            while i < b.count {
                var j = i
                while j < b.count, b[j] == 0x20 || b[j] == 0x09 || b[j] == 0x0D { j += 1 }
                if j < b.count, b[j] == 0x2A {
                    let e = lineEnd(j)
                    if e - j <= 400, let m = gutenbergMarker(string(j..<e)) { found.append(Line(start: i, end: e, marker: m)) }
                    i = e + 1
                } else {
                    while i < b.count, b[i] != 0x0A { i += 1 }
                    i += 1
                }
            }
            guard let s = found.first(where: { $0.marker == .start }), let e = found.last(where: { $0.marker == .end }), e.start > s.end else { return nil }
            func trimmed(_ r: Range<Int>) -> String { string(r).trimmingCharacters(in: .whitespacesAndNewlines) }
            // A long title wraps the marker over two or three lines.
            var from = s.end
            var tries = 0
            while tries < 3, !trimmed(s.start..<from).hasSuffix("*"), from < e.start {
                let next = lineEnd(from + 1)
                guard next < e.start else { break }
                from = next
                tries += 1
            }
            if !trimmed(s.start..<from).hasSuffix("*") { from = s.end }
            // The paragraph of credits under it.
            var p = from
            while p < e.start, b[p] <= 0x20 { p += 1 }
            var q = p
            while q < e.start, q - p < 800 {
                let le = lineEnd(q)
                if trimmed(q..<min(le, e.start)).isEmpty { break }
                q = min(le + 1, e.start)
            }
            if q > p, isGutenbergCredit(string(p..<q)) { from = q }
            // The farewell above the end marker.
            var to = e.start
            var k = to - 1
            while k > from, b[k] <= 0x20 { k -= 1 }
            var ls = k
            while ls > from, b[ls - 1] != 0x0A { ls -= 1 }
            if k > ls, isGutenbergFarewell(string(ls..<(k + 1))) { to = ls }
            // Begins at the first word: with "\r\n" the end of the marker line is the middle of a character, where no text can be cut.
            while from < to, b[from] <= 0x20 { from += 1 }
            return from <= to ? (from, to) : nil
        }
        guard let (from, to) = bounds else { return nil }
        let u = text.utf8
        let a = u.index(u.startIndex, offsetBy: from), z = u.index(u.startIndex, offsetBy: to)
        guard let lower = a.samePosition(in: text), let upper = z.samePosition(in: text) else { return nil }
        return lower..<upper
    }
}
