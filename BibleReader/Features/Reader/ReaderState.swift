import Observation
import Foundation
import os
import UIKit

@MainActor
@Observable
final class ReaderState {
    // Only the active chapter is retained; the lightweight catalog contains no Scripture text.
    var typography = ReadingTypography()
    var editionNotice = ""
    var chapters: [ChapterDocument] = []
    var catalog: [ChapterSummary] = [] {
        didSet { catalogIndex = Dictionary(uniqueKeysWithValues: catalog.enumerated().map { ($0.element.id, $0.offset) }) }
    }
    private(set) var catalogIndex: [String: Int] = [:]
    func catalogChapter(_ id: String) -> ChapterSummary? { catalogIndex[id].map { catalog[$0] } }
    var books: [BookSummary] = []
    var chapterID: String?
    var highlights: [String: HighlightColor] = [:] { didSet { annotationsRevision += 1 } }
    var bookmarks: Set<String> = [] { didSet { annotationsRevision += 1 } }
    var exactAnnotations: [ExactAnnotation] {
        get {
            _ = annotationsRevision
            if let flattenedExact { return flattenedExact }
            let result = exactByChapter.values.flatMap { $0 }.sorted { $0.id < $1.id }
            flattenedExact = result
            return result
        }
        set {
            exactByChapter = Dictionary(grouping: newValue, by: { $0.passage.chapterID })
            highlightedExactChapters = Set(newValue.filter { $0.color != nil }.map(\.passage.chapterID))
            flattenedExact = nil
            annotationsRevision += 1
        }
    }
    private(set) var annotationsRevision = 0
    @ObservationIgnored private var flattenedExact: [ExactAnnotation]?
    @ObservationIgnored private var highlightedChaptersCache: (revision: Int, ids: Set<String>)?
    /// Exact records for loaded chapters only (current, neighbors, recently read). A missing key means
    /// "not loaded", never "no annotations"; the full library is never decoded for reading.
    @ObservationIgnored private var exactByChapter: [String: [ExactAnnotation]] = [:]
    /// Chapters with exact highlights across the whole library, from the store's chapter index.
    @ObservationIgnored private var highlightedExactChapters: Set<String> = []
    @ObservationIgnored private var legacyHighlights: [HighlightRecord] = []
    @ObservationIgnored private var bookmarkCache: [String: (Int, Set<String>)] = [:]

    func exactAnnotations(in chapterID: String) -> [ExactAnnotation] {
        _ = annotationsRevision
        return exactByChapter[chapterID] ?? []
    }

    func bookmarkIndicators(in document: ChapterDocument) -> Set<String> {
        if let cached = bookmarkCache[document.id], cached.0 == annotationsRevision { return cached.1 }
        let verses = document.verses.map(\.id)
        let index = Dictionary(uniqueKeysWithValues: verses.enumerated().map { ($0.element, $0.offset) })
        var marked = Set<String>()
        for bookmark in bookmarkRanges {
            if let start = index[bookmark.startID], let end = index[bookmark.endID], start <= end {
                marked.formUnion(verses[start...end])
            }
        }
        for record in exactAnnotations(in: document.id) where record.isBookmark {
            marked.formUnion(record.passage.verseIDs.filter { index[$0] != nil })
        }
        if bookmarkCache.count >= 6 { bookmarkCache.removeAll() }
        bookmarkCache[document.id] = (annotationsRevision, marked)
        return marked
    }
    var bookmarkRanges: [BookmarkRecord] = [] { didSet { annotationsRevision += 1 } }
    var savedItems: [SavedItem] = []
    /// Whole chapters saved by identity, across the library.
    var savedChapterIDs: Set<String> = []
    var isCurrentChapterSaved: Bool { chapterID.map(savedChapterIDs.contains) ?? false }
    var savedRevision = 0
    var savedLoadedRevision = -1
    var savedError: String?
    var isLoadingSaved = false
    var loadFailed = false
    var isLoading = true
    var isNavigating = false
    var isSaving = false
    var annotationEditingEnabled = true
    var errorMessage: String?
    /// A specific alert title for `errorMessage`.
    var errorTitle = String(localized: "Couldn’t Complete Action")
    private enum AnnotationRetry {
        case save(ExactPassage, HighlightColor?, Bool?)
        case delete(SavedItem)
        case saveChapter(String, Bool)
        case refresh
        case undo
    }
    @ObservationIgnored private var savedRequest = UUID()
    @ObservationIgnored private var annotationRetry: AnnotationRetry?
    /// Why local reading data last failed to open, or nil after a successful open.
    private(set) var openFailure: ReaderOpenFailure?
    /// Retry is offered unless the open failure cannot change without an app update.
    var canRetry: Bool { annotationRetry != nil || (store == nil && openFailure?.isRetryable != false) }
    var navigationRevision = 0
    var navigationCollapsed = false
    var navigationCue: Set<String> = []
    /// Source notes to present, from a verse marker, a VoiceOver action, or More.
    var notesRequest: SourceNotesRequest?
    @ObservationIgnored private var cueTask: Task<Void, Never>?
    var canUndo = false
    /// Set only after a save, removal, or bookmark change has committed to the store; the toast reads it.
    var saveConfirmation: SaveConfirmation?
    /// The most recent undoable change's name, for menu titles such as "Undo Highlight".
    var undoActionName: String?
    @ObservationIgnored weak var systemUndoManager: UndoManager?
    @ObservationIgnored var selection: PassageSelection?
    @ObservationIgnored var anchor: ReadingAnchor? { didSet { if anchor != oldValue { schedulePositionSave() } } }
    @ObservationIgnored private var store: BibleStore?
    @ObservationIgnored private var positionTask: Task<Void, Never>?
    @ObservationIgnored private var navigationTask: Task<Void, Never>?
    @ObservationIgnored private var navigationRequest = UUID()
    @ObservationIgnored private var holdUnresolvedPosition = false
    @ObservationIgnored private var undoHistory: [ReaderAnnotationChange] = []
    /// Action names parallel to `undoHistory`.
    @ObservationIgnored private var undoNames: [String] = []
    @ObservationIgnored private let makeStore: @Sendable () async throws -> BibleStore

