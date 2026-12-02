import SwiftUI

struct SearchView: View {
    @Bindable var state: SearchState
    var active = true
    let open: (ResolvedPassage) -> Void
    @FocusState private var focused: Bool
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                results
            }
            .scrollTargetLayout()
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollPosition(id: Binding(get: { state.scrollID }, set: { if let id = $0 { state.scrollID = id } }), anchor: .top)
        .accessibilityIdentifier("searchResults")
        .foregroundStyle(Color(.readingPrimary))
        .background(Color(.readingCanvas))
        .navigationTitle("Search")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $state.query,
                    placement: horizontalSizeClass == .regular ? .automatic : .navigationBarDrawer(displayMode: .always),
                    prompt: Text("Word, phrase, or reference"))
        .searchFocused($focused)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .onSubmit(of: .search) { focused = false }
        .task(id: "\(state.query)|\(state.retryToken)|\(active)") { if active { await state.run() } }
        // Opening the tab must not summon the keyboard: its first presentation after launch
        // stalls the main thread on device. Tapping the field, ⌘F, or More → Search focuses it.
        .onChange(of: active) { _, active in if !active { focused = false } }
        .onChange(of: state.focusRequest) { _,_ in focused = active }
    }

    @ViewBuilder private var results: some View {
        switch state.status {
        case .idle:
            SearchIntro { state.query = $0 }
                .padding(.top, 40)
                .accessibilityIdentifier("searchGuidance")
        case .loading:
            ProgressView("Searching…").frame(maxWidth: .infinity).padding(.top,30)
        case .failed:
            ContentUnavailableView {
                Label("Search Couldn’t Complete", systemImage: "exclamationmark.magnifyingglass")
            } description: {
                Text("Your query has been kept.")
            } actions: {
                Button("Try Again") { state.retry() }
                    .accessibilityIdentifier("searchRetry")
            }
            .padding(.top, 40)
        case .loaded(let response):
            switch response {
            case .empty: guidance("Enter a word, a quoted phrase, or a reference such as John 3:16.")
            case .invalid(let message): guidance(message)
            case .reference(let passage):
                ReferenceResult(passage: passage, suggestion: false) { focused = false; open(passage) }
            case .suggestion(let passage):
                guidance("No reference found for “\(state.query)”. Did you mean:")
                ReferenceResult(passage: passage, suggestion: true) { focused = false; open(passage) }
            case .results(let page):
                if let book = page.book {
                    BookShortcutRow(book: book) { focused = false; open(book.passage) }
                        .padding(.horizontal, 16)
                        .background(Color(.cardSurface), in: .rect(cornerRadius: 22))
                        .padding(.bottom, 8)
                }
                if page.total == 0 {
                    ContentUnavailableView {
                        Label("No Results for “\(state.query)”", systemImage: "magnifyingglass")
                    } description: {
                        Text("Try another word or phrase from the King James Version.")
                    }
                    .padding(.top, 40)
                    .accessibilityIdentifier("searchNoResults")
                } else {
                    Text("^[\(page.total) verse](inflect: true) · King James Version")
                        .font(.caption).foregroundStyle(Color(.readingSecondary)).padding(.vertical,12)
                        .accessibilityIdentifier("searchCount")
                    LazyVStack(spacing: 0) {
                    ForEach(page.hits) { hit in
                        Button {
                            state.selectedID = hit.id
                            focused = false
                            open(ResolvedPassage(chapterID: hit.chapterID,verseIDs: [hit.id],reference: hit.reference,preview: hit.plainExcerpt))
                        } label: { SearchResultRow(hit: hit) }
                        .buttonStyle(.plain)
                        .background(state.selectedID == hit.id ? Color(.accent).opacity(0.08) : Color(.cardSurface))
                        .accessibilityIdentifier("search-hit-\(hit.id)")
                        .accessibilityAddTraits(state.selectedID == hit.id ? .isSelected : [])
                        .id(hit.id)
                        .onAppear {
                            // Load the next page as the last rows arrive; a failed page waits for Retry.
                            if hit.id == page.hits.last?.id, page.hasMore, !state.pageError {
                                Task { await state.loadMore() }
                            }
                        }
                        if hit.id != page.hits.last?.id {
                            Rectangle().fill(Color(.cardHairline)).frame(height: 0.5).padding(.leading, 16)
                        }
                    }
                    }
                    .clipShape(.rect(cornerRadius: 22))
                    if page.hasMore {
                        if state.pageError {
                            Button("Retry Loading Results") { Task { await state.loadMore() } }
                                .frame(maxWidth: .infinity,minHeight: 44)
                                .disabled(state.isLoadingMore)
                                .accessibilityIdentifier("searchLoadMore")
                        } else {
                            ProgressView("Loading more…").frame(maxWidth: .infinity).padding(.vertical, 12)
                                .accessibilityIdentifier("searchLoadingMore")
                        }
                    }
                }
            }
        }
    }

    private func guidance(_ message: String) -> some View {
        Text(message).font(.subheadline).foregroundStyle(Color(.readingSecondary)).padding(.vertical,20)
            .accessibilityIdentifier("searchGuidance")
    }
}

