// Localised content for "it".
//
// - samples: [0] "How your eyes move when you read" (plain text), [1] "Welcome" guide (Markdown).
//   The English Alice excerpt is appended by `LocalizedContent.samples(for:)`.
//   Translated for meaning, at a plain register (about school grade 7 to 8), with the informal "tu"
//   that iOS uses in Italian. UI words follow iOS Italian: pagina successiva / pagina precedente,
//   barra grigia, Ascolta, Impostazioni, libreria.
// - passages: seven calibration passages with the same ids and topics as the English ones.
//   No digits, one question each, three options, the answer stated directly in the text.
//   Past events use the passato prossimo, which reads naturally across all of Italy.
//
// Typography note: only plain spaces are used (no non-breaking spaces, no guillemets). `TextModel`
// and `CalibrationPassage.wordCount` split on any whitespace, so a non-breaking space would turn a
// punctuation mark into a separate word in the reader. The apostrophe is the typographic one (U+2019).

import Foundation

private let eyesText = """
Quando leggi, hai l’impressione che gli occhi scivolino dolcemente lungo ogni riga, ma non è così. I tuoi occhi si muovono con una serie di piccoli salti veloci, separati da brevi pause. Ogni salto si chiama saccade e ogni pausa si chiama fissazione. Quasi tutta la lettura avviene durante le pause, quando gli occhi sono fermi e il cervello può raccogliere le lettere.

Una saccade è velocissima. Di solito dura solo pochi centesimi di secondo, e mentre avviene percepisci pochissimo. Le pause sono più lunghe, spesso intorno a un quarto di secondo. Un salto tipico copre circa sette o otto lettere, anche se la distanza cambia a seconda del testo e di chi legge.

Non guardi ogni parola. Le parole brevi e familiari (il, di, e, un) vengono spesso saltate, perché gli occhi riescono a vederle in parte anche da un punto appena accanto a quello che stai fissando. Le parole lunghe o sconosciute di solito ricevono uno sguardo più lungo. A volte gli occhi tornano anche indietro per controllare qualcosa. Questi piccoli salti all’indietro, chiamati regressioni, capitano a ogni lettore di tanto in tanto.

Quando arrivi alla fine di una riga, gli occhi devono tornare all’inizio di quella successiva. Questo lungo spostamento si chiama movimento di ritorno, ed è uno dei momenti in cui è più facile perdere il segno. Gli occhi possono posarsi sulla riga sbagliata, oppure a metà riga invece che all’inizio, così potresti leggere due volte la stessa riga o saltarne una del tutto. Può succedere a chiunque, e succede più spesso con le righe lunghe, perché il tragitto di ritorno è più lungo e la riga successiva è più difficile da trovare.

Questo è uno dei motivi per cui le righe più corte possono aiutare. Quando ogni riga è più corta, anche il movimento di ritorno è più breve ed è più facile ritrovare l’inizio della riga successiva. Neanche le righe cortissime sono l’ideale, perché richiedono più passaggi, e ogni passaggio è un’altra occasione per perdere il segno. Molti lettori si trovano bene con una via di mezzo, spesso intorno ai quaranta o cinquanta caratteri per riga. La lunghezza migliore è diversa per ogni persona, quindi vale la pena provarne qualcuna.

Anche altre cose influiscono sulla facilità con cui gli occhi trovano la strada. Lo spazio tra le righe offre agli occhi un percorso chiaro da seguire, mentre righe molto vicine possono confondersi tra loro. Lo spazio tra le parole aiuta il cervello a capire dove finisce una parola e dove comincia la successiva.

Niente di tutto questo significa che esista un solo modo giusto di leggere. Le persone sono diverse per come si muovono i loro occhi, per quanto in fretta si stancano e per quale impaginazione trovano comoda. Se perdi spesso il segno, puoi provare qualche piccolo cambiamento, come una riga più corta o più spazio tra le righe, e notare quali ti sembrano più facili. Leggere è un’abilità fatta di tante piccole parti, e i tuoi occhi svolgono un lavoro rapido e straordinario ogni volta che leggi una pagina.
"""

