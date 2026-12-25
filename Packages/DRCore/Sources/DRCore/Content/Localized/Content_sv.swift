// Localised content for "sv" (Swedish, informal "du"). Two samples (explainer, Welcome guide) and
// seven calibration passages p1...p7 on the same topics as the English ones in CalibrationPassages.swift.
//
// Written for meaning, not word for word. Plain register (about school grade 7 to 8), conservative
// claims, no medical wording. Names are common in Sweden. No digits in passages.
// UI terms used in the Welcome guide: sida, nästa sida, föregående sida, grå list, Läs upp, Inställningar.
import Foundation

private let eyesText_sv = """
När du läser känns det som om blicken glider mjukt längs varje rad, men det gör den inte. Dina ögon rör sig i en serie snabba hopp med korta stopp emellan. Varje hopp kallas en sackad och varje stopp kallas en fixering. Nästan all läsning sker under stoppen, när ögonen står stilla och hjärnan kan ta in bokstäverna.

En sackad är oerhört snabb. Den varar oftast bara några hundradelar av en sekund, och under tiden tar du in väldigt lite. Stoppen är längre, ofta ungefär en fjärdedels sekund. Ett typiskt hopp täcker omkring sju eller åtta bokstäver, men avståndet varierar med texten och med läsaren.

Du tittar inte på varje ord. Korta, välbekanta ord som ”och” och ”att” hoppas ofta över, eftersom ögonen delvis kan se dem från platsen precis bredvid där du tittar. Längre eller ovanliga ord får vanligtvis en längre blick. Ibland hoppar ögonen också bakåt för att kontrollera något. De små hoppen bakåt kallas regressioner, och de händer alla läsare då och då.

När du kommer till slutet av en rad måste ögonen färdas tillbaka till början av nästa. Den långa rörelsen kallas returrörelse, och det är en av de vanligaste platserna där man tappar bort sig. Ögonen kan landa på fel rad, eller en bit in på raden i stället för i början, så att du läser samma rad två gånger eller hoppar över en rad helt. Det kan hända vem som helst, och det sker oftare med långa rader, eftersom vägen tillbaka är längre och nästa rad är svårare att hitta.

Det är en av anledningarna till att kortare rader kan hjälpa. När varje rad är kortare blir returrörelsen också kortare, och det är lättare att landa i början av nästa rad. Mycket korta rader är inte heller idealiska, för då blir det fler resor, och varje resa är ännu ett tillfälle att snubbla. Många läsare trivs med något mittemellan, ofta ungefär fyrtio till femtio tecken på en rad. Den bästa längden är olika för varje person, så det är värt att prova några.

Andra saker påverkar också hur lätt ögonen hittar rätt. Utrymmet mellan raderna ger ögonen en tydlig väg att följa, så rader som sitter tätt ihop kan flyta ihop. Utrymmet mellan orden hjälper hjärnan att se var ett ord slutar och nästa börjar.

Inget av detta betyder att det finns ett enda rätt sätt att läsa. Människor skiljer sig åt i hur ögonen rör sig, hur snabbt de blir trötta och vilken layout som känns bekväm. Om du ofta tappar bort dig i texten kan du prova några små ändringar, till exempel en kortare rad eller mer utrymme mellan raderna, och lägga märke till vilka som känns lättare. Läsning är en färdighet som består av många små delar, och dina ögon gör ett anmärkningsvärt snabbt arbete varje gång du läser en sida.
"""

