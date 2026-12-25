// Localised content for "es" (neutral Spanish, written to be easy to read in Latin America, the US and Spain).
//
// - Two samples, in this order: the "How your eyes move when you read" explainer (plain text) and the
//   "Welcome" guide (Markdown). `LocalizedContent` adds the English Alice excerpt as the third sample.
// - Seven calibration passages with the same ids and topics as the English ones (p1 to p7), 110 to 117
//   words each, no digits, one question with three options and the answer stated directly in the text.
//
// Dialect choices: informal "tu" for instructions, "gorro", "baranda", "vaso de papel", "huerto" and other words that
// are understood from Mexico to Spain. The Settings app is called "Configuración" in Latin America and "Ajustes" in
// Spain, so the welcome guide names both.

import Foundation

private let eyesText = """
Cuando lees, parece que tus ojos se deslizan suavemente por cada línea, pero no es así. Tus ojos avanzan en una serie de saltos rápidos, con pequeñas paradas entre uno y otro. Cada salto se llama sacada y cada parada se llama fijación. Casi toda la lectura ocurre durante las paradas, cuando tus ojos están quietos y tu cerebro puede captar las letras.

Una sacada es muy rápida: suele durar solo unas centésimas de segundo, y mientras ocurre captas muy poco. Las paradas son más largas, a menudo de alrededor de un cuarto de segundo. Un salto típico abarca unas siete u ocho letras, aunque la distancia cambia según el texto y la persona que lee.

No miras todas las palabras. Las palabras cortas y conocidas, como “de” y “la”, muchas veces se saltan, porque tus ojos pueden verlas en parte desde un punto cercano a donde estás mirando. Las palabras más largas o desconocidas suelen recibir una mirada más larga. A veces tus ojos también saltan hacia atrás para comprobar algo. Esos pequeños saltos hacia atrás se llaman regresiones, y a todas las personas que leen les ocurren de vez en cuando.

Al llegar al final de una línea, tus ojos tienen que volver al principio de la siguiente. Este movimiento largo se llama barrido de retorno, y es uno de los momentos en que es más fácil perder el lugar. Tus ojos pueden caer en la línea equivocada, o en mitad de la línea en lugar de al principio, y entonces puedes leer dos veces la misma línea o saltarte una por completo. Le puede pasar a cualquiera, y ocurre más con las líneas largas, porque el camino de vuelta es más largo y cuesta más encontrar la línea siguiente.

Esa es una de las razones por las que las líneas más cortas pueden ayudar. Cuando cada línea es más corta, el barrido de retorno también es más corto y resulta más fácil caer al principio de la línea siguiente. Las líneas muy cortas tampoco son lo ideal, porque implican más viajes, y cada viaje es otra oportunidad de equivocarse. Muchas personas se sienten cómodas con algo intermedio, a menudo entre cuarenta y cincuenta caracteres por línea. La longitud ideal es distinta para cada persona, así que vale la pena probar varias.

Otras cosas también influyen en lo fácil que resulta orientarse. El espacio entre líneas deja a tus ojos un camino despejado, así que las líneas muy pegadas pueden mezclarse unas con otras. El espacio entre palabras ayuda a tu cerebro a ver dónde termina una palabra y dónde empieza la siguiente.

Nada de esto significa que exista una única forma correcta de leer. Cada persona es distinta en cómo se mueven sus ojos, en lo rápido que se cansa y en el diseño que le resulta cómodo. Si a menudo pierdes el lugar, puedes probar algunos cambios pequeños, como una línea más corta o más espacio entre líneas, y fijarte en cuáles te resultan más fáciles. Leer es una habilidad formada por muchas piezas pequeñas, y tus ojos hacen una cantidad enorme de trabajo rápido cada vez que lees una página.
"""

