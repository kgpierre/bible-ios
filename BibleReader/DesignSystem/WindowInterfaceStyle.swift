import SwiftUI
import UIKit

/// Applies the chosen theme to the whole window, so the reader, popovers, and sheets always share
/// it. `preferredColorScheme(nil)` (System) didn't reliably return presented content to the system
/// style after Light or Dark, leaving a light panel over the dark reader (owner report,
/// 1 December 2026).
struct WindowInterfaceStyle: UIViewRepresentable {
    let scheme: ColorScheme?

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.style = Self.style(for: scheme)
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) { view.style = Self.style(for: scheme) }

    static func style(for scheme: ColorScheme?) -> UIUserInterfaceStyle {
        switch scheme {
        case .dark: .dark
        case .light: .light
        default: .unspecified
        }
    }

    final class ProbeView: UIView {
        var style: UIUserInterfaceStyle = .unspecified { didSet { apply() } }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }

        required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        private func apply() {
            guard let window, window.overrideUserInterfaceStyle != style else { return }
            window.overrideUserInterfaceStyle = style
        }
    }
}
