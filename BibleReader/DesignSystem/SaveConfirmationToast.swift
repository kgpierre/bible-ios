import SwiftUI

/// Feedback that a save committed. Published by `ReaderState` after the store write succeeds.
struct SaveConfirmation: Equatable, Identifiable {
    enum Kind: Equatable {
        case chapterSaved, chapterRemoved, highlighted, highlightRemoved, bookmarkAdded, bookmarkRemoved
    }
    let id = UUID()
    let kind: Kind
    /// Whether the change was recorded in session Undo, so the toast may offer it.
    let canUndo: Bool

    var message: String {
        switch kind {
        case .chapterSaved: String(localized: "Chapter Saved")
        case .chapterRemoved: String(localized: "Removed from Saved")
        case .highlighted: String(localized: "Highlight Saved")
        case .highlightRemoved: String(localized: "Highlight Removed")
        case .bookmarkAdded: String(localized: "Bookmark Added")
        case .bookmarkRemoved: String(localized: "Bookmark Removed")
        }
    }

    var symbol: String {
        switch kind {
        case .chapterSaved: "text.badge.checkmark"
        case .highlighted: "highlighter"
        case .bookmarkAdded: "bookmark.fill"
        case .chapterRemoved, .highlightRemoved, .bookmarkRemoved: "minus.circle"
        }
    }

    var isRemoval: Bool {
        switch kind {
        case .chapterRemoved, .highlightRemoved, .bookmarkRemoved: true
        default: false
        }
    }
}

/// A brief glass capsule near the top of the reader: icon, message, and Undo. It dismisses itself.
private struct SaveConfirmationToast: ViewModifier {
    let reader: ReaderState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let confirmation = reader.saveConfirmation {
                    ToastCapsule(confirmation: confirmation) {
                        Task { await reader.undo() }
                    }
                    .id(confirmation.id)
                    .padding(.top, 56)
                    .padding(.horizontal, 16)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    .task(id: confirmation.id) {
                        try? await Task.sleep(for: .seconds(voiceOver ? 5 : 2.2))
                        guard !Task.isCancelled, reader.saveConfirmation?.id == confirmation.id else { return }
                        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .smooth) { reader.saveConfirmation = nil }
                    }
                }
            }
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.4, bounce: 0.25),
                       value: reader.saveConfirmation?.id)
            .sensoryFeedback(.success, trigger: reader.saveConfirmation?.id) { _, new in
                new != nil && reader.saveConfirmation?.isRemoval == false
            }
    }
}

private struct ToastCapsule: View {
    let confirmation: SaveConfirmation
    let undo: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: confirmation.symbol)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Color(.accent))
                .symbolEffect(.bounce, options: .nonRepeating, isActive: !reduceMotion && !confirmation.isRemoval)
                .accessibilityHidden(true)
            Text(confirmation.message)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color(.readingPrimary))
                .accessibilityHidden(true) // Announced to VoiceOver when it appears.
            if confirmation.canUndo {
                Button("Undo", action: undo)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(.accent))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier("saveConfirmationUndo")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, confirmation.canUndo ? 16 : 16)
        .frame(minHeight: 44)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("saveConfirmationToast")
    }
}

extension View {
    /// Shows `reader.saveConfirmation` as a self-dismissing glass toast.
    func saveConfirmationToast(_ reader: ReaderState) -> some View {
        modifier(SaveConfirmationToast(reader: reader))
    }
}