    init(makeStore: @escaping @Sendable () async throws -> BibleStore = StoreLocation.open) {
        self.makeStore = makeStore
    }

    var highlightedChapterIDs: Set<String> {
        _ = annotationsRevision
        if let cached = highlightedChaptersCache, cached.revision == annotationsRevision { return cached.ids }
        var ids = highlightedExactChapters
        // Legacy verse IDs follow the edition:book:chapter:verse identity contract.
        for verseID in highlights.keys {
            if let separator = verseID.lastIndex(of: ":") { ids.insert(String(verseID[..<separator])) }
        }
        highlightedChaptersCache = (annotationsRevision, ids)
        return ids
    }

    var document: ChapterDocument? { chapters.first { $0.id == chapterID } }

    func summaryState(for chapter: ChapterDocument) -> ChapterSummaryState {
        let capturedStore = store
        return ChapterSummaryState(chapter: chapter, sources: { question in
            guard let capturedStore else { throw StorageIssue.invalidPassage }
            return try await capturedStore.summarySources(bookID: chapter.bookID, chapterID: chapter.id, question: question.question, preferred: question.preferred, preferredOnly: question.preferredOnly)
        })
    }

    /// Read Aloud reads the bundled corpus only, so it never waits on annotation loads. Its position
    /// goes through `anchor`, keeping one writer of the reading position.
    func narrationSource() -> NarrationSource {
        NarrationSource(
            chapter: { [weak self] id in
                guard let store = self?.store else { throw StorageIssue.incompatibleCorpus }
                return try await store.chapter(id)
            },
            adjacentChapterID: { [weak self] id, delta in
                guard let self, let index = catalogIndex[id], catalog.indices.contains(index + delta) else { return nil }
                return catalog[index + delta].id
            },
            bookChapterCount: { [weak self] bookID in self?.books.first { $0.id == bookID }?.chapterCount ?? 0 },
            savePosition: { [weak self] chapterID, anchor in
                guard let self else { return }
                if pendingNarrationFollow?.chapterID == chapterID {
                    pendingNarrationFollow = (chapterID, anchor)
                    recordNarrationPosition(chapterID: chapterID, anchor: anchor)
                }
                // A chapter the user is not viewing keeps their browsing position.
                guard self.chapterID == chapterID, pendingNarrationFollow == nil else { return }
                self.anchor = ReadingAnchor(text: anchor, viewportY: 0.2)
            },
            followChapter: { [weak self] from, to in
                guard let self, self.chapterID == from || pendingNarrationFollow?.chapterID == from else { return }
                // Navigating loads annotations from the user store, which is unreadable while the
                // device is locked. And while the scene is inactive (the screenshot editor, Control
                // Center) a page curl can be dropped, leaving the reader blank (owner report,
                // 7 November 2026). Either way the reader catches up when the scene is active.
                if UIApplication.shared.applicationState != .active || pendingNarrationFollow != nil {
                    pendingNarrationFollow = (to, nil)
                    return
                }
                guard !isNavigating, let chapter = catalogChapter(to) else { return }
                navigate(to: chapter)
            },
            isAppActive: { UIApplication.shared.applicationState != .background })
    }

    /// Narration moved into a chapter while the app was in the background (newest first anchor).
    @ObservationIgnored private var pendingNarrationFollow: (chapterID: String, anchor: VerseAnchor?)?
    @ObservationIgnored private var narrationPositionTask: Task<Void, Never>?

    /// Shows the chapter narration moved into while the app was in the background.
    func applyPendingNarrationFollow() {
        guard let pending = pendingNarrationFollow, let chapter = catalogChapter(pending.chapterID) else { return }
        pendingNarrationFollow = nil
        narrationPositionTask?.cancel()
        navigate(to: chapter, verseID: pending.anchor?.verseID, utf16Offset: pending.anchor?.utf16Offset ?? 0)
    }

