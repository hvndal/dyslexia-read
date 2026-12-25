// Localised content for "pt" (neutral Portuguese, written to be easy to read in Brazil and Portugal).
//
// - Two samples, in this order: the "How your eyes move when you read" explainer (plain text) and the
//   "Welcome" guide (Markdown). `LocalizedContent` adds the English Alice excerpt as the third sample.
// - Seven calibration passages with the same ids and topics as the English ones (p1 to p7), 108 to 116
//   words each, no digits, one question with three options and the answer stated directly in the text.
//
// Dialect choices: 1990 spelling agreement, no "você" or "tu" (impersonal or "pode" forms), words that both countries
// understand ("documento", "cinza", "tipo de letra", "caneca", "vagão-leito", "gorro"). Words that differ a lot between
// Brazil and Portugal (for example "ficheiro" and "arquivo", "paragem" and "parada", "chávena" and "xícara") are avoided
// where a neutral word exists. The one unavoidable split is "trem" (used here) against "comboio".
// The Settings app is "Ajustes" in Brazil and "Definições" in Portugal, so the welcome guide names both.

import Foundation

private let eyesText = """
Quando se lê, parece que os olhos deslizam suavemente por cada linha, mas não é isso que acontece. Os olhos avançam em saltos rápidos, com pequenas pausas entre um salto e outro. Cada salto chama-se sacada e cada pausa chama-se fixação. Quase toda a leitura acontece durante as pausas, quando os olhos estão quietos e o cérebro consegue captar as letras.

Uma sacada é muito rápida: costuma durar apenas alguns centésimos de segundo, e durante esse salto quase nada é captado. As pausas são mais longas, muitas vezes de cerca de um quarto de segundo. Um salto típico cobre umas sete ou oito letras, embora a distância mude conforme o texto e a pessoa que lê.

Não se olha para todas as palavras. As palavras curtas e conhecidas, como “de” e “a”, muitas vezes são saltadas, porque os olhos conseguem vê-las em parte, de relance, a partir do ponto ao lado daquele em que o olhar está fixo. As palavras mais longas ou desconhecidas costumam receber um olhar mais demorado. Às vezes os olhos também saltam para trás, para verificar alguma coisa. Esses pequenos saltos para trás chamam-se regressões e acontecem com qualquer pessoa de vez em quando.

Ao chegar ao fim de uma linha, os olhos precisam de voltar ao início da seguinte. Esse longo percurso chama-se retorno de linha, e é um dos momentos em que mais facilmente se perde o lugar. Os olhos podem pousar na linha errada, ou no meio da linha em vez de no início, e assim a mesma linha pode ser lida duas vezes ou uma linha pode ser saltada por completo. Isso pode acontecer com qualquer pessoa, e acontece mais com linhas compridas, porque o caminho de volta é maior e a linha seguinte é mais difícil de encontrar.

É uma das razões pelas quais linhas mais curtas podem ajudar. Quando cada linha é mais curta, o retorno de linha também é menor, e fica mais fácil pousar no início da linha seguinte. Linhas muito curtas também não são o ideal, porque exigem mais idas e vindas, e cada ida é mais uma chance de errar. Muitas pessoas sentem-se à vontade com um meio-termo, muitas vezes entre quarenta e cinquenta caracteres por linha. O melhor comprimento é diferente para cada pessoa, por isso vale a pena experimentar alguns.

Outros fatores também influenciam a facilidade com que os olhos encontram o caminho. O espaço entre as linhas dá aos olhos um caminho livre para seguir, por isso linhas muito juntas podem misturar-se umas com as outras. O espaço entre as palavras ajuda o cérebro a ver onde uma palavra termina e a seguinte começa.

Nada disso significa que exista uma única maneira certa de ler. As pessoas são diferentes na forma como os olhos se movem, na rapidez com que se cansam e no formato que lhes parece confortável. Quem perde o lugar com frequência pode experimentar pequenas mudanças, como uma linha mais curta ou mais espaço entre as linhas, e observar quais deixam a leitura mais fácil. Ler é uma habilidade formada por muitas partes pequenas, e os olhos fazem uma quantidade notável de trabalho rápido sempre que se lê uma página.
"""

