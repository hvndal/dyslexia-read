// Localised content for "nl" (Dutch, informal "je"). Two samples (explainer, Welcome guide) and
// seven calibration passages p1...p7 on the same topics as the English ones in CalibrationPassages.swift.
//
// Written for meaning, not word for word. Plain register (about school grade 7 to 8), conservative
// claims, no medical wording. Names are common in the Netherlands and Belgium. No digits in passages.
import Foundation

private let eyesText_nl = """
Als je leest, voelt het alsof je ogen soepel langs elke regel glijden, maar dat doen ze niet. Je ogen bewegen in een reeks snelle sprongetjes met korte stops ertussen. Elke sprong heet een saccade en elke stop heet een fixatie. Bijna al het lezen gebeurt tijdens de stops, wanneer je ogen stilstaan en je hersenen de letters kunnen opnemen.

Een saccade is razendsnel. Hij duurt meestal maar een paar honderdsten van een seconde, en terwijl hij plaatsvindt, neem je bijna niets waar. De stops duren langer, vaak ongeveer een kwart seconde. Een gewone sprong overbrugt zo'n zeven of acht letters, al verschilt de afstand per tekst en per lezer.

Je kijkt niet naar elk woord. Korte, bekende woorden zoals „de“ en „en“ sla je vaak over, omdat je ogen ze gedeeltelijk al zien vanaf een plek vlak naast het punt waar je naar kijkt. Langere of onbekende woorden krijgen meestal een langere blik. Soms springen je ogen ook terug om iets na te kijken. Die kleine sprongen terug heten regressies, en elke lezer doet dat af en toe.

Aan het einde van een regel moeten je ogen terug naar het begin van de volgende. Die lange beweging heet de terugzwaai, en het is een van de plekken waar je het vaakst de regel kwijtraakt. Je ogen kunnen op de verkeerde regel terechtkomen, of halverwege de regel in plaats van aan het begin, zodat je dezelfde regel twee keer leest of een regel helemaal overslaat. Dat kan iedereen overkomen, en het gebeurt vaker bij lange regels, omdat de weg terug dan langer is en de volgende regel moeilijker te vinden is.

Dat is een reden waarom kortere regels kunnen helpen. Als elke regel korter is, is ook de terugzwaai korter, en is het makkelijker om aan het begin van de volgende regel te landen. Heel korte regels zijn ook niet ideaal, want die betekenen meer terugzwaaien, en elke terugzwaai is weer een kans om de regel kwijt te raken. Veel mensen vinden iets in het midden prettig, vaak rond de veertig tot vijftig tekens per regel. De beste lengte is voor ieder mens anders, dus het loont om er een paar uit te proberen.

Ook andere dingen bepalen hoe makkelijk je ogen hun weg vinden. Ruimte tussen de regels geeft je ogen een duidelijk pad om te volgen, en regels die heel dicht op elkaar staan, kunnen in elkaar overlopen. Ruimte tussen de woorden helpt je hersenen te zien waar het ene woord eindigt en het volgende begint.

Niets hiervan betekent dat er één juiste manier van lezen is. Mensen verschillen in hoe hun ogen bewegen, hoe snel ze moe worden en welke opmaak prettig voelt. Als je vaak je plek kwijtraakt, kun je een paar kleine veranderingen proberen, zoals een kortere regel of meer ruimte tussen de regels, en merken welke veranderingen het makkelijker maken. Lezen is een vaardigheid die uit veel kleine onderdelen bestaat, en je ogen doen elke keer dat je een pagina leest verrassend veel snel werk.
"""

