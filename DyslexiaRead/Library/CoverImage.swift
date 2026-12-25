import ImageIO
import UIKit

/// Pictures from books are made small once, when they come in: a shelf never needs a full page scan, and a page never needs
/// more than the screen has. ImageIO reads them at the small size, so even a huge picture needs little memory.
enum CoverImage {
    static let maxSide: CGFloat = 600
    /// The longest side of a picture on a page.
    static let maxPictureSide: CGFloat = 1600
    /// Smaller pictures are ornaments, bullets and lines, not something to look at.
    static let minPictureSide = 90

    /// `data` redrawn no larger than `maxSide` as a JPEG, or nil when it is not a picture that can be read.
    static func thumbnail(_ data: Data) -> Data? {
        picture(data, maxSide: maxSide)?.data
    }

    /// A picture for a page, with its size, or nil when it cannot be read or is only an ornament.
    static func page(_ data: Data) -> (data: Data, width: Int, height: Int)? {
        guard let made = picture(data, maxSide: maxPictureSide), min(made.width, made.height) >= minPictureSide else { return nil }
        return made
    }

    /// A picture file, decoded no larger than `maxSide` points of one pixel each.
    static func load(_ url: URL?, maxSide: CGFloat) -> UIImage? {
        guard let url, let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return small(source, maxSide: maxSide).map(UIImage.init(cgImage:))
    }

    private static func picture(_ data: Data, maxSide: CGFloat) -> (data: Data, width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = small(source, maxSide: maxSide) else { return nil }
        let size = CGSize(width: image.width, height: image.height)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        // On white, because a JPEG has no see-through parts and drawings in books are often made that way.
        let jpeg = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.82) { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIImage(cgImage: image).draw(in: CGRect(origin: .zero, size: size))
        }
        return (jpeg, image.width, image.height)
    }

    private static func small(_ source: CGImageSource, maxSide: CGFloat) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              image.width > 0, image.height > 0 else { return nil }
        return image
    }
}