    /// Saves narration's position for a chapter the reader hasn't caught up to. A locked store is
    /// retried after unlock, never reported; the newest position replaces any waiting one.
    private func recordNarrationPosition(chapterID: String, anchor: VerseAnchor) {
        guard let store else { return }
        narrationPositionTask?.cancel()
        let position = ReadingAnchor(text: anchor, viewportY: 0.2)
        let lease = BackgroundWriteLease()
        narrationPositionTask = Task {
            defer { lease.end() }
            do { try await store.savePosition(chapterID: chapterID, anchor: position) }
            catch is CancellationError { }
            catch {
                lease.end()
                guard await Self.waitForProtectedData(center: .default, isAvailable: { UIApplication.shared.isProtectedDataAvailable }),
                      !Task.isCancelled else { return }
                try? await store.savePosition(chapterID: chapterID, anchor: position)
            }
        }
    }

    func load() async {
        guard store == nil else { return }
        let interval = ReaderPerformance.signposter.beginInterval("Reader load", id: ReaderPerformance.signposter.makeSignpostID())
        defer { ReaderPerformance.signposter.endInterval("Reader load", interval) }
        isLoading = true
        do {
            let opened = try await makeStore()
            let initialData = try await opened.readerBootstrap()
            let books = initialData.books, catalog = initialData.catalog, position = initialData.position
            try Task.checkCancellation()
            editionNotice = initialData.notice
            store = opened
            self.books = books
            self.catalog = catalog
            var initial = position?.chapterID ?? catalog.first?.id
            #if DEBUG
            if let requested = ProcessInfo.processInfo.environment["BIBLE_TEST_CHAPTER"], position == nil {
                initial = catalog.first { "\($0.bookID):\($0.label)" == requested }?.id ?? initial
            }
            #endif
            if let proposed = initial, catalogIndex[proposed] == nil {
                holdUnresolvedPosition = true
                initial = catalog.first?.id
                errorTitle = String(localized: "Chapter Unavailable")
                errorMessage = String(localized: "Your saved chapter is unavailable in this edition. Its reference has been kept. Choose a chapter to continue.")
            }
            guard let initial else { throw StorageIssue.incompatibleCorpus }
            let chapter = try await opened.chapter(initial)
            chapters = [chapter]
            chapterID = chapter.id
            anchor = holdUnresolvedPosition ? nil : position?.anchor
            #if DEBUG
            // UI tests that need a long Saved library highlight the opening words of the first N verses.
            if let count = ProcessInfo.processInfo.environment["BIBLE_TEST_SAVED_COUNT"].flatMap(Int.init), position == nil {
                for verse in chapter.verses.prefix(count) {
                    guard let part = SavedTextPart(verseID: verse.id, text: verse.text, range: NSRange(location: 0, length: 2)) else { continue }
                    let passage = ExactPassage(chapterID: chapter.id, reference: chapter.reference + ":" + verse.label, parts: [part])
                    _ = try await opened.editExact(passage, color: .yellow)
                }
            }
            #endif
            try await refreshAnnotations()
            loadFailed = false
            openFailure = nil
        } catch {
            loadFailed = true
            let failure = ReaderOpenFailure(error, protectedDataAvailable: UIApplication.shared.isProtectedDataAvailable)
            openFailure = failure
            errorTitle = failure.title
            errorMessage = failure.message
            store = nil
        }
        isLoading = false
    }

    func navigate(to chapter: ChapterSummary, verseID: String? = nil, utf16Offset: Int = 0, cueVerseIDs: [String] = []) {
        guard let store else { return }
        flushPosition()
        navigationTask?.cancel()
        let request = UUID()
        navigationRequest = request
        isNavigating = true
        navigationTask = Task {
            defer { if request == navigationRequest { isNavigating = false } }
            do {
                let document = try await store.chapter(chapter.id)
                try await ensureAnnotations(for: [document.id])
                try Task.checkCancellation()
                guard request == navigationRequest else { return }
                holdUnresolvedPosition = false
                chapters = [document]
                chapterID = document.id
                selection = nil
                anchor = verseID.map { ReadingAnchor(text: VerseAnchor(verseID: $0, utf16Offset: utf16Offset), viewportY: 0.2) }
                navigationRevision += 1
                navigationCollapsed = false
                updateBookmarkIndicators()
                flushPosition()
                cueTask?.cancel()
                navigationCue = Set(cueVerseIDs)
                if !navigationCue.isEmpty {
                    cueTask = Task {
                        do {
                            try await Task.sleep(for: .seconds(2))
                            guard request == navigationRequest else { return }
                            navigationCue = []
                        } catch { }
                    }
                }
            } catch is CancellationError { } catch {
                errorTitle = String(localized: "Couldn’t Load Chapter")
                errorMessage = String(localized: "This chapter could not load. Your current passage and saved data have been kept.")
            }
        }
    }

