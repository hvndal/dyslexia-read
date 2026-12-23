// Five calm passages for "Try" (CONTRACT-R5 section 2.9) in each language that has content: bread, a bicycle, rain,
// a garden and a train ride, in that order. Two or three sentences each, everyday words, no digits.

import Foundation

extension LocalizedContent {
    /// Five short texts in the language ("pt-BR" counts as "pt"), English otherwise.
    public static func compareTexts(for languageCode: String) -> [String] {
        compareTextTable[normalized(languageCode)] ?? compareTextTable["en"] ?? []
    }

    private static let compareTextTable: [String: [String]] = [
        "en": [
            "The bread came out of the oven early in the morning. It was too hot to cut, so we left it by the open window. "
                + "Soon the whole kitchen smelled warm, and everyone wanted the first slice with a little butter.",
            "My old bicycle has a bell that only rings on the second try. I ride it down the quiet road to the shop, past two "
                + "red houses and a long stone wall. On the way home the basket is full of apples.",
            "Rain began just after lunch and tapped softly on the roof. We moved the chairs inside and put the kettle on. "
                + "From the window we watched small rivers run along the path and fill the old bucket by the door.",
            "Behind the house there is a small garden with beans, mint and one crooked pear tree. In the evening my "
                + "grandmother walks between the rows with a green watering can. She talks to the plants as if they were old "
                + "friends.",
            "The train left the station and the town slowly slipped away behind us. We passed brown fields, a river with a "
                + "narrow bridge and a herd of sleepy cows. I opened a bag of nuts and looked out until it grew dark.",
        ],
        "es": [
            "El pan salió del horno muy temprano por la mañana. Estaba demasiado caliente para cortarlo, así que lo dejamos "
                + "junto a la ventana abierta. Pronto toda la cocina olía muy bien y todos querían la primera rebanada con un poco "
                + "de mantequilla.",
            "Mi vieja bicicleta tiene un timbre que solo suena al segundo intento. Bajo con ella por la calle tranquila hasta "
                + "la tienda, paso por dos casas rojas y un largo muro de piedra. A la vuelta, la cesta viene llena de manzanas.",
            "La lluvia empezó justo después de comer y golpeaba suavemente el tejado. Metimos las sillas en casa y pusimos "
                + "agua a calentar. Desde la ventana vimos pequeños ríos que corrían por el camino y llenaban el viejo cubo junto a "
                + "la puerta.",
            "Detrás de la casa hay un pequeño huerto con judías, menta y un peral torcido. Por la tarde mi abuela camina "
                + "entre las plantas con una regadera verde. Les habla en voz baja como si fueran viejas amigas.",
            "El tren salió de la estación y el pueblo se fue quedando atrás poco a poco. Pasamos campos marrones, un río con "
                + "un puente estrecho y unas vacas medio dormidas. Abrí una bolsa de nueces y miré por la ventana hasta que "
                + "oscureció.",
        ],
        "fr": [
            "Le pain est sorti du four très tôt le matin. Il était trop chaud pour être coupé, alors nous l'avons posé près "
                + "de la fenêtre ouverte. Bientôt toute la cuisine sentait bon et chacun voulait la première tranche avec un peu de "
                + "beurre.",
            "Mon vieux vélo a une sonnette qui ne marche qu'au deuxième essai. Je descends la rue calme jusqu'à la boutique, "
                + "je passe devant deux maisons rouges et un long mur de pierre. Au retour, le panier est rempli de pommes.",
            "La pluie a commencé juste après le repas et tapait doucement sur le toit. Nous avons rentré les chaises et mis "
                + "de l'eau à chauffer. Par la fenêtre, nous regardions de petits ruisseaux courir sur le chemin et remplir le "
                + "vieux seau près de la porte.",
            "Derrière la maison, il y a un petit jardin avec des haricots, de la menthe et un poirier tout tordu. Le soir, ma "
                + "grand-mère marche entre les rangs avec un arrosoir vert. Elle parle aux plantes comme à de vieilles amies.",
            "Le train a quitté la gare et la ville a disparu peu à peu derrière nous. Nous avons longé des champs bruns, une "
                + "rivière avec un pont étroit et des vaches à moitié endormies. J'ai ouvert un sachet de noix et regardé dehors "
                + "jusqu'au soir.",
        ],
        "de": [
            "Das Brot kam früh am Morgen aus dem Ofen. Es war noch zu heiß zum Schneiden, also haben wir es neben das offene "
                + "Fenster gelegt. Bald roch die ganze Küche warm und gut, und alle wollten die erste Scheibe mit etwas Butter.",
            "Mein altes Fahrrad hat eine Klingel, die erst beim zweiten Versuch läutet. Ich fahre damit die ruhige Straße "
                + "hinunter zum Laden, vorbei an zwei roten Häusern und einer langen Mauer aus Stein. Auf dem Heimweg ist der Korb "
                + "voller Äpfel.",
            "Gleich nach dem Mittagessen begann es zu regnen, und die Tropfen klopften leise auf das Dach. Wir holten die "
                + "Stühle ins Haus und setzten Wasser auf. Vom Fenster aus sahen wir kleine Bäche über den Weg laufen und den alten "
                + "Eimer füllen.",
            "Hinter dem Haus liegt ein kleiner Garten mit Bohnen, Minze und einem schiefen Birnbaum. Am Abend geht meine "
                + "Großmutter mit einer grünen Gießkanne zwischen den Beeten entlang. Sie spricht mit den Pflanzen, als wären es "
                + "alte Freunde.",
            "Der Zug fuhr aus dem Bahnhof, und die Stadt blieb langsam hinter uns zurück. Wir kamen an braunen Feldern, einem "
                + "Fluss mit einer schmalen Brücke und ein paar müden Kühen vorbei. Ich öffnete eine Tüte Nüsse und schaute hinaus, "
                + "bis es dunkel wurde.",
        ],
        "it": [
            "Il pane è uscito dal forno la mattina presto. Era troppo caldo per tagliarlo, così lo abbiamo lasciato vicino "
                + "alla finestra aperta. Presto tutta la cucina aveva un buon profumo e ognuno voleva la prima fetta con un poco di "
                + "burro.",
            "La mia vecchia bicicletta ha un campanello che suona solo al secondo tentativo. Scendo per la strada tranquilla "
                + "fino al negozio, passo davanti a due case rosse e a un lungo muro di pietra. Al ritorno il cestino è pieno di "
                + "mele.",
            "La pioggia è cominciata subito dopo pranzo e picchiava piano sul tetto. Abbiamo portato dentro le sedie e messo "
                + "l'acqua a scaldare. Dalla finestra guardavamo piccoli rivoli correre lungo il sentiero e riempire il vecchio "
                + "secchio accanto alla porta.",
            "Dietro la casa c'è un piccolo orto con i fagiolini, la menta e un pero tutto storto. La sera mia nonna cammina "
                + "tra le file con un annaffiatoio verde. Parla con le piante come se fossero vecchie amiche.",
            "Il treno è partito dalla stazione e la città è rimasta piano piano alle nostre spalle. Abbiamo visto campi "
                + "scuri, un fiume con un ponte stretto e alcune mucche mezze addormentate. Ho aperto un sacchetto di noci e ho "
                + "guardato fuori fino a sera.",
        ],
        "pt": [
            "O pão saiu do forno logo cedo pela manhã. Estava quente demais para cortar, por isso deixamos ele perto da "
                + "janela aberta. Em pouco tempo a cozinha toda cheirava bem e cada um queria a primeira fatia com um pouco de "
                + "manteiga.",
            "A minha velha bicicleta tem uma campainha que só toca na segunda tentativa. Desço com ela pela rua calma até a "
                + "loja, passo por duas casas vermelhas e um muro comprido de pedra. Na volta, o cesto vem cheio de maçãs.",
            "A chuva começou logo depois do almoço e batia de leve no telhado. Levamos as cadeiras para dentro e pusemos água "
                + "para esquentar. Da janela, vimos pequenos riachos correrem pelo caminho e encherem o balde velho ao lado da "
                + "porta.",
            "Atrás da casa há uma pequena horta com feijão, hortelã e uma pereira toda torta. No fim da tarde, a minha avó "
                + "anda entre os canteiros com um regador verde. Ela conversa com as plantas como se fossem velhas amigas.",
            "O trem saiu da estação e a cidade foi ficando para trás bem devagar. Passamos por campos escuros, um rio com uma "
                + "ponte estreita e algumas vacas sonolentas. Abri um pacote de nozes e fiquei olhando pela janela até escurecer.",
        ],
        "nl": [
            "Het brood kwam vroeg in de ochtend uit de oven. Het was nog te warm om te snijden, dus we legden het bij het "
                + "open raam. Al snel rook de hele keuken lekker en iedereen wilde de eerste snee met een beetje boter.",
            "Mijn oude fiets heeft een bel die pas bij de tweede keer rinkelt. Ik rijd ermee door de stille straat naar de "
                + "winkel, langs twee rode huizen en een lange stenen muur. Op de terugweg zit de mand vol appels.",
            "Vlak na het middageten begon het te regenen en de druppels tikten zacht op het dak. We zetten de stoelen binnen "
                + "en kookten water voor thee. Door het raam zagen we kleine stroompjes over het pad lopen en de oude emmer bij de "
                + "deur vullen.",
            "Achter het huis ligt een kleine tuin met bonen, munt en een scheve perenboom. In de avond loopt mijn oma met een "
                + "groene gieter tussen de rijen. Ze praat met de planten alsof het oude vrienden zijn.",
            "De trein reed het station uit en de stad bleef langzaam achter ons liggen. We kwamen langs bruine akkers, een "
                + "rivier met een smalle brug en een paar slaperige koeien. Ik maakte een zakje noten open en keek naar buiten tot "
                + "het donker werd.",
        ],
        "sv": [
            "Brödet kom ut ur ugnen tidigt på morgonen. Det var för varmt att skära, så vi lade det vid det öppna fönstret. "
                + "Snart doftade hela köket gott och alla ville ha den första skivan med lite smör på.",
            "Min gamla cykel har en ringklocka som bara låter på andra försöket. Jag cyklar längs den lugna vägen till "
                + "affären, förbi två röda hus och en lång mur av sten. På vägen hem är korgen full av äpplen.",
            "Regnet började strax efter lunchen och knackade mjukt på taket. Vi bar in stolarna och satte på vatten till te. "
                + "Från fönstret såg vi små bäckar rinna längs gången och fylla den gamla hinken som stod bredvid dörren.",
            "Bakom vårt hus finns en liten och mysig trädgård med bönor, mynta och ett snett päronträd. På kvällen går min "
                + "mormor mellan raderna med en grön vattenkanna. Hon pratar med växterna som om de vore gamla vänner.",
            "Tåget lämnade stationen och staden försvann sakta bakom oss. Vi åkte förbi bruna åkrar, en flod med en smal bro "
                + "och några sömniga kor. Jag öppnade en påse nötter och tittade ut genom fönstret tills det blev mörkt.",
        ],
        "pl": [
            "Chleb wyszedł z pieca wcześnie rano. Był zbyt gorący, żeby go kroić, więc na chwilę położyliśmy go przy otwartym "
                + "oknie. Wkrótce w całej kuchni pięknie pachniało i każdy chciał dostać pierwszą kromkę z odrobiną masła.",
            "Mój stary rower ma dzwonek, który dzwoni dopiero za drugim razem. Jadę nim spokojną drogą do sklepu, obok dwóch "
                + "czerwonych domów i długiego muru z kamienia. W drodze powrotnej koszyk jest pełen świeżych, czerwonych jabłek.",
            "Deszcz zaczął padać zaraz po obiedzie i cicho stukał w dach. Wnieśliśmy krzesła do domu i nastawiliśmy wodę na "
                + "herbatę. Z okna patrzyliśmy, jak małe strumyki płyną po ścieżce i napełniają stare wiadro przy drzwiach.",
            "Za naszym domem jest mały, cichy ogródek z zieloną fasolą, miętą i jedną krzywą gruszą. Wieczorem moja babcia "
                + "chodzi między grządkami z zieloną konewką. Rozmawia z roślinami tak, jakby to byli jej starzy, dobrzy "
                + "przyjaciele.",
            "Pociąg ruszył ze stacji i miasto powoli zostało za nami. Mijaliśmy brązowe pola, rzekę z wąskim mostem i kilka "
                + "sennych krów. Otworzyłem torebkę orzechów i patrzyłem przez okno, aż na dworze zrobiło się zupełnie ciemno.",
        ],
        "tr": [
            "Ekmek sabah erkenden fırından çıktı. Hemen kesmek için hâlâ çok sıcaktı, bu yüzden onu açık pencerenin yanına "
                + "koyduk. Kısa süre sonra bütün mutfak mis gibi koktu ve herkes üzerine biraz tereyağı sürülmüş ilk dilimi yemek "
                + "istedi.",
            "Eski bisikletimin zili ancak ikinci denemede çalıyor. Onunla her sabah sakin yoldan aşağıya, dükkana kadar "
                + "gidiyorum, iki kırmızı evin ve uzun bir taş duvarın önünden geçiyorum. Eve dönerken sepetim taze ve güzel kokulu "
                + "elmalarla dolu oluyor.",
            "Yağmur öğle yemeğinden hemen sonra başladı ve çatıya hafifçe vurdu. Sandalyeleri hemen içeri taşıdık ve sıcak "
                + "bir çay için su koyduk. Pencereden, küçük su yollarının patika boyunca akıp kapının yanındaki eski kovayı "
                + "yavaşça doldurmasını uzun uzun izledik.",
            "Evin arkasında fasulye, nane ve eğri bir armut ağacı olan küçük ve sessiz bir bahçe var. Akşam olunca büyükannem "
                + "elinde yeşil bir sulama kabıyla sıraların arasında yürür. Bitkilerle sanki eski dostlarıymış gibi tatlı tatlı "
                + "konuşur.",
            "Tren sabah erkenden istasyondan ayrıldı ve kasaba yavaş yavaş arkamızda kaldı. Kahverengi tarlaların, dar bir "
                + "köprüsü olan bir nehrin ve uykulu ineklerin yanından geçtik. Bir paket fındık açtım ve hava kararana kadar "
                + "camdan dışarıyı seyrettim.",
        ],
    ]
}
