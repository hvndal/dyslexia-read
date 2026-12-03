// Reading passages for the "Find my fastest font" calibration.
//
// Seven short passages (100 to 120 words each) on neutral everyday topics, written at a similar
// difficulty (about US grade 7 to 8) and a similar average word length, so that the font being
// tested, not the passage, is what changes the reading time. Each has one question with three
// options. The answer is stated directly in the passage. None of the passages mention reading,
// fonts or any condition, and none contains digits.

import Foundation

public enum CalibrationContent {
    public static let passages: [CalibrationPassage] = [
        CalibrationPassage(
            id: "p1",
            text: "Every weekday morning, the small ferry leaves the east dock and carries workers, students, and a few people with bicycles across the harbour to the far shore. Captain Lena stands near the front and watches closely for fog, because a thick cloud over the water can make the crossing much slower than usual. Most passengers prefer to stand outside beside the railing, even when the wind is cold. Last week a young boy dropped his red hat into the water. Lena slowed the engines, and a deckhand used a long pole to lift the hat back onto the deck. The boy thanked everyone and wore it for the rest of the trip.",
            question: "What did the deckhand lift out of the water?",
            options: [
                "A bicycle wheel",
                "A child's red hat",
                "A coil of heavy rope",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p2",
            text: "On baking days, Marta wakes up well before sunrise. She mixes flour, water, salt, and a little yeast in a large bowl, and then she folds the dough with wet hands until it feels smooth and elastic. The dough has to rest in a warm place for several hours so that it can rise properly. While she waits, Marta cleans the counter and sets out her baking stones. When the dough has doubled in size, she carefully shapes it into round loaves and cuts a small cross on top of each one. Marta always lets the finished bread cool completely before slicing it, because warm bread can become sticky inside.",
            question: "What does Marta do while the dough rises?",
            options: [
                "She cleans the counter and sets out baking stones",
                "She heats the oven and greases the loaf pans",
                "She weighs the next batch of flour and salt",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p3",
            text: "Sam's bicycle made a loud clicking sound every time he turned the pedals. That evening he turned it upside down in the garage and slowly spun the back wheel while he listened carefully for the problem. The noise was coming from the chain, which was dry and covered with dirt, so Sam wiped it clean with an old cloth and put a few drops of oil on every link. He also noticed that one brake pad had become very thin, and he replaced it with a new one from his toolbox. After turning the bicycle upright, he rode around the block to test his repairs. The clicking had disappeared completely, and the brakes felt firm.",
            question: "What was causing the clicking sound?",
            options: [
                "A loose pedal bolt",
                "A bent back wheel",
                "A dry, dirty chain",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p4",
            text: "Rain began early on Saturday morning, so far fewer people came to the market than usual. The cheese seller pulled a blue tarp over his table, and the flower stall moved its buckets under a large tree. Inside the covered area, a woman sold hot soup in paper cups, and a long line formed at her stand. A group of musicians played near the entrance while the drummer tapped along with the sound of the rain on the roof. Around noon the clouds finally began to thin. An apple seller wrote a chalk sign offering a lower price on bruised fruit, and by late afternoon every bag was sold.",
            question: "What did the woman in the covered area sell?",
            options: [
                "Warm bread in paper bags",
                "Hot soup in paper cups",
                "Hot tea in glass jars",
            ],
            answerIndex: 1
        ),
        CalibrationPassage(
            id: "p5",
            text: "Old Tomas has taken care of the lighthouse on Gull Point for many years. Each evening he climbs the narrow stairs to the lamp room and carefully cleans the thick glass with a soft cloth. Then he checks the light and writes a few lines about the weather in a heavy notebook, because boats passing during the night depend on the beam to stay clear of the dangerous rocks. In winter the wind shakes the whole tower, so Tomas keeps a small stove burning in the kitchen below. Sometimes a fishing crew stops by in the morning to share tea and talk about the sea.",
            question: "What does Tomas write in his notebook?",
            options: [
                "The names of passing boats",
                "The count of fishing crews",
                "The weather each evening",
            ],
            answerIndex: 2
        ),
        CalibrationPassage(
            id: "p6",
            text: "On the corner of Maple Street, there is a community garden with about thirty small plots, and people who do not have yards at home can grow vegetables there for a low yearly fee. Priya's plot is near the fence, and she plants tomatoes, beans, and a row of tall sunflowers. Every second Sunday the members meet to share tools and trade seeds. Last month a retired teacher named Mr. Brooks built a bench from old fence boards so that everyone could rest in the shade, and Priya brought lemonade to thank him. Now the bench is the most popular spot for gardeners to sit and talk after a long morning of weeding.",
            question: "What did Mr. Brooks build for the garden?",
            options: [
                "A wooden bench",
                "A tool shed",
                "A rain barrel",
            ],
            answerIndex: 0
        ),
        CalibrationPassage(
            id: "p7",
            text: "The night train leaves the city just after dark and travels north through quiet farm country. Dana has a small bed in the sleeping car, with a curtain that she can pull shut for privacy. Before she lies down, she walks to the dining car and buys a cup of cocoa. Through the window she watches the lights of small villages go past, and then there is only darkness. The gentle rocking of the carriage soon makes her sleepy, and at dawn the conductor knocks on every door and announces the name of the next station. Dana opens her curtain and sees a pale pink sky above a peaceful lake.",
            question: "What does Dana buy before she lies down?",
            options: [
                "A fresh sandwich",
                "A cup of cocoa",
                "A cup of tea",
            ],
            answerIndex: 1
        ),
    ]
}
