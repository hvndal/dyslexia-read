// Localised content for "fr" (neutral French, fine for France and Canada).
//
// - samples: [0] "How your eyes move when you read" (plain text), [1] "Welcome" guide (Markdown).
//   The English Alice excerpt is appended by `LocalizedContent.samples(for:)`.
//   Translated for meaning, at a plain register (about school grade 7 to 8), with "vous".
//   UI words follow iOS French: page suivante / page précédente, barre grise, Écouter, Réglages.
// - passages: seven calibration passages with the same ids and topics as the English ones.
//   No digits, one question each, three options, the answer stated directly in the text.
//
// Typography note: only plain spaces are used (no non-breaking spaces, no guillemets, no space
// before ? ! : ;). `TextModel` and `CalibrationPassage.wordCount` split on any whitespace, so a
// non-breaking space would turn "?" or "»" into a separate word in the reader. The apostrophe is
// the typographic one (U+2019).

import Foundation

private let eyesText = """
Quand vous lisez, on a l’impression que vos yeux glissent en douceur le long de chaque ligne, mais ce n’est pas le cas. Vos yeux avancent par une suite de petits sauts rapides, séparés par de courtes pauses. Chaque saut s’appelle une saccade, et chaque pause s’appelle une fixation. Presque toute la lecture se fait pendant les pauses, quand vos yeux sont immobiles et que votre cerveau peut saisir les lettres.

Une saccade est extrêmement rapide. Elle ne dure en général que quelques centièmes de seconde, et vous percevez très peu de choses pendant ce temps. Les pauses sont plus longues, souvent d’environ un quart de seconde. Un saut moyen couvre sept ou huit lettres, même si la distance varie selon le texte et la personne qui lit.

Vous ne regardez pas chaque mot. Les mots courts et familiers (le, la, et, de) sont souvent sautés, car vos yeux peuvent les voir en partie depuis l’endroit juste à côté de celui que vous fixez. Les mots longs ou inconnus retiennent en général le regard plus longtemps. Parfois, vos yeux font aussi un saut en arrière pour vérifier quelque chose. Ces petits retours, appelés régressions, arrivent de temps en temps à tout le monde.

Quand vous arrivez au bout d’une ligne, vos yeux doivent revenir au début de la suivante. Ce long déplacement s’appelle le balayage de retour, et c’est l’un des moments où l’on perd le plus souvent sa place. Vos yeux peuvent se poser sur la mauvaise ligne, ou au milieu de la ligne au lieu du début. Vous risquez alors de lire deux fois la même ligne ou d’en sauter une complètement. Cela peut arriver à n’importe qui, et plus souvent avec les lignes longues, car le trajet de retour est plus long et la ligne suivante plus difficile à repérer.

C’est l’une des raisons pour lesquelles des lignes plus courtes peuvent aider. Quand chaque ligne est plus courte, le balayage de retour l’est aussi, et il est plus facile de retomber au début de la ligne suivante. Les lignes très courtes ne sont pas idéales non plus, car elles obligent à faire plus de trajets, et chaque trajet est une nouvelle occasion de perdre sa place. Beaucoup de lecteurs se sentent à l’aise avec une longueur intermédiaire, souvent autour de quarante à cinquante caractères par ligne. La meilleure longueur n’est pas la même pour tout le monde, alors cela vaut la peine d’en essayer plusieurs.

D’autres éléments influencent aussi la facilité avec laquelle vos yeux se repèrent. L’espace entre les lignes offre un chemin clair à suivre, et des lignes très serrées peuvent se mélanger. L’espace entre les mots aide votre cerveau à voir où un mot se termine et où le suivant commence.

Rien de tout cela ne veut dire qu’il existe une seule bonne façon de lire. Les yeux ne bougent pas de la même manière chez tout le monde, se fatiguent plus ou moins vite, et chacun trouve confortable une mise en page différente. Si vous perdez souvent votre place, vous pouvez essayer quelques petits changements, comme une ligne plus courte ou plus d’espace entre les lignes, et remarquer ceux qui vous semblent plus faciles. La lecture est une compétence faite de nombreuses petites parties, et vos yeux accomplissent un travail rapide remarquable chaque fois que vous lisez une page.
"""