private let welcomeText = """
## Boas-vindas

Este é um leitor tranquilo. Ele mostra o seu texto com cores calmas, espaçamento constante e nada que se mova sozinho. Leia um livro grátis ou adicione o seu próprio texto.

## Páginas ou rolagem

Toque no lado direito para ir à página seguinte. Toque no lado esquerdo para voltar à página anterior. A página muda de uma vez, sem deslizar. Se preferir rolar o texto, toque em Ajustes (ou Definições) durante a leitura e escolha Rolagem (ou Deslocamento). Tudo funciona dos dois jeitos. Em um teclado, as setas para a direita e para a esquerda também viram as páginas.

## Para não perder a linha

A barra cinza marca a linha em leitura. Mova a barra com Descer linha e Subir linha. Em um teclado, aperte a seta para baixo ou a seta para cima. A barra avança uma linha por vez, e só quando se pede. Ela nunca segue o seu dedo.

## Ouvir

Toque em Ouvir e o texto é lido em voz alta. A palavra falada ganha um destaque suave e constante, para ser fácil acompanhar. Pode parar quando quiser. Para ouvir só uma palavra, toque e segure a palavra.

## Do seu jeito

Em Ajustes (ou Definições) pode mudar a cor da página, o espaçamento, o comprimento da linha e a fonte. Não sabe do que gosta? Testar (ou Experimentar) mostra duas páginas, e basta ficar com a mais fácil. Não há resposta certa, só o que funciona melhor para cada pessoa.

## Estudo em pequenos passos

Estudo conta o tempo durante a leitura e avisa quando é hora de uma pausa. Um som suave pode tocar junto, se gostar.

## Para adicionar o seu texto

Toque em Adicionar um texto na Biblioteca para colar algo, escolher um documento ou digitalizar uma página. Os seus textos lembram onde a leitura parou.

## A sua privacidade

Os seus textos ficam no seu dispositivo. Não há contas nem rastreamento. O Lagom só usa a internet quando se pede: para buscar um texto de um link ou para baixar a voz natural.
"""

enum Content_pt {
    static let samples: [(title: String, text: String, isMarkdown: Bool)] = [
        (title: "Como os olhos se movem durante a leitura", text: eyesText, isMarkdown: false),
        (title: "Boas-vindas", text: welcomeText, isMarkdown: true),
    ]

