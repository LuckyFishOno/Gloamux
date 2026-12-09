import Terminal
import XCTest

/// vttest's VT100, VT102 and VT220 screens drawn on a Gloamux terminal, checked against what each page says the
/// screen should show. vttest runs at 24 by 80 with an 80-column limit, so it skips the 132-column pages. It is not
/// part of macOS; the tests are skipped where it is not installed.
final class VTTestTests: XCTestCase {
    private static let path = "/opt/homebrew/bin/vttest"
    private var home: URL!

    override func setUpWithError() throws {
        guard FileManager.default.isExecutableFile(atPath: Self.path) else { throw XCTSkip("vttest is not installed") }
        home = FileManager.default.temporaryDirectory.appendingPathComponent("gloamux-vttest-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let home {
            try? FileManager.default.removeItem(at: home)
        }
    }

    /// vttest at its main menu, with the menu choices in `choices` made.
    private func vttest(_ choices: String...) throws -> ProgramOnScreen {
        let vttest = try ProgramOnScreen(
            Self.path,
            ["24x80.80"],
            environment: ["HOME": home.path, "LANG": "C", "TERM": "xterm-256color"],
            directory: home.path,
            rows: 24,
            cols: 80
        )
        wait(vttest, for: "Enter choice number")
        for choice in choices {
            vttest.type(choice + "\r")
            vttest.read(for: 0.5)
        }
        return vttest
    }

    /// Pushes Return until a finished page shows `text`. A page is finished once it asks for Return or a choice; some
    /// come before the one looked for, and some are drawn twice, once for each width.
    private func next(_ vttest: ProgramOnScreen, to text: String, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<20 {
            vttest.type("\r")
            if vttest.read(for: 4, until: { Self.finished($0, showing: text) }) {
                return
            }
        }
        XCTFail("the page with \(text) did not come up:\n\(vttest.text)", file: file, line: line)
    }

    private func wait(_ vttest: ProgramOnScreen, for text: String, file: StaticString = #filePath, line: UInt = #line) {
        let found = vttest.read { Self.finished($0, showing: text) }
        XCTAssertTrue(found, "the page with \(text) did not come up:\n\(vttest.text)", file: file, line: line)
    }

    private static func finished(_ screen: TerminalScreen, showing text: String) -> Bool {
        let rows = (0..<screen.rows).map { screen.lineText($0) }
        return rows.contains { $0.contains(text) }
            && rows.contains { $0.contains("Push <RETURN>") || $0.contains("Enter choice number") || $0.contains("RETURN key") }
    }

    /// The first row below `row` with text.
    private func text(below row: Int, on screen: TerminalScreen) -> String {
        (row + 1..<screen.rows).lazy.map { screen.lineText($0) }.first { !$0.isEmpty } ?? ""
    }

    private func repeated(_ character: Character, _ count: Int) -> String {
        String(repeating: character, count: count)
    }

    func testCursorMovementsDrawTheFramesAndTheWrappedMargins() throws {
        let vttest = try vttest("1")
        wait(vttest, for: "free position around it")
        let screen = vttest.screen
        // A border of *'s around one of +'s, and a frame of E's in the middle.
        XCTAssertEqual(screen.lineText(0), repeated("*", 80))
        XCTAssertEqual(screen.lineText(23), repeated("*", 80))
        XCTAssertEqual(screen.lineText(1), "*" + repeated("+", 78) + "*")
        XCTAssertEqual(screen.lineText(22), "*" + repeated("+", 78) + "*")
        for row in 2...21 {
            XCTAssertEqual(screen.cell(row: row, col: 0).character, "*", "row \(row)")
            XCTAssertEqual(screen.cell(row: row, col: 1).character, "+", "row \(row)")
            XCTAssertEqual(screen.cell(row: row, col: 78).character, "+", "row \(row)")
            XCTAssertEqual(screen.cell(row: row, col: 79).character, "*", "row \(row)")
        }
        XCTAssertEqual(screen.lineText(8), "*+        " + repeated("E", 60) + "        +*")
        XCTAssertEqual(screen.lineText(15), "*+        " + repeated("E", 60) + "        +*")

        next(vttest, to: "Test of autowrap")
        // Letters I to Z down both margins, from text that wraps and moves with control characters.
        for (offset, letter) in "IJKLMNOPQRSTUVWXYZ".enumerated() {
            XCTAssertEqual(screen.cell(row: 2 + offset, col: 0).character, letter, vttest.text)
            XCTAssertEqual(screen.cell(row: 2 + offset, col: 79).character, Character(letter.lowercased()), vttest.text)
        }

        next(vttest, to: "four identical lines")
        let lines = (0..<24).filter { screen.lineText($0) == "A B C D E F G H I" }
        XCTAssertEqual(lines.count, 4, vttest.text)
        XCTAssertEqual(lines.last.map { $0 - lines[0] }, 3, "on rows one after another:\n\(vttest.text)")

        next(vttest, to: "leading zeros")
        XCTAssertNotNil(vttest.row(containing: "This is a correct sentence"), vttest.text)
        next(vttest, to: "Enter choice number")
    }

