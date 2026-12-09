import Terminal
import XCTest

/// Vim and tmux run as they do in a Gloamux terminal, and the screen shows what they drew: the alternate screen,
/// scrolling regions, inserted and deleted lines, wide characters, status lines, splits, resizing, and the answers to
/// their queries. Each runs with its own home folder and without the user's configuration.
final class ProgramCompatibilityTests: XCTestCase {
    private var home: URL!
    /// tmux's socket goes in a short folder: a socket path has to fit in 104 bytes.
    private var socketFolder = ""

    override func setUpWithError() throws {
        let name = "gloamux-\(UUID().uuidString.prefix(8))"
        home = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        socketFolder = "/tmp/\(name)"
        for folder in [home.path, socketFolder] {
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        }
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: home)
        try? FileManager.default.removeItem(atPath: socketFolder)
    }

    private func program(_ path: String, _ arguments: [String], rows: Int = 24, cols: Int = 80) throws -> ProgramOnScreen {
        guard FileManager.default.isExecutableFile(atPath: path) else { throw XCTSkip("\(path) is not installed") }
        return try ProgramOnScreen(
            path,
            arguments,
            environment: [
                "HOME": home.path,
                "LANG": "en_US.UTF-8",
                "LC_ALL": "en_US.UTF-8",
                "SHELL": "/bin/sh",
                "ENV": "",
                "TMUX": "",
                "TMUX_TMPDIR": socketFolder,
                "VIMINIT": "",
            ],
            directory: home.path,
            rows: rows,
            cols: cols
        )
    }

    // MARK: Vim

    private func vim(_ file: String, rows: Int = 24, cols: Int = 80) throws -> ProgramOnScreen {
        try program("/usr/bin/vim", ["-u", "NONE", "-N", "-i", "NONE", "-n", file], rows: rows, cols: cols)
    }

    func testVimDrawsAFileOnTheAlternateScreenAndRestoresTheShellScreen() throws {
        let lines = (1...100).map { "line \($0)" }
        try lines.joined(separator: "\n").appending("\n").write(
            to: home.appendingPathComponent("lines.txt"),
            atomically: true,
            encoding: .utf8
        )
        let vim = try vim("lines.txt")
        // Vim shows the file's name and size while it reads it, then draws the text.
        XCTAssertTrue(vim.read { $0.lineText(0) == "line 1" && $0.lineText(22) == "line 23" }, vim.text)
        XCTAssertTrue(vim.screen.usingAlternate)

        // Down a page, then a line at a time past the bottom, which scrolls the screen up.
        vim.type("\u{06}")
        vim.wait(for: "line 44")
        vim.type(":1\r")
        XCTAssertTrue(vim.read { $0.lineText(0) == "line 1" }, vim.text)
        vim.type("22j")
        vim.read(for: 0.5)
        vim.type("jjj")
        XCTAssertTrue(vim.read { $0.lineText(22) == "line 26" }, vim.text)
        XCTAssertEqual(vim.screen.lineText(0), "line 4")
        XCTAssertEqual(vim.screen.cursorRow, 22)

        // Deleting a line pulls the rows below it up; putting it back pushes them down.
        vim.type(":1\r")
        XCTAssertTrue(vim.read { $0.lineText(0) == "line 1" }, vim.text)
        vim.type("dd")
        XCTAssertTrue(vim.read { $0.lineText(0) == "line 2" && $0.lineText(22) == "line 24" }, vim.text)
        vim.type("P")
        XCTAssertTrue(vim.read { $0.lineText(0) == "line 1" && $0.lineText(22) == "line 23" }, vim.text)

        vim.type(":q!\r")
        XCTAssertTrue(vim.read { !$0.usingAlternate }, "vim leaves the alternate screen:\n\(vim.text)")
        XCTAssertNil(vim.row(containing: "line 1"), "the shell's screen comes back without vim's text")
    }

    func testVimInsertsWideCharactersAndKeepsTheCursorOnThem() throws {
        let vim = try vim("wide.txt")
        vim.wait(for: "wide.txt")
        XCTAssertTrue(vim.read { $0.lineText(1) == "~" }, vim.text)
        vim.type("iab中文cd\u{1b}")
        XCTAssertTrue(vim.read { $0.lineText(0) == "ab中文cd" }, vim.text)
        let screen = vim.screen
        XCTAssertEqual((0..<8).map { screen.cell(row: 0, col: $0).width }, [1, 1, 2, 0, 2, 0, 1, 1])
        // Escape leaves the cursor on the last character typed; two characters back is on 文.
        XCTAssertEqual(screen.cursorCol, 7)
        vim.type("hh")
        XCTAssertTrue(vim.read { $0.cursorCol == 4 }, "the cursor is on the first cell of 文, column \(screen.cursorCol)")
        vim.type("x")
        XCTAssertTrue(vim.read { $0.lineText(0) == "ab中cd" }, vim.text)
        vim.type(":wq\r")
        XCTAssertTrue(vim.read { !$0.usingAlternate }, vim.text)
        XCTAssertEqual(try String(contentsOf: home.appendingPathComponent("wide.txt"), encoding: .utf8), "ab中cd\n")
    }

    func testVimRedrawsForTheNewSizeWhenTheTerminalIsResized() throws {
        let lines = (1...100).map { "line \($0)" }
        try lines.joined(separator: "\n").appending("\n").write(
            to: home.appendingPathComponent("size.txt"),
            atomically: true,
            encoding: .utf8
        )
        let vim = try vim("size.txt", rows: 24, cols: 80)
        XCTAssertTrue(vim.read { $0.lineText(22) == "line 23" }, vim.text)
        vim.type(":set ruler\r")
        vim.read(for: 0.5)
        vim.resize(rows: 40, cols: 100)
        XCTAssertTrue(vim.read { $0.lineText(38) == "line 39" }, "vim fills the taller screen:\n\(vim.text)")
        vim.type(":echo &lines &columns\r")
        vim.wait(for: "40 100")
        XCTAssertEqual(vim.row(containing: "40 100"), 39, "the message is on the new last row")
        vim.resize(rows: 10, cols: 40)
        vim.type("\u{0c}")
        XCTAssertTrue(vim.read { $0.lineText(8) == "line 9" && $0.lineText(9).isEmpty == false }, vim.text)
        vim.type(":q!\r")
        XCTAssertTrue(vim.read { !$0.usingAlternate }, vim.text)
    }

    // MARK: tmux

    private func tmux(rows: Int = 24, cols: Int = 80) throws -> (ProgramOnScreen, String) {
        let socket = "gloamux-test-\(UUID().uuidString.prefix(8))"
        let tmux = try program(
            "/opt/homebrew/bin/tmux",
            ["-L", socket, "-f", "/dev/null", "new-session", "-s", "gtest", "/bin/sh"],
            rows: rows,
            cols: cols
        )
        addTeardownBlock { [home, socketFolder] in
            let stop = Process()
            stop.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/tmux")
            stop.arguments = ["-L", socket, "kill-server"]
            stop.environment = ["TMUX_TMPDIR": socketFolder, "HOME": home!.path]
            stop.standardError = FileHandle.nullDevice
            try? stop.run()
            stop.waitUntilExit()
        }
        return (tmux, socket)
    }

    func testTmuxDrawsItsStatusLineAndThePane() throws {
        let (tmux, _) = try tmux()
        tmux.wait(for: "[gtest]")
        let screen = tmux.screen
        XCTAssertTrue(screen.usingAlternate)
        XCTAssertEqual(tmux.row(containing: "[gtest]"), 23, "the status line is the last row")
        XCTAssertNotEqual(screen.cell(row: 23, col: 0).style.background, .default, "in tmux's colors")
        tmux.waitForPrompt()
        // 中文 in octal, so only the output has the characters.
        tmux.type("printf 'one\\n\\344\\270\\255\\346\\226\\207 two\\n'\r")
        tmux.wait(for: "中文 two")
        let row = try XCTUnwrap(tmux.row(containing: "中文 two"))
        XCTAssertGreaterThan(row, 0)
        XCTAssertEqual(screen.cell(row: row, col: 0).width, 2)
        XCTAssertEqual(screen.lineText(max(row - 1, 0)), "one")
    }

    func testTmuxSplitsThePaneAndScrollsEachOnItsOwn() throws {
        let (tmux, _) = try tmux()
        tmux.wait(for: "[gtest]")
        tmux.waitForPrompt()
        // Control-B % puts a new pane on the right, with a border between the two.
        tmux.type("\u{02}%")
        XCTAssertTrue(tmux.read { screen in (0..<23).allSatisfy { screen.cell(row: $0, col: 40).character == "│" } }, tmux.text)
        tmux.waitForPrompt()
        // Output that scrolls the right pane leaves the left pane where it was.
        tmux.type("for i in $(seq 1 60); do echo right$i; done\r")
        tmux.wait(for: "right60")
        let screen = tmux.screen
        XCTAssertTrue((0..<23).allSatisfy { !String(screen.lineText($0).prefix(40)).contains("right") }, tmux.text)
        XCTAssertTrue(screen.lineText(0).contains("$"), "the left pane still starts with its prompt:\n\(tmux.text)")
        // Control-B o goes to the left pane, which is drawn without the right one's output.
        tmux.type("\u{02}o")
        tmux.read(for: 0.5)
        tmux.type("echo left-done\r")
        tmux.wait(for: "left-done")
        let row = try XCTUnwrap(tmux.row(containing: "left-done"))
        XCTAssertLessThan(screen.lineText(row).range(of: "left-done")!.lowerBound.utf16Offset(in: screen.lineText(row)), 40)
    }

    func testTmuxFollowsAResizeAndDetachesToTheShellScreen() throws {
        let (tmux, _) = try tmux(rows: 24, cols: 80)
        tmux.wait(for: "[gtest]")
        tmux.waitForPrompt()
        tmux.resize(rows: 30, cols: 100)
        XCTAssertTrue(
            tmux.read { $0.lineText(29).contains("[gtest]") },
            "the status line moves to the new last row:\n\(tmux.text)"
        )
        tmux.type("stty size\r")
        tmux.wait(for: "29 100", "the pane is the screen less the status line")
        tmux.type("\u{02}d")
        tmux.wait(for: "[detached")
        XCTAssertFalse(tmux.screen.usingAlternate)
    }
}
