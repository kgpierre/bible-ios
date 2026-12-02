import SwiftUI
import UIKit

/// Reports the bottom edge of the system tab bar in window coordinates (nil while none shows), so
/// floating controls can line up with it. Finds the `UITabBarController` that hosts SwiftUI's
/// `TabView` from the window's view controllers; public API only.
struct TabBarBottomProbe: UIViewRepresentable {
    let onChange: @MainActor (CGFloat?) -> Void

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: ProbeView, context: Context) {
        view.onChange = onChange
        view.scheduleReport()
    }

    final class ProbeView: UIView {
        var onChange: (@MainActor (CGFloat?) -> Void)?
        private var reported: CGFloat??
        private var pending = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }

        required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            scheduleReport()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            scheduleReport()
        }

        /// After the current layout pass, when the tab bar has moved for a rotation or fold.
        func scheduleReport() {
            guard !pending else { return }
            pending = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.pending = false
                let bottom = self.tabBarBottom()
                guard self.reported != .some(bottom) else { return }
                self.reported = .some(bottom)
                self.onChange?(bottom)
            }
        }

        private func tabBarBottom() -> CGFloat? {
            guard let window, let controller = Self.tabBarController(in: window.rootViewController) else { return nil }
            let bar = controller.tabBar
            guard bar.window === window, !bar.isHidden, bar.alpha > 0, !bar.bounds.isEmpty else { return nil }
            // The bar's own frame spans the whole column (in the Duo's vertical bar, the window's
            // full height). Its visible items end at the glass's bottom edge: use the lowest one.
            return Self.lowestItemBottom(in: bar, limit: bar.bounds.height / 2, window: window)
        }

        /// The lowest bottom edge among the bar's visible descendants that are item-sized, skipping
        /// hidden subtrees and full-column backgrounds. Public `UIView` properties only.
        private static func lowestItemBottom(in view: UIView, limit: CGFloat, window: UIWindow) -> CGFloat? {
            var lowest: CGFloat?
            for subview in view.subviews where !subview.isHidden && subview.alpha > 0.01 {
                let frame = subview.convert(subview.bounds, to: window)
                if frame.height > 0, frame.height < limit, frame.width > 0 { lowest = max(lowest ?? frame.maxY, frame.maxY) }
                if let nested = lowestItemBottom(in: subview, limit: limit, window: window) { lowest = max(lowest ?? nested, nested) }
            }
            return lowest
        }

        private static func tabBarController(in controller: UIViewController?) -> UITabBarController? {
            guard let controller else { return nil }
            if let tabs = controller as? UITabBarController { return tabs }
            for child in controller.children {
                if let found = tabBarController(in: child) { return found }
            }
            return nil
        }
    }
}