private let welcomeText = """
## Te damos la bienvenida

Esta es una app de lectura tranquila. Muestra tu texto con colores serenos, un espaciado estable y nada que se mueva solo. Lee un libro gratis o añade tu propio texto.

## Páginas o desplazamiento

Toca el lado derecho para ir a la página siguiente. Toca el lado izquierdo para volver a la página anterior. La página cambia al instante, sin deslizarse. Si prefieres desplazarte, toca Configuración mientras lees y elige Desplazamiento. Todo funciona en los dos modos. Con un teclado, las flechas derecha e izquierda también pasan página.

## No perder el sitio

La barra gris marca la línea que estás leyendo. Muévela con Bajar línea y Subir línea. Con un teclado, pulsa la flecha abajo o la flecha arriba. La barra avanza de línea en línea, y solo cuando tú lo pides. Nunca sigue tu dedo.

## Escuchar

Toca Escuchar y el texto se lee en voz alta. La palabra que suena tiene un tinte suave y fijo, para que puedas seguirla. Puedes parar en cualquier momento. Para oír una sola palabra, mantenla pulsada.

## Ponte a gusto

En Configuración (los Ajustes de la app) puedes cambiar el color de la página, el espaciado, la longitud de línea y el tipo de letra. ¿No sabes qué te gusta? Probar te muestra dos páginas, y te quedas con la más fácil. No hay respuesta correcta, solo lo que te funciona a ti.

## Estudia a pasos cortos

Estudio cuenta el tiempo mientras lees y te avisa cuando toca descansar. Si te gusta, puede sonar de fondo un sonido suave.

## Añadir tu propio texto

Toca Añadir un texto en la biblioteca para pegar algo, elegir un archivo o escanear una página. Tus textos recuerdan dónde lo dejaste.

## Tu privacidad

Tus textos se quedan en tu dispositivo. No hay cuentas ni seguimiento. Lagom solo se conecta a internet cuando tú se lo pides: para obtener el texto de un enlace o para descargar la voz natural.
"""

enum Content_es {
    static let samples: [(title: String, text: String, isMarkdown: Bool)] = [
        (title: "Cómo se mueven tus ojos al leer", text: eyesText, isMarkdown: false),
        (title: "Bienvenida", text: welcomeText, isMarkdown: true),
    ]