private let welcomeText_sv = """
## Välkommen

Det här är en stilla läsare. Den visar din text med lugna färger, jämna avstånd och inget som rör sig av sig själv. Läs en gratis bok eller lägg till egen text.

## Sidor eller skrollning

Tryck på höger sida av sidan för att gå till nästa sida. Tryck på vänster sida för att gå tillbaka. Sidan byts direkt, utan att glida. Vill du hellre skrolla? Tryck på Inställningar medan du läser och välj Skrolla. Allt fungerar på båda sätten. På ett tangentbord bläddrar du också med höger och vänster piltangent.

## Hålla din plats

Den grå listen markerar raden du läser. Flytta den med Rad ned och Rad upp. På ett tangentbord trycker du på nedpilen eller uppilen. Listen flyttas en rad i taget, och bara när du ber den. Den följer aldrig ditt finger.

## Lyssna

Tryck på Läs upp så läses texten upp. Ordet som sägs får en mjuk, stilla färg, så att du kan följa med. Du kan stoppa när du vill. Vill du bara höra ett ord? Håll in det.

## Gör det bekvämt

I Inställningar ändrar du sidfärg, avstånd, radlängd och typsnitt. Vet du inte vad du gillar? Prova visar två sidor, och du behåller den som är lättast. Det finns inget rätt svar, bara det som fungerar för dig.

## Studera i små steg

Studera håller tiden medan du läser och säger till när det är dags för paus. Ett stilla ljud kan spelas i bakgrunden om du vill.

## Lägga till egen text

Tryck på Lägg till text i biblioteket för att klistra in något, välja en fil eller skanna en sida. Dina texter minns var du slutade.

## Din integritet

Dina texter stannar på din enhet. Det finns inga konton och ingen spårning. Lagom går bara ut på internet när du ber om det: för att hämta en text från en länk eller för att hämta den naturliga rösten.
"""

enum Content_sv {
    static let samples: [(title: String, text: String, isMarkdown: Bool)] = [
        (title: "Så rör sig dina ögon när du läser", text: eyesText_sv, isMarkdown: false),
        (title: "Välkommen", text: welcomeText_sv, isMarkdown: true),
    ]

