// Localised content for "de" (German, informal "du"). Two samples (explainer, Welcome guide) and
// seven calibration passages p1...p7 on the same topics as the English ones in CalibrationPassages.swift.
//
// Written for meaning, not word for word. Plain register (about school grade 7 to 8), conservative
// claims, no medical wording. Names are common in German-speaking countries. No digits in passages.
import Foundation

private let eyesText_de = """
Beim Lesen fühlt es sich an, als würden deine Augen gleichmäßig an jeder Zeile entlanggleiten. Das tun sie aber nicht. Deine Augen bewegen sich in einer Folge schneller Sprünge, zwischen denen sie kurz stillstehen. Einen Sprung nennt man Sakkade, einen Stopp nennt man Fixation. Fast das gesamte Lesen findet während der Stopps statt, wenn die Augen ruhig sind und dein Gehirn die Buchstaben aufnehmen kann.

Eine Sakkade ist extrem schnell. Sie dauert meist nur wenige Hundertstelsekunden, und währenddessen nimmst du kaum etwas wahr. Die Stopps dauern länger, oft etwa eine Viertelsekunde. Ein typischer Sprung überbrückt ungefähr sieben oder acht Buchstaben, aber die Weite hängt vom Text und vom Leser ab.

Du schaust nicht jedes Wort an. Kurze, vertraute Wörter wie „der“ und „und“ werden oft übersprungen, weil deine Augen sie schon teilweise erkennen, wenn du knapp daneben schaust. Längere oder unbekannte Wörter bekommen meistens einen längeren Blick. Manchmal springen die Augen auch zurück, um etwas zu überprüfen. Diese kleinen Rücksprünge heißen Regressionen, und jeder Mensch macht sie hin und wieder.

Am Ende einer Zeile müssen deine Augen zurück zum Anfang der nächsten wandern. Diese lange Bewegung heißt Zeilenwechsel, und sie ist eine der häufigsten Stellen, an denen man leicht die Zeile verliert. Die Augen landen vielleicht in der falschen Zeile oder mitten in der Zeile statt ganz am Anfang, sodass man dieselbe Zeile zweimal liest oder eine Zeile ganz überspringt. Das kann jedem passieren, und bei langen Zeilen passiert es öfter, weil der Weg zurück länger ist und die nächste Zeile schwerer zu finden ist.

Das ist ein Grund, warum kürzere Zeilen helfen können. Ist jede Zeile kürzer, wird auch der Zeilenwechsel kürzer, und es fällt leichter, am Anfang der nächsten Zeile zu landen. Ganz kurze Zeilen sind allerdings auch nicht ideal, denn sie bedeuten mehr Wege, und jeder Weg ist eine weitere Gelegenheit, die Zeile zu verlieren. Viele Menschen fühlen sich mit einer mittleren Länge wohl, oft etwa vierzig bis fünfzig Zeichen pro Zeile. Die beste Länge ist bei jedem anders, deshalb lohnt es sich, ein paar auszuprobieren.

Auch andere Dinge beeinflussen, wie leicht deine Augen sich zurechtfinden. Abstand zwischen den Zeilen gibt den Augen einen klaren Weg, dem sie folgen können, und Zeilen, die sehr eng beieinanderstehen, können ineinander verschwimmen. Abstand zwischen den Wörtern hilft deinem Gehirn zu erkennen, wo ein Wort endet und das nächste beginnt.

Nichts davon bedeutet, dass es nur einen richtigen Weg zu lesen gibt. Menschen unterscheiden sich darin, wie sich ihre Augen bewegen, wie schnell sie ermüden und welches Layout sich angenehm anfühlt. Wenn du oft die Zeile verlierst, kannst du ein paar kleine Änderungen ausprobieren, etwa eine kürzere Zeile oder mehr Abstand zwischen den Zeilen, und darauf achten, was sich leichter anfühlt. Lesen ist eine Fähigkeit, die aus vielen kleinen Teilen besteht, und deine Augen leisten bei jeder Seite, die du liest, erstaunlich viel schnelle Arbeit.
"""