private let welcomeText = """
## Bienvenue

Voici un lecteur tout calme. Il montre votre texte avec des couleurs douces, un espacement régulier et rien qui bouge tout seul. Lisez un livre gratuit ou ajoutez votre texte.

## Pages ou défilement

Touchez le côté droit pour aller à la page suivante. Touchez le côté gauche pour revenir à la page précédente. La page change d’un coup, sans glisser. Si vous préférez faire défiler, touchez Réglages pendant la lecture et choisissez Défilement. Tout marche dans les deux cas. Avec un clavier, les flèches Droite et Gauche tournent aussi les pages.

## Garder votre ligne

La barre grise marque la ligne que vous lisez. Déplacez-la avec Descendre et Monter. Avec un clavier, appuyez sur la flèche vers le bas ou la flèche vers le haut. La barre avance d’une ligne à la fois, seulement quand vous le demandez. Elle ne suit jamais votre doigt.

## Écouter

Touchez Écouter et le texte est lu à voix haute. Le mot prononcé a une teinte douce et fixe, pour que vous puissiez suivre. Vous pouvez arrêter à tout moment. Pour entendre un seul mot, appuyez longuement dessus.

## Lire confortablement

Les Réglages changent la couleur de la page, l’espacement, la longueur des lignes et la police. Si vous ne savez pas ce que vous préférez, Essayer vous montre deux pages, et vous gardez la plus facile. Il n’y a pas de bonne réponse, seulement ce qui vous convient.

## Étudier par petites étapes

Étude compte le temps pendant que vous lisez et vous dit quand faire une pause. Un son discret peut vous accompagner, si vous aimez.

## Ajouter votre texte

Touchez Ajouter un texte dans la bibliothèque pour coller un texte, choisir un fichier ou scanner une page. Vos textes retiennent où vous vous êtes arrêté.

## Votre vie privée

Vos textes restent sur votre appareil. Il n’y a ni compte ni suivi. Lagom ne va sur Internet que si vous le demandez, pour récupérer le texte d’un lien ou télécharger la voix naturelle.
"""

enum Content_fr {
    static let samples: [(title: String, text: String, isMarkdown: Bool)] = [
        (title: "Comment vos yeux se déplacent quand vous lisez", text: eyesText, isMarkdown: false),
        (title: "Bienvenue", text: welcomeText, isMarkdown: true),
    ]

