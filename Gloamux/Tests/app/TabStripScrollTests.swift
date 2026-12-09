@testable import App
import XCTest

/// A full tab bar scrolls instead of shrinking tabs past their titles or covering +.
@MainActor
final class TabStripScrollTests: XCTestCase {
    func testTabsShareTheBarUntilTheirTitlesWouldNotFit() {
        XCTAssertEqual(TabStripScroll.layout(available: 1000, count: 2).width, StripTab.maximumWidth)
        XCTAssertEqual(TabStripScroll.layout(available: 1000, count: 2).visible, 2)
        XCTAssertEqual(TabStripScroll.layout(available: 1000, count: 8), .init(width: 125, visible: 8))
        // 12 tabs would be 83 points: the bar shows 9 of them at 111 points and scrolls.
        let full = TabStripScroll.layout(available: 1000, count: 12)
        XCTAssertEqual(full.visible, 9)
        XCTAssertGreaterThanOrEqual(full.width, TabStripScroll.readableWidth)
        XCTAssertEqual(full.width * CGFloat(full.visible), 1000, accuracy: 0.01, "the shown tabs fill the bar up to +")
        XCTAssertEqual(TabStripScroll.layout(available: 60, count: 3).visible, 1, "at least one tab shows")
    }

    func testANewTabScrollsIntoViewAndTheWheelMovesOneTabAtATime() {
        let scroll = TabStripScroll()
        scroll.update(count: 12, visible: 9, width: 111)
        XCTAssertEqual(scroll.start, 0)
        // + opened the 13th tab and selected it: the bar scrolls right just far enough to show it.
        scroll.update(count: 13, visible: 9, width: 111)
        scroll.reveal(12)
        XCTAssertEqual(scroll.start, 4)
        // Wheel up shows the earlier tabs, one per notch; it stops at the first.
        XCTAssertTrue(scroll.handle(delta: 1, precise: false))
        XCTAssertEqual(scroll.start, 3)
        for _ in 0..<10 { _ = scroll.handle(delta: 3, precise: false) }
        XCTAssertEqual(scroll.start, 0)
        // Down shows later ones and stops with the last tab at the edge.
        for _ in 0..<10 { _ = scroll.handle(delta: -1, precise: false) }
        XCTAssertEqual(scroll.start, 4)
        // A trackpad moves a tab for every half tab of travel.
        XCTAssertTrue(scroll.handle(delta: 40, precise: true))
        XCTAssertEqual(scroll.start, 4)
        _ = scroll.handle(delta: 30, precise: true)
        XCTAssertEqual(scroll.start, 3)
        // Choosing a tab out of view brings it back; one in view does not move the bar.
        scroll.reveal(0)
        XCTAssertEqual(scroll.start, 0)
        scroll.reveal(5)
        XCTAssertEqual(scroll.start, 0)
    }

    func testAWiderWindowOrClosedTabsScrollBack() {
        let scroll = TabStripScroll()
        scroll.update(count: 13, visible: 9, width: 111)
        scroll.reveal(12)
        XCTAssertEqual(scroll.start, 4)
        scroll.update(count: 13, visible: 11, width: 111)
        XCTAssertEqual(scroll.start, 2)
        scroll.update(count: 10, visible: 11, width: 111)
        XCTAssertEqual(scroll.start, 0)
        XCTAssertFalse(scroll.scrolls)
        XCTAssertFalse(scroll.handle(delta: 1, precise: false), "a bar with every tab shown leaves the wheel alone")
    }
}
