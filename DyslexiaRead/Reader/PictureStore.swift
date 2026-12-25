// PictureStore.swift
// The pictures of the text on show, read from the disk away from the main thread and no larger than they are drawn. Until a
// picture is there its room stays quietly empty; then it is there at once, without a fade.

import Observation
import UIKit
import DRCore

@MainActor
@Observable
final class PictureStore {
    private var images: [Int: UIImage] = [:]
    /// Longest side in pixels each picture was asked for.
    @ObservationIgnored private var sizes: [Int: CGFloat] = [:]
    @ObservationIgnored private var tasks: [Int: Task<Void, Never>] = [:]

    func image(_ word: Int) -> UIImage? { images[word] }

    /// Reads the picture at `word` unless it is there in this size already. A picture that is shown larger than before keeps
    /// the smaller one until the new one is ready.
    func want(_ word: Int, at url: URL?, pixels: CGFloat) {
        let pixels = pixels.rounded(.up)
        guard pixels > 0, (sizes[word] ?? 0) < pixels else { return }
        sizes[word] = pixels
        tasks[word]?.cancel()
        tasks[word] = Task { [weak self] in
            let image = await Task.detached(priority: .userInitiated) { CoverImage.load(url, maxSide: pixels) }.value
            guard !Task.isCancelled, let self else { return }
            self.tasks[word] = nil
            if let image { self.images[word] = image }
        }
    }

    /// Forgets every picture that is not in `words`.
    func keep(only words: Set<Int>) {
        for word in sizes.keys where !words.contains(word) {
            tasks[word]?.cancel()
            tasks[word] = nil
            sizes[word] = nil
            images[word] = nil
        }
    }
}
