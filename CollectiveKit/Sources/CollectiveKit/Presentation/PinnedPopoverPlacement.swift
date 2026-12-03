import CoreGraphics

/// Where a pinned popover goes. Pinned, the panel is a window of its own that
/// the user moves; the app keeps its top-left corner and asks here for the
/// frame at launch, after a move, after the content changed size and after a
/// screen came or went. The math is free of AppKit; all frames are in AppKit
/// screen coordinates (origin bottom-left, y up), as in `PopoverPlacement`.
public enum PinnedPopoverPlacement {
    /// The frame for `contentSize` whose top-left corner is `topLeft`, on the
    /// screen that holds most of it and inside that screen's visible frame.
    /// When no screen holds any of it (its screen is gone), it goes to the top
    /// right of `mainVisibleFrame`.
    ///
    /// The top edge stays where it is as long as the content fits below it; a
    /// popover that would reach past the bottom moves up, and one taller than
    /// the screen is capped, as under the icon.
    /// - Parameters:
    ///   - visibleFrames: the visible frames of all screens.
    ///   - mainVisibleFrame: the visible frame of the screen with the menu bar.
    public static func frame(topLeft: CGPoint, contentSize: CGSize, visibleFrames: [CGRect], mainVisibleFrame: CGRect) -> CGRect {
        let wanted = CGRect(x: topLeft.x, y: topLeft.y - contentSize.height, width: contentSize.width, height: contentSize.height)
        if let screen = screen(holdingMostOf: wanted, in: visibleFrames) {
            return clamped(wanted, into: screen)
        }
        let top = mainVisibleFrame.maxY - PopoverPlacement.gap
        let fallback = CGRect(
            x: mainVisibleFrame.maxX - PopoverPlacement.margin - contentSize.width, y: top - contentSize.height,
            width: contentSize.width, height: contentSize.height
        )
        return clamped(fallback, into: mainVisibleFrame)
    }

    /// The status item button's frame on another screen's menu bar: every
    /// screen shows the status items at the same distance from its right and
    /// top edges. Unpinning hangs the popover under the icon of the screen it
    /// is on, which need not be the screen AppKit reports for the button.
    /// - Parameters:
    ///   - screen: the full frame of the screen that holds `iconFrame`.
    ///   - target: the full frame of the screen to move it to.
    public static func iconFrame(_ iconFrame: CGRect, from screen: CGRect, to target: CGRect) -> CGRect {
        iconFrame.offsetBy(dx: target.maxX - screen.maxX, dy: target.maxY - screen.maxY)
    }

    /// The visible frame with the largest overlap with `frame`; nil when none overlaps.
    static func screen(holdingMostOf frame: CGRect, in visibleFrames: [CGRect]) -> CGRect? {
        let overlaps = visibleFrames.map { ($0, area($0.intersection(frame))) }.filter { $0.1 > 0 }
        return overlaps.max { $0.1 < $1.1 }?.0
    }

    /// `frame` moved inside `visible`, at least `PopoverPlacement.margin` from
    /// its left, right and bottom edges; the top may touch the menu bar. Too
    /// tall, the height is capped; too wide, the left margin wins.
    static func clamped(_ frame: CGRect, into visible: CGRect) -> CGRect {
        let margin = PopoverPlacement.margin
        let height = max(0, min(frame.height, visible.height - margin))
        let lowestTop = visible.minY + margin + height
        let top = max(min(frame.maxY, visible.maxY), lowestTop)
        let x = max(visible.minX + margin, min(frame.minX, visible.maxX - margin - frame.width))
        return CGRect(x: x, y: top - height, width: frame.width, height: height)
    }

    private static func area(_ rect: CGRect) -> CGFloat {
        rect.isNull ? 0 : rect.width * rect.height
    }
}