private struct SearchResultRow: View {
    let hit: SearchHit
    @ScaledMetric(relativeTo: .body) private var excerptSize = 18.0
    private var excerpt: AttributedString {
        var result = AttributedString()
        for part in hit.excerpt {
            var run = AttributedString(part.text)
            if part.isMatch {
                run.font = .system(size: excerptSize,weight: .semibold,design: .serif)
                run.backgroundColor = Color(.accent).opacity(0.18)
            }
            result.append(run)
        }
        return result
    }
    var body: some View {
        VStack(alignment: .leading,spacing: 4) {
            Text(hit.reference).font(.subheadline.weight(.semibold)).foregroundStyle(Color(.accent))
            Text(excerpt).font(.system(size: excerptSize,design: .serif)).lineSpacing(4)
                .foregroundStyle(Color(.readingPrimary))
        }
        .frame(maxWidth: .infinity,alignment: .leading)
        .padding(.horizontal,16)
        .padding(.vertical,14)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// The explicit book offer above word results for a bare book-name query such as `Mark`.
private struct BookShortcutRow: View {
    let book: BookShortcut
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            Label(String(localized: "Open \(book.name)"), systemImage: "book")
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
        }
        .padding(.vertical, 8)
        .accessibilityLabel(String(localized: "Open \(book.name)"))
        .accessibilityHint(String(localized: "Opens \(book.passage.reference) in the reader."))
        .accessibilityIdentifier("openBook")
    }
}

struct ReferenceResult: View {
    let passage: ResolvedPassage
    let suggestion: Bool
    var active = true
    let open: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button("Open \(passage.reference)", systemImage: "arrow.right") { open() }
                .font(.body.weight(.semibold)).frame(minHeight: 44)
                .accessibilityIdentifier(suggestion ? "openReferenceSuggestion" : "openReference")
            if !suggestion {
                Text(passage.preview).font(.system(.body,design: .serif)).lineLimit(4)
                    .foregroundStyle(Color(.readingSecondary))
            }
        }
        .padding(.vertical,12)
    }
}

/// The idle state: guidance plus tappable example queries. The examples are search inputs, not Scripture.
private struct SearchIntro: View {
    let choose: (String) -> Void
    private let examples = ["John 3:16", "Psalm 23", "grace", "“let there be light”"]
    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "text.magnifyingglass")
                .font(.system(size: 32, weight: .regular)).imageScale(.large)
                .foregroundStyle(Color(.accent))
                .frame(width: 72, height: 72)
                .background(Color(.accent).opacity(0.10), in: .circle)
                .accessibilityHidden(true)
            Text("Search the Bible")
                .font(.system(.title2, design: .serif, weight: .semibold))
                .padding(.top, 18)
                .accessibilityAddTraits(.isHeader)
            Text("Find a passage by reference, or any word or phrase in the King James Version.")
                .font(.subheadline).foregroundStyle(Color(.readingSecondary))
                .multilineTextAlignment(.center).padding(.top, 8)
            FlowLayout(spacing: 8) {
                ForEach(examples, id: \.self) { example in
                    Button(example) { choose(example) }
                        .font(.subheadline).foregroundStyle(Color(.readingPrimary))
                        .padding(.horizontal, 16).frame(minHeight: 44)
                        .background(Color(.cardSurface), in: .capsule)
                        .overlay { Capsule().strokeBorder(Color(.cardHairline), lineWidth: 0.5) }
                        .contentShape(.capsule)
                }
            }
            .padding(.top, 22)
            Text("Use quotation marks to match an exact phrase.")
                .font(.footnote).foregroundStyle(Color(.readingSecondary)).padding(.top, 14)
        }
        .frame(maxWidth: 340)
        .frame(maxWidth: .infinity)
    }
}

/// Wraps centered chips onto as many rows as the width and type size require.
private struct FlowLayout: Layout {
    var spacing: CGFloat
    private func rows(_ subviews: Subviews, width: CGFloat) -> [[Int]] {
        var rows: [[Int]] = [[]], x: CGFloat = 0
        for index in subviews.indices {
            let w = subviews[index].sizeThatFits(.unspecified).width
            if x > 0, x + w > width { rows.append([]); x = 0 }
            rows[rows.count - 1].append(index); x += w + spacing
        }
        return rows
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        let grouped = rows(subviews, width: width)
        let height = grouped.reduce(CGFloat(0)) { total, row in
            total + (row.map { subviews[$0].sizeThatFits(.unspecified).height }.max() ?? 0)
        } + spacing * CGFloat(max(grouped.count - 1, 0))
        return CGSize(width: width, height: height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            let sizes = row.map { subviews[$0].sizeThatFits(.unspecified) }
            let total = sizes.reduce(0) { $0 + $1.width } + spacing * CGFloat(max(row.count - 1, 0))
            var x = bounds.midX - min(total, bounds.width) / 2
            for (offset, index) in row.enumerated() {
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sizes[offset]))
                x += sizes[offset].width + spacing
            }
            y += (sizes.map(\.height).max() ?? 0) + spacing
        }
    }
}
