import SwiftUI

struct AppearanceView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Bindable var preferences: ReaderPreferences
    /// Two Pages needs a window that can fit facing pages; see `offersPageLayout`.
    var showsPageLayout = false
    /// Facing pages in a book pose apply only to devices with a hinge.
    var showsFoldOptions = false
    /// Read Aloud settings live on their own screen so Appearance stays about how text looks.
    var narration: NarrationController?
    /// The opening verses of John 1, read from the bundled corpus; the card is omitted until they load.
    @State private var excerpt: PassageExcerpt?
    @ScaledMetric(relativeTo: .body) private var smallA: CGFloat = 15
    @ScaledMetric(relativeTo: .body) private var largeA: CGFloat = 23

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if let excerpt {
                        AppearancePreviewCard(excerpt: excerpt, typography: preferences.typography)
                    }
                    themeSection
                    readingSection
                    if showsPageLayout { layoutSection }
                    extrasSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 32)
            }
            .background(Color(.readingCanvas))
            .navigationTitle("Appearance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .close) { dismiss() }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("appearanceDoneButton")
                }
            }
            .task {
                guard excerpt == nil else { return }
                excerpt = await PassageExcerptLoader.load(bookID: "JHN", chapterLabel: "1", verseLabels: ["1", "2"])
            }
        }
        .tint(Color(.accent))
    }

    // MARK: Sections

    private var themeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Theme")
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
            layout {
                ForEach(AppAppearance.allCases) { option in
                    ThemeOptionButton(option: option, isSelected: preferences.theme == option,
                                      isRow: dynamicTypeSize.isAccessibilitySize) {
                        preferences.theme = option
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 18)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity)
            .card()
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Theme")
            .accessibilityIdentifier("themePicker")
        }
    }

    private var readingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Reading")
            VStack(spacing: 0) {
                menuRow("Reading Font", value: preferences.typography.face.title, valueFont: faceFont, id: "readingFacePicker") {
                    Picker("Reading Font", selection: $preferences.typography.face) {
                        ForEach(ReadingFace.allCases) { Text($0.title).tag($0) }
                    }
                }
                RowSeparator()
                sizeRow
                RowSeparator()
                menuRow("Line Spacing", value: preferences.typography.spacing.title, valueFont: .body, id: "readingSpacingPicker") {
                    Picker("Line Spacing", selection: $preferences.typography.spacing) {
                        ForEach(ReadingSpacing.allCases) { Text($0.title).tag($0) }
                    }
                }
            }
            .card()
            footer("Starts from your device’s Text Size, then applies these adjustments. Saved on this device.")
        }
    }

    private var layoutSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Layout")
            VStack(spacing: 0) {
                menuRow("Landscape Pages", value: preferences.pageLayout.title, valueFont: .body, id: "pageLayoutPicker") {
                    Picker("Landscape Pages", selection: $preferences.pageLayout) {
                        ForEach(ReadingPageLayout.allCases) { Text($0.title).tag($0) }
                    }
                }
            }
            .card()
            footer("Facing pages turn like a book when there’s room, and always when your device is folded like a book. Narrow windows and accessibility text sizes scroll instead.")
        }
    }

    private var extrasSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 0) {
                Toggle("Show Source Notes", isOn: $preferences.typography.showsNotes)
                    .frame(minHeight: 52)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .accessibilityIdentifier("sourceNotesToggle")
                RowSeparator()
                Button { preferences.resetReadingStyle() } label: {
                    Text("Reset Reading Style")
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("resetReadingStyle")
                if let narration {
                    RowSeparator()
                    NavigationLink { NarrationSettingsView(narration: narration) } label: {
                        HStack {
                            Text("Read Aloud")
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.forward")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color(.readingSecondary))
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("readAloudSettings")
                }
            }
            .card()
            footer("Marks verses that have marginal notes from the source edition. Tap a marked verse number to read them.")
        }
    }

    // MARK: Rows

    private var faceFont: Font {
        .system(.title3, design: preferences.typography.face == .serif ? .serif : .default)
    }

    private func menuRow<Options: View>(_ title: LocalizedStringKey, value: String, valueFont: Font, id: String,
                                         @ViewBuilder options: () -> Options) -> some View {
        Menu {
            options()
        } label: {
            // Accessibility sizes stack the title above its value so neither wraps mid-word.
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                Text(title).foregroundStyle(Color(.readingPrimary))
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 8) }
                HStack(spacing: 7) {
                    Text(value).font(valueFont).foregroundStyle(Color(.accent))
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color(.accent))
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(id)
    }

    private var sizeRow: some View {
        let range = Double(ReadingTypography.sizeRange.lowerBound)...Double(ReadingTypography.sizeRange.upperBound)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Text Size").foregroundStyle(Color(.readingPrimary))
                Spacer(minLength: 8)
                Text(sizeLabel).foregroundStyle(Color(.readingSecondary))
            }
            .accessibilityHidden(true)
            HStack(spacing: 10) {
                Text("A").font(.system(size: smallA, design: .serif)).foregroundStyle(Color(.readingPrimary)).accessibilityHidden(true)
                // Stepped sliders draw their own tick marks.
                // Whole steps only: each one is a 2-point change on top of Dynamic Type.
                Slider(value: sizeStep, in: range, step: 1) { Text("Text Size") }
                    .accessibilityValue(sizeLabel)
                    .accessibilityIdentifier("readingSizeSlider")
                Text("A").font(.system(size: largeA, design: .serif)).foregroundStyle(Color(.readingPrimary)).accessibilityHidden(true)
            }
            .padding(.bottom, 4)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private func sectionTitle(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(Color(.readingSecondary))
            .padding(.horizontal, 16)
            .accessibilityAddTraits(.isHeader)
    }

    private func footer(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Color(.readingSecondary))
            .padding(.horizontal, 16)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Whether to offer the page layout, from live traits rather than the device idiom. Regular
    /// width is the reader's own precondition for facing pages, and a hinge keeps the choice
    /// available on a closed foldable. Two Pages is the default, so compact windows, which
    /// always scroll, need no control.
    static func offersPageLayout(horizontalSizeClass: UserInterfaceSizeClass?, hasHinge: Bool) -> Bool {
        horizontalSizeClass == .regular || hasHinge
    }

    private var sizeStep: Binding<Double> {
        Binding(get: { Double(preferences.typography.sizeAdjustment) },
                set: { preferences.typography.sizeAdjustment = Int($0.rounded()) })
    }

    private var sizeLabel: String {
        let value = preferences.typography.sizeAdjustment
        return value == 0 ? String(localized: "Default") : (value > 0 ? "+\(value)" : "\(value)")
    }
}

