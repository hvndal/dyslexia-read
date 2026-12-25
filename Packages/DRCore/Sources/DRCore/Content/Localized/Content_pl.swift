// Localised content for "pl" (Polish, informal "ty"). Two samples (explainer, Welcome guide) and
// seven calibration passages p1...p7 on the same topics as the English ones in CalibrationPassages.swift.
//
// Written for meaning, not word for word. Plain register (about school grade 7 to 8), conservative
// claims, no medical wording. Names are common in Poland. No digits in passages.
// UI terms used in the Welcome guide: strona, następna strona, poprzednia strona, szary pasek, Słuchaj, Ustawienia.
import Foundation

private let eyesText_pl = """
Kiedy czytasz, wydaje się, że oczy płynnie suną wzdłuż każdej linijki, ale tak nie jest. Twoje oczy poruszają się serią szybkich skoków z krótkimi przystankami pomiędzy nimi. Każdy skok nazywa się sakkadą, a każdy przystanek fiksacją. Prawie całe czytanie dzieje się podczas przystanków, kiedy oczy są nieruchome, a mózg może spokojnie przyjąć litery.

Sakkada jest niezwykle szybka. Trwa zwykle zaledwie kilka setnych sekundy i w tym czasie dostrzegasz bardzo niewiele. Przystanki są dłuższe, często mniej więcej ćwierć sekundy. Typowy skok obejmuje około siedmiu lub ośmiu liter, chociaż odległość zmienia się w zależności od tekstu i konkretnego czytelnika.

Nie patrzysz na każde słowo. Krótkie, znajome słowa, takie jak „i” czy „w”, często się pomija, bo oczy częściowo widzą je z miejsca tuż obok punktu, na który patrzysz. Dłuższe lub nieznane słowa zwykle dostają dłuższe spojrzenie. Czasem oczy skaczą też do tyłu, żeby coś sprawdzić albo jeszcze raz spojrzeć na słowo. Te małe skoki wstecz, zwane regresjami, zdarzają się każdemu czytelnikowi od czasu do czasu.

Gdy dojdziesz do końca linijki, oczy muszą wrócić na początek następnej. Ten długi ruch nazywa się ruchem powrotnym i właśnie przy nim najłatwiej zgubić miejsce w tekście. Oczy mogą trafić na złą linijkę albo w połowę linijki zamiast na jej początek, więc możesz przeczytać tę samą linijkę dwa razy albo całkiem pominąć jedną. Może się to zdarzyć każdemu, a przy długich linijkach zdarza się częściej, bo droga powrotna jest dłuższa i trudniej od razu znaleźć właściwą następną linijkę.

To jeden z powodów, dla których krótsze linijki mogą pomagać. Gdy każda linijka jest krótsza, ruch powrotny też jest krótszy i łatwiej trafić na początek następnej. Bardzo krótkie linijki również nie są idealne, bo oznaczają więcej podróży, a każda podróż to kolejna szansa na potknięcie. Wielu czytelników dobrze czuje się z czymś pośrodku, często od czterdziestu do pięćdziesięciu znaków w jednej linijce. Najlepsza długość jest inna dla każdego, więc warto wypróbować kilka różnych.

Na to, jak łatwo oczy znajdują drogę, wpływają też inne rzeczy. Odstęp między linijkami daje oczom wyraźną ścieżkę do podążania, więc linijki ustawione bardzo blisko siebie mogą zlewać się ze sobą. Odstęp między słowami pomaga mózgowi zobaczyć, gdzie kończy się jedno słowo, a zaczyna następne, dzięki czemu łatwiej rozpoznać każde z nich.

Nic z tego nie znaczy, że istnieje jeden właściwy sposób czytania. Ludzie różnią się tym, jak poruszają się ich oczy, jak szybko się męczą i jaki układ tekstu jest dla nich wygodny. Jeśli często gubisz miejsce, możesz wypróbować kilka drobnych zmian, na przykład krótszą linijkę albo większy odstęp między linijkami, i zauważyć, które z nich są dla ciebie łatwiejsze. Czytanie to umiejętność złożona z wielu małych części, a twoje oczy wykonują niezwykłą ilość szybkiej pracy za każdym razem, gdy czytasz nawet jedną stronę.
"""

