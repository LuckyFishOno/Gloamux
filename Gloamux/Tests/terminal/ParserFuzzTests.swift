import Terminal
import XCTest

/// A small generator with a fixed seed, so a failure can be run again exactly.
private struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Output made of the pieces a terminal meets: text in several scripts and widths, controls, escape sequences with
/// odd and oversized parameters, unfinished sequences, strings (OSC, DCS, APC) cut short, and bytes that are not UTF-8.
private struct NoiseWriter {
    var random: SplitMix64

    private static let texts = ["hello ", "a", "中文", "한글", "e\u{301}", "👍🏽", "🇹🇼", "\u{200b}", "ｱ", "─│┌", "\t", "  "]
    private static let finals = Array("@ABCDEFGHIJKLMPSTXZ`abcdefghlmnpqrstuxz{|}~").map { UInt8($0.asciiValue!) }
    private static let modes = [1, 3, 6, 7, 12, 25, 47, 66, 69, 1000, 1002, 1004, 1006, 1047, 1048, 1049, 2004, 2026]

    mutating func number() -> Int {
        switch Int.random(in: 0..<10, using: &random) {
        case 0: Int.random(in: 0...65535, using: &random)
        case 1: [0, 1, 255, 256, 32767, 65536, 2_147_483_647, 99_999_999_999].randomElement(using: &random)!
        default: Int.random(in: 0...120, using: &random)
        }
    }

    mutating func parameters() -> String {
        (0..<Int.random(in: 0...5, using: &random)).map { _ in
            let value = Bool.random(using: &random) ? String(number()) : ""
            return Bool.random(using: &random) && Int.random(in: 0..<6, using: &random) == 0
                ? value + ":" + String(number())
                : value
        }.joined(separator: ";")
    }

    mutating func piece() -> [UInt8] {
        switch Int.random(in: 0..<20, using: &random) {
        case 0...5:
            return Array(Self.texts.randomElement(using: &random)!.utf8)
        case 6:
            return [[0x07, 0x08, 0x0A, 0x0D, 0x0B, 0x0C, 0x0E, 0x0F, 0x00, 0x7F, 0x85].randomElement(using: &random)!]
        case 7,
             8:
            let marker = ["", "", "?", ">", "=", "<"].randomElement(using: &random)!
            let intermediate = Int.random(in: 0..<8, using: &random) == 0
                ? [" ", "!", "\"", "$", "'"].randomElement(using: &random)!
                : ""
            return Array("\u{1b}[\(marker)\(parameters())\(intermediate)".utf8) + [Self.finals.randomElement(using: &random)!]
        case 9:
            let mode = Self.modes.randomElement(using: &random)!
            return Array("\u{1b}[?\(mode)\(Bool.random(using: &random) ? "h" : "l")".utf8)
        case 10:
            let top = Int.random(in: 0...30, using: &random), bottom = Int.random(in: 0...30, using: &random)
            return Array((Bool.random(using: &random) ? "\u{1b}[\(top);\(bottom)r" : "\u{1b}[\(top);\(bottom)s").utf8)
        case 11:
            return Array([
                "\u{1b}7",
                "\u{1b}8",
                "\u{1b}D",
                "\u{1b}E",
                "\u{1b}M",
                "\u{1b}H",
                "\u{1b}=",
                "\u{1b}>",
                "\u{1b}(0",
                "\u{1b}(B",
                "\u{1b}#8",
                "\u{1b}#3",
                "\u{1b}#6",
                "\u{1b}%G",
                "\u{1b}",
            ].randomElement(using: &random)!.utf8)
        case 12:
            let body = [
                "0;title \(number())",
                "2;中文",
                "7;file://host/tmp",
                "8;;https://example.com/",
                "8;;",
                "52;c;aGVsbG8=",
                "133;A",
                "133;B",
                "133;C",
                "133;D;\(number())",
                "4;1;rgb:ff/00/00",
                "10;?",
                "1337;SetMark",
                "\(number());\(parameters())",
            ].randomElement(using: &random)!
            let end = ["\u{07}", "\u{1b}\\", "", "\u{9c}"].randomElement(using: &random)!
            return Array("\u{1b}]\(body)\(end)".utf8)
        case 13:
            let body = ["q\"1;1;4;4#0;2;100;0;0#0~~@@-", "$q m", "+q544e", "1;2|", "\(parameters())q#1!\(number())~"]
                .randomElement(using: &random)!
            return Array("\u{1b}P\(body)\(Bool.random(using: &random) ? "\u{1b}\\" : "")".utf8)
        case 14:
            let body = ["Ga=T,f=24,s=1,v=1;AAAA", "Ga=p,i=\(number())", "Ga=d", "Gf=100,m=1;iVBORw0KGgo", "G\(parameters())"]
                .randomElement(using: &random)!
            return Array("\u{1b}_\(body)\(Bool.random(using: &random) ? "\u{1b}\\" : "")".utf8)
        case 15:
            return (0..<Int.random(in: 1...4, using: &random)).map { _ in UInt8.random(in: 0x80...0xFF, using: &random) }
        case 16:
            return Array("\u{1b}[\(number());\(number())H".utf8)
        case 17:
            return Array(
                "\u{1b}[\(["", "1", "2", "3"].randomElement(using: &random)!)\(["J", "K", "X", "@", "P", "L", "M"].randomElement(using: &random)!)"
                    .utf8
            )
        case 18:
            return Array("\u{1b}[\(number())b".utf8)
        default:
            return Array(String(repeating: "x", count: Int.random(in: 1...200, using: &random)).utf8)
        }
    }