private let welcomeText = """
## Ti diamo il benvenuto

Questa è un’app di lettura tranquilla. Mostra il tuo testo con colori calmi, spazi regolari e niente che si muove da solo. Leggi un libro gratis, o aggiungi un tuo testo.

## Pagine o scorrimento

Tocca il lato destro per andare alla pagina successiva. Tocca il lato sinistro per tornare alla pagina precedente. La pagina cambia subito, senza scivolare. Se preferisci scorrere, tocca Impostazioni mentre leggi e scegli Scorrimento. Tutto funziona in entrambi i modi. Con una tastiera, anche le frecce destra e sinistra voltano pagina.

## Tenere il segno

La barra grigia segna la riga che stai leggendo. Spostala con Riga in basso e Riga in alto. Con una tastiera, premi la freccia giù o la freccia su. La barra si sposta di una riga alla volta, e solo quando lo chiedi tu. Non segue mai il dito.

## Ascoltare

Tocca Ascolta e il testo viene letto ad alta voce. La parola pronunciata ha una tinta leggera e ferma, così puoi seguire. Puoi fermarti in ogni momento. Per sentire una sola parola, tienila premuta.

## Stare comodi

In Impostazioni cambi il colore della pagina, la spaziatura, la lunghezza delle righe e il tipo di carattere. Non sai cosa ti piace? Prova ti mostra due pagine, e tieni quella più facile. Non c’è una risposta giusta, solo quello che va bene per te.

## Studiare a piccoli passi

Studio tiene il tempo mentre leggi e ti dice quando è ora di una pausa. Se ti piace, può esserci anche un suono leggero in sottofondo.

## Aggiungere un tuo testo

Tocca Aggiungi un testo nella libreria per incollare qualcosa, scegliere un file o scansionare una pagina. I tuoi testi ricordano dove ti eri fermato.

## La tua privacy

I tuoi testi restano sul tuo dispositivo. Non ci sono account e non c’è tracciamento. Lagom va online solo quando lo chiedi tu: per scaricare il testo da un link o la voce naturale.
"""

enum Content_it {
    static let samples: [(title: String, text: String, isMarkdown: Bool)] = [
        (title: "Come si muovono gli occhi quando leggi", text: eyesText, isMarkdown: false),
        (title: "Per iniziare", text: welcomeText, isMarkdown: true),
    ]

