import Foundation
import DRCore

/// The free books in the app: `Resources/Books/catalog.json` and one folder for each book. Read only.
enum BookShelf {
    private static let folder = "Books"

    static func load(from bundle: Bundle = .main) -> [PictureBook] {
        guard let url = bundle.url(forResource: "catalog", withExtension: "json", subdirectory: folder),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(BookCatalog.self, from: data) else { return [] }
        return catalog.books.sorted { ($0.order, $0.id) < ($1.order, $1.id) }
    }

    static func url(_ file: String, in book: String, bundle: Bundle = .main) -> URL? {
        bundle.resourceURL?
            .appendingPathComponent(folder, isDirectory: true)
            .appendingPathComponent(book, isDirectory: true)
            .appendingPathComponent(file, isDirectory: false)
    }

    static func text(of book: PictureBook) -> String? {
        url(book.text, in: book.id).flatMap { try? String(contentsOf: $0, encoding: .utf8) }
    }
}