    mutating func output(pieces: Int) -> [UInt8] {
        (0..<pieces).flatMap { _ in piece() }
    }
}

/// Everything a program's output can change that the display shows, to compare two screens.
private struct Snapshot: Equatable {
    var rows: [[Cell]]
    var scrollback: [[Cell]]
    var cursor: [Int]
    var flags: [Bool]
    var title: String

    init(_ screen: TerminalScreen) {
        rows = (0..<screen.rows).map { row in (0..<screen.cols).map { screen.cell(row: row, col: $0) } }
        scrollback = screen.scrollback
        cursor = [screen.cursorRow, screen.cursorCol]
        flags = [
            screen.usingAlternate,
            screen.cursorVisible,
            screen.cursorAtRowEnd,
            screen.applicationCursorKeys,
            screen.bracketedPaste,
        ]
        title = screen.title
    }
}

/// Random output, generated from fixed seeds, must never crash or hang the parser or leave the screen in a state the
/// display cannot draw, and output must mean the same whether it arrives at once or in pieces.
final class ParserFuzzTests: XCTestCase {
    private func screen(rows: Int = 24, cols: Int = 80, scrollback: Int = 200) -> TerminalScreen {
        var options = TerminalOptions()
        options.rows = rows
        options.cols = cols
        options.scrollbackSize = scrollback
        return TerminalScreen(options: options)
    }

    /// The screen is one the display can draw: the cursor on it, every row as wide as the screen, both halves of each
    /// wide character together, and the scrollback within its limit.
    private func check(
        _ screen: TerminalScreen,
        _ context: @autoclosure () -> String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(
            (0..<screen.rows).contains(screen.cursorRow),
            "cursor row \(screen.cursorRow), \(context())",
            file: file,
            line: line
        )
        XCTAssertTrue(
            (0..<screen.cols).contains(screen.cursorCol),
            "cursor column \(screen.cursorCol), \(context())",
            file: file,
            line: line
        )
        XCTAssertLessThanOrEqual(screen.scrollback.count, screen.options.scrollbackSize, context(), file: file, line: line)
        for (index, cells) in screen.scrollback.enumerated() where cells.isEmpty {
            XCTFail("empty scrollback line \(index), \(context())", file: file, line: line)
        }
        for row in 0..<screen.rows {
            for column in 0..<screen.cols {
                let cell = screen.cell(row: row, col: column)
                if cell.width == 2 {
                    let next = column + 1 < screen.cols ? screen.cell(row: row, col: column + 1).width : 0
                    if next != 0 {
                        return XCTFail(
                            "wide character without its right half at \(row),\(column), \(context())",
                            file: file,
                            line: line
                        )
                    }
                } else if cell.width == 0 {
                    if column == 0 || screen.cell(row: row, col: column - 1).width != 2 {
                        return XCTFail(
                            "right half without its character at \(row),\(column), \(context())",
                            file: file,
                            line: line
                        )
                    }
                }
            }
        }
    }

    func testRandomOutputLeavesAScreenTheDisplayCanDraw() {
        for seed in 1...300 as ClosedRange<UInt64> {
            var writer = NoiseWriter(random: SplitMix64(state: seed))
            let s = screen(
                rows: Int.random(in: 1...30, using: &writer.random),
                cols: Int.random(in: 1...100, using: &writer.random)
            )
            let started = Date()
            for round in 0..<8 {
                s.feed(writer.output(pieces: 60))
                _ = s.takeEvents()
                check(s, "seed \(seed), round \(round)")
            }
            XCTAssertLessThan(Date().timeIntervalSince(started), 2, "seed \(seed) took too long")
        }
    }

