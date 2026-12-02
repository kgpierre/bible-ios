import SwiftUI
import UIKit

/// Owner-supplied identity. Keep links user-initiated; the app never fetches them itself.
enum AppInfo {
    static let name = "Bible"
    static let author = "Kyle Pierre"
    static let authorURL = URL(string: "https://kpierre.dev")!
    static let scriptureSourceURL = URL(string: "https://ebible.org/find/show.php?id=eng-kjv")!
    static let grdbURL = URL(string: "https://github.com/groue/GRDB.swift")!
    static let privacyPolicyURL = URL(string: "https://kpierre.dev/bible/privacy-policy/")!

    /// "Version 1.0" in release builds; development builds add the build number, "Version 1.0 (10)".
    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        #if DEBUG
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return String(localized: "Version \(short) (\(build))")
        #else
        return String(localized: "Version \(short)")
        #endif
    }
}

struct AboutView: View {
    let editionNotice: String
    let close: () -> Void
    @Environment(TipStore.self) private var tips

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    AboutHero()
                    PrivacyPromisesCard()
                    developerSection
                    supportSection
                    scriptureSection
                    softwareSection
                    privacySection
                    AboutVerseFooter()
                }
                .frame(maxWidth: 640, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.readingCanvas))
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .tint(Color(.accent))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .close, action: close)
                        .labelStyle(.iconOnly)
                        // Toolbar items don't inherit the content's tint; match the app's accent.
                        .tint(Color(.accent))
                        .accessibilityIdentifier("aboutCloseButton")
                }
            }
        }
    }

    private var developerSection: some View {
        AboutCard {
            Link(destination: AppInfo.authorURL) {
                HStack(spacing: 12) {
                    MonogramAvatar(initials: "KP")
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: AppInfo.author)
                            .font(.body)
                            .foregroundStyle(Color(.readingPrimary))
                        Text("Developer")
                            .font(.footnote)
                            .foregroundStyle(Color(.readingSecondary))
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "arrow.up.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color(.readingSecondary).opacity(0.7))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(minHeight: 64)
                .contentShape(Rectangle())
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Made by \(AppInfo.author)"))
            .accessibilityValue(Text("Developer"))
            .accessibilityHint("Opens the author’s website")
            .accessibilityAddTraits(.isLink)
        }
    }

    private var supportSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            AboutCard {
                NavigationLink {
                    TipJarView(store: tips, close: close)
                } label: {
                    HStack(spacing: 14) {
                        IconTile(systemImage: "heart.fill")
                        Text("Support Development")
                            .font(.body)
                            .foregroundStyle(Color(.readingPrimary))
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color(.readingSecondary))
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("supportDevelopmentButton")
            }
            Text("Bible is free. Optional tips support its development and unlock nothing.")
                .font(.footnote)
                .foregroundStyle(Color(.readingSecondary))
                .padding(.horizontal, 16)
        }
    }

    private var scriptureSection: some View {
        AboutSection("Scripture") {
            AboutCard {
                VStack(alignment: .leading, spacing: 0) {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            Text("Translation")
                            Spacer(minLength: 12)
                            Text("King James Version").foregroundStyle(Color(.readingSecondary))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Translation")
                            Text("King James Version").foregroundStyle(Color(.readingSecondary))
                        }
                    }
                    .font(.body)
                    .foregroundStyle(Color(.readingPrimary))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .frame(minHeight: 52)
                    .accessibilityElement(children: .combine)
                    AboutDivider()
                    Text("Standardized 1769 text, 66 books. Provided by CrossWire Bible Society and eBible.org. Source files dated 17 September 2026, retrieved 21 September 2026.")
                        .font(.footnote).foregroundStyle(Color(.readingSecondary))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    AboutDivider()
                    ExternalLinkRow(title: "eBible.org Source", systemImage: "globe", destination: AppInfo.scriptureSourceURL)
                    AboutDivider()
                    NavigationLink {
                        NoticePage(title: "Edition Notice", text: editionNotice)
                    } label: {
                        ChevronRowLabel(title: "Edition Notice", systemImage: "doc.text")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var softwareSection: some View {
        AboutSection("Software") {
            VStack(alignment: .leading, spacing: 10) {
                AboutCard {
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("GRDB.swift").font(.body)
                                .foregroundStyle(Color(.readingPrimary))
                            Text("SQLite toolkit by Gwendal Roué. MIT License.")
                                .font(.subheadline).foregroundStyle(Color(.readingSecondary))
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        AboutDivider()
                        ExternalLinkRow(title: "GRDB.swift on GitHub", systemImage: "globe", destination: AppInfo.grdbURL)
                        AboutDivider()
                        NavigationLink {
                            NoticePage(title: "GRDB License", text: Self.bundledText("GRDB-LICENSE"))
                        } label: {
                            ChevronRowLabel(title: "GRDB License", systemImage: "doc.text")
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("Chapter summaries are generated on this device by Apple Intelligence when available. They are not Scripture and may contain mistakes.")
                    .font(.footnote)
                    .foregroundStyle(Color(.readingSecondary))
                    .padding(.horizontal, 16)
            }
        }
    }

    private var privacySection: some View {
        AboutSection("Privacy") {
            AboutCard {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Highlights, bookmarks, and reading position are saved on this device. No accounts, tracking, or app-operated sync. Device backups may include your saved data.")
                        .font(.subheadline)
                        .foregroundStyle(Color(.readingPrimary))
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    AboutDivider()
                    ExternalLinkRow(title: "Privacy Policy", systemImage: "hand.raised", destination: AppInfo.privacyPolicyURL)
                }
            }
        }
    }

    private static func bundledText(_ name: String) -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return text
    }
}

// MARK: - Building blocks

/// Rounded panel used behind every group on the screen.
private struct AboutCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.cardSurface), in: .rect(cornerRadius: 22, style: .continuous))
    }
}