private let welcomeText_nl = """
## Welkom

Dit is een rustige lezer. Je tekst staat er in rustige kleuren, met gelijkmatige afstanden en niets dat vanzelf beweegt. Lees een gratis boek of voeg je eigen tekst toe.

## Pagina’s of scrollen

Tik rechts op de pagina om naar de volgende pagina te gaan. Tik links om terug te gaan. De pagina wisselt meteen, zonder te schuiven. Scrol je liever? Tik dan tijdens het lezen op Instellingen en kies Scrollen. Alles werkt op beide manieren. Op een toetsenbord kun je ook bladeren met de pijltjes naar rechts en naar links.

## Je plek houden

De grijze balk markeert de regel die je leest. Verschuif hem met Regel omlaag en Regel omhoog. Op een toetsenbord druk je op de pijl omlaag of de pijl omhoog. De balk gaat één regel per keer, en alleen als jij dat vraagt. Hij volgt nooit je vinger.

## Luisteren

Tik op Voorlezen en de tekst wordt voorgelezen. Het woord dat wordt uitgesproken, krijgt een zachte, rustige kleur, zodat je kunt meelezen. Je kunt altijd stoppen. Wil je maar één woord horen? Houd het dan ingedrukt.

## Maak het prettig

In Instellingen wijzig je de paginakleur, de afstanden, de regellengte en het lettertype. Weet je niet wat je fijn vindt? Proberen laat je twee pagina’s zien, en jij houdt de makkelijkste. Er is geen goed antwoord, alleen wat voor jou werkt.

## Studeren in kleine stappen

Studeren houdt de tijd bij terwijl je leest, en zegt wanneer het tijd is voor een pauze. Als je wilt, klinkt er een zacht geluid bij.

## Je eigen tekst toevoegen

Tik in de bibliotheek op Tekst toevoegen om iets te plakken, een bestand te kiezen of een pagina te scannen. Je teksten onthouden waar je bent gestopt.

## Je privacy

Je teksten blijven op je apparaat. Er zijn geen accounts en er is geen tracking. Lagom gaat alleen online als jij dat vraagt: om tekst van een link te halen, of om de natuurlijke stem te downloaden.
"""

enum Content_nl {
    static let samples: [(title: String, text: String, isMarkdown: Bool)] = [
        (title: "Hoe je ogen bewegen als je leest", text: eyesText_nl, isMarkdown: false),
        (title: "Welkom", text: welcomeText_nl, isMarkdown: true),
    ]