private let welcomeText_de = """
## Willkommen

Das ist ein ruhiger Reader. Er zeigt deinen Text mit ruhigen Farben, gleichmäßigen Abständen und nichts, was sich von selbst bewegt. Lies ein kostenloses Buch oder füge deinen eigenen Text hinzu.

## Seiten oder Scrollen

Tippe rechts auf die Seite, um zur nächsten Seite zu gehen. Tippe links, um zurückzugehen. Die Seite wechselt sofort, ohne zu gleiten. Wenn du lieber scrollst, tippe beim Lesen auf „Einstellungen“ und wähle „Scrollen“. Alles geht auf beide Arten. Mit einer Tastatur blätterst du auch mit den Pfeiltasten rechts und links.

## Die Stelle behalten

Der graue Balken markiert die Zeile, die du gerade liest. Bewege ihn mit „Zeile nach unten“ und „Zeile nach oben“. Auf einer Tastatur drückst du die Taste nach unten oder nach oben. Der Balken springt immer eine Zeile weiter, und nur, wenn du es willst. Er folgt nie deinem Finger.

## Vorlesen

Tippe auf „Vorlesen“, und der Text wird dir vorgelesen. Das gesprochene Wort ist sanft und ruhig eingefärbt, so kannst du mitlesen. Du kannst jederzeit aufhören. Um nur ein Wort zu hören, halte es gedrückt.

## Es angenehm machen

In den Einstellungen änderst du Seitenfarbe, Abstände, Zeilenlänge und Schrift. Du weißt nicht, was dir gefällt? „Ausprobieren“ zeigt dir zwei Seiten, und du behältst die leichtere. Es gibt keine richtige Antwort, nur das, was für dich passt.

## Lernen in kleinen Schritten

„Lernen“ misst die Zeit, während du liest, und sagt dir, wann eine Pause dran ist. Wenn du magst, kann dabei ein leiser Klang laufen.

## Eigene Texte hinzufügen

Tippe in der Bibliothek auf „Text hinzufügen“, um etwas einzufügen, eine Datei zu wählen oder eine Seite zu scannen. Deine Texte merken sich, wo du aufgehört hast.

## Deine Privatsphäre

Deine Texte bleiben auf deinem Gerät. Es gibt keine Konten und kein Tracking. Lagom geht nur online, wenn du darum bittest: um Text von einem Link zu holen oder die natürliche Stimme zu laden.
"""

enum Content_de {
    static let samples: [(title: String, text: String, isMarkdown: Bool)] = [
        (title: "Wie sich deine Augen beim Lesen bewegen", text: eyesText_de, isMarkdown: false),
        (title: "Willkommen", text: welcomeText_de, isMarkdown: true),
    ]

