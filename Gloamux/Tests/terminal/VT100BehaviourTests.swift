import Terminal
import XCTest

/// VT100 and VT220 behaviour that vttest found missing: column mode, tab clearing, the G0 and G1 character sets,
/// repeat, horizontal scrolling, reports, newline mode, and soft reset.
final class VT100BehaviourTests: XCTestCase {
    private func screen(rows: Int = 5, cols: Int = 10) -> TerminalScreen {
        var options = TerminalOptions()
        options.rows = rows
        options.cols = cols
        return TerminalScreen(options: options)
    }

    private func replies(_ s: TerminalScreen) -> [String] {
        s.takeEvents().compactMap { event in
            if case let .reply(bytes) = event {
                return String(decoding: bytes, as: UTF8.self)
            }
            return nil
        }
    }

    func testColumnModeClearsTheScreenResetsTheMarginsAndHomesTheCursor() {
        let s = screen()
        s.feed("one\r\ntwo\u{1b}[2;4r\u{1b}[4;5H")
        s.feed("\u{1b}[?3h")
        XCTAssertEqual((0..<5).map { s.lineText($0) }, ["", "", "", "", ""])
        XCTAssertEqual(s.cursorRow, 0)
        XCTAssertEqual(s.cursorCol, 0)
        XCTAssertEqual(s.cols, 10, "the width stays the window's")
        // The scrolling region is the whole screen again: line feeds at the bottom scroll the top row away.
        s.feed("top\u{1b}[5;1Hbottom\n")
        XCTAssertEqual(s.lineText(3), "bottom")
        XCTAssertEqual(s.lineText(0), "")
    }

    func testTabClearOnlyClearsTheStopAtTheCursorOrAllOfThem() {
        let s = screen(cols: 30)
        s.feed("\u{1b}[1g\u{1b}[2g\tx")
        XCTAssertEqual(s.cursorCol, 9, "1 and 2 clear nothing")
        s.feed("\r\n\u{1b}[9G\u{1b}[0g\r\tx")
        XCTAssertEqual(s.cursorCol, 17, "0 clears the stop at column 9")
        s.feed("\r\n\u{1b}[3g\tx")
        XCTAssertEqual(s.cursorCol, 29, "3 clears every stop")
    }

    func testShiftOutUsesG1AndSaveCursorKeepsTheCharacterSets() {
        let s = screen(cols: 20)
        s.feed("\u{1b})0q\u{0e}q\u{0f}q")
        XCTAssertEqual(s.lineText(0), "q─q")
        s.feed("\r\n\u{1b}(0\u{1b}7\u{1b}(Bx\u{1b}8x")
        XCTAssertEqual(s.lineText(1), "│", "restoring the cursor brings back line drawing in G0")
        s.feed("\u{1b}c\u{0e}q")
        XCTAssertEqual(s.lineText(0), "q", "a reset goes back to ASCII in G0 and G1")
    }

    func testTheBritishSetAndTheRestOfTheSpecialGraphics() {
        let s = screen(cols: 40)
        s.feed("\u{1b}(A#$\u{1b}(B#\r\n\u{1b}(0_`abcdefghijklmnopqrstuvwxyz{|}~\u{1b}(B")
        XCTAssertEqual(s.lineText(0), "£$#")
        XCTAssertEqual(s.lineText(1), " ◆▒␉␌␍␊°±␤␋┘┐┌└┼⎺⎻─⎼⎽├┤┴┬│≤≥π≠£·")
    }

    func testRepeatRepeatsTheCharacterJustWrittenOnce() {
        let s = screen(cols: 20)
        s.feed("a\u{1b}[3b")
        XCTAssertEqual(s.lineText(0), "aaaa")
        s.feed("\u{1b}[3b")
        XCTAssertEqual(s.lineText(0), "aaaa", "a second repeat has nothing to repeat")
        s.feed("b\r\n\u{1b}[2b")
        XCTAssertEqual(s.lineText(1), "", "a control in between ends it")
        s.feed("中\u{1b}[b")
        XCTAssertEqual(s.lineText(1), "中中")
        XCTAssertEqual(s.cell(row: 1, col: 2).width, 2)
    }