    static let passages: [CalibrationPassage] = [
        CalibrationPassage(
            id: "p1",
            text: "Elke werkdagochtend vertrekt de kleine veerboot van de oostelijke pier en brengt hij werknemers, scholieren en een paar mensen met fietsen over de haven naar de overkant. Kapitein Lena staat helemaal voorop en let goed op mist, want een dikke wolk boven het water kan de overtocht veel langzamer maken dan normaal. De meeste passagiers staan liever buiten langs de reling, ook als het koud waait. Vorige week liet een jongetje zijn rode muts in het water vallen. Lena minderde vaart, en een matroos tilde de muts met een lange stok terug aan dek. Het jongetje bedankte iedereen en droeg de muts de rest van de reis.",
            question: "Wat tilde de matroos uit het water?",
            options: [
                "Een fietswiel",
                "Een dik touw",
                "De rode muts van een kind",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p2",
            text: "Op bakdagen staat Lotte lang voor zonsopgang op. Ze mengt bloem, water, zout en een beetje gist in een grote kom en vouwt het deeg geduldig met natte handen tot het glad en soepel aanvoelt. Daarna moet het deeg enkele uren op een warme plek rusten, zodat het goed kan rijzen. Terwijl Lotte wacht, veegt ze het aanrecht schoon en legt ze bakpapier klaar. Als het deeg dubbel zo groot is geworden, vormt ze er voorzichtig ronde broden van en snijdt ze bovenop elk brood een klein kruisje. Het afgebakken brood laat Lotte altijd helemaal afkoelen voordat ze het snijdt, want warm brood kan van binnen plakkerig worden.",
            question: "Wat doet Lotte terwijl het deeg rijst?",
            options: [
                "Ze verwarmt de oven en vet de bakvormen in",
                "Ze veegt het aanrecht schoon en legt bakpapier klaar",
                "Ze weegt de volgende bloem en het zout af",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p3",
            text: "De fiets van Daan maakte een luid tikkend geluid zodra hij de pedalen rondtrapte. Die avond zette hij hem ondersteboven in de garage en draaide hij langzaam het achterwiel rond, terwijl hij goed luisterde naar het probleem. Het geluid kwam van de ketting, die droog en vies was, dus Daan veegde hem schoon met een oude doek en deed een paar druppels olie op elke schakel. Hij zag ook dat een remblokje erg dun was geworden, en hij verving het door een nieuw exemplaar uit zijn gereedschapskist. Daarna zette hij de fiets weer rechtop en reed een rondje om het blok om de reparatie te testen. Het getik was helemaal verdwenen en de remmen voelden stevig.",
            question: "Waardoor kwam het tikkende geluid?",
            options: [
                "Een droge, vuile ketting",
                "Een losse pedaalbout",
                "Een verbogen achterwiel",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p4",
            text: "Zaterdagochtend begon het al vroeg te regenen, dus er kwamen veel minder mensen naar de markt dan normaal. De kaasverkoper trok een blauw zeil over zijn tafel en de bloemenkraam zette zijn emmers onder een grote boom. In het overdekte deel verkocht een vrouw warme soep in papieren bekers, en bij haar kraam ontstond een lange rij. Een groepje muzikanten speelde bij de ingang, en de drummer tikte mee met het getrommel van de regen op het dak. Rond het middaguur werden de wolken eindelijk dunner. Een appelverkoper schreef met krijt een bordje waarop hij beschadigd fruit voor een lagere prijs aanbood, en tegen het eind van de middag was elke zak verkocht.",
            question: "Wat verkocht de vrouw in het overdekte deel?",
            options: [
                "Warm brood in papieren zakken",
                "Warme thee in glazen potjes",
                "Warme soep in papieren bekers",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p5",
            text: "Oude Wim zorgt al jaren voor de vuurtoren op Meeuwenpunt. Elke avond klimt hij de smalle trap op naar de lantaarn en maakt hij het dikke glas voorzichtig schoon met een zachte doek. Daarna controleert hij het licht en schrijft hij een paar regels over het weer in een zwaar notitieboek, want schepen die 's nachts voorbijvaren, hebben de lichtbundel nodig om uit de buurt van de gevaarlijke rotsen te blijven. In de winter schudt de wind de hele toren door elkaar, daarom houdt Wim beneden in de keuken een klein kacheltje aan. Soms komt 's ochtends de bemanning van een vissersboot langs om thee te drinken en over de zee te praten.",
            question: "Wat schrijft Wim in zijn notitieboek?",
            options: [
                "Het weer van elke avond",
                "De namen van voorbijvarende schepen",
                "Het aantal vissersboten",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p6",
            text: "Op de hoek van de Esdoornstraat ligt een gemeenschapstuin met ongeveer dertig kleine perkjes, en mensen die thuis geen tuin hebben, kunnen daar voor een lage jaarlijkse bijdrage groenten telen. Sannes perkje ligt bij het hek, en ze plant er tomaten, bonen en een rij hoge zonnebloemen. Elke tweede zondag komen de leden bijeen om gereedschap te delen en zaden te ruilen. Vorige maand maakte een gepensioneerde leraar, meneer De Vries, van oude hekplanken een bankje, zodat iedereen in de schaduw kon uitrusten, en Sanne bracht limonade mee om hem te bedanken. Nu is het bankje de populairste plek waar de tuinders na een lange ochtend wieden gaan zitten kletsen.",
            question: "Wat maakte meneer De Vries voor de tuin?",
            options: [
                "Een gereedschapsschuur",
                "Een houten bankje",
                "Een regenton",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p7",
            text: "De nachttrein verlaat de stad zodra het donker is en rijdt noordwaarts door stil boerenland. Femke heeft een klein bed in de slaapwagen, met een gordijn dat ze dicht kan trekken voor haar privacy. Voordat ze gaat liggen, loopt ze naar de restauratiewagen en koopt ze een kop chocolademelk. Door het raam ziet ze de lichtjes van kleine dorpen voorbijgaan, en daarna is er alleen nog duisternis. Het zachte schommelen van de wagon maakt haar al snel slaperig, en bij zonsopgang klopt de conducteur op elke deur en kondigt hij de naam van het volgende station aan. Femke schuift haar gordijn open en ziet een bleekroze hemel boven een rustig meer.",
            question: "Wat koopt Femke voordat ze gaat liggen?",
            options: [
                "Een vers broodje",
                "Een kop thee",
                "Een kop chocolademelk",
            ],
            answerIndex: 2
        ),
    ]
}
