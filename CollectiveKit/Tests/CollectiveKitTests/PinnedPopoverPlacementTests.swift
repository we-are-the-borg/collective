import CoreGraphics
import Testing
@testable import CollectiveKit

@Suite struct PinnedPopoverPlacementTests {
    /// A 1440x900 main screen whose menu bar (24 pt) lies above the visible frame,
    /// and a 1920x1080 screen to its right, its menu bar as well.
    let main = CGRect(x: 0, y: 0, width: 1440, height: 876)
    let second = CGRect(x: 1440, y: 0, width: 1920, height: 1055)
    let size = CGSize(width: 400, height: 300)

    func frame(topLeft: CGPoint, size: CGSize? = nil, screens: [CGRect]? = nil) -> CGRect {
        PinnedPopoverPlacement.frame(topLeft: topLeft, contentSize: size ?? self.size, visibleFrames: screens ?? [main, second], mainVisibleFrame: main)
    }

    @Test func aPlaceInsideAScreenIsKept() {
        let placed = frame(topLeft: CGPoint(x: 2000, y: 900))
        #expect(placed == CGRect(x: 2000, y: 600, width: 400, height: 300))
    }

    @Test func theTopMayTouchTheMenuBar() {
        let placed = frame(topLeft: CGPoint(x: 300, y: main.maxY))
        #expect(placed.maxY == main.maxY)
    }

    @Test func aTopAboveTheVisibleFrameComesDownToIt() {
        let placed = frame(topLeft: CGPoint(x: 300, y: main.maxY + 50))
        #expect(placed.maxY == main.maxY)
        #expect(placed.height == 300)
    }

    @Test func contentThatWouldReachPastTheBottomMovesUp() {
        let placed = frame(topLeft: CGPoint(x: 300, y: 200))
        #expect(placed.minY == main.minY + PopoverPlacement.margin)
        #expect(placed.height == 300)
    }

    @Test func contentTallerThanTheScreenIsCappedFromTheMenuBarDown() {
        let placed = frame(topLeft: CGPoint(x: 300, y: 500), size: CGSize(width: 400, height: 3000))
        #expect(placed.maxY == main.maxY)
        #expect(placed.minY == main.minY + PopoverPlacement.margin)
    }

    @Test func anEdgePastTheSideComesBackInsideTheMargin() {
        let left = frame(topLeft: CGPoint(x: -150, y: 600))
        #expect(left.minX == main.minX + PopoverPlacement.margin)
        let right = frame(topLeft: CGPoint(x: second.maxX - 100, y: 600))
        #expect(right.maxX == second.maxX - PopoverPlacement.margin)
    }

    /// Dropped across the border between the screens, it goes to the one that holds more of it.
    @Test func astrideTwoScreensItGoesToTheOneHoldingMore() {
        let mostlyRight = frame(topLeft: CGPoint(x: main.maxX - 100, y: 700))
        #expect(mostlyRight.minX >= second.minX)
        let mostlyLeft = frame(topLeft: CGPoint(x: main.maxX - 300, y: 700))
        #expect(mostlyLeft.maxX <= main.maxX)
    }

    @Test func aScreenThatIsGoneSendsItToTheTopRightOfTheMainScreen() {
        let placed = frame(topLeft: CGPoint(x: 2000, y: 900), screens: [main])
        #expect(placed.maxX == main.maxX - PopoverPlacement.margin)
        #expect(placed.maxY == main.maxY - PopoverPlacement.gap)
        #expect(placed.size == size)
    }

    /// The math must not assume the screens start at the origin.
    @Test func aScreenLeftOfAndBelowTheMainOneKeepsAPlaceInside() {
        let below = CGRect(x: -1920, y: -1080, width: 1920, height: 1055)
        let placed = frame(topLeft: CGPoint(x: -1000, y: -200), screens: [main, below])
        #expect(placed == CGRect(x: -1000, y: -500, width: 400, height: 300))
    }

    @Test func noScreenAtAllStillGivesAFrame() {
        let placed = PinnedPopoverPlacement.frame(topLeft: CGPoint(x: 10, y: 10), contentSize: size, visibleFrames: [], mainVisibleFrame: main)
        #expect(placed.maxX == main.maxX - PopoverPlacement.margin)
    }

    @Test func theIconKeepsItsDistanceToTheRightAndTopEdges() {
        let mainScreen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let secondScreen = CGRect(x: 1440, y: -180, width: 1920, height: 1080)
        let icon = CGRect(x: 1200, y: 876, width: 30, height: 24)
        let moved = PinnedPopoverPlacement.iconFrame(icon, from: mainScreen, to: secondScreen)
        #expect(moved == CGRect(x: 1200 + 1920, y: 876, width: 30, height: 24))
        #expect(secondScreen.maxX - moved.maxX == mainScreen.maxX - icon.maxX)
        #expect(secondScreen.maxY - moved.maxY == mainScreen.maxY - icon.maxY)
        #expect(PinnedPopoverPlacement.iconFrame(icon, from: mainScreen, to: mainScreen) == icon)
    }
}