private extension View {
    /// A rounded surface slightly apart from the reading canvas.
    func card() -> some View {
        background(AppearancePalette.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

// MARK: - Preview card

/// Real Scripture in the reader's current face, size, and spacing, so changes show as they are made.
private struct AppearancePreviewCard: View {
    let excerpt: PassageExcerpt
    let typography: ReadingTypography
    @ScaledMetric(relativeTo: .caption) private var eyebrowScale: CGFloat = 1
    @ScaledMetric(relativeTo: .caption) private var numberSize: CGFloat = 11

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(excerpt.reference.uppercased())
                .font(.system(size: 12 * eyebrowScale, weight: .semibold))
                .tracking(0.96)
                .foregroundStyle(Color(.readingSecondary))
            Text(passage)
                .readerTypography(.verse)
                .lineSpacing(6 + typography.spacing.extraPoints)
                .foregroundStyle(Color(.readingPrimary))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 20)
        .padding(.horizontal, 22)
        .padding(.bottom, 22)
        .background(AppearancePalette.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color(.readingPrimary).opacity(0.08), lineWidth: 0.5))
        .environment(\.readingTypography, typography)
        .accessibilityElement(children: .combine)
    }

    private var passage: AttributedString {
        var result = AttributedString()
        for (index, verse) in excerpt.verses.enumerated() {
            if index > 0 { result += AttributedString(" ") }
            var number = AttributedString(verse.label)
            number.font = .system(size: numberSize, weight: .semibold)
            number.baselineOffset = 8
            number.foregroundColor = Color(.accent)
            result += number
            result += AttributedString("\u{2009}")
            for run in verse.runs {
                var piece = AttributedString(run.text)
                if run.italic { piece.inlinePresentationIntent = .emphasized }
                result += piece
            }
        }
        return result
    }
}

