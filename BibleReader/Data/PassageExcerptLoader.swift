import Foundation
import GRDB

/// A short run of verses read straight from the bundled corpus, for places that show real
/// Scripture without a reader, such as the Appearance preview. Text and italics are exactly the
/// corpus's; nothing is typed, trimmed, or rewritten here.
struct PassageExcerpt: Equatable, Sendable {
    let reference: String
    let verses: [ChapterDocument.Verse]
}

enum PassageExcerptLoader {
    /// Opens the immutable bundled corpus read-only. Returns nil if it is missing or unreadable, so a
    /// caller can omit the excerpt instead of showing placeholder text.
    static func load(bookID: String, chapterLabel: String, verseLabels: [String]) async -> PassageExcerpt? {
        await Task.detached(priority: .userInitiated) { () -> PassageExcerpt? in
            guard let url = Bundle.main.url(forResource: "BibleCorpus", withExtension: "sqlite") else { return nil }
            do {
                var config = Configuration()
                config.readonly = true
                let queue = try DatabaseQueue(path: url.path, configuration: config)
                let document = try queue.read { db -> ChapterDocument? in
                    guard let payload = try Data.fetchOne(db, sql: "SELECT chapter_document.payload FROM chapter_document JOIN chapter ON chapter.id=chapter_document.chapterID WHERE chapter.bookID=? AND chapter.label=?", arguments: [bookID, chapterLabel]) else { return nil }
                    let inflated = try (payload as NSData).decompressed(using: .zlib) as Data
                    return try JSONDecoder().decode(ChapterDocument.self, from: inflated)
                }
                guard let document else { return nil }
                let verses = verseLabels.compactMap { label in document.verses.first { $0.label == label } }
                guard verses.count == verseLabels.count else { return nil }
                return PassageExcerpt(reference: document.reference, verses: verses)
            } catch { return nil }
        }.value
    }
}
