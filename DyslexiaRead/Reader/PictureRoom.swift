// PictureRoom.swift
// How much room a picture keeps in the text. The text is laid out before any picture is read from the disk, so the room comes
// from the numbers stored with the picture and never changes afterwards. Foundation and DRCore only.

import Foundation
import DRCore

enum PictureRoom {
    /// Between a picture and its caption, as `PictureView` draws them.
    static let captionGap: Double = 6

    /// Pages: a picture takes at most 60 percent of the page. On a low page, a phone on its side, that would be a stamp, so
    /// there it may take 90 percent, up to 220 points.
    static func limit(pageHeight: Double) -> Double {
        max(0.6 * pageHeight, min(0.9 * pageHeight, 220))
    }

    /// Scroll: the limit follows the column and not the screen, so turning the phone does not change a picture's share.
    static func limit(columnWidth: Double) -> Double {
        1.2 * columnWidth
    }

    /// Height of the line that keeps room for a picture and its caption, in whole points.
    ///
    /// `ceiling` is the most the line may take. In Pages it lies below the page height: a line higher than the page would
    /// push all the text after it off the pages.
    static func height(_ picture: DocumentPicture, columnWidth: Double, limit: Double, captionRoom: Double,
                       ceiling: Double = .infinity) -> Double {
        // A lost picture has no size. It keeps the room of an ordinary one, so the page does not look broken.
        let known = picture.width > 0 && picture.height > 0
        let width = known ? Double(picture.width) : 4000
        let height = known ? Double(picture.height) : 3000
        // Never larger than one point for each pixel: a small drawing blown up to the column is only blurred.
        let scale = min(columnWidth / width, limit / height, 1)
        let caption = (picture.caption ?? "").isEmpty ? 0 : captionRoom + captionGap
        return max(1, min((height * scale).rounded(.up) + caption, ceiling).rounded(.down))
    }

    /// The longest side of a picture drawn into a room of this size.
    static func longestSide(_ picture: DocumentPicture, width: Double, height: Double) -> Double {
        guard picture.width > 0, picture.height > 0 else { return max(width, height) }
        let scale = min(width / Double(picture.width), height / Double(picture.height))
        return Double(max(picture.width, picture.height)) * scale
    }
}
