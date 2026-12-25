import CoreGraphics
import XCTest
@testable import InputMethodIndicatorCore

final class BadgeLayoutTests: XCTestCase {
    private let badge = CGSize(width: 34, height: 34)
    private let primaryScreen = CGRect(x: 0, y: 0, width: 1000, height: 800)
    private let defaultOffset = CGPoint(x: 14, y: 12)

    private func assertRect(
        _ rect: CGRect,
        x: CGFloat,
        y: CGFloat,
        width: CGFloat = 34,
        height: CGFloat = 34,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(rect.origin.x, x, accuracy: 0.001, "x", file: file, line: line)
        XCTAssertEqual(rect.origin.y, y, accuracy: 0.001, "y", file: file, line: line)
        XCTAssertEqual(rect.size.width, width, accuracy: 0.001, "width", file: file, line: line)
        XCTAssertEqual(rect.size.height, height, accuracy: 0.001, "height", file: file, line: line)
    }

    func testPreferredPositionIsRightAndBelowPointer() {
        let frame = BadgeLayout.frame(
            badgeSize: badge,
            pointer: CGPoint(x: 500, y: 400),
            offset: defaultOffset,
            screenVisibleFrame: primaryScreen
        )
        assertRect(frame, x: 514, y: 354)
    }

    func testWithoutScreenUsesPreferredPosition() {
        let frame = BadgeLayout.frame(
            badgeSize: badge,
            pointer: CGPoint(x: 500, y: 400),
            offset: defaultOffset,
            screenVisibleFrame: nil
        )
        assertRect(frame, x: 514, y: 354)
    }

    func testNearRightEdgeFlipsToLeft() {
        let frame = BadgeLayout.frame(
            badgeSize: badge,
            pointer: CGPoint(x: 990, y: 400),
            offset: defaultOffset,
            screenVisibleFrame: primaryScreen
        )
        // 990 - 14 - 34 = 942; right edge ends 14 pt left of the pointer.
        assertRect(frame, x: 942, y: 354)
    }

    func testNearBottomEdgeFlipsAbove() {
        let frame = BadgeLayout.frame(
            badgeSize: badge,
            pointer: CGPoint(x: 500, y: 10),
            offset: defaultOffset,
            screenVisibleFrame: primaryScreen
        )
        // 10 + 12 = 22: bottom edge 12 pt above the pointer, fully on screen.
        assertRect(frame, x: 514, y: 22)
        XCTAssertGreaterThanOrEqual(frame.minY, 10)
    }

    func testNearBottomRightCornerFlipsBothAxes() {
        let frame = BadgeLayout.frame(
            badgeSize: badge,
            pointer: CGPoint(x: 990, y: 10),
            offset: defaultOffset,
            screenVisibleFrame: primaryScreen
        )
        assertRect(frame, x: 942, y: 22)
    }

    func testStaysBelowPointerNearTopEdgeWhenItFits() {
        let frame = BadgeLayout.frame(
            badgeSize: badge,
            pointer: CGPoint(x: 500, y: 790),
            offset: defaultOffset,
            screenVisibleFrame: primaryScreen
        )
        // 790 - 12 - 34 = 744; top edge 778 is still below the pointer.
        assertRect(frame, x: 514, y: 744)
        XCTAssertLessThanOrEqual(frame.maxY, 790)
    }

    func testNegativeOffsetsPlaceBadgeLeftAndAbovePointer() {
        let frame = BadgeLayout.frame(
            badgeSize: badge,
            pointer: CGPoint(x: 500, y: 400),
            offset: CGPoint(x: -20, y: -12),
            screenVisibleFrame: primaryScreen
        )
        // Right edge = 500 - 20 = 480; bottom edge = 400 + 12 = 412.
        assertRect(frame, x: 446, y: 412)
        XCTAssertEqual(frame.maxX, 480, accuracy: 0.001)
        XCTAssertEqual(frame.minY, 412, accuracy: 0.001)
    }

    func testNegativeXOffsetFlipsToRightNearLeftEdge() {
        let frame = BadgeLayout.frame(
            badgeSize: badge,
            pointer: CGPoint(x: 10, y: 400),
            offset: CGPoint(x: -20, y: 12),
            screenVisibleFrame: primaryScreen
        )
        // Mirrored: left edge 20 pt to the right of the pointer.
        assertRect(frame, x: 30, y: 354)
    }

    func testNegativeYOffsetFlipsBelowNearTopEdge() {
        let frame = BadgeLayout.frame(
            badgeSize: badge,
            pointer: CGPoint(x: 500, y: 790),
            offset: CGPoint(x: 14, y: -12),
            screenVisibleFrame: primaryScreen
        )
        // Mirrored: top edge 12 pt below the pointer.
        assertRect(frame, x: 514, y: 744)
        XCTAssertEqual(frame.maxY, 778, accuracy: 0.001)
    }

    func testHugeOffsetIsClampedIntoVisibleArea() {
        let frame = BadgeLayout.frame(
            badgeSize: badge,
            pointer: CGPoint(x: 500, y: 400),
            offset: CGPoint(x: 500, y: 500),
            screenVisibleFrame: primaryScreen
        )
        // Visible area with 2 pt margin is (2, 2, 996, 796).
        assertRect(frame, x: 964, y: 2)
    }

    func testScreenSmallerThanBadgeStillReturnsInBoundsOrigin() {
        let tinyScreen = CGRect(x: 0, y: 0, width: 30, height: 30)
        let frame = BadgeLayout.frame(
            badgeSize: badge,
            pointer: CGPoint(x: 15, y: 15),
            offset: defaultOffset,
            screenVisibleFrame: tinyScreen
        )
        assertRect(frame, x: 2, y: 2)
    }

    func testSecondaryScreenWithNegativeOrigin() {
        let leftScreen = CGRect(x: -1000, y: 0, width: 1000, height: 800)
        let frame = BadgeLayout.frame(
            badgeSize: badge,
            pointer: CGPoint(x: -10, y: 400),
            offset: defaultOffset,
            screenVisibleFrame: leftScreen
        )
        // Mirrored within the left screen: -10 - 14 - 34 = -58.
        assertRect(frame, x: -58, y: 354)
    }
}
