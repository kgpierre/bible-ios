import Foundation

enum StoreLocation {
    /// The app's store, opened at launch before SwiftUI builds the first frame so the two overlap
    /// (performance pass, 1 December 2026). The first `open()` takes it; later calls open afresh.
    @MainActor private static var early: Task<BibleStore, Error>?

    /// Starts opening the store. Called once from the app's initializer.
    @MainActor static func beginOpening() {
        guard early == nil else { return }
        early = Task.detached(priority: .userInitiated) { try openNow() }
    }

    static func open() async throws -> BibleStore {
        if let early = await takeEarly() { return try await early.value }
        return try await Task.detached(priority: .userInitiated) { try openNow() }.value
    }

    @MainActor private static func takeEarly() -> Task<BibleStore, Error>? {
        defer { early = nil }
        return early
    }

    private static func openNow() throws -> BibleStore {
        guard let corpus = Bundle.main.url(forResource: "BibleCorpus", withExtension: "sqlite") else {
            throw StorageIssue.incompatibleCorpus
        }
        var directory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("ReaderData", isDirectory: true)
        #if DEBUG
        // Dedicated isolated test stores; never reset or delete the real user database.
        if let token = ProcessInfo.processInfo.environment["BIBLE_TEST_STORE"], let uuid = UUID(uuidString: token) {
            directory = directory.appendingPathComponent("Tests/\(uuid.uuidString)", isDirectory: true)
        }
        #endif
        return try BibleStore(corpusURL: corpus, userURL: directory.appendingPathComponent("User.sqlite"))
    }
}
