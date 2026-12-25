// ReaderMemory.swift
// Opening Settings, Find place or the Plus screen from a text takes the reader off the screen. This remembers the text, so
// it is not read and cut into sentences again, and where the person was in it beyond the saved word.

import Foundation
import DRCore

@MainActor
final class ReaderMemory {
    static let shared = ReaderMemory()

    /// A document ready to be laid out.
    struct Prepared {
        let text: ReadingText
        let chapters: [Chapter]
        let language: String?
        let script: Script
    }

    /// What is on the screen besides the saved word.
    struct Stay {
        let documentID: UUID
        /// The saved word. When it is another one on the way back, somebody chose a new place.
        var word: Int
        /// First word of the line the reading guide is on.
        var guide: Int?
        /// Where the voice was stopped.
        var paused: Int?
        var sleepChoice: Int?
        var nudgeShown: Bool
        var restClock: RestReminder
        var timers: ListeningTimers
    }

    /// Everything the text is made from. A changed text or a new picture list is a new document.
    private struct Key: Equatable {
        var id: UUID
        var isMarkdown: Bool
        var segmentation: Int?
        var pictures: [DocumentPicture]?
        var text: String
    }

    private var key: Key?
    private var prepared: Prepared?
    private var stay: Stay?

    /// Only the last document is kept.
    func prepared(_ document: Document) -> Prepared {
        let wanted = Key(id: document.id, isMarkdown: document.isMarkdown, segmentation: document.segmentation,
                         pictures: document.pictures, text: document.text)
        if let prepared, key == wanted { return prepared }
        let blocks = document.blocks
        let made = Prepared(text: ReadingText(blocks: blocks, pictures: document.pictures ?? []),
                            chapters: Chapters.list(blocks), language: DocumentLanguage.detect(in: document.text),
                            script: ScriptProfile.dominant(in: document.text))
        key = wanted
        prepared = made
        return made
    }

    /// nil forgets it: the person left the text for good.
    func keep(_ next: Stay?) {
        stay = next
    }

    /// Works once.
    func takeStay(for id: UUID) -> Stay? {
        defer { stay = nil }
        return stay?.documentID == id ? stay : nil
    }
}