    func search(_ input: String, offset: Int = 0) async throws -> SearchResponse {
        guard let store else { throw StorageIssue.incompatibleCorpus }
        return try await store.search(input, offset: offset)
    }

    func prewarmSearch() {
        guard let store else { return }
        Task(priority: .utility) { await store.prewarmSearch() }
    }

    func lookupReference(_ input: String) async throws -> SearchResponse {
        guard let store else { throw StorageIssue.incompatibleCorpus }
        return try await store.lookupReference(input)
    }

    func openPassage(_ passage: ResolvedPassage) {
        guard let chapter = catalogChapter(passage.chapterID) else { return }
        navigate(to: chapter, verseID: passage.verseIDs.first, cueVerseIDs: passage.verseIDs)
    }

    /// Whether a verse exists in the installed corpus's chapter, for validating external links.
    func containsVerse(_ verseID: String, inChapter chapterID: String) async -> Bool {
        guard let store, let document = try? await store.chapter(chapterID) else { return false }
        return document.verses.contains { $0.id == verseID }
    }

    func chapterForTurn(_ id: String) async throws -> ChapterDocument {
        guard let store else { throw StorageIssue.incompatibleCorpus }
        let document = try await store.chapter(id)
        // A neighbor page renders its annotations; load them before the page is built.
        try await ensureAnnotations(for: [id])
        return document
    }

    /// Loads exact annotations for chapters not yet loaded. Records already loaded are kept, so a
    /// pending (optimistic) edit is never overwritten by an older read.
    private func ensureAnnotations(for chapterIDs: [String]) async throws {
        guard let store else { return }
        let missing = chapterIDs.filter { exactByChapter[$0] == nil }
        guard !missing.isEmpty else { return }
        let loaded = try await store.exactAnnotations(in: missing)
        var changed = false
        for (id, records) in loaded where exactByChapter[id] == nil {
            exactByChapter[id] = records
            changed = true
        }
        guard changed else { return }
        pruneLoadedAnnotations(keeping: missing)
        flattenedExact = nil
        annotationsRevision += 1
    }

    /// Keeps the loaded set bounded during long sessions: current chapter and neighbors stay, and so
    /// do the chapters just loaded. Navigation loads its destination before `chapterID` changes.
    private func pruneLoadedAnnotations(keeping incoming: [String]) {
        guard exactByChapter.count > 24, let index = chapterID.flatMap({ catalogIndex[$0] }) else { return }
        let keep = Set((index - 1...index + 1).compactMap { catalog.indices.contains($0) ? catalog[$0].id : nil } + incoming)
        exactByChapter = exactByChapter.filter { keep.contains($0.key) }
    }

    /// Commit only a completed native turn; a cancelled or stale turn never changes the store.
    func commitTurn(to document: ChapterDocument, from sourceID: String) {
        guard !isNavigating, chapterID == sourceID,
              let source = catalogIndex[sourceID],
              let target = catalogIndex[document.id], abs(target - source) == 1 else { return }
        flushPosition()
        navigationTask?.cancel()
        navigationRequest = UUID()
        cueTask?.cancel()
        holdUnresolvedPosition = false
        chapters = [document]
        chapterID = document.id
        selection = nil
        anchor = nil
        navigationRevision += 1
        navigationCue = []
        navigationCollapsed = false
        updateBookmarkIndicators()
        flushPosition()
    }

    func moveChapter(by amount: Int) {
        guard let index = chapterID.flatMap({ catalogIndex[$0] }), catalog.indices.contains(index + amount) else { return }
        navigate(to: catalog[index + amount])
    }

    func hasAdjacentChapter(_ amount: Int) -> Bool {
        guard let index = chapterID.flatMap({ catalogIndex[$0] }) else { return false }
        return catalog.indices.contains(index + amount)
    }

    func saveExact(_ passage: ExactPassage, color: HighlightColor?, bookmarkAction: Bool? = nil) async {
        guard annotationEditingEnabled, let store, !isSaving else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        // Preview uses the transaction's reducer; completed success/Undo/Saved wait for commit.
        var pending: ExactAnnotationChange?
        if let document, document.id == passage.chapterID {
            let ids = Set(passage.verseIDs)
            let before = exactAnnotations(in: passage.chapterID).filter { !$0.passage.parts.allSatisfy { !ids.contains($0.verseID) } }.sorted { $0.id < $1.id }
            let legacy = AnnotationSnapshot(highlights: legacyHighlights.filter { ids.contains($0.verseID) },
                bookmarks: bookmarkRanges.filter { $0.startID == passage.verseIDs.first && $0.endID == passage.verseIDs.last })
            pending = try? ExactAnnotationEditor.change(passage: passage, document: document, before: before,
                legacyBefore: legacy, color: color, bookmarkAction: bookmarkAction,
                edition: store.editionID, revision: store.revision, now: Date().timeIntervalSince1970, newID: UUID().uuidString)
            if let pending { apply(pending) }
        }
        do {
            let change = try await store.editExact(passage, color: color, bookmarkAction: bookmarkAction)
            if let pending { apply(pending, reversed: true) }
            apply(change)
            recordUndo(.exact(change), name: Self.undoName(color: color, bookmarkAction: bookmarkAction))
            savedRevision += 1
            confirm(bookmarkAction != nil ? (bookmarkAction == true ? .bookmarkAdded : .bookmarkRemoved)
                                          : (color == nil ? .highlightRemoved : .highlighted))
            annotationRetry = nil
        } catch {
            if let pending { apply(pending, reversed: true) }
            annotationRetry = .save(passage, color, bookmarkAction)
            errorTitle = String(localized: "Couldn’t Save Selection")
            errorMessage = String(localized: "The selected words in \(passage.reference) could not be saved. Your existing annotations have been kept. Retry to save this selection.")
        }
    }