    func testScreenFeaturesWrapTabAndSaveTheCursorWithItsStyleAndCharacterSet() throws {
        let vttest = try vttest("2")
        wait(vttest, for: "Test of WRAP AROUND")
        let screen = vttest.screen
        XCTAssertEqual((0...2).map { screen.lineText($0) }, Array(repeating: repeated("*", 80), count: 3), vttest.text)

        // Tab stops set and cleared one by one, then all cleared and set again, give the same line twice.
        next(vttest, to: "Test of TAB setting")
        XCTAssertFalse(screen.lineText(0).isEmpty)
        XCTAssertEqual(screen.lineText(0), screen.lineText(1), vttest.text)

        next(vttest, to: "Origin mode test")
        let origin = try XCTUnwrap(vttest.row(containing: "Origin mode test"))
        XCTAssertEqual(origin, 23, "origin mode puts the line at the bottom of the scrolling region:\n\(vttest.text)")

        next(vttest, to: "SAVE/RESTORE CURSOR")
        XCTAssertEqual((0...3).map { screen.lineText($0) }, Array(repeating: "AAAAA", count: 4), vttest.text)
        let stars = try XCTUnwrap(vttest.row(containing: "stars:"))
        XCTAssertEqual(screen.lineText(stars).components(separatedBy: "**********").count, 6, vttest.text)
        // Each column's style, saved and restored with the cursor, along with the line-drawing character set.
        let columns = [11, 23, 35, 47, 59]
        XCTAssertEqual(columns.map { screen.cell(row: stars, col: $0).style.bold }, [false, true, false, false, false])
        XCTAssertEqual(columns.map { screen.cell(row: stars, col: $0).style.underline }, [false, false, true, false, false])
        XCTAssertEqual(columns.map { screen.cell(row: stars, col: $0).style.blink }, [false, false, false, true, false])
        XCTAssertEqual(columns.map { screen.cell(row: stars, col: $0).style.inverse }, [false, false, false, false, true])
        let lines = try XCTUnwrap(vttest.row(containing: "line:"))
        XCTAssertEqual(screen.lineText(lines).components(separatedBy: repeated("─", 10)).count, 6, vttest.text)
        let diamonds = try XCTUnwrap(vttest.row(containing: "diamonds:"))
        XCTAssertEqual(screen.lineText(diamonds).components(separatedBy: repeated("◆", 10)).count, 6, vttest.text)
        next(vttest, to: "Enter choice number")
    }

    func testVT100CharacterSetsMapInG0AndG1() throws {
        let vttest = try vttest("3", "8")
        wait(vttest, for: "These are the installed character sets")
        let graphics = "◆▒␉␌␍␊°±␤␋┘┐┌└┼⎺⎻─⎼⎽├┤┴┬│≤≥π≠£·"
        let rows = (0..<24).map { vttest.screen.lineText($0) }
        XCTAssertEqual(rows.filter { $0.contains(graphics) }.count, 1, vttest.text)
        XCTAssertEqual(rows.first { $0.contains(graphics) }?.components(separatedBy: graphics).count, 3, "as G0 and as G1")
        let british = try XCTUnwrap(rows.firstIndex { $0.hasPrefix("Character set A (British)") })
        XCTAssertEqual(rows[british + 1].components(separatedBy: "!\"£$%").count, 3, vttest.text)
        let ascii = try XCTUnwrap(rows.firstIndex { $0.hasPrefix("Character set B (US ASCII)") })
        XCTAssertEqual(rows[ascii + 1].components(separatedBy: "!\"#$%").count, 3, vttest.text)
    }

    func testReportsAnswerAsVttestExpects() throws {
        let vttest = try vttest("6")
        vttest.type("3\r")
        wait(vttest, for: "Push <RETURN>")
        XCTAssertNotNil(vttest.row(containing: "\"TERMINAL OK\""), vttest.text)
        XCTAssertEqual((0..<24).filter { vttest.screen.lineText($0).hasSuffix("R  -- OK") }.count, 2, vttest.text)

        for (choice, answer) in [("5", "Pv=10, firmware version 1.0"), ("6", "0 0 0 0 0 0 0 0 <27> \\  ok")] {
            next(vttest, to: "Enter choice number")
            vttest.type(choice + "\r")
            wait(vttest, for: "Push <RETURN>")
            XCTAssertNotNil(vttest.row(containing: answer), vttest.text)
        }

        next(vttest, to: "Enter choice number")
        vttest.type("7\r")
        wait(vttest, for: "argument 1")
        vttest.read(for: 1)
        XCTAssertEqual((0..<24).filter { vttest.screen.lineText($0).hasSuffix("x  -- OK") }.count, 2, vttest.text)

        // In newline mode Return sends a line feed after the carriage return, as Gloamux's Return key does.
        next(vttest, to: "Enter choice number")
        vttest.type("2\r")
        wait(vttest, for: "NewLine mode set")
        XCTAssertTrue(vttest.screen.newlineMode)
        vttest.type("\r\n")
        wait(vttest, for: "NewLine mode reset")
        XCTAssertFalse(vttest.screen.newlineMode)
        vttest.type("\r")
        wait(vttest, for: "Push <RETURN>")
        XCTAssertNil(vttest.row(containing: "Not expected"), vttest.text)
    }

