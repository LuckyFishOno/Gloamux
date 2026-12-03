@testable import Terminal
import XCTest

/// Moving the cursor inside a command at the prompt: the rows the command covers, and how many characters a click or a
/// move to another row is.
final class CommandCursorTests: XCTestCase {
    private func screen(rows: Int = 10, cols: Int = 40) -> TerminalScreen {
        var options = TerminalOptions()
        options.rows = rows
        options.cols = cols
        return TerminalScreen(options: options)
    }

    /// A command pasted into bash, which draws each line of it on its own row.
    private func bashCommand(_ s: TerminalScreen) {
        s.feed("user@host:~$ echo aaaa \\\r\nbbbb \\\r\ncccc")
    }

    func testRowsJoinedByABackslashAreOneCommandWithoutShellIntegration() throws {
        let s = screen()
        s.feed("earlier output\r\n")
        bashCommand(s)
        let input = try XCTUnwrap(s.commandInput)
        XCTAssertEqual(input, .init(firstRow: 1, firstColumn: 13, lastRow: 3, marked: false))
    }

    func testUpGoesToTheSameColumnOfTheRowAbove() throws {
        let s = screen()
        bashCommand(s)
        let input = try XCTUnwrap(s.commandInput)
        XCTAssertEqual(s.cursorRow, 2)
        XCTAssertEqual(s.cursorCol, 4)
        // From the end of "cccc" to after "bb": the rest of "cccc", the line break, and " \" and "bb" of the row above.
        XCTAssertEqual(s.commandMove(to: 1, column: 2, in: input), -9)
        // From there, ↓ comes back.
        XCTAssertEqual(s.commandMove(to: 2, column: 2, in: input, from: (1, 2)), 7)
        // Past the end of a shorter row stops at its end.
        XCTAssertEqual(s.commandMove(to: 1, column: 30, in: input), -5)
    }

    func testAClickOnThePromptGoesToTheStartOfTheCommand() throws {
        let s = screen()
        bashCommand(s)
        let input = try XCTUnwrap(s.commandInput)
        // "echo aaaa \" (11), a line break, "bbbb \" (6), a line break, "cccc" (4).
        XCTAssertEqual(s.commandMove(to: 0, column: 3, in: input), -23)
        XCTAssertEqual(s.commandMove(to: 0, column: 18, in: input), -18)
        XCTAssertEqual(s.commandMove(to: 2, column: 4, in: input), 0)
    }

    func testAWideCharacterIsOneCharacterInTwoCells() throws {
        let s = screen()
        s.feed("$ echo 中文字 \\\r\nab")
        let input = try XCTUnwrap(s.commandInput)
        XCTAssertEqual(input.firstColumn, 2)
        // "echo " is five cells, then 中 文 字 take two each, so column 9 is 文: six characters into the command. The
        // cursor is after "ab", thirteen characters in: "echo 中文字 \", a line break, and "ab".
        XCTAssertEqual(s.commandMove(to: 0, column: 9, in: input), 6 - 13)
        // The right half of a wide character counts as the character itself.
        XCTAssertEqual(s.commandMove(to: 0, column: 10, in: input), s.commandMove(to: 0, column: 9, in: input))
    }

    func testALongCommandThatWrapsHasNoLineBreakBetweenRows() throws {
        let s = screen(cols: 20)
        s.feed("$ " + String(repeating: "x", count: 30))
        let input = try XCTUnwrap(s.commandInput)
        XCTAssertEqual(input, .init(firstRow: 0, firstColumn: 2, lastRow: 1, marked: false))
        XCTAssertEqual(s.cursorRow, 1)
        XCTAssertEqual(s.cursorCol, 12)
        XCTAssertEqual(s.commandMove(to: 0, column: 12, in: input), -20)
    }

    func testTheContinuationPromptStartsANewCommand() throws {
        let s = screen()
        s.feed("$ echo one \\\r\n> two \\\r\n> three")
        let input = try XCTUnwrap(s.commandInput)
        // The rows above were already sent to the shell, so only the row at the cursor can be edited.
        XCTAssertEqual(input.firstRow, 2)
        XCTAssertEqual(input.firstColumn, 2)
        XCTAssertEqual(input.lastRow, 2)
    }

    func testShellIntegrationMarksWhereThePromptEnds() throws {
        let s = screen()
        s.feed("\u{1b}]133;A\u{07}host % \u{1b}]133;B\u{07}for i in 1 2\r\ndo echo $i\r\ndone")
        let input = try XCTUnwrap(s.commandInput)
        XCTAssertEqual(input, .init(firstRow: 0, firstColumn: 7, lastRow: 2, marked: true))
        XCTAssertEqual(s.commandMove(to: 0, column: 0, in: input), -(12 + 1 + 10 + 1 + 4))
        s.feed("\r\n\u{1b}]133;C\u{07}1\r\n")
        XCTAssertNil(s.commandInput, "nothing to edit while the command runs")
    }

    func testFullScreenProgramsAndMouseReportingAreLeftAlone() {
        let s = screen()
        bashCommand(s)
        s.feed("\u{1b}[?1049h")
        XCTAssertNil(s.commandInput)
        s.feed("\u{1b}[?1049l\u{1b}[?1000h")
        XCTAssertNil(s.commandInput)
    }

    func testAPasswordPromptIsNotACommand() {
        let s = screen()
        s.feed("Password:")
        XCTAssertNil(s.commandInput, "arrow keys typed here would become part of the password")
        s.feed("\r\nsome output\r\n")
        XCTAssertNil(s.commandInput)
    }

    func testARemotePromptInsideAMarkedLocalShell() throws {
        let s = screen()
        s.feed("\u{1b}]133;A\u{07}% \u{1b}]133;B\u{07}ssh host\r\n\u{1b}]133;C\u{07}")
        s.feed("me@host:~$ echo one \\\r\ntwo")
        let input = try XCTUnwrap(s.commandInput)
        XCTAssertEqual(input, .init(firstRow: 1, firstColumn: 11, lastRow: 2, marked: false))
    }

    func testASingleRowCommand() throws {
        let s = screen()
        s.feed("$ ls -la")
        let input = try XCTUnwrap(s.commandInput)
        XCTAssertEqual(input.firstRow, input.lastRow)
        XCTAssertEqual(s.commandMove(to: 0, column: 5, in: input), -3)
    }

    /// Readline (bash 5 with bracketed paste) keeps the line breaks of a pasted command and draws each by filling the
    /// rest of the row with spaces, so the terminal wraps to the next row.
    func testReadlineDrawsALineBreakAsSpacesToTheEndOfTheRow() throws {
        let s = screen()
        s.feed("$ echo aaaa \\" + String(repeating: " ", count: 27) + "bbbb")
        XCTAssertEqual(s.cursorRow, 1)
        let input = try XCTUnwrap(s.commandInput)
        XCTAssertEqual(input, .init(firstRow: 0, firstColumn: 2, lastRow: 1, marked: false))
        // "echo aaaa \\", one line break, and "bbbb": ↑ goes to column 4 of the row above, before the prompt ends.
        XCTAssertEqual(s.commandMove(to: 0, column: 4, in: input), 2 - 16)
        // A click in the spaces goes to the end of the line, before its line break.
        XCTAssertEqual(s.commandMove(to: 0, column: 30, in: input), 11 - 16)
    }
}