private let welcomeText_pl = """
## Witaj

To spokojny czytnik. Pokazuje Twój tekst w łagodnych kolorach, z równymi odstępami i bez niczego, co rusza się samo. Możesz przeczytać tu darmową książkę albo dodać własny tekst, który chcesz przeczytać.

## Strony lub przewijanie

Dotknij prawej strony ekranu, aby przejść do następnej strony. Dotknij lewej, aby wrócić. Strona zmienia się od razu, bez przesuwania. Jeśli wolisz przewijać, dotknij Ustawienia podczas czytania i wybierz Przewijanie. Wszystko działa tak samo w obu trybach. Jeśli masz klawiaturę, strony możesz zmieniać też strzałkami w prawo i w lewo.

## Trzymanie się linijki

Szary pasek zaznacza linijkę, którą czytasz. Przesuwaj go przyciskami Linijka niżej i Linijka wyżej. Na klawiaturze naciśnij strzałkę w dół lub w górę. Pasek przesuwa się o jedną linijkę i tylko wtedy, gdy o to poprosisz. Nigdy nie podąża za palcem.

## Słuchanie

Dotknij Słuchaj, a tekst zostanie przeczytany na głos. Czytane słowo ma delikatne, stałe podświetlenie, więc łatwo je śledzić. Możesz przerwać w każdej chwili. Aby usłyszeć tylko jedno słowo, przytrzymaj je.

## Jak ustawić wygodnie

W Ustawieniach zmienisz kolor strony, odstępy, długość linijki i czcionkę. Nie wiesz, co lubisz? Wypróbuj pokazuje dwie strony, a Ty zostawiasz łatwiejszą. Nie ma dobrej odpowiedzi, jest tylko to, co działa dla Ciebie.

## Nauka małymi krokami

Nauka pilnuje czasu, gdy czytasz, i mówi, kiedy pora na przerwę. W tle może grać cichy dźwięk, jeśli taki lubisz.

## Dodawanie własnego tekstu

Dotknij Dodaj tekst w bibliotece, aby coś wkleić, wybrać plik lub zeskanować stronę. Teksty pamiętają, gdzie kończy się Twoje czytanie.

## Twoja prywatność

Twoje teksty zostają na Twoim urządzeniu i nigdzie nie trafiają. Nie ma kont i nie ma śledzenia. Lagom łączy się z internetem tylko na Twoją prośbę: aby pobrać tekst z linku albo naturalny głos.
"""

enum Content_pl {
    static let samples: [(title: String, text: String, isMarkdown: Bool)] = [
        (title: "Jak poruszają się twoje oczy podczas czytania", text: eyesText_pl, isMarkdown: false),
        (title: "Witaj", text: welcomeText_pl, isMarkdown: true),
    ]