// MARK: - Theme options

private struct ThemeOptionButton: View {
    let option: AppAppearance
    let isSelected: Bool
    let isRow: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if isRow {
                HStack(spacing: 14) {
                    ThemeThumbnail(option: option).frame(width: 76, height: 100)
                    Text(option.title).font(.body).foregroundStyle(Color(.readingPrimary))
                    Spacer(minLength: 8)
                    RadioIndicator(isSelected: isSelected)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(spacing: 10) {
                    ThemeThumbnail(option: option).frame(width: 76, height: 100)
                    Text(option.title).font(.subheadline).foregroundStyle(Color(.readingPrimary))
                    RadioIndicator(isSelected: isSelected)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(option.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("theme-\(option.rawValue)")
    }
}

private struct RadioIndicator: View {
    let isSelected: Bool

    var body: some View {
        ZStack {
            if isSelected {
                Circle().fill(Color(.accent))
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(Color(.readingCanvas))
            } else {
                Circle().stroke(Color(.readingSecondary).opacity(0.5), lineWidth: 1.5)
            }
        }
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
    }
}

/// A miniature page. These depict the themes explicitly, so they use fixed light and dark palettes
/// rather than the current appearance.
private struct ThemeThumbnail: View {
    let option: AppAppearance

    private static let lightPage = Color(red: 0xFB / 255, green: 0xF8 / 255, blue: 0xF1 / 255)
    private static let lightInk = Color(red: 0x1C / 255, green: 0x1B / 255, blue: 0x18 / 255)
    private static let darkPage = Color(red: 0x1E / 255, green: 0x1D / 255, blue: 0x1A / 255)
    private static let darkInk = Color(red: 0xEC / 255, green: 0xE6 / 255, blue: 0xD9 / 255)

    var body: some View {
        ZStack {
            switch option {
            case .light:
                page(background: Self.lightPage, ink: Self.lightInk, barOpacity: 0.22)
            case .dark:
                page(background: Self.darkPage, ink: Self.darkInk, barOpacity: 0.30)
            case .system:
                page(background: Self.lightPage, ink: Self.lightInk, barOpacity: 0.22)
                page(background: Self.darkPage, ink: Self.darkInk, barOpacity: 0.30)
                    .mask(HStack(spacing: 0) { Color.clear; Color.black })
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(.readingPrimary).opacity(0.18), lineWidth: 0.5))
        .accessibilityHidden(true)
    }

    private func page(background: Color, ink: Color, barOpacity: Double) -> some View {
        ZStack {
            background
            VStack(alignment: .leading, spacing: 6) {
                Text("Aa")
                    .font(.system(size: 17, weight: .semibold, design: .serif))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                ForEach([1.0, 0.88, 1.0, 0.64], id: \.self) { fraction in
                    Capsule().fill(ink.opacity(barOpacity)).frame(width: 56 * fraction, height: 3)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

enum AppearancePalette {
    /// Raised surface over the reading canvas, shared with About, Saved, and Search.
    static let card = Color(.cardSurface)
}

private struct RowSeparator: View {
    var body: some View {
        Rectangle().fill(Color(.cardHairline)).frame(height: 0.5).padding(.leading, 16)
            .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Appearance") {
    AppearanceView(preferences: ReaderPreferences(defaults: UserDefaults(suiteName: "AppearancePreview")), showsPageLayout: true)
}

#Preview("Dark, large text") {
    AppearanceView(preferences: ReaderPreferences(defaults: UserDefaults(suiteName: "AppearancePreview")), showsPageLayout: true)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
}
#endif