    static let passages: [CalibrationPassage] = [
        CalibrationPassage(
            id: "p1",
            text: "Todas as manhãs, de segunda a sexta, o pequeno ferry parte do cais leste e atravessa o porto com trabalhadores, estudantes e pessoas com bicicletas. A capitã Helena fica perto da proa e vigia se há nevoeiro, porque uma nuvem espessa sobre a água pode tornar a travessia muito mais lenta. A maioria dos passageiros prefere ficar fora, junto à amurada, mesmo com vento frio. Na semana passada, um menino deixou cair na água o gorro vermelho. Helena reduziu a velocidade e um marinheiro usou uma vara comprida para tirar da água o gorro e trazê-lo ao convés. O menino agradeceu a todos e usou o gorro pelo resto da viagem.",
            question: "O que o marinheiro tirou da água?",
            options: [
                "Uma roda de bicicleta",
                "Um rolo de corda grossa",
                "O gorro vermelho de uma criança",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p2",
            text: "Nos dias de fazer pão, Marta acorda sempre muito antes do nascer do sol. Mistura farinha, água, sal e um pouco de fermento numa tigela grande, e depois dobra a massa com as mãos molhadas até ficar macia e elástica. A massa precisa de descansar num lugar quente durante várias horas para crescer bem. Enquanto espera, Marta limpa a bancada e arruma as formas que vai usar. Quando a massa dobra de tamanho, molda com cuidado pães redondos e faz um pequeno corte em cruz em cima de cada um. Marta deixa sempre o pão ficar totalmente frio antes de cortar, porque o pão quente pode ficar pegajoso por dentro.",
            question: "O que faz Marta enquanto a massa cresce?",
            options: [
                "Limpa a bancada e arruma as formas",
                "Aquece o forno e corta a manteiga",
                "Pesa a farinha e o sal da próxima fornada",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p3",
            text: "A bicicleta do Pedro fazia um clique forte sempre que ele girava os pedais. Naquela noite, Pedro virou a bicicleta de cabeça para baixo na garagem e girou devagar a roda de trás, enquanto escutava com atenção. O clique vinha da corrente, que estava seca e muito suja, então ele limpou a corrente com um pano velho e pôs algumas gotas de óleo em cada elo. Também reparou que o pneu da frente estava um pouco vazio e encheu-o com a bomba da sua caixa de ferramentas. Depois de pôr a bicicleta de pé, deu uma volta ao quarteirão para testar o resultado. O clique tinha desaparecido por completo e a bicicleta andava macia.",
            question: "O que causava o clique?",
            options: [
                "Um parafuso solto no pedal",
                "Uma corrente seca e suja",
                "Uma roda traseira torta",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p4",
            text: "A chuva começou cedo no sábado, por isso foram muito menos pessoas ao mercado do que o habitual. O vendedor de queijo puxou uma lona azul sobre a sua mesa, e o vendedor de flores levou os baldes para debaixo de uma árvore. Na parte coberta, uma mulher vendia sopa quente em copos de papel, e formou-se uma fila comprida. Perto da entrada tocava um grupo de músicos, e o baterista seguia o ritmo da chuva no telhado. Por volta do meio-dia, as nuvens finalmente se abriram. Um vendedor de maçãs escreveu com giz um cartaz com um preço mais baixo para as frutas com marcas, e antes do anoitecer já tinha vendido todos os sacos.",
            question: "O que vendia a mulher da parte coberta?",
            options: [
                "Sopa quente em copos de papel",
                "Pão quente em sacos de papel",
                "Chá quente em jarros de vidro",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p5",
            text: "O velho Manuel cuida do farol da Ponta da Gaivota há muitos anos. Todas as tardes sobe a escada estreita para chegar à sala da lâmpada e limpa com cuidado o vidro grosso com um pano macio. Depois verifica a luz e anota num caderno grosso como esteve o tempo, porque os barcos que passam à noite dependem do feixe de luz para ficar longe das rochas perigosas. No inverno, o vento sacode a torre inteira, por isso Manuel mantém um pequeno fogão a lenha aceso na cozinha, no andar de baixo. Às vezes, uma tripulação de pescadores passa de manhã para tomar chá e conversar sobre o mar.",
            question: "O que escreve Manuel no caderno?",
            options: [
                "Os nomes dos barcos que passam",
                "O número de grupos de pescadores",
                "Como esteve o tempo",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p6",
            text: "Na esquina da Rua do Carvalho há uma horta comunitária com cerca de trinta canteiros, e quem não tem quintal em casa pode plantar legumes ali por uma taxa anual baixa. O canteiro da Clara fica junto à cerca, e ela planta tomates, feijão e uma fila de girassóis altos. A cada duas semanas, aos domingos, os membros reúnem-se para emprestar ferramentas e trocar sementes. No mês passado, o senhor Matos, um antigo professor, fez um banco com tábuas de uma cerca velha para que todos descansassem à sombra, e Clara trouxe limonada para agradecer. Agora o banco é o lugar favorito dos jardineiros para se sentar e conversar depois de uma longa manhã de trabalho.",
            question: "O que o senhor Matos fez para a horta?",
            options: [
                "Um abrigo para ferramentas",
                "Um banco de madeira",
                "Um barril para água da chuva",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p7",
            text: "O trem noturno sai da cidade logo depois de escurecer e segue para o norte por uma tranquila região de campos agrícolas. Sofia tem uma cama pequena no vagão-leito, com uma cortina que pode fechar para ter privacidade. Antes de se deitar, vai ao vagão-restaurante e compra uma caneca de chocolate quente. Pela janela, vê as luzes das pequenas vilas passarem, e depois só há escuridão. O balanço suave do vagão logo lhe dá sono, e ao amanhecer um funcionário do trem bate a cada porta e anuncia o nome da próxima estação. Sofia abre a cortina e vê um céu rosa pálido sobre um lago muito tranquilo.",
            question: "O que compra Sofia antes de se deitar?",
            options: [
                "Uma caneca de chocolate quente",
                "Uma fatia de bolo",
                "Uma caneca de chá",
            ],
            answerIndex: 0
        ),
    ]
}
