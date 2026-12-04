@testable import Terminal
import XCTest

/// Terminal › Reset terminal and Clear scrollback.
final class SessionControlTests: XCTestCase {
    private func screen(_ rows: Int, _ cols: Int) -> TerminalScreen {
        var options = TerminalOptions()
        options.rows = rows
        options.cols = cols
        options.scrollbackSize = 100
        return TerminalScreen(options: options)
    }

    func testResetLeavesAGarbledTerminalLikeNewAndKeepsItsText() {
        let s = screen(4, 20)
        s.feed("one\r\ntwo\r\n")
        // A program that died inside the alternate screen with odd modes, a scroll region and the line-drawing set.
        s.feed("\u{1B}[?1049h\u{1B}[2;3r\u{1B}[?1h\u{1B}[?2004h\u{1B}[?1002h\u{1B}[?25l\u{1B}[4h\u{1B}[31m\u{1B}(0garbled")
        s.resetTerminal()
        XCTAssertFalse(s.usingAlternate)
        XCTAssertFalse(s.applicationCursorKeys)
        XCTAssertFalse(s.bracketedPaste)
        XCTAssertEqual(s.mouseTracking, .off)
        XCTAssertTrue(s.cursorVisible)
        XCTAssertEqual([s.cursorRow, s.cursorCol], [0, 0])
        XCTAssertEqual(s.lines, ["", "", "", ""], "The screen is clear")
        XCTAssertEqual(s.scrollback.count, 2, "The shell's lines moved into the scrollback")
        s.feed("qx\r\nab\r\ncd\r\nef")
        XCTAssertEqual(s.lines, ["qx", "ab", "cd", "ef"], "Plain ASCII, no insert mode, and the whole screen scrolls")
        XCTAssertEqual(s.cell(row: 0, col: 0).style.foreground, .default)
    }

    func testClearScrollbackKeepsTheScreen() {
        let s = screen(3, 20)
        s.feed((1...10).map { "line \($0)" }.joined(separator: "\r\n"))
        XCTAssertEqual(s.scrollback.count, 7)
        s.clearScrollback()
        XCTAssertTrue(s.scrollback.isEmpty)
        XCTAssertEqual(s.lines, ["line 8", "line 9", "line 10"])
        s.feed("\r\nline 11")
        XCTAssertEqual(s.scrollback.count, 1)
        XCTAssertEqual(s.lines, ["line 9", "line 10", "line 11"])
    }
}
