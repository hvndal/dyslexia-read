// Built-in sample texts, written for DRCore.
//
// - "How your eyes move when you read": an original explainer (plain text).
// - "Alice in Wonderland (excerpt)": the opening of chapter I of "Alice's Adventures in Wonderland"
//   by Lewis Carroll. Public domain. Text from Project Gutenberg eBook #11 with line wraps joined
//   into paragraphs and the italics markers (underscores) removed. Wording is unchanged.
// - "Welcome": a short Markdown guide to the app.
//
// Contract: `Samples.all` is `[(title: String, text: String, isMarkdown: Bool)]`.

import Foundation

private let eyesText = """
When you read, it feels as if your eyes glide smoothly along each line, but they do not. Your eyes move in a series of quick jumps with short stops in between. Each jump is called a saccade, and each stop is called a fixation. Almost all of the reading happens during the stops, when your eyes are still and your brain can take in the letters.

A saccade is extremely fast, usually lasting only a few hundredths of a second, and you take in very little while it happens. The stops are longer, often around a quarter of a second. A typical jump covers about seven or eight letters, although the distance changes depending on the text and the reader.

You do not look at every word. Short, familiar words such as “the” and “and” are often skipped, because your eyes can partly see them from just beside the spot where you are looking. Longer or unfamiliar words usually get a longer look. Sometimes your eyes also jump backward to check something, and these small backward jumps, called regressions, happen to every reader now and then.

When you reach the end of a line, your eyes have to travel back to the beginning of the next one. This long movement is called the return sweep, and it is one of the most common places to lose your spot. Your eyes may land on the wrong line, or partway along the line instead of at the start, so you might read the same line twice or skip a line completely. This can happen to anyone, and it happens more often with long lines, because the trip back is longer and the next line is harder to find.

That is one reason shorter lines can help. When each line is shorter, the return sweep is shorter as well, and it is easier to land at the start of the next line. Very short lines are not ideal either, because they mean more trips, and every trip is another chance to slip. Many readers feel comfortable with something in the middle, often around forty to fifty characters in a line. The best length is different for each person, so it is worth trying a few.

Other things also affect how easily your eyes find their way. Space between lines gives your eyes a clear path to follow, so lines that sit very close together can blur into each other. Space between words helps your brain see where one word ends and the next one begins.

None of this means there is one right way to read. People differ in how their eyes move, how quickly they get tired, and which layout feels comfortable. If you often lose your place, you can try a few small changes, such as a shorter line or more space between lines, and notice which changes feel easier. Reading is a skill built from many small parts, and your eyes do a remarkable amount of quick work every time you read a page.
"""

private let aliceText = """
Alice was beginning to get very tired of sitting by her sister on the bank, and of having nothing to do: once or twice she had peeped into the book her sister was reading, but it had no pictures or conversations in it, “and what is the use of a book,” thought Alice “without pictures or conversations?”

So she was considering in her own mind (as well as she could, for the hot day made her feel very sleepy and stupid), whether the pleasure of making a daisy-chain would be worth the trouble of getting up and picking the daisies, when suddenly a White Rabbit with pink eyes ran close by her.

There was nothing so very remarkable in that; nor did Alice think it so very much out of the way to hear the Rabbit say to itself, “Oh dear! Oh dear! I shall be late!” (when she thought it over afterwards, it occurred to her that she ought to have wondered at this, but at the time it all seemed quite natural); but when the Rabbit actually took a watch out of its waistcoat-pocket, and looked at it, and then hurried on, Alice started to her feet, for it flashed across her mind that she had never before seen a rabbit with either a waistcoat-pocket, or a watch to take out of it, and burning with curiosity, she ran across the field after it, and fortunately was just in time to see it pop down a large rabbit-hole under the hedge.

In another moment down went Alice after it, never once considering how in the world she was to get out again.

The rabbit-hole went straight on like a tunnel for some way, and then dipped suddenly down, so suddenly that Alice had not a moment to think about stopping herself before she found herself falling down a very deep well.

Either the well was very deep, or she fell very slowly, for she had plenty of time as she went down to look about her and to wonder what was going to happen next. First, she tried to look down and make out what she was coming to, but it was too dark to see anything; then she looked at the sides of the well, and noticed that they were filled with cupboards and book-shelves; here and there she saw maps and pictures hung upon pegs. She took down a jar from one of the shelves as she passed; it was labelled “ORANGE MARMALADE”, but to her great disappointment it was empty: she did not like to drop the jar for fear of killing somebody underneath, so managed to put it into one of the cupboards as she fell past it.
"""

private let welcomeText = """
## Welcome

This is a quiet reader. It shows your text with calm colors, steady spacing and nothing that moves by itself. Read a free book, or add your own text.

## Pages or scroll

Tap the right side of the page to go to the next page. Tap the left side of the page to go back. The page changes at once, without sliding. If you would rather scroll, tap Settings while you read and choose Scroll. Everything works in both. On a keyboard, the Right and Left arrow keys turn pages too.

## Keeping your place

The gray bar marks the line you are reading. Move it with Line down and Line up. On a keyboard, press the Down key or the Up key. The bar moves one line at a time, and only when you ask it to. It never follows your finger.

## Listening

Tap Listen and the text is read aloud. The word being spoken has a soft, steady tint, so you can follow along. You can stop at any time. To hear only one word, press and hold it.

## Making it comfortable

Settings changes the page color, the spacing, the line length and the font. Not sure what you like? Try shows you two pages, and you keep the easier one. There is no right answer, only what works for you.

## Study in small steps

Study keeps the time while you read, and tells you when a break is due. A quiet sound can play along if you like one.

## Adding your own text

Tap Add a text in the library to paste something, choose a file or scan a page. Your texts remember where you stopped.

## Your privacy

Your texts stay on your device. There are no accounts and there is no tracking. Lagom goes online only when you ask it to: to get a text from a link, or to download the natural voice.
"""

public enum Samples {
    public static let all: [(title: String, text: String, isMarkdown: Bool)] = [
        (title: "How your eyes move when you read", text: eyesText, isMarkdown: false),
        (title: "Alice in Wonderland (excerpt)", text: aliceText, isMarkdown: false),
        (title: "Welcome", text: welcomeText, isMarkdown: true),
    ]
}