    func testVT102InsertsAndDeletesLinesAndCharacters() throws {
        let vttest = try vttest("8")
        wait(vttest, for: "Screen accordion test")
        let screen = vttest.screen
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWX")
        for row in 0..<24 where row != 3 {
            XCTAssertEqual(screen.lineText(row), repeated(letters[row], 80), vttest.text)
        }

        next(vttest, to: "Top line: A's")
        XCTAssertEqual(screen.lineText(0), repeated("A", 80))
        XCTAssertEqual(screen.lineText(23), repeated("X", 80))
        XCTAssertTrue((2...22).allSatisfy { screen.lineText($0).isEmpty }, vttest.text)

        next(vttest, to: "Test of 'Insert Mode'")
        XCTAssertEqual(screen.lineText(0), "A" + repeated("*", 78) + "B")
        next(vttest, to: "Test of 'Delete Character'")
        XCTAssertEqual(screen.lineText(0), "AB")

        // Deleting one more character from each row leaves the right column staggered.
        next(vttest, to: "should be staggered")
        for row in 0..<24 where ![3, 4].contains(row) {
            XCTAssertEqual(screen.lineText(row), repeated(letters[row], 79 - row), vttest.text)
        }

        next(vttest, to: "ANSI 'Insert Character'")
        let rows = (0..<24).filter { screen.lineText($0) == "  A B C D E F G H I J K L M N O P Q R S T U V W X Y Z" }
        XCTAssertEqual(rows.count, 2, vttest.text)
    }

    func testResetToInitialStateClearsTheScreen() throws {
        let vttest = try vttest("10")
        vttest.type("1\r")
        wait(vttest, for: "will now be RESET")
        vttest.type("\r")
        XCTAssertTrue(vttest.read { screen in (0..<screen.rows).allSatisfy { screen.lineText($0).isEmpty } }, vttest.text)
        XCTAssertEqual(vttest.screen.cursorRow, 0)

        // A soft reset keeps the screen's text.
        next(vttest, to: "Enter choice number")
        vttest.type("3\r")
        wait(vttest, for: "will now soft-reset")
        vttest.type("\r")
        vttest.read(for: 1)
        XCTAssertNotNil(vttest.row(containing: "will now soft-reset"), vttest.text)
    }

    func testXtermCursorAndScrollingControls() throws {
        let vttest = try vttest("11", "5")
        // HPA draws a box of *'s.
        vttest.type("1\r")
        wait(vttest, for: "Character-Position-Absolute")
        let screen = vttest.screen
        let box = repeated("*", 40)
        let top = try XCTUnwrap(vttest.row(containing: box))
        XCTAssertEqual(screen.lineText(top + 12), repeated(" ", 19) + box, vttest.text)
        XCTAssertTrue((top + 1..<top + 12)
            .allSatisfy { screen.lineText($0) == repeated(" ", 19) + "*" + repeated(" ", 38) + "*" })

        // CHT lines match the normal tab line.
        next(vttest, to: "Enter choice number")
        vttest.type("4\r")
        wait(vttest, for: "Cursor-Horizontal-Index")
        let normal = text(below: try XCTUnwrap(vttest.row(containing: "Normal tabs:")), on: screen)
        XCTAssertEqual(normal.filter { $0 == "*" }.count, 10, vttest.text)
        XCTAssertEqual(text(below: try XCTUnwrap(vttest.row(containing: "CHT with param == 1:")), on: screen), normal)
        XCTAssertEqual(
            text(below: try XCTUnwrap(vttest.row(containing: "CHT with param != 1:")), on: screen),
            normal.replacingOccurrences(of: "*", with: "+")
        )

        // REP repeats only the character just written, making a diagonal of ++ down to the row of *'s.
        next(vttest, to: "Enter choice number")
        vttest.type("0\r")
        vttest.read(for: 0.5)
        vttest.type("7\r")
        vttest.read(for: 0.5)
        vttest.type("2\r")
        wait(vttest, for: "Test Repeat (REP)")
        for row in 0..<17 {
            XCTAssertEqual(screen.lineText(row), repeated(" ", row + 1) + "++", vttest.text)
        }
        XCTAssertEqual(screen.lineText(17), repeated("*", 18) + "++" + repeated("*", 60), vttest.text)

        // SL and SR move the screen's columns, leaving a centred column of *'s.
        for (choice, title) in [("4", "Scroll-Left (SL)"), ("5", "Scroll-Right (SR)")] {
            next(vttest, to: "Enter choice number")
            vttest.type(choice + "\r")
            wait(vttest, for: title)
            XCTAssertTrue((0..<20).allSatisfy { screen.lineText($0) == self.repeated(" ", 39) + "*" }, vttest.text)
        }
    }
}
