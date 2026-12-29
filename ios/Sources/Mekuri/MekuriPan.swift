#if os(iOS)
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

struct MekuriPan: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let report: (MekuriDrag.Event) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> Pan {
        let pan = Pan(target: nil, action: nil)
        pan.delegate = context.coordinator
        pan.maximumNumberOfTouches = 1
        pan.cancelsTouchesInView = false
        pan.isEnabled = self.isEnabled
        return pan
    }

    func updateUIGestureRecognizer(_ pan: Pan, context: Context) {
        pan.isEnabled = self.isEnabled
    }

    func handleUIGestureRecognizerAction(_ pan: Pan, context: Context) {
        switch pan.state {
        case .began, .changed, .ended:
            guard let down = pan.down else { return }
            let converter = context.converter
            let location = converter.location(in: .local)
            let global = converter.location(in: .global)
            // UIKit can discard the travel before recognition. Recover it in SwiftUI’s global space.
            if pan.start == nil {
                let current = pan.location(in: nil)
                pan.start = converter.convert(globalPoint: CGPoint(
                    x: global.x - (current.x - down.x),
                    y: global.y - (current.y - down.y)
                ))
            }
            guard let start = pan.start else { return }
            let translation = CGSize(width: location.x - start.x, height: location.y - start.y)
            if pan.state == .ended {
                pan.onCancel = nil
                let velocity = pan.velocity(in: nil)
                let projected = converter.convert(globalPoint: CGPoint(x: global.x + velocity.x, y: global.y + velocity.y))
                self.report(.ended(translation, velocity: projected.x - location.x, grabY: start.y))
            } else {
                pan.onCancel = { self.report(.cancelled) }
                self.report(.changed(translation, grabY: start.y))
            }
        case .cancelled, .failed:
            pan.cancelDrag()
        default:
            break
        }
    }

    final class Pan: UIPanGestureRecognizer {
        private(set) var down: CGPoint?
        var start: CGPoint?
        var onCancel: (() -> Void)?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            guard self.down == nil, touches.count == 1, let touch = touches.first else {
                self.state = self.state == .possible ? .failed : .cancelled
                return
            }
            self.down = touch.location(in: nil)
            super.touchesBegan(touches, with: event)
        }

        func cancelDrag() {
            let cancel = self.onCancel
            self.onCancel = nil
            cancel?()
        }

        // A failed recognizer can reset without sending a final action.
        override func reset() {
            self.cancelDrag()
            self.down = nil
            self.start = nil
            super.reset()
        }
    }

    @MainActor final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer, pan.numberOfTouches == 1 else { return false }
            return MekuriDrag.shouldBegin(translation: pan.translation(in: nil), velocity: pan.velocity(in: nil))
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            if other is UIPinchGestureRecognizer { return true }
            guard let scroll = other.view as? UIScrollView else { return false }
            return other === scroll.panGestureRecognizer
        }
    }
}
#endif