    func testScrollLeftAndRightMoveTheColumnsOfTheScrollingRegion() {
        let s = screen(rows: 3, cols: 6)
        s.feed("abcdef\r\nabcdef\r\nabcdef\u{1b}[1;2r\u{1b}[2 @")
        XCTAssertEqual((0..<3).map { s.lineText($0) }, ["cdef", "cdef", "abcdef"])
        s.feed("\u{1b}[3 A")
        XCTAssertEqual((0..<3).map { s.lineText($0) }, ["   cde", "   cde", "abcdef"])
        // Moving half of a wide character off the edge blanks the other half.
        s.feed("\u{1b}[r\u{1b}[3;1H中文ok\u{1b}[1 @")
        XCTAssertEqual(s.lineText(2), " 文ok")
    }

    func testReportsForParametersAndUnitID() {
        let s = screen()
        s.feed("\u{1b}[x\u{1b}[1x\u{1b}[2x\u{1b}[=c\u{1b}[>c")
        XCTAssertEqual(replies(s), [
            "\u{1b}[2;1;1;128;128;1;0x",
            "\u{1b}[3;1;1;128;128;1;0x",
            "\u{1b}P!|00000000\u{1b}\\",
            "\u{1b}[>0;10;1c",
        ])
    }

    func testLinuxCursorSettingsAndDeviceAttributesReportsDoNotSendInput() {
        let s = screen()
        let csi = "\u{1b}["
        // Vim uses these extra cursor controls with TERM=linux. A reply would become input to Vim or the shell.
        s.feed(["?25l", "?1c", "?25h", "?0c", "?62;4;22c", ">0;10;1c"].map { csi + $0 }.joined())
        XCTAssertTrue(replies(s).isEmpty)
        XCTAssertTrue(s.cursorVisible)

        s.feed(["0c", ">0c", "=0c"].map { csi + $0 }.joined())
        XCTAssertEqual(replies(s), ["\u{1b}[?62;4;22c", "\u{1b}[>0;10;1c", "\u{1b}P!|00000000\u{1b}\\"])
    }

    func testNewlineModeMovesToTheLineStartOnALineFeed() {
        let s = screen()
        s.feed("ab\n")
        XCTAssertEqual(s.cursorCol, 2)
        s.feed("\u{1b}[20h")
        XCTAssertTrue(s.newlineMode)
        s.feed("cd\n")
        XCTAssertEqual(s.cursorRow, 2)
        XCTAssertEqual(s.cursorCol, 0)
        s.feed("\u{1b}[20l")
        XCTAssertFalse(s.newlineMode)
        s.feed("\u{1b}[20h\u{1b}c")
        XCTAssertFalse(s.newlineMode, "a reset turns it off")
    }

    func testSoftResetKeepsTheTextAndCursorButResetsTheModes() {
        let s = screen()
        s.feed("\u{1b}[?25l\u{1b}[4h\u{1b}[2;4r\u{1b}[?6h\u{1b}[1m\u{1b}(0")
        s.feed("\u{1b}[1;3Hq")
        s.feed("\u{1b}[!p")
        XCTAssertEqual(s.lineText(1), "  ─")
        XCTAssertEqual(s.cursorRow, 1)
        XCTAssertEqual(s.cursorCol, 3)
        XCTAssertTrue(s.cursorVisible)
        s.feed("q")
        XCTAssertEqual(s.lineText(1), "  ─q", "ASCII again, and no insert mode")
        XCTAssertFalse(s.cell(row: 1, col: 3).style.bold)
        s.feed("\u{1b}[1;1H")
        XCTAssertEqual(s.cursorRow, 0, "origin mode is off")
    }
}