    static let passages: [CalibrationPassage] = [
        CalibrationPassage(
            id: "p1",
            text: "Jeden Werktagmorgen legt die kleine Fähre am Osthafen ab und bringt Berufstätige, Schüler und ein paar Leute mit Fahrrädern über den Hafen ans andere Ufer. Kapitänin Lena steht ganz vorn und hält genau nach Nebel Ausschau, denn eine dichte Wolke über dem Wasser kann die Überfahrt deutlich langsamer machen als sonst. Die meisten Fahrgäste stehen lieber draußen am Geländer, auch wenn der Wind kalt ist. Letzte Woche ließ ein kleiner Junge seine rote Mütze ins Wasser fallen. Lena drosselte die Motoren, und ein Matrose hob die Mütze mit einer langen Stange zurück an Deck. Der Junge bedankte sich bei allen und trug sie für den Rest der Fahrt.",
            question: "Was hob der Matrose aus dem Wasser?",
            options: [
                "Ein Fahrradrad",
                "Die rote Mütze eines Kindes",
                "Ein dickes Tau",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p2",
            text: "An Backtagen steht Marta lange vor Sonnenaufgang auf. Sie mischt Mehl, Wasser, Salz und ein wenig Hefe in einer großen Schüssel und faltet den Teig geduldig mit nassen Händen, bis er glatt und elastisch ist. Dann muss der Teig mehrere Stunden lang an einem warmen Ort ruhen, damit er richtig aufgehen kann. Während Marta wartet, wischt sie die Arbeitsfläche ab und legt Backpapier zurecht. Hat sich der Teig in seiner Größe verdoppelt, formt sie ihn vorsichtig zu runden Broten und schneidet oben ein kleines Kreuz ein. Das fertig gebackene Brot lässt Marta immer vollständig auskühlen, bevor sie es anschneidet, denn warmes Brot kann innen klebrig werden.",
            question: "Was macht Marta, während der Teig aufgeht?",
            options: [
                "Sie putzt die Arbeitsfläche und legt Backpapier zurecht",
                "Sie heizt den Ofen vor und fettet die Formen ein",
                "Sie wiegt das nächste Mehl und Salz ab",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p3",
            text: "Das Fahrrad von Jonas klickte laut, sobald er in die Pedale trat. Am Abend stellte er es in der Garage auf den Kopf und drehte langsam das Hinterrad, während er genau auf das Geräusch horchte. Es kam von der Kette, die trocken und voller Schmutz war. Jonas wischte sie mit einem alten Lappen sauber und gab auf jedes Glied ein paar Tropfen Öl. Außerdem bemerkte er einen sehr dünnen Bremsbelag und tauschte ihn gegen einen neuen aus seinem Werkzeugkasten aus. Dann stellte er das Rad wieder auf die Reifen und fuhr einmal um den Block, um die Reparatur zu testen. Das Klicken war völlig verschwunden, und die Bremsen griffen fest.",
            question: "Was verursachte das Klicken?",
            options: [
                "Eine lockere Pedalschraube",
                "Ein verbogenes Hinterrad",
                "Eine trockene, schmutzige Kette",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p4",
            text: "Am Samstagmorgen setzte früh der Regen ein, deshalb kamen viel weniger Leute auf den Markt als sonst. Der Käsehändler zog eine blaue Plane über seinen Tisch, und der Blumenstand stellte seine Eimer unter einen großen Baum. Im überdachten Bereich verkaufte eine Frau heiße Suppe in Pappbechern, und an ihrem Stand bildete sich eine lange Schlange. Eine Gruppe von Musikern spielte am Eingang, und der Schlagzeuger klopfte im Takt zum Prasseln des Regens auf dem Dach. Gegen Mittag wurden die Wolken endlich dünner. Ein Apfelhändler schrieb mit Kreide ein Schild, auf dem Äpfel mit Druckstellen billiger angeboten wurden, und am späten Nachmittag war jede Tüte verkauft.",
            question: "Was verkaufte die Frau im überdachten Bereich?",
            options: [
                "Warmes Brot in Papiertüten",
                "Heiße Suppe in Pappbechern",
                "Heißen Tee in Gläsern",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p5",
            text: "Der alte Tomas kümmert sich seit vielen Jahren um den Leuchtturm auf der Möwenspitze. Jeden Abend steigt er die schmale Treppe zum Laternenhaus hinauf und putzt das dicke Glas sorgfältig mit einem weichen Tuch. Dann prüft er das Licht und schreibt ein paar Zeilen über das Wetter in ein schweres Notizbuch, denn Boote, die nachts vorbeifahren, sind auf den Lichtstrahl angewiesen, um von den gefährlichen Felsen fernzubleiben. Im Winter rüttelt der Wind am ganzen Turm, deshalb lässt Tomas unten in der Küche einen kleinen Ofen brennen. Manchmal schaut morgens die Besatzung eines Fischkutters vorbei, um Tee zu trinken und über das Meer zu reden.",
            question: "Was schreibt Tomas in sein Notizbuch?",
            options: [
                "Die Namen vorbeifahrender Boote",
                "Die Zahl der Fischkutter",
                "Das Wetter jedes Abends",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p6",
            text: "An der Ecke Ahornstraße gibt es einen Gemeinschaftsgarten mit etwa dreißig kleinen Beeten, und wer zu Hause keinen Garten hat, kann dort für eine niedrige Jahresgebühr Gemüse anbauen. Miras Beet liegt am Zaun, und sie pflanzt Tomaten, Bohnen und eine Reihe hoher Sonnenblumen. Jeden zweiten Sonntag treffen sich die Mitglieder, um Werkzeug zu teilen und Samen zu tauschen. Letzten Monat baute ein pensionierter Lehrer namens Herr Brandt aus alten Zaunbrettern eine Bank, damit alle im Schatten ausruhen konnten, und Mira brachte Limonade mit, um ihm zu danken. Jetzt ist die Bank der beliebteste Platz, auf dem die Gärtner nach einem langen Vormittag voller Unkrautjäten sitzen und plaudern.",
            question: "Was baute Herr Brandt für den Garten?",
            options: [
                "Eine Holzbank",
                "Einen Geräteschuppen",
                "Eine Regentonne",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p7",
            text: "Der Nachtzug verlässt die Stadt kurz nach Einbruch der Dunkelheit und fährt durch ruhiges Ackerland nach Norden. Dana hat ein kleines Bett im Schlafwagen, mit einem Vorhang, den sie zum Schutz vor Blicken zuziehen kann. Bevor sie sich hinlegt, geht sie in den Speisewagen und kauft eine Tasse Kakao. Durch das Fenster sieht sie die Lichter kleiner Dörfer vorbeiziehen, und dann ist da nur noch Dunkelheit. Das sanfte Schaukeln des Wagens macht sie bald müde, und im Morgengrauen klopft der Schaffner an jede Tür und sagt den Namen der nächsten Station an. Dana öffnet ihren Vorhang und sieht einen blassrosa Himmel über einem stillen See.",
            question: "Was kauft Dana, bevor sie sich hinlegt?",
            options: [
                "Ein frisches Sandwich",
                "Eine Tasse Kakao",
                "Eine Tasse Tee",
            ],
            answerIndex: 1
        ),
    ]
}