    static let passages: [CalibrationPassage] = [
        CalibrationPassage(
            id: "p1",
            text: "W każdy dzień roboczy rano mały prom odpływa ze wschodniego nabrzeża i przewozi pracowników, uczniów oraz kilka osób z rowerami przez port na drugi brzeg. W pogodny dzień przeprawa trwa zaledwie kwadrans. Kapitan Lena stoi z przodu i uważnie wypatruje mgły, bo gęsty obłok nad wodą potrafi znacznie wydłużyć rejs. Większość pasażerów woli stać na zewnątrz przy relingu, nawet gdy wiatr jest zimny. W zeszłym tygodniu, tuż przed przybiciem do brzegu, mały chłopiec upuścił do wody swoją czerwoną czapkę. Lena zwolniła silniki, a marynarz długim bosakiem wydobył czapkę z powrotem na pokład. Chłopiec podziękował wszystkim i do końca rejsu nosił ją na głowie, mocno naciągniętą na uszy.",
            question: "Co marynarz wyłowił z wody?",
            options: [
                "Koło od roweru",
                "Zwój grubej liny",
                "Czerwoną czapkę dziecka",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p2",
            text: "W dni pieczenia Marta wstaje na długo przed świtem, kiedy w domu jest jeszcze cicho i ciemno. Miesza mąkę, wodę, sól i odrobinę drożdży w dużej misce, a potem składa ciasto mokrymi rękami, aż stanie się gładkie i sprężyste. Ciasto musi odpoczywać w ciepłym miejscu przez kilka godzin, żeby dobrze wyrosło, więc Marta przykrywa miskę czystą ściereczką. Kiedy czeka, Marta sprząta blat i przygotowuje kamienie do pieczenia, a w domu pachnie drożdżami. Gdy ciasto podwoi objętość, ostrożnie formuje z niego okrągłe bochenki i nacina na każdym mały krzyżyk. Gotowy chleb zawsze zostawia do całkowitego wystygnięcia przed krojeniem, ponieważ ciepły chleb może być w środku kleisty.",
            question: "Co robi Marta, gdy ciasto rośnie?",
            options: [
                "Rozgrzewa piekarnik i smaruje formy",
                "Sprząta blat i przygotowuje kamienie do pieczenia",
                "Odważa kolejną porcję mąki i soli",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p3",
            text: "Rower Kuby wydawał głośne klikanie za każdym razem, gdy obracał pedały. Klikanie słychać było już z daleka, a sąsiedzi odwracali głowy. Wieczorem przewrócił go w garażu do góry kołami i powoli kręcił tylnym kołem, uważnie nasłuchując, skąd dochodzi hałas. Dźwięk wydobywał się z łańcucha, który był suchy i oblepiony brudem, więc Kuba wytarł go starą szmatką i na każde ogniwo nałożył kilka kropli oleju. Zauważył też, że jeden klocek hamulcowy bardzo się wytarł, i wymienił go na nowy ze swojej skrzynki z narzędziami. Po postawieniu roweru na kołach przejechał się wokół całego osiedla, żeby sprawdzić naprawę. Klikanie całkiem zniknęło, a hamulce działały pewnie i cicho.",
            question: "Co powodowało klikanie?",
            options: [
                "Suchy, brudny łańcuch",
                "Luźna śruba w pedale",
                "Wygięte tylne koło",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p4",
            text: "W sobotę rano zaczął padać deszcz, więc na targ przyszło dużo mniej osób niż zwykle. Sprzedawca sera naciągnął niebieską plandekę na swój stół, a stoisko z kwiatami przeniosło wiadra pod duże drzewo. Pod zadaszeniem kobieta sprzedawała gorącą zupę w papierowych kubkach i przy jej stoisku ustawiła się długa kolejka ludzi. Przy wejściu grali muzycy, a perkusista wybijał rytm w takt szumu deszczu na dachu. Kilkoro dzieci skakało po kałużach przed wejściem. Około południa chmury wreszcie zaczęły się przerzedzać i między straganami pojawiły się promyki słońca. Sprzedawca jabłek napisał kredą na tabliczce, że obite owoce są w niższej cenie, i późnym popołudniem każda torba była sprzedana.",
            question: "Co sprzedawała kobieta pod zadaszeniem?",
            options: [
                "Ciepły chleb w papierowych torbach",
                "Gorącą herbatę w szklanych słoikach",
                "Gorącą zupę w papierowych kubkach",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p5",
            text: "Stary Tomasz od wielu lat opiekuje się latarnią morską na Mewim Przylądku. Wieża jest stara i biała, z czerwonym paskiem tuż pod lampą. Do najbliższej wsi trzeba stamtąd iść ponad godzinę. Każdego wieczoru wchodzi po wąskich schodach do pomieszczenia z lampą i starannie czyści grube szkło miękką ściereczką. Potem sprawdza światło, ponieważ łodzie przepływające nocą polegają na promieniu, żeby omijać niebezpieczne skały, i zapisuje kilka zdań o pogodzie w ciężkim zeszycie. Zimą wiatr trzęsie całą wieżą, więc Tomasz pali w małym piecu w kuchni na dole, żeby nie zmarznąć. Czasem rano wpada załoga kutra, żeby wypić herbatę i porozmawiać o morzu, a Tomasz zawsze chętnie słucha ich opowieści.",
            question: "Co Tomasz zapisuje w zeszycie?",
            options: [
                "Nazwy przepływających łodzi",
                "Pogodę z każdego wieczoru",
                "Liczbę załóg kutrów",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p6",
            text: "Na rogu ulicy Klonowej jest ogród społeczny z około trzydziestoma małymi działkami, a ludzie, którzy nie mają ogródka przy domu, mogą tam uprawiać warzywa za niską roczną opłatę. Działka Zosi leży przy płocie, w najsłoneczniejszym kącie ogrodu, a ona sadzi pomidory, fasolę i rząd wysokich słoneczników. Co drugą niedzielę wszyscy członkowie spotykają się przy bramie, żeby podzielić się narzędziami i wymienić nasiona. W zeszłym miesiącu emerytowany nauczyciel, pan Brzeziński, zbudował ławkę ze starych desek z płotu, żeby każdy mógł odpocząć w cieniu, a Zosia przyniosła lemoniadę, żeby mu podziękować. Teraz ławka jest najpopularniejszym miejscem, w którym ogrodnicy siadają, żeby odpocząć i porozmawiać po długim przedpołudniu pielenia i podlewania.",
            question: "Co zbudował pan Brzeziński dla ogrodu?",
            options: [
                "Drewnianą ławkę",
                "Szopę na narzędzia",
                "Beczkę na deszczówkę",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p7",
            text: "Pociąg nocny odjeżdża z miasta zaraz po zmroku i jedzie na północ przez spokojne tereny rolnicze. Ola ma małe łóżko w wagonie sypialnym z zasłoną, którą może zasunąć dla prywatności. Zanim się położy, idzie do wagonu restauracyjnego i kupuje kubek kakao, które niesie ostrożnie z powrotem przez wąski korytarz. Przez okno patrzy, jak mijają ją światła małych wiosek, a potem jest już tylko ciemność i szum kół. Delikatne, miarowe kołysanie wagonu szybko ją usypia, a o świcie konduktor puka cicho do każdych drzwi i ogłasza nazwę następnej stacji. Ola odsuwa zasłonę i widzi bladoróżowe niebo nad spokojnym jeziorem, na którym unosi się cienka mgła.",
            question: "Co kupuje Ola, zanim się położy?",
            options: [
                "Świeżą kanapkę",
                "Kubek herbaty",
                "Kubek kakao",
            ],
            answerIndex: 2
        ),
    ]
}
