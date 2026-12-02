import SwiftUI

/// Read Aloud settings: voice, speed, announcements, and continuation. Separate from Appearance,
/// which controls how text looks. Cards over the reading canvas, matching Appearance and About.
struct NarrationSettingsView: View {
    let narration: NarrationController
    /// Shown when presented as its own sheet rather than pushed from Appearance.
    var showsCloseButton = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The download guide starts open while only basic voices are installed.
    @State private var guideOpen = false

    var body: some View {
        @Bindable var preferences = narration.preferences
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if let reason = narration.unavailableReason {
                    Text(reason)
                        .foregroundStyle(Color(.readingPrimary))
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .settingsCard()
                }
                voiceSection
                guideSection
                personalVoiceSection
                playbackSection(preferences: preferences)
                announceSection(preferences: preferences)
                footer("Read Aloud speaks with voices on this device, with no internet connection, and plays even when your device is set to silent.")
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 48)
        }
        .background(Color(.readingCanvas))
        .tint(Color(.accent))
        .navigationTitle("Read Aloud")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsCloseButton {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .close) { dismiss() }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("narrationSettingsDone")
                }
            }
        }
        .onChange(of: preferences.rate) { _, _ in narration.speechSettingsChanged() }
        .onChange(of: preferences.voiceID) { _, _ in narration.speechSettingsChanged() }
        .onChange(of: preferences.usesVoiceOverSettings) { _, _ in narration.speechSettingsChanged() }
        .onChange(of: preferences.versePause) { _, _ in narration.speechSettingsChanged() }
        .onChange(of: preferences.usesPronunciationHints) { _, _ in narration.speechSettingsChanged() }
        .onDisappear { narration.voices.stopSample() }
        .onAppear { if !narration.voices.hasNaturalVoice { guideOpen = true } }
    }

    // MARK: Voice

    private var currentVoice: NarrationVoice? {
        narration.voices.resolve(narration.preferences.voiceID).voice
    }

    private var voiceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Voice")
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    voiceMenu
                    if let voice = currentVoice {
                        Button {
                            if narration.status == .playing { narration.pause(.user) }
                            narration.voices.playSample(voice, rate: narration.preferences.rate)
                        } label: {
                            Image(systemName: "play.fill")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Color(.accent), in: Circle())
                                .shadow(color: Color(.accent).opacity(0.35), radius: 6, y: 4)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Play Sample of \(voice.name)")
                        .accessibilityIdentifier("narrationPlaySample")
                    }
                }
                .padding(.leading, 16)
                .padding(.trailing, 14)
                .padding(.vertical, 14)
                SettingsSeparator()
                toggleRow("Use VoiceOver Voice Settings", isOn: Bindable(narration.preferences).usesVoiceOverSettings)
                    .accessibilityHint("When VoiceOver is on, Read Aloud uses your VoiceOver voice and speaking rate.")
            }
            .settingsCard()
        }
    }

    private var voiceMenu: some View {
        Menu {
            Picker("Voice", selection: voiceSelection) {
                ForEach(NarrationVoice.Quality.allCases.reversed(), id: \.self) { quality in
                    let voices = narration.voices.voices.filter { $0.quality == quality }
                    if !voices.isEmpty {
                        Section(quality == .personal ? quality.title : String(localized: "\(quality.title) Voices")) {
                            ForEach(voices) { voice in
                                Text(verbatim: "\(voice.name) · \(languageName(voice.language))")
                                    .tag(Optional(voice.id))
                            }
                        }
                    }
                }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "waveform")
                    .font(.title3)
                    .foregroundStyle(Color(.accent))
                    .frame(width: 44, height: 44)
                    .background(Color(.accent).opacity(0.10), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(currentVoice?.name ?? String(localized: "No Voice"))
                            .font(.headline)
                            .foregroundStyle(Color(.readingPrimary))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color(.accent))
                            .accessibilityHidden(true)
                    }
                    if let voice = currentVoice {
                        Text("\(languageName(voice.language)) · \(voice.quality.title)")
                            .font(.footnote)
                            .foregroundStyle(Color(.readingSecondary))
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Voice")
        .accessibilityValue(currentVoice.map { "\($0.name), \($0.quality.title)" } ?? "")
        .accessibilityIdentifier("narrationVoiceMenu")
    }

    private var voiceSelection: Binding<String?> {
        Binding(get: { currentVoice?.id }, set: { narration.preferences.voiceID = $0 })
    }

    private func languageName(_ identifier: String) -> String {
        Locale.current.localizedString(forIdentifier: identifier) ?? identifier
    }

    // MARK: Natural voices guide

    private var guideSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 0) {
                Button {
                    withAnimation(.snappy) { guideOpen.toggle() }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.down.circle")
                            .font(.title2)
                            .foregroundStyle(Color(.accent))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Get More Natural Voices").foregroundStyle(Color(.readingPrimary))
                            Text("Enhanced and Premium voices are free.")
                                .font(.footnote)
                                .foregroundStyle(Color(.readingSecondary))
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color(.accent))
                            .rotationEffect(.degrees(guideOpen ? 90 : 0))
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(guideOpen ? String(localized: "Expanded") : String(localized: "Collapsed"))
                .accessibilityIdentifier("voiceGuideToggle")
                if guideOpen {
                    NarrationVoiceGuide(narration: narration)
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                        .padding(.bottom, 18)
                        .transition(.opacity)
                }
            }
            .settingsCard()
            footer("VoiceOver can stay off. Downloaded voices work in every app and show up here when they finish.")
        }
    }

    /// Personal Voice is used only with the user's permission, and only when they pick it (0023, Q5).
    @ViewBuilder private var personalVoiceSection: some View {
        switch narration.voices.personalVoiceAccess {
        case .notDetermined:
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    Task { await narration.voices.requestPersonalVoice() }
                } label: {
                    rowLabel("Use My Personal Voice…", systemImage: "person.wave.2")
                }
                .buttonStyle(.plain)
                .settingsCard()
                .accessibilityIdentifier("narrationRequestPersonalVoice")
                footer("Read Aloud can speak with the Personal Voice you created on this device. It stays on this device.")
            }
        case .denied:
            VStack(alignment: .leading, spacing: 8) {
                sectionTitle("Personal Voice")
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    rowLabel("Open Settings", systemImage: "gear")
                }
                .buttonStyle(.plain)
                .settingsCard()
                footer("Bible doesn’t have access to your Personal Voice. You can allow it in Settings.")
            }
        case .authorized where !narration.voices.hasPersonalVoice:
            VStack(alignment: .leading, spacing: 8) {
                sectionTitle("Personal Voice")
                Text("No Personal Voice is set up on this device. You can create one in Settings → Accessibility → Personal Voice.")
                    .font(.subheadline)
                    .foregroundStyle(Color(.readingPrimary))
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .settingsCard()
            }
        case .authorized, .unsupported:
            EmptyView()
        }
    }

    // MARK: Playback

    private func playbackSection(preferences: NarrationPreferences) -> some View {
        @Bindable var preferences = preferences
        return VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Playback")
            VStack(spacing: 0) {
                speedRow(preferences: preferences)
                SettingsSeparator()
                Menu {
                    Picker("Pause Between Verses", selection: $preferences.versePause) {
                        ForEach(NarrationVersePause.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    let layout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                        : AnyLayout(HStackLayout(spacing: 8))
                    layout {
                        Text("Pause Between Verses").foregroundStyle(Color(.readingPrimary))
                        if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 8) }
                        HStack(spacing: 7) {
                            Text(preferences.versePause.title).foregroundStyle(Color(.accent))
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
                .accessibilityIdentifier("narrationVersePause")
                SettingsSeparator()
                toggleRow("Continue to Next Chapter", isOn: $preferences.continuesToNextChapter)
                if narration.hasPronunciationHints {
                    SettingsSeparator()
                    toggleRow("Use Pronunciation Hints", isOn: $preferences.usesPronunciationHints)
                }
            }
            .settingsCard()
        }
    }

    private func speedRow(preferences: NarrationPreferences) -> some View {
        let rates = NarrationRate.allCases
        let index = Binding<Double>(
            get: { Double(rates.firstIndex(of: preferences.rate) ?? 1) },
            set: { preferences.rate = rates[min(max(Int($0.rounded()), 0), rates.count - 1)] })
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Speed").foregroundStyle(Color(.readingPrimary))
                Spacer(minLength: 8)
                Text(preferences.rate.title)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(Color(.accent))
            }
            .accessibilityHidden(true)
            HStack(spacing: 10) {
                Text(rates.first?.title ?? "")
                    .font(.footnote).monospacedDigit()
                    .foregroundStyle(Color(.readingSecondary))
                    .accessibilityHidden(true)
                Slider(value: index, in: 0...Double(rates.count - 1), step: 1) { Text("Speed") }
                    .accessibilityValue(preferences.rate.title)
                    .accessibilityIdentifier("narrationSpeed")
                Text(rates.last?.title ?? "")
                    .font(.footnote).monospacedDigit()
                    .foregroundStyle(Color(.readingSecondary))
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    // MARK: Announce

    private func announceSection(preferences: NarrationPreferences) -> some View {
        @Bindable var preferences = preferences
        return VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Announce")
            VStack(spacing: 0) {
                toggleRow("Chapters", isOn: $preferences.announcesChapters)
                    .accessibilityLabel("Announce Chapters")
                SettingsSeparator()
                toggleRow("Verse Numbers", isOn: $preferences.announcesVerseNumbers)
                    .accessibilityLabel("Announce Verse Numbers")
            }
            .settingsCard()
            footer("Takes effect from the next chapter you start.")
        }
    }

    // MARK: Rows

    private func toggleRow(_ title: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title).foregroundStyle(Color(.readingPrimary))
        }
        .frame(minHeight: 52)
        .padding(.leading, 16)
        .padding(.trailing, 14)
        .padding(.vertical, 4)
    }

    private func rowLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
        Label {
            Text(title).foregroundStyle(Color(.readingPrimary))
        } icon: {
            Image(systemName: systemImage).foregroundStyle(Color(.accent))
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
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
}

private struct SettingsSeparator: View {
    var body: some View {
        Rectangle().fill(Color(.cardHairline)).frame(height: 0.5).padding(.leading, 16)
            .accessibilityHidden(true)
    }
}

private extension View {
    func settingsCard() -> some View {
        background(Color(.cardSurface), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