    static let passages: [CalibrationPassage] = [
        CalibrationPassage(
            id: "p1",
            text: "Cada mañana, de lunes a viernes, el pequeño ferry sale del muelle este y cruza el puerto con trabajadores, estudiantes y personas con bicicletas. La capitana Elena se queda cerca de la proa y vigila si hay niebla, porque una nube espesa sobre el agua puede hacer la travesía mucho más lenta. La mayoría de los pasajeros prefiere quedarse afuera, junto a la baranda, aunque el viento sea frío. La semana pasada, un niño dejó caer su gorro rojo al agua. Elena redujo la velocidad y un marinero usó una vara larga para sacar el gorro y devolverlo a cubierta. El niño dio las gracias a todos y lo llevó puesto el resto del viaje.",
            question: "¿Qué sacó del agua el marinero?",
            options: [
                "Una rueda de bicicleta",
                "El gorro rojo de un niño",
                "Un rollo de cuerda gruesa",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p2",
            text: "Los días de hornear, Marta se despierta mucho antes del amanecer. Mezcla harina, agua, sal y un poco de levadura en un recipiente grande, y luego dobla la masa con las manos mojadas hasta que queda suave y elástica. La masa debe reposar en un lugar cálido varias horas para subir bien. Mientras espera, Marta limpia la mesa de trabajo y prepara las bandejas del horno. Cuando la masa duplica su tamaño, forma con cuidado unos panes redondos y hace un pequeño corte en cruz sobre cada uno. Marta siempre deja que el pan se enfríe por completo antes de cortarlo, porque el pan caliente puede quedar pegajoso por dentro.",
            question: "¿Qué hace Marta mientras la masa sube?",
            options: [
                "Calienta el horno y engrasa los moldes",
                "Pesa la próxima tanda de harina y sal",
                "Limpia la mesa de trabajo y prepara las bandejas",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p3",
            text: "La bicicleta de Mateo hacía un fuerte ruido de clic cada vez que movía los pedales. Esa tarde la puso boca abajo en el garaje y giró despacio la rueda trasera mientras escuchaba con atención. El ruido venía de la cadena, que estaba seca y llena de suciedad, así que Mateo la limpió con un trapo viejo y puso unas gotas de aceite en cada eslabón. También notó que el neumático delantero estaba un poco blando, y lo infló con la bomba de su caja de herramientas. Después de ponerla de pie, dio una vuelta a la manzana para probar el resultado. El clic había desaparecido por completo y la bicicleta rodaba suave.",
            question: "¿Qué causaba el ruido de clic?",
            options: [
                "Una cadena seca y sucia",
                "Un tornillo suelto en el pedal",
                "Una rueda trasera torcida",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p4",
            text: "El sábado empezó a llover temprano, así que fue mucha menos gente al mercado de lo habitual. El vendedor de queso extendió una lona azul sobre su mesa, y el puesto de flores movió sus cubos debajo de un árbol. En la zona cubierta, una mujer vendía sopa caliente en vasos de papel, y se formó una larga fila. Cerca de la entrada tocaba un grupo de músicos, y el baterista seguía el ritmo de la lluvia sobre el techo. Hacia el mediodía las nubes por fin se abrieron. Un vendedor de manzanas escribió con tiza un cartel con un precio menor para la fruta golpeada, y antes del anochecer ya había vendido todas las bolsas.",
            question: "¿Qué vendía la mujer de la zona cubierta?",
            options: [
                "Pan caliente en bolsas de papel",
                "Té caliente en jarras de vidrio",
                "Sopa caliente en vasos de papel",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p5",
            text: "Don Tomás cuida el faro de Punta Gaviota desde hace muchos años. Cada tarde sube por la estrecha escalera hasta la sala de la lámpara y limpia con cuidado el grueso cristal con un paño suave. Después revisa la luz y anota en un cuaderno pesado cómo estuvo el tiempo, porque los barcos que pasan de noche dependen del haz de luz para mantenerse lejos de las rocas peligrosas. En invierno el viento sacude toda la torre, así que Tomás mantiene una pequeña estufa encendida en la cocina de abajo. A veces una tripulación de pescadores se detiene por la mañana a compartir un té y a conversar sobre el mar.",
            question: "¿Qué escribe Tomás en su cuaderno?",
            options: [
                "Los nombres de los barcos que pasan",
                "Cómo estuvo el tiempo",
                "El número de tripulaciones de pescadores",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p6",
            text: "En la esquina de la calle Roble hay un huerto del barrio con unas treinta parcelas, y quienes no tienen patio en casa pueden plantar allí verduras por un pago anual bajo. La parcela de Lucía está junto a la valla, y allí planta tomates, lechugas y una fila de girasoles altos. Cada dos domingos los miembros se juntan para prestar palas y cambiar semillas. El mes pasado, don Ramiro, un antiguo maestro, hizo un banco con tablas de una valla vieja para que todos se sentaran a la sombra, y Lucía trajo limonada para agradecerle. Ahora el banco es el lugar favorito de los vecinos para quedarse a charlar después de una larga mañana de trabajo.",
            question: "¿Qué hizo don Ramiro para el huerto?",
            options: [
                "Un banco de madera",
                "Un cobertizo para herramientas",
                "Un barril para agua de lluvia",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p7",
            text: "El tren nocturno sale de la ciudad poco después de que oscurece y viaja hacia el norte por un tranquilo campo de cultivos. Julia tiene una cama pequeña en el vagón dormitorio, con una cortina que puede cerrar para tener privacidad. Antes de acostarse, camina hasta el vagón comedor y compra una taza de chocolate caliente. Por la ventana ve pasar las luces de los pueblos pequeños, y después solo queda la oscuridad. El suave balanceo del vagón pronto le da sueño, y al amanecer un empleado del tren golpea cada puerta y anuncia el nombre de la próxima estación. Julia abre su cortina y ve un cielo rosa pálido sobre un lago tranquilo.",
            question: "¿Qué compra Julia antes de acostarse?",
            options: [
                "Un sándwich fresco",
                "Una taza de chocolate caliente",
                "Una taza de té",
            ],
            answerIndex: 1
        ),
    ]
}