private struct AboutSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var content: Content
    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color(.readingSecondary))
                .padding(.horizontal, 16)
                .accessibilityAddTraits(.isHeader)
            content
        }
    }
}

private struct AboutDivider: View {
    var body: some View {
        Divider().padding(.leading, 16)
    }
}

private struct IconTile: View {
    let systemImage: String
    @ScaledMetric(relativeTo: .body) private var size = 30.0
    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.55, weight: .regular))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                LinearGradient(colors: [Color(red: 0.871, green: 0.557, blue: 0.243),
                                        Color(red: 0.769, green: 0.408, blue: 0.165)],
                               startPoint: .top, endPoint: .bottom),
                in: .rect(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)
    }
}

private struct MonogramAvatar: View {
    let initials: String
    @ScaledMetric(relativeTo: .body) private var size = 40.0
    var body: some View {
        Text(verbatim: initials)
            .font(.system(.callout, design: .serif, weight: .semibold))
            .tracking(0.3)
            .foregroundStyle(Color(.accent))
            .frame(width: size, height: size)
            .background(Color(.accent).opacity(0.12), in: .circle)
            .accessibilityHidden(true)
    }
}

private struct ChevronRowLabel: View {
    let title: LocalizedStringKey
    let systemImage: String
    var body: some View {
        HStack {
            Label {
                Text(title).foregroundStyle(Color(.readingPrimary))
            } icon: {
                Image(systemName: systemImage).foregroundStyle(Color(.accent))
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color(.readingSecondary))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// Open hero: icon over a warm radial glow, title, version pill, and description. No box.
private struct AboutHero: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            AppIconMark()
                .padding(.leading, 16)
                .padding(.top, 6)
                .background(alignment: .topLeading) {
                    RadialGradient(colors: [Color(red: 0.925, green: 0.643, blue: 0.322).opacity(0.34),
                                            Color(red: 0.925, green: 0.643, blue: 0.322).opacity(0.12),
                                            Color(red: 0.925, green: 0.643, blue: 0.322).opacity(0)],
                                   center: .center, startRadius: 0, endRadius: 160)
                        .frame(width: 320, height: 320)
                        .offset(x: -80, y: -80)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            Text("About Quiet KJV Bible")
                .font(.system(.largeTitle, design: .serif, weight: .semibold))
                .tracking(-0.5)
                .foregroundStyle(Color(.readingPrimary))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 20)
                .padding(.horizontal, 16)
                .accessibilityAddTraits(.isHeader)
            Text(AppInfo.version)
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(Color(.readingSecondary))
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(Color(.readingSecondary).opacity(0.12), in: .capsule)
                .padding(.top, 8)
                .padding(.horizontal, 16)
            Text("A quiet, private King James Bible. Every book is on your device and works offline.")
                .font(.subheadline)
                .foregroundStyle(Color(.readingSecondary))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
                .padding(.horizontal, 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One card, three columns separated by hairlines; stacks with horizontal hairlines at accessibility sizes.
private struct PrivacyPromisesCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        AboutCard {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 0) {
                    PromiseCell(title: "No accounts", systemImage: "person.slash")
                    Divider()
                    PromiseCell(title: "No ads", systemImage: "speaker.slash")
                    Divider()
                    PromiseCell(title: "No tracking", systemImage: "eye.slash")
                }
            } else {
                HStack(spacing: 0) {
                    PromiseCell(title: "No accounts", systemImage: "person.slash")
                    Divider()
                    PromiseCell(title: "No ads", systemImage: "speaker.slash")
                    Divider()
                    PromiseCell(title: "No tracking", systemImage: "eye.slash")
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct PromiseCell: View {
    let title: LocalizedStringKey
    let systemImage: String
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(spacing: 14))
            : AnyLayout(VStackLayout(spacing: 8))
        layout {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(Color(.accent))
                .frame(minHeight: 30)
                .accessibilityHidden(true)
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color(.readingPrimary))
                .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .center)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: typeSize.isAccessibilitySize ? .leading : .top)
        .padding(.top, 18)
        .padding(.bottom, 16)
        .padding(.horizontal, typeSize.isAccessibilitySize ? 16 : 6)
        .accessibilityElement(children: .combine)
    }
}

/// Closing quotation. Text is copied verbatim from the bundled corpus (Psalm 119:105, KJV).
private struct AboutVerseFooter: View {
    var body: some View {
        VStack(alignment: .center, spacing: 10) {
            RaysMark()
                .stroke(Color(red: 0.784, green: 0.455, blue: 0.169),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .frame(width: 28, height: 14)
                .accessibilityHidden(true)
            Text(verbatim: "Thy word is a lamp unto my feet, and a light unto my path.")
                .font(.system(.body, design: .serif).italic())
                .foregroundStyle(Color(.readingPrimary).opacity(0.85))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text("Psalm 119:105")
                .font(.caption.weight(.medium))
                .textCase(.uppercase)
                .tracking(1.0)
                .foregroundStyle(Color(.readingSecondary))
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .accessibilityElement(children: .combine)
    }
}

private struct RaysMark: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 28, sy = rect.height / 14
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        var p = Path()
        for end in [(14.0, 2.0), (6.5, 5.0), (21.5, 5.0), (3.0, 10.0), (25.0, 10.0)] {
            p.move(to: pt(14, 13))
            p.addLine(to: pt(end.0, end.1))
        }
        return p
    }
}

/// A row that leaves the app: leading symbol, primary title, trailing outbound arrow.
private struct ExternalLinkRow: View {
    let title: LocalizedStringKey
    let systemImage: String
    let destination: URL
    var body: some View {
        Link(destination: destination) {
            HStack {
                Label {
                    Text(title).foregroundStyle(Color(.readingPrimary))
                } icon: {
                    Image(systemName: systemImage).foregroundStyle(Color(.accent))
                }
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(.readingSecondary))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
    }
}

private struct NoticePage: View {
    let title: LocalizedStringKey
    let text: String
    var body: some View {
        ScrollView {
            Text(text)
                .font(.footnote)
                .foregroundStyle(Color(.readingPrimary))
                .textSelection(.enabled)
                .frame(maxWidth: 640, alignment: .leading)
                .padding(20)
                .frame(maxWidth: .infinity)
        }
        .background(Color(.readingCanvas))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Shows the "AboutIcon" image once the final app icon artwork is added to the asset catalog;
/// until then, a neutral placeholder in the app's accent color.
private struct AppIconMark: View {
    @ScaledMetric(relativeTo: .largeTitle) private var size = 112.0
    var body: some View {
        Group {
            if let icon = UIImage(named: "AboutIcon") {
                Image(uiImage: icon).resizable().scaledToFill()
            } else {
                ZStack {
                    Color(.accent)
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: size * 0.42, weight: .medium))
                        .foregroundStyle(Color(.readingCanvas))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.223, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.223, style: .continuous)
                .strokeBorder(Color.black.opacity(0.08), lineWidth: 0.5)
        }
        .shadow(color: Color(red: 0.12, green: 0.17, blue: 0.38).opacity(0.10), radius: 2, y: 2)
        .shadow(color: Color(red: 0.12, green: 0.17, blue: 0.38).opacity(0.40), radius: 18, y: 12)
        .accessibilityHidden(true)
    }
}
