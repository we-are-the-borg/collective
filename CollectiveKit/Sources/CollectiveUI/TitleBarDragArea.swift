import AppKit
import SwiftUI

/// The free part of the popover's title bar, where dragging moves the
/// window. The popover's panel is borderless and not movable by AppKit (under
/// the icon it must not move), so the area moves it itself; a drag of a few
/// points starts the move, a click without one does nothing.
///
/// Invisible and without a pointer of its own, like any title bar.
struct TitleBarDragArea: NSViewRepresentable {
    /// The pointer moved far enough to start a move, before the window moves.
    let onBegan: () -> Void
    /// The button went up after a move.
    let onEnded: () -> Void

    func makeNSView(context: Context) -> DragView {
        let view = DragView()
        view.onBegan = onBegan
        view.onEnded = onEnded
        return view
    }

    func updateNSView(_ view: DragView, context: Context) {
        view.onBegan = onBegan
        view.onEnded = onEnded
    }

    final class DragView: NSView {
        /// How far the pointer moves before a click becomes a drag.
        static let threshold: CGFloat = 3

        var onBegan: () -> Void = {}
        var onEnded: () -> Void = {}
        /// Pointer and window origin at the mouse-down, in screen coordinates.
        private var start: (pointer: NSPoint, origin: NSPoint)?
        private var isMoving = false

        /// The first click into the panel, which is not key yet, already drags.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            start = (NSEvent.mouseLocation, window.frame.origin)
            isMoving = false
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start, let window else { return }
            let pointer = NSEvent.mouseLocation
            let dx = pointer.x - start.pointer.x
            let dy = pointer.y - start.pointer.y
            if !isMoving {
                guard abs(dx) >= Self.threshold || abs(dy) >= Self.threshold else { return }
                isMoving = true
                onBegan()
            }
            window.setFrameOrigin(NSPoint(x: start.origin.x + dx, y: start.origin.y + dy))
        }

        override func mouseUp(with event: NSEvent) {
            let moved = isMoving
            start = nil
            isMoving = false
            if moved { onEnded() }
        }
    }
}