    /// Saves or removes the whole current chapter in one transaction, with session Undo.
    func setCurrentChapterSaved(_ saved: Bool) async {
        guard let chapterID else { return }
        await setChapterSaved(chapterID, saved: saved)
    }

    @discardableResult
    private func setChapterSaved(_ chapterID: String, saved: Bool, expecting: SavedChapterRecord? = nil) async -> Bool {
        guard annotationEditingEnabled, let store, !isSaving else { return false }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let change = try await store.setChapterSaved(chapterID, saved: saved, expecting: expecting)
            applyChapter(change.after != nil, chapterID)
            if change.before != change.after {
                recordUndo(.chapter(change), name: saved ? String(localized: "Save Chapter") : String(localized: "Remove Saved Chapter"))
                confirm(saved ? .chapterSaved : .chapterRemoved)
            }
            savedRevision += 1
            annotationRetry = nil
            return true
        } catch {
            annotationRetry = .saveChapter(chapterID, saved)
            let reference = catalogChapter(chapterID)?.reference ?? String(localized: "This chapter")
            errorTitle = saved ? String(localized: "Couldn’t Save Chapter") : String(localized: "Couldn’t Remove Saved Chapter")
            errorMessage = saved
                ? String(localized: "\(reference) could not be saved. Your existing saved items have been kept. Retry to save it.")
                : String(localized: "\(reference) could not be removed from Saved. Your saved items have been kept. Retry, or reload Saved.")
            return false
        }
    }

    private func applyChapter(_ saved: Bool, _ chapterID: String) {
        if saved { savedChapterIDs.insert(chapterID) } else { savedChapterIDs.remove(chapterID) }
    }

    func deleteSaved(_ item: SavedItem) async {
        if let record = item.records.chapters.first {
            if await setChapterSaved(record.chapterID, saved: false, expecting: record) {
                savedItems.removeAll { $0.id == item.id }
            } else {
                annotationRetry = .delete(item)
            }
            return
        }
        guard annotationEditingEnabled, let store, !isSaving else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let change = try await store.deleteSaved(item)
            apply(change)
            recordUndo(.exact(change), name: String(localized: "Delete"))
            savedItems.removeAll { $0.id == item.id }
            savedRevision += 1
            annotationRetry = nil
        } catch {
            annotationRetry = .delete(item)
            errorTitle = String(localized: "Couldn’t Delete Saved Item")
            errorMessage = String(localized: "This saved item could not be deleted. Your annotations have been kept. Retry, or reload Saved if the item has changed.")
        }
    }

    private func apply(_ change: ExactAnnotationChange, reversed: Bool = false) {
        let removing = reversed ? change.after : change.before
        let inserting = reversed ? change.before : change.after
        let removed = Set(removing.map(\.id))
        let chapterID = ScriptureID.chapter(containing: change.verseIDs[0])
        if var records = exactByChapter[chapterID] {
            records.removeAll { removed.contains($0.id) }
            records.append(contentsOf: inserting)
            exactByChapter[chapterID] = records.sorted { $0.id < $1.id }
            if records.contains(where: { $0.color != nil }) { highlightedExactChapters.insert(chapterID) }
            else { highlightedExactChapters.remove(chapterID) }
        } else {
            // A Saved deletion can touch an unloaded chapter; the change holds only its scope,
            // so ask the store's index instead of guessing the chapter's remaining highlights.
            if inserting.contains(where: { $0.color != nil }) { highlightedExactChapters.insert(chapterID) }
            refreshHighlightedChapters()
        }
        flattenedExact = nil
        annotationsRevision += 1
        let legacy = reversed ? change.legacyBefore : change.legacyAfter
        let ids = Set(change.verseIDs)
        legacyHighlights.removeAll { ids.contains($0.verseID) }
        legacyHighlights.append(contentsOf: legacy.highlights)
        var newHighlights = highlights
        for id in ids { newHighlights.removeValue(forKey: id) }
        for record in legacy.highlights { newHighlights[record.verseID] = record.color }
        highlights = newHighlights
        var newBookmarks = bookmarkRanges.filter { !($0.startID == change.verseIDs.first && $0.endID == change.verseIDs.last) }
        newBookmarks.append(contentsOf: legacy.bookmarks)
        bookmarkRanges = newBookmarks
        updateBookmarkIndicators()
    }

    func retry() async {
        let pending = annotationRetry
        errorMessage = nil
        switch pending {
        case .save(let passage, let color, let bookmark):
            await saveExact(passage, color: color, bookmarkAction: bookmark)
        case .delete(let item): await deleteSaved(item)
        case .saveChapter(let id, let saved): _ = await setChapterSaved(id, saved: saved)
        case .refresh:
            guard !isSaving else { return }
            isSaving = true
            defer { isSaving = false }
            do { try await refreshAnnotations(); annotationRetry = nil }
            catch { errorTitle = String(localized: "Couldn’t Refresh Annotations"); errorMessage = String(localized: "Your saved annotations could not refresh. Please try again.") }
        case .undo: await undo()
        case nil: await load()
        }
    }

    func dismissError() {
        errorMessage = nil
        annotationRetry = nil
    }

    func isExactlyBookmarked(_ passage: ExactPassage) -> Bool {
        if exactAnnotations(in: passage.chapterID).contains(where: { $0.isBookmark && $0.passage.parts == passage.parts }) { return true }
        guard let document, passage.chapterID == document.id,
              passage.parts.allSatisfy({ part in
                  part.start == 0 && part.end == document.verses.first(where: { $0.id == part.verseID })?.text.utf16.count
              }) else { return false }
        return bookmarkRanges.contains { $0.startID == passage.verseIDs.first && $0.endID == passage.verseIDs.last }
    }

    func connectUndoManager(_ manager: UndoManager?) {
        guard systemUndoManager !== manager else { return }
        systemUndoManager?.removeAllActions(withTarget: self)
        systemUndoManager = manager
        for name in undoNames { registerSystemUndo(name) }
    }

    /// Session Undo keeps the most recent edits only. Each entry retains before/after records,
    /// so an uncapped history grows for as long as the app stays open.
    static let undoLimit = 100

    /// Publishes completed-save feedback and announces it to VoiceOver. Call only after the commit.
    private func confirm(_ kind: SaveConfirmation.Kind) {
        let confirmation = SaveConfirmation(kind: kind, canUndo: true)
        saveConfirmation = confirmation
        AccessibilityNotification.Announcement(confirmation.message).post()
    }

    private func recordUndo(_ change: ReaderAnnotationChange, name: String) {
        undoHistory.append(change)
        undoNames.append(name)
        if undoHistory.count > Self.undoLimit {
            undoHistory.removeFirst(undoHistory.count - Self.undoLimit)
            undoNames.removeFirst(undoNames.count - Self.undoLimit)
        }
        systemUndoManager?.levelsOfUndo = Self.undoLimit
        canUndo = true
        undoActionName = name
        registerSystemUndo(name)
    }

    private static func undoName(color: HighlightColor?, bookmarkAction: Bool?) -> String {
        switch bookmarkAction {
        case true?: String(localized: "Bookmark")
        case false?: String(localized: "Remove Bookmark")
        case nil: color == nil ? String(localized: "Remove Highlight") : String(localized: "Highlight")
        }
    }

    private func registerSystemUndo(_ name: String) {
        guard let manager = systemUndoManager else { return }
        manager.registerUndo(withTarget: self) { reader in
            Task { @MainActor in await reader.undo(fromSystem: true) }
        }
        manager.setActionName(name)
    }

    func undo(fromSystem: Bool = false) async {
        if fromSystem, isSaving { registerSystemUndo(undoNames.last ?? ""); return }
        guard let store, let lastChange = undoHistory.last, !isSaving else { return }
        if !fromSystem { systemUndoManager?.removeAllActions(withTarget: self) }
        isSaving = true
        defer {
            isSaving = false
            if !fromSystem { for name in undoNames { registerSystemUndo(name) } }
        }
        do {
            switch lastChange {
            case .legacy(let change): try await store.undo(change)
            case .exact(let change):
                try await store.undoExact(change)
                apply(change, reversed: true)
            case .chapter(let change):
                try await store.undoChapter(change)
                applyChapter(change.before != nil, change.chapterID)
            }
            undoHistory.removeLast()
            undoNames.removeLast()
            canUndo = !undoHistory.isEmpty
            undoActionName = undoNames.last
        } catch StorageIssue.undoConflict {
            // The saved records changed after this edit (another window or a later write), so it
            // can never apply. Drop only this entry so earlier edits stay undoable; nothing changed.
            undoHistory.removeLast()
            undoNames.removeLast()
            canUndo = !undoHistory.isEmpty
            undoActionName = undoNames.last
            annotationRetry = nil
            errorTitle = String(localized: "Couldn’t Undo")
            errorMessage = canUndo
                ? String(localized: "This change was edited again after it was made, so it can’t be undone. The current version has been kept. Earlier changes can still be undone.")
                : String(localized: "This change was edited again after it was made, so it can’t be undone. The current version has been kept.")
            // Show the store's current records in place of what this entry expected.
            try? await refreshAnnotations()
            return
        } catch {
            if fromSystem { registerSystemUndo(undoNames.last ?? "") }
            annotationRetry = .undo
            errorTitle = String(localized: "Couldn’t Undo")
            errorMessage = String(localized: "Undo could not complete. Later changes and saved data have been kept.")
            return
        }
        do {
            if case .legacy = lastChange { try await refreshAnnotations() }
            else { savedRevision += 1 }
            annotationRetry = nil
        } catch {
            annotationRetry = .refresh
            errorTitle = String(localized: "Couldn’t Refresh Annotations")
            errorMessage = String(localized: "Undo was saved, but the display could not refresh. Please try again.")
        }
    }

    private func refreshHighlightedChapters() {
        guard let store else { return }
        Task {
            guard let ids = try? await store.highlightedExactChapterIDs(), ids != highlightedExactChapters else { return }
            highlightedExactChapters = ids
            annotationsRevision += 1
        }
    }

    private func refreshAnnotations() async throws {
        guard let store else { return }
        let loaded = Set(exactByChapter.keys).union(chapterID.map { [$0] } ?? [])
        let annotations = try await store.readerAnnotations(chapterIDs: loaded.sorted())
        let snapshot = annotations.legacy
        exactByChapter = annotations.exact
        highlightedExactChapters = annotations.highlightedChapterIDs
        flattenedExact = nil
        annotationsRevision += 1
        legacyHighlights = snapshot.highlights
        highlights = Dictionary(uniqueKeysWithValues: snapshot.highlights.map { ($0.verseID,$0.color) })
        bookmarkRanges = snapshot.bookmarks
        savedChapterIDs = try await store.savedChapterIDs()
        updateBookmarkIndicators()
        savedRevision += 1
    }

    func loadSavedItems(force: Bool = false) async {
        if force { savedLoadedRevision = -1 }
        guard let store, savedLoadedRevision != savedRevision else { return }
        let revision = savedRevision
        let request = UUID()
        savedRequest = request
        isLoadingSaved = true
        savedError = nil
        defer { if request == savedRequest { isLoadingSaved = false } }
        do {
            let items = try await store.savedItems()
            try Task.checkCancellation()
            guard revision == savedRevision, request == savedRequest else { return }
            savedItems = items
            savedLoadedRevision = revision
        } catch is CancellationError { } catch {
            savedError = String(localized: "Saved passages could not load. Your annotations have been kept. Try again.")
        }
    }

    private func updateBookmarkIndicators() {
        bookmarks = document.map { bookmarkIndicators(in: $0) } ?? []
    }

    private func schedulePositionSave() {
        positionTask?.cancel()
        guard !holdUnresolvedPosition, pendingNarrationFollow == nil, let store, let chapterID else { return }
        let anchor = anchor
        positionTask = Task {
            do {
                try await Task.sleep(for: .milliseconds(400))
                try Task.checkCancellation()
                try await store.savePosition(chapterID: chapterID, anchor: anchor)
            } catch is CancellationError { } catch {
                if await retryPositionAfterUnlock() { return }
                errorTitle = String(localized: "Couldn’t Save Reading Position")
                errorMessage = String(localized: "Your reading position could not be saved. Your annotations have been kept.")
            }
        }
    }

    /// A write refused because the device is locked (Complete protection) is retried, not
    /// reported: once protected data returns, the current position is saved. Returns false for
    /// any other failure, which the caller reports.
    private func retryPositionAfterUnlock() async -> Bool {
        guard await Self.waitForProtectedData(center: .default,
                                              isAvailable: { UIApplication.shared.isProtectedDataAvailable }) else { return false }
        // A newer save replaced this one while waiting; it owns the write now.
        guard !Task.isCancelled else { return true }
        flushPosition()
        return true
    }

    /// Waits for protected data. Observers are installed before the availability check, so an
    /// unlock between the check and the subscription is not missed. Becoming active is also a
    /// signal, since an unlock notification can arrive while the app is not running code.
    /// Returns false at once when data is already available (the failure had another cause),
    /// and true after protected data returns or when the waiting task is cancelled.
    static func waitForProtectedData(center: NotificationCenter, isAvailable: () -> Bool) async -> Bool {
        let (signals, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let observers = [UIApplication.protectedDataDidBecomeAvailableNotification, UIApplication.didBecomeActiveNotification].map { name in
            center.addObserver(forName: name, object: nil, queue: nil) { _ in continuation.yield() }
        }
        defer {
            for observer in observers { center.removeObserver(observer) }
            continuation.finish()
        }
        guard !isAvailable() else { return false }
        for await _ in signals where isAvailable() { break }
        return true
    }

    #if DEBUG
    /// Lock probe step: one user-store read, one position write, and an integrity check.
    /// Outcomes only; error descriptions come from SQLite codes, not stored content.
    func lockProbeCheck() async -> String {
        guard let store, let chapterID else { return "store not open" }
        var parts: [String] = []
        do { _ = try await store.position(); parts.append("read ok") } catch { parts.append("read failed \(Self.probeCode(error))") }
        do { try await store.savePosition(chapterID: chapterID, anchor: anchor); parts.append("write ok") } catch { parts.append("write failed \(Self.probeCode(error))") }
        parts.append("integrity \((try? await store.quickCheck()) ?? "check failed")")
        return parts.joined(separator: ", ")
    }

    private static func probeCode(_ error: Error) -> String {
        let text = String(describing: error)
        return text.firstMatch(of: #/SQLite error \d+/#).map { String($0.output) } ?? String(describing: type(of: error))
    }
    #endif

    func flushPosition(protectInBackground: Bool = false) {
        positionTask?.cancel()
        // Narration owns the position while the reader hasn't caught up to its chapter.
        guard !holdUnresolvedPosition, pendingNarrationFollow == nil, let store, let chapterID else { return }
        let anchor = anchor
        let lease = protectInBackground ? BackgroundWriteLease() : nil
        positionTask = Task {
            defer { lease?.end() }
            do { try await store.savePosition(chapterID: chapterID, anchor: anchor) }
            catch is CancellationError { }
            catch {
                lease?.end()
                if await retryPositionAfterUnlock() { return }
                errorTitle = String(localized: "Couldn’t Save Reading Position"); errorMessage = String(localized: "Your reading position could not be saved. Please try again.")
            }
        }
    }
}

enum HighlightColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case yellow, sage, blue, rose
    var id: Self { self }
    var title: String {
        switch self {
        case .yellow: String(localized: "Yellow")
        case .sage: String(localized: "Sage")
        case .blue: String(localized: "Blue")
        case .rose: String(localized: "Rose")
        }
    }
    var verseActionTitle: String {
        switch self {
        case .yellow: String(localized: "Highlight verse yellow")
        case .sage: String(localized: "Highlight verse sage")
        case .blue: String(localized: "Highlight verse blue")
        case .rose: String(localized: "Highlight verse rose")
        }
    }
    var accessibilityDescription: String {
        switch self {
        case .yellow: String(localized: "yellow highlight")
        case .sage: String(localized: "sage highlight")
        case .blue: String(localized: "blue highlight")
        case .rose: String(localized: "rose highlight")
        }
    }
    var assetName: String { "Highlight" + rawValue.capitalized }
}

