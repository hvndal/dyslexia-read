import Foundation
import UIKit
import ImageIO
import Vision
import UniformTypeIdentifiers

/// Reads what the host app shared. Runs entirely on the device: no network, no UIApplication.
/// Written without Xcode, so unverified until the CI build.
enum ShareLoader {
    enum Found {
        /// Shared text (already tidied by `ShareText.clean`).
        case text(title: String, body: String)
        /// A link with no text of its own.
        case linkOnly
        /// Nothing usable.
        case nothing
    }

    /// Tries plain text first, then an image (read with on-device text recognition), then a web link.
    static func load(from providers: [NSItemProvider]) async -> Found {
        var sawLink = false

        // 1. Plain text. A text that is only a link counts as a link.
        for provider in providers {
            guard let typeID = textTypeIdentifier(of: provider),
                  let raw = await loadString(from: provider, typeIdentifier: typeID) else { continue }
            let cleaned = ShareText.clean(raw)
            if cleaned.text.isEmpty { continue }
            if ShareText.isBareURL(cleaned.text) { sawLink = true; continue }
            return .text(title: cleaned.title, body: cleaned.text)
        }

        // 2. Image: recognise the text in it.
        for provider in providers {
            guard let typeID = imageTypeIdentifier(of: provider) else { continue }
            let recognised = await recognizeText(in: provider, typeIdentifier: typeID)
            let cleaned = ShareText.clean(recognised)
            if !cleaned.text.isEmpty {
                return .text(title: cleaned.title, body: cleaned.text)
            }
        }

        // 3. Web link with no text.
        if !sawLink {
            sawLink = providers.contains { $0.hasItemConformingToTypeIdentifier(UTType.url.identifier) }
        }
        return sawLink ? .linkOnly : .nothing
    }

    // MARK: Type identifiers

    /// The registered type to ask for: a plain-text type when there is one, otherwise another text type.
    private static func textTypeIdentifier(of provider: NSItemProvider) -> String? {
        if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            return provider.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .plainText) == true }
                ?? UTType.plainText.identifier
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
            return provider.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .text) == true }
                ?? UTType.text.identifier
        }
        return nil
    }

    private static func imageTypeIdentifier(of provider: NSItemProvider) -> String? {
        guard provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) else { return nil }
        return provider.registeredTypeIdentifiers.first { UTType($0)?.conforms(to: .image) == true }
            ?? UTType.image.identifier
    }

    // MARK: Text

    private static func loadString(from provider: NSItemProvider, typeIdentifier: String) async -> String? {
        await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            provider.loadItem(forTypeIdentifier: typeIdentifier, options: nil) { item, _ in
                let value: String?
                if let string = item as? String {
                    value = string
                } else if let attributed = item as? NSAttributedString {
                    value = attributed.string
                } else if let data = item as? Data {
                    value = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16)
                } else {
                    value = nil
                }
                continuation.resume(returning: value)
            }
        }
    }

    // MARK: Image

    /// Largest decoded image, in pixels. Keeps memory small inside the extension. Long screenshots are
    /// scaled by area, not by their long side, so the text stays readable.
    private static let maxPixels: Double = 10_000_000

    private static func recognizeText(in provider: NSItemProvider, typeIdentifier: String) async -> String {
        // Prefer the file on disk: it can be downsampled without loading the whole image.
        let fromFile: String? = await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            _ = provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier) { url, _ in
                // The file only exists until this closure returns, so read it here.
                guard let url, let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
                      let image = downsampled(source) else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: recognize(image))
            }
        }
        if let fromFile { return fromFile }

        // Some apps hand over an in-memory image or data instead of a file.
        return await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            provider.loadItem(forTypeIdentifier: typeIdentifier, options: nil) { item, _ in
                var image: CGImage?
                if let url = item as? URL, let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) {
                    image = downsampled(source)
                } else if let data = item as? Data, let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) {
                    image = downsampled(source)
                } else if let ui = item as? UIImage {
                    image = ui.cgImage
                }
                continuation.resume(returning: image.map { recognize($0) } ?? "")
            }
        }
    }

    /// Decodes the first image at no more than `maxPixels`, with its orientation applied.
    private static func downsampled(_ source: CGImageSource) -> CGImage? {
        var longSide: Double = 3000
        if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
           let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
           w > 0, h > 0 {
            let scale = min(1.0, (maxPixels / (w * h)).squareRoot())
            longSide = max(w, h) * scale
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(256, Int(longSide.rounded(.down))),
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Accurate on-device recognition with language correction. Lines come back as Vision orders them.
    private static func recognize(_ image: CGImage) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return ""
        }
        let observations = request.results ?? []
        let lines = observations.compactMap { $0.topCandidates(1).first?.string }
        return lines.joined(separator: "\n")
    }
}
