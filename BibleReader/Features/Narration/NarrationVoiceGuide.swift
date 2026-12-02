import SwiftUI

/// Numbered steps for downloading a natural voice (owner request, 7 November 2026). Apps can't
/// download voices or open that screen, so the steps are guidance; the last one shows a checkmark
/// when a new Enhanced or Premium voice arrives, and offers to use it.
struct NarrationVoiceGuide: View {
    let narration: NarrationController

    enum Step: Int, CaseIterable, Identifiable {
        case accessibility, speech, choose, download
        var id: Self { self }
        var title: LocalizedStringKey {
            switch self {
            case .accessibility: "Open **Settings** › **Accessibility**"
            case .speech: "Tap **VoiceOver** › **Speech** › **Voice**"
            case .choose: "Choose **English**, then a voice like **Ava** or **Zoe**"
            case .download: "Download its **Enhanced** or **Premium** version"
            }
        }
    }

    /// The best newly available natural voice, once there is one.
    private var naturalVoice: NarrationVoice? {
        narration.voices.voices.first { $0.quality == .premium || $0.quality == .enhanced }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Step.allCases) { step in
                let isLast = step == Step.allCases.last
                let done = step == .download && naturalVoice != nil
                HStack(alignment: .top, spacing: 12) {
                    VStack(spacing: 4) {
                        ZStack {
                            Circle().fill(Color(.accent).opacity(0.10))
                            if done {
                                Image(systemName: "checkmark").font(.caption.weight(.bold))
                            } else {
                                Text(verbatim: "\(step.rawValue + 1)").font(.footnote.weight(.semibold)).monospacedDigit()
                            }
                        }
                        .foregroundStyle(Color(.accent))
                        .frame(width: 26, height: 26)
                        if !isLast {
                            Capsule().fill(Color(.accent).opacity(0.28)).frame(width: 1.5).frame(minHeight: 8)
                        }
                    }
                    .accessibilityHidden(true)
                    Text(step.title)
                        .font(.subheadline)
                        .foregroundStyle(Color(.readingPrimary))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 3)
                        .padding(.bottom, isLast ? 0 : 14)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text("Step \(step.rawValue + 1): ") + Text(step.title))
                .accessibilityValue(done ? String(localized: "Done") : "")
                .accessibilityIdentifier("voiceGuideStep-\(step.rawValue)")
            }
            if let voice = naturalVoice {
                let selected = narration.voices.resolve(narration.preferences.voiceID).voice?.id == voice.id
                Button(selected ? "Using \(voice.name) (\(voice.quality.title))" : "Use \(voice.name) (\(voice.quality.title))") {
                    narration.preferences.voiceID = voice.id
                }
                .buttonStyle(.bordered)
                .disabled(selected)
                .padding(.top, 14)
                .accessibilityIdentifier("voiceGuideUseVoice")
            }
        }
        .animation(.default, value: naturalVoice?.id)
    }
}