/// Specific, actionable guidance when local reading data cannot open. Every case keeps the
/// user's data unchanged and never suggests deleting or reinstalling.
struct ReaderOpenFailure: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// Complete protection keeps the store unreadable until the device is unlocked.
        case locked
        /// Too little free space to back up and migrate safely, or a write ran out of space.
        case insufficientSpace
        /// The store was written by a newer version of the app (a downgrade).
        case newerUserStore
        /// A pending migration failed and was rolled back.
        case migrationFailed
        /// The bundled Bible text is missing or incompatible with this build.
        case corpusUnavailable
        case other
    }

    let kind: Kind

    init(kind: Kind) { self.kind = kind }

    init(_ error: any Error, protectedDataAvailable: Bool) {
        if BibleStore.isOutOfSpace(error) { kind = .insufficientSpace }
        else if case StorageIssue.incompatibleUserStore? = error as? StorageIssue { kind = .newerUserStore }
        else if case StorageIssue.incompatibleCorpus? = error as? StorageIssue { kind = .corpusUnavailable }
        else if !protectedDataAvailable { kind = .locked }
        else if error is BibleStore.MigrationFailure { kind = .migrationFailed }
        else { kind = .other }
    }

    /// False when retrying cannot help until the app is updated.
    var isRetryable: Bool { kind != .newerUserStore && kind != .corpusUnavailable }

    var title: String {
        switch kind {
        case .locked: String(localized: "Unlock to Continue Reading")
        case .insufficientSpace: String(localized: "Not Enough Storage")
        case .newerUserStore: String(localized: "Update Required")
        case .migrationFailed: String(localized: "Couldn’t Update Reading Data")
        case .corpusUnavailable: String(localized: "Bible Text Unavailable")
        case .other: String(localized: "Couldn’t Open Reading Data")
        }
    }

    var message: String {
        switch kind {
        case .locked:
            String(localized: "Your reading data is protected while this device is locked. Unlock the device, then try again. Your saved data has been kept.")
        case .insufficientSpace:
            String(localized: "There isn’t enough free storage to open your reading data safely. Free up some storage on this device, then try again. Your saved data has been kept unchanged.")
        case .newerUserStore:
            String(localized: "Your saved data was created by a newer version of this app. It has been kept unchanged. Update the app to open it.")
        case .migrationFailed:
            String(localized: "Your saved data couldn’t be updated for this version of the app. It has been kept unchanged. Try again. If this continues, check for an app update.")
        case .corpusUnavailable:
            String(localized: "The Bible text included with this app couldn’t be opened. Your saved data has not been changed. Check for an app update.")
        case .other:
            String(localized: "Local reading data couldn’t open. Your saved data has been kept. Try again.")
        }
    }
}