    static let passages: [CalibrationPassage] = [
        CalibrationPassage(
            id: "p1",
            text: "Chaque matin en semaine, le petit ferry quitte le quai est et transporte des travailleurs, des élèves et quelques cyclistes de l’autre côté du port. La capitaine Léa se tient à l’avant et surveille le brouillard, car un épais nuage sur l’eau peut rendre la traversée bien plus lente que d’habitude. La plupart des passagers préfèrent rester dehors près du bastingage, même quand le vent est froid. La semaine dernière, un petit garçon a laissé tomber son chapeau rouge dans l’eau. Léa a ralenti les moteurs, et un matelot a repêché le chapeau avec une longue perche. Le garçon a remercié tout le monde et l’a gardé sur la tête jusqu’à l’arrivée.",
            question: "Qu’est-ce que le matelot a sorti de l’eau?",
            options: [
                "Une roue de vélo",
                "Le chapeau rouge d’un enfant",
                "Un rouleau de grosse corde",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p2",
            text: "Les jours de cuisson, Claire se réveille bien avant le lever du soleil. Elle mélange de la farine, de l’eau, du sel et un peu de levure dans un grand saladier, puis elle plie la pâte avec les mains mouillées jusqu’à ce qu’elle devienne lisse et élastique. La pâte doit reposer plusieurs heures dans un endroit tiède pour bien lever. Pendant qu’elle attend, Claire nettoie le plan de travail et sort ses pierres de cuisson. Quand la pâte a doublé, elle façonne des pains ronds et marque une petite croix sur chacun. Claire laisse toujours le pain refroidir avant de le couper, car un pain encore chaud peut devenir collant à l’intérieur.",
            question: "Que fait Claire pendant que la pâte lève?",
            options: [
                "Elle chauffe le four et graisse les moules",
                "Elle pèse la prochaine dose de farine et de sel",
                "Elle nettoie le plan de travail et sort ses pierres",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p3",
            text: "Le vélo de Hugo faisait un grand cliquetis chaque fois qu’il tournait les pédales. Ce soir-là, il l’a retourné dans le garage et a fait tourner lentement la roue arrière en écoutant avec attention. Le bruit venait de la chaîne, sèche et couverte de saleté. Hugo l’a donc essuyée avec un vieux chiffon et a mis quelques gouttes d’huile sur chaque maillon. Il a aussi remarqué qu’une plaquette de frein était très mince, et il l’a remplacée par une neuve. Après avoir remis le vélo à l’endroit, il a fait le tour du quartier pour tester ses réparations. Le cliquetis avait disparu, et les freins étaient fermes.",
            question: "Qu’est-ce qui causait le cliquetis?",
            options: [
                "Une chaîne sèche et sale",
                "Un boulon de pédale desserré",
                "Une roue arrière tordue",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p4",
            text: "La pluie a commencé tôt le samedi matin, et bien moins de gens que d’habitude sont venus au marché. Le fromager a tendu une bâche bleue sur son étal, et la fleuriste a déplacé ses seaux sous un grand arbre. Dans la partie couverte, une femme vendait de la soupe chaude dans des gobelets en carton, et une longue file s’est formée devant son comptoir. Un groupe de musiciens jouait près de l’entrée, et le batteur suivait le rythme de la pluie sur le toit. Vers midi, les nuages ont commencé à s’éclaircir. Un marchand de pommes a écrit à la craie un prix réduit pour les fruits abîmés, et avant le soir, tout était vendu.",
            question: "Qu’est-ce que la femme de la partie couverte vendait?",
            options: [
                "Du pain chaud dans des sacs en papier",
                "Du thé chaud dans des bocaux en verre",
                "De la soupe chaude dans des gobelets en carton",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p5",
            text: "Le vieux Gaspard s’occupe du phare de la pointe des Mouettes depuis de nombreuses années. Chaque soir, il monte l’étroit escalier jusqu’à la lanterne, tout en haut, et nettoie l’épaisse vitre avec un chiffon doux. Puis il vérifie la lumière et note quelques lignes sur la météo dans un gros carnet, car les bateaux qui passent pendant la nuit comptent sur le faisceau pour éviter les rochers dangereux. En hiver, le vent secoue toute la tour, alors Gaspard garde un petit poêle allumé dans la cuisine en bas. Parfois, un équipage de pêcheurs s’arrête le matin pour partager un thé et parler de la mer.",
            question: "Que note Gaspard dans son carnet?",
            options: [
                "Le nom des bateaux qui passent",
                "La météo de chaque soir",
                "Le nombre d’équipages de pêcheurs",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p6",
            text: "Au coin de la rue des Tilleuls, il y a un jardin communautaire d’une trentaine de parcelles, où les gens sans jardin peuvent faire pousser des légumes pour un faible prix par an. La parcelle d’Inès est près de la clôture, et elle y plante des tomates, des haricots et une rangée de grands tournesols. Un dimanche sur deux, les membres partagent des outils et échangent des graines. Le mois dernier, un enseignant à la retraite, monsieur Lambert, a construit un banc avec de vieilles planches de clôture pour que chacun puisse se reposer à l’ombre, et Inès a apporté de la limonade pour le remercier. Ce banc est maintenant l’endroit préféré des jardiniers pour bavarder.",
            question: "Qu’est-ce que monsieur Lambert a construit pour le jardin?",
            options: [
                "Un banc en bois",
                "Une cabane à outils",
                "Un récupérateur d’eau de pluie",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p7",
            text: "Le train de nuit quitte la ville juste après la tombée du jour et file vers le nord à travers une campagne tranquille. Clara a un petit lit dans le wagon-lit, avec un rideau qu’elle peut tirer pour s’isoler. Avant de s’allonger, elle se rend au wagon-restaurant et achète un chocolat chaud. Par la fenêtre, elle regarde défiler les lumières des petits villages, puis il n’y a plus que l’obscurité. Le doux balancement du wagon lui donne vite sommeil, et à l’aube, le contrôleur frappe à chaque porte et annonce le nom de la prochaine gare. Clara ouvre son rideau et découvre un ciel rose pâle au-dessus d’un lac paisible.",
            question: "Qu’est-ce que Clara achète avant de s’allonger?",
            options: [
                "Un sandwich frais",
                "Un thé chaud",
                "Un chocolat chaud",
            ],
            answerIndex: 2
        ),
    ]
}
