import SwiftUI
import UIKit

/// Follows a one-finger downward drag anywhere on the screen it is placed in.
/// A SwiftUI drag gesture would also claim the sideways swipes of a pager;
/// this recognizer only ever starts for a drag that is clearly downward.
struct DownwardPanReader: UIViewRepresentable {
    var isEnabled: Bool
    var onChange: (_ distance: CGFloat) -> Void
    var onEnd: (_ distance: CGFloat, _ velocity: CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> InstallerView {
        let view = InstallerView()
        view.isUserInteractionEnabled = false
        view.recognizer = context.coordinator.recognizer
        update(context.coordinator)
        return view
    }

    func updateUIView(_ view: InstallerView, context: Context) {
        update(context.coordinator)
    }

    static func dismantleUIView(_ view: InstallerView, coordinator: Coordinator) {
        coordinator.recognizer.view?.removeGestureRecognizer(coordinator.recognizer)
    }

    private func update(_ coordinator: Coordinator) {
        coordinator.onChange = onChange
        coordinator.onEnd = onEnd
        coordinator.recognizer.isEnabled = isEnabled
    }

    /// Hands the recognizer to the presented screen, which is only reachable
    /// once this view is in a window.
    final class InstallerView: UIView {
        var recognizer: UIPanGestureRecognizer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, let recognizer, recognizer.view == nil else { return }
            var responder: UIResponder? = next
            while let current = responder, !(current is UIViewController) { responder = current.next }
            (responder as? UIViewController)?.view.addGestureRecognizer(recognizer)
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let recognizer = UIPanGestureRecognizer()
        var onChange: (CGFloat) -> Void = { _ in }
        var onEnd: (CGFloat, CGFloat) -> Void = { _, _ in }

        override init() {
            super.init()
            recognizer.maximumNumberOfTouches = 1
            recognizer.delegate = self
            recognizer.addTarget(self, action: #selector(panned))
        }

        @objc private func panned() {
            let distance = max(0, recognizer.translation(in: recognizer.view).y)
            switch recognizer.state {
            case .began, .changed: onChange(distance)
            case .ended: onEnd(distance, recognizer.velocity(in: recognizer.view).y)
            case .cancelled, .failed: onEnd(0, 0)
            default: break
            }
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            let velocity = recognizer.velocity(in: recognizer.view)
            return velocity.y > 0 && velocity.y > abs(velocity.x) * 1.4
        }

        /// The pager waits for the direction to be known before it moves.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            other is UIPanGestureRecognizer && other.view is UIScrollView
        }
    }
}

/// When letting go of a pulled-down image closes it, and how it looks on the way.
enum PullToClose {
    static func closes(distance: CGFloat, velocity: CGFloat) -> Bool {
        distance > 120 || (distance > 24 && velocity > 900)
    }

    /// 0 where the drag started, 1 once the image counts as pulled away.
    static func progress(_ distance: CGFloat) -> CGFloat {
        min(max(distance / 320, 0), 1)
    }
}