    static let passages: [CalibrationPassage] = [
        CalibrationPassage(
            id: "p1",
            text: "Varje vardagsmorgon lämnar den lilla färjan östra kajen och för arbetare, studenter och några personer med cyklar över hamnen till andra stranden. Överfarten tar bara en kvart i klart väder. Kapten Lena står längst fram och spanar noga efter dimma, eftersom ett tjockt moln över vattnet kan göra resan mycket långsammare än vanligt. De flesta passagerare vill helst stå ute vid relingen, även när vinden är kall. Förra veckan tappade en liten pojke sin röda mössa i vattnet. Lena saktade ner motorerna, och en matros lyfte upp mössan på däck med en lång stång. Pojken tackade alla och hade den på sig under resten av turen.",
            question: "Vad lyfte matrosen upp ur vattnet?",
            options: [
                "Ett cykelhjul",
                "Ett barns röda mössa",
                "Ett tjockt rep",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p2",
            text: "På bakdagar går Marta upp långt före soluppgången. Hon blandar mjöl, vatten, salt och lite jäst i en stor skål och viker degen med blöta händer tills den känns slät och smidig. Sedan måste degen vila på en varm plats i flera timmar så att den hinner jäsa ordentligt. Medan hon väntar torkar Marta av bänken och ställer fram sina bakstenar. När degen har fördubblats i storlek formar hon den försiktigt till runda bröd och skär ett litet kryss i toppen på varje. Marta låter alltid det färdiga brödet svalna helt innan hon skär upp det, eftersom varmt bröd kan bli kladdigt inuti.",
            question: "Vad gör Marta medan degen jäser?",
            options: [
                "Hon torkar av bänken och ställer fram bakstenar",
                "Hon värmer ugnen och smörjer formarna",
                "Hon väger upp nästa sats mjöl och salt",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p3",
            text: "Sams cykel gav ifrån sig ett högt klickande ljud varje gång han trampade runt. På kvällen vände han den upp och ner i garaget och snurrade sakta på bakhjulet medan han lyssnade noga efter felet. Ljudet kom från kedjan, som var torr och full av smuts, så Sam torkade den ren med en gammal trasa och droppade lite olja på varje länk. Han märkte också att ena bromsklossen hade blivit mycket tunn, och han bytte ut den mot en ny från verktygslådan. När cykeln stod upprätt igen cyklade han ett varv runt kvarteret för att pröva reparationen. Klickandet var helt borta, och bromsarna kändes fasta.",
            question: "Vad orsakade klickandet?",
            options: [
                "En lös pedalbult",
                "Ett böjt bakhjul",
                "En torr, smutsig kedja",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p4",
            text: "Regnet började tidigt på lördagsmorgonen, så det kom mycket färre människor till marknaden än vanligt. Ostförsäljaren drog en blå presenning över sitt bord, och blomsterståndet flyttade sina hinkar under ett stort träd. Inne i den övertäckta delen sålde en kvinna varm soppa i pappersmuggar, och en lång kö bildades vid hennes stånd. En grupp musiker spelade vid ingången medan trummisen slog takten till regnets smattrande mot taket. Några barn hoppade i pölarna utanför. Vid lunchtid började molnen äntligen glesna och några solstrålar föll ner mellan stånden. En äppelförsäljare skrev med krita på en skylt att skadade frukter fick lägre pris, och framåt sen eftermiddag var varje påse såld.",
            question: "Vad sålde kvinnan i den övertäckta delen?",
            options: [
                "Varmt bröd i papperspåsar",
                "Varm soppa i pappersmuggar",
                "Hett te i glasburkar",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p5",
            text: "Gamle Tomas har tagit hand om fyren på Måsudden i många år. Tornet är gammalt och vitt, med en röd rand högst upp. Varje kväll går han uppför den smala trappan till lamprummet och putsar det tjocka glaset noga med en mjuk trasa. Sedan kontrollerar han ljuset och skriver några rader om vädret i en tung anteckningsbok, eftersom båtarna som passerar under natten litar på strålen för att hålla sig borta från de farliga skären. På vintern skakar vinden hela tornet, så Tomas håller en liten kamin tänd i köket nedanför. Ibland tittar en fiskebesättning förbi på morgonen för att dricka te och prata om havet.",
            question: "Vad skriver Tomas i sin anteckningsbok?",
            options: [
                "Namnen på båtar som passerar",
                "Antalet fiskebesättningar",
                "Vädret varje kväll",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p6",
            text: "I hörnet av Lönngatan finns en gemensam odlingsträdgård med ungefär trettio små lotter, och de som inte har någon trädgård hemma kan odla grönsaker där för en låg årsavgift. Gretas lott ligger vid stängslet, och hon odlar tomater, bönor och en rad höga solrosor. Varannan söndag träffas medlemmarna för att dela verktyg och byta frön. Förra månaden byggde en pensionerad lärare som heter Bengt en bänk av gamla stängselbrädor så att alla kunde vila i skuggan, och Greta kom med hemlagad lemonad för att tacka honom. Nu är bänken den populäraste platsen där odlarna sitter och pratar efter en lång förmiddag av ogräsrensning.",
            question: "Vad byggde Bengt åt trädgården?",
            options: [
                "En träbänk",
                "Ett redskapsskjul",
                "En regntunna",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p7",
            text: "Nattåget lämnar staden strax efter mörkrets inbrott och rullar norrut genom stilla jordbruksbygd. Disa har en liten bädd i sovvagnen, med en gardin som hon kan dra igen för att vara ifred. Innan hon lägger sig går hon till restaurangvagnen och köper en kopp kakao. Hon bär den försiktigt tillbaka genom den smala korridoren. Genom fönstret ser hon ljusen från små byar glida förbi, och sedan finns det bara mörker. Vaggandet från vagnen gör henne snart sömnig, och i gryningen knackar konduktören på varje dörr och ropar ut namnet på nästa station. Disa drar undan gardinen och ser en blekrosa himmel över en fridfull sjö.",
            question: "Vad köper Disa innan hon lägger sig?",
            options: [
                "En färsk smörgås",
                "En kopp kakao",
                "En kopp te",
            ],
            answerIndex: 1
        ),
    ]
}