    static let passages: [CalibrationPassage] = [
        CalibrationPassage(
            id: "p1",
            text: "Ogni mattina feriale il piccolo traghetto lascia la banchina est e porta lavoratori, studenti e qualche ciclista dall’altra parte del porto. La capitana Giulia sta a prua e osserva con attenzione la nebbia, perché una fitta nuvola sull’acqua può rendere la traversata molto più lenta del solito. La maggior parte dei passeggeri preferisce restare fuori accanto al parapetto, anche quando il vento è freddo. La settimana scorsa un bambino ha lasciato cadere in acqua il suo cappello rosso. Giulia ha rallentato i motori e un marinaio ha ripescato il cappello con una lunga pertica. Il bambino ha ringraziato tutti e lo ha tenuto in testa fino all’arrivo.",
            question: "Che cosa ha tirato fuori dall’acqua il marinaio?",
            options: [
                "Una ruota di bicicletta",
                "Il cappello rosso di un bambino",
                "Un rotolo di grossa corda",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p2",
            text: "Nei giorni in cui fa il pane, Marta si sveglia ben prima dell’alba. Mescola farina, acqua, sale e un po’ di lievito in una grande ciotola, poi piega l’impasto con le mani bagnate finché diventa liscio ed elastico. L’impasto deve riposare per diverse ore in un luogo tiepido, in modo da lievitare bene. Mentre aspetta, Marta pulisce il piano di lavoro e prepara le sue pietre refrattarie. Quando l’impasto è raddoppiato di volume, forma con cura delle pagnotte rotonde e incide una piccola croce su ciascuna. Marta lascia sempre raffreddare il pane prima di tagliarlo, perché il pane ancora caldo può diventare appiccicoso all’interno.",
            question: "Che cosa fa Marta mentre l’impasto lievita?",
            options: [
                "Scalda il forno e unge gli stampi",
                "Pesa la prossima dose di farina e sale",
                "Pulisce il piano di lavoro e prepara le pietre",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p3",
            text: "La bicicletta di Luca faceva un forte ticchettio a ogni pedalata. Quella sera l’ha capovolta nel garage e ha fatto girare lentamente la ruota posteriore, ascoltando con attenzione per capire il problema. Il rumore veniva dalla catena, secca e coperta di sporco, così Luca l’ha pulita con uno straccio vecchio e ha messo qualche goccia d’olio su ogni maglia. Ha notato anche che una pastiglia del freno si era assottigliata molto, e l’ha sostituita con una nuova presa dalla cassetta degli attrezzi. Rimessa la bici in piedi, ha fatto un giro dell’isolato per provare le riparazioni. Il ticchettio era sparito del tutto e i freni rispondevano bene.",
            question: "Che cosa causava il ticchettio?",
            options: [
                "Una catena secca e sporca",
                "Un bullone del pedale allentato",
                "Una ruota posteriore storta",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p4",
            text: "Sabato mattina ha cominciato a piovere presto, così al mercato sono venute molte meno persone del solito. Il venditore di formaggi ha steso un telo azzurro sul suo banco e la fioraia ha spostato i secchi sotto un grande albero. Nella zona coperta una donna vendeva zuppa calda in bicchieri di carta, e davanti al suo banco si è formata una lunga fila. Un gruppo di musicisti suonava vicino all’ingresso, mentre il batterista seguiva il ritmo della pioggia sul tetto. Verso mezzogiorno le nuvole hanno cominciato a diradarsi. Un venditore di mele ha scritto col gesso un prezzo ridotto per la frutta ammaccata, e prima di sera era tutto venduto.",
            question: "Che cosa vendeva la donna nella zona coperta?",
            options: [
                "Pane caldo in sacchetti di carta",
                "Zuppa calda in bicchieri di carta",
                "Tè caldo in barattoli di vetro",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p5",
            text: "Il vecchio Tommaso si prende cura del faro di Punta dei Gabbiani da molti anni. Ogni sera sale le strette scale fino alla lanterna e pulisce con cura il vetro spesso con un panno morbido. Poi controlla la luce e scrive qualche riga sul meteo in un pesante quaderno, perché le barche che passano di notte contano sul fascio luminoso per tenersi lontane dagli scogli pericolosi. In inverno il vento scuote tutta la torre, così Tommaso tiene accesa una piccola stufa nella cucina sottostante. A volte un equipaggio di pescatori si ferma la mattina per bere un tè insieme e parlare del mare.",
            question: "Che cosa scrive Tommaso nel suo quaderno?",
            options: [
                "I nomi delle barche di passaggio",
                "Il numero degli equipaggi di pescatori",
                "Il meteo di ogni sera",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p6",
            text: "All’angolo di via dei Tigli c’è un orto comunitario con una trentina di piccoli appezzamenti, dove chi non ha un giardino a casa può coltivare ortaggi pagando una piccola quota all’anno. L’appezzamento di Irene è vicino alla recinzione, e lei pianta pomodori, fagioli e una fila di alti girasoli. Una domenica sì e una no i soci si incontrano per condividere gli attrezzi e scambiarsi i semi. Il mese scorso un insegnante in pensione, il signor Bruni, ha costruito una panchina con vecchie assi di recinzione, così che tutti potessero riposare all’ombra, e Irene ha portato della limonata per ringraziarlo. Ora la panchina è il posto preferito di chi lavora nell’orto per chiacchierare.",
            question: "Che cosa ha costruito il signor Bruni per l’orto?",
            options: [
                "Una panchina di legno",
                "Un capanno per gli attrezzi",
                "Una botte per l’acqua piovana",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p7",
            text: "Il treno notturno lascia la città subito dopo il tramonto e viaggia verso nord attraverso una tranquilla campagna. Chiara ha un piccolo letto nel vagone letto, con una tendina che può tirare per isolarsi. Prima di sdraiarsi va al vagone ristorante in fondo al treno e compra una tazza di cioccolata calda. Dal finestrino guarda scorrere le luci dei piccoli paesi, poi resta solo il buio. Il dolce dondolio del vagone la rende presto assonnata, e all’alba il capotreno bussa a ogni porta e annuncia il nome della stazione successiva. Chiara apre la tendina e vede un cielo rosa pallido sopra un lago sereno.",
            question: "Che cosa compra Chiara prima di sdraiarsi?",
            options: [
                "Un panino fresco",
                "Una tazza di cioccolata calda",
                "Una tazza di tè",
            ],
            answerIndex: 1
        ),
    ]
}