    func testOutputMeansTheSameInOnePieceOrMany() {
        for seed in 1...200 as ClosedRange<UInt64> {
            var writer = NoiseWriter(random: SplitMix64(state: seed &* 7919))
            let bytes = writer.output(pieces: 300)
            let whole = screen(), parts = screen()
            whole.feed(bytes)
            var index = 0
            while index < bytes.count {
                let size = Int.random(in: 1...12, using: &writer.random)
                parts.feed(Array(bytes[index..<min(index + size, bytes.count)]))
                index += size
            }
            XCTAssertEqual(Snapshot(whole), Snapshot(parts), "seed \(seed &* 7919)")
            XCTAssertEqual(whole.takeEvents(), parts.takeEvents(), "seed \(seed &* 7919)")
        }
    }

    func testResizingBetweenRandomOutputKeepsTheScreenDrawable() {
        for seed in 1...150 as ClosedRange<UInt64> {
            var writer = NoiseWriter(random: SplitMix64(state: seed &+ 100_000))
            let s = screen()
            for round in 0..<10 {
                s.feed(writer.output(pieces: 40))
                s.resize(
                    rows: Int.random(in: 1...40, using: &writer.random),
                    cols: Int.random(in: 1...120, using: &writer.random)
                )
                _ = s.takeEvents()
                check(s, "seed \(seed &+ 100_000), round \(round)")
            }
        }
    }

    func testAResetAfterRandomOutputGivesAFreshScreen() {
        let fresh = Snapshot(screen())
        for seed in 1...100 as ClosedRange<UInt64> {
            var writer = NoiseWriter(random: SplitMix64(state: seed &+ 200_000))
            let s = screen()
            s.feed(writer.output(pieces: 200))
            // End any string or sequence left open, then reset (RIS).
            s.feed(Array("\u{18}\u{1b}\\\u{1b}c".utf8))
            var snapshot = Snapshot(s)
            snapshot.scrollback = []
            snapshot.title = ""
            XCTAssertEqual(snapshot, fresh, "seed \(seed &+ 200_000)")
            s.feed(Array("ok".utf8))
            XCTAssertEqual(s.lineText(0), "ok", "seed \(seed &+ 200_000)")
        }
    }

    // MARK: Found by the tests above

    func testAMarkThatCannotJoinThePreviousCharacterIsDropped() {
        let s = screen()
        // A zero-width space after a letter is a character of its own, not part of the letter; it used to crash.
        s.feed(Array("a\u{200b}b".utf8))
        XCTAssertEqual(s.lineText(0), "ab")
        // A combining mark after a wide character joins it, not its right half.
        s.feed(Array("\r\n中\u{301}".utf8))
        XCTAssertEqual(s.cell(row: 1, col: 0).character, "中\u{301}")
        XCTAssertEqual(s.cell(row: 1, col: 1).width, 0)
    }

    func testInsertingOrErasingHalfAWideCharacterBlanksTheOtherHalf() {
        for sequence in ["\u{1b}[@", "\u{1b}[P", "\u{1b}[X", "\u{1b}[K", "\u{1b}[1K", "\u{1b}[J", "\u{1b}[4hx"] {
            let s = screen(cols: 10)
            // The cursor on the right half of 中.
            s.feed(Array("中文\r\u{1b}[C\(sequence)".utf8))
            XCTAssertEqual(s.cell(row: 0, col: 0).width, 1, "\(sequence.debugDescription): the left half is blanked")
            XCTAssertEqual(s.cell(row: 0, col: 0).character, " ", sequence.debugDescription)
            check(s, sequence.debugDescription)
        }
        // A wide character pushed against the right edge is blanked rather than cut.
        let s = screen(cols: 3)
        s.feed(Array("a中\r\u{1b}[@".utf8))
        XCTAssertEqual(s.lineText(0), " a")
        check(s, "insert at the edge")
    }

    func testAControlInTheMiddleOfAUTF8CharacterEndsIt() {
        let s = screen()
        s.feed([0xE4, 0xB8] + Array("\u{1b}[1mok".utf8))
        XCTAssertEqual(s.lineText(0), "\u{FFFD}ok", "the broken character is shown where it was cut, once")
        s.feed([0xE4] + Array("\u{1b}c".utf8))
        s.feed(Array("ok".utf8))
        XCTAssertEqual(s.lineText(0), "ok", "a reset leaves nothing of it behind")
    }
}
