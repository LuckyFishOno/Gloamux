@testable import App
import AppKit
import Terminal
import XCTest

/// The terminal view's input method composition, find, mouse reports, and cursor, in a real window.
@MainActor
final class TerminalViewBehaviorTests: XCTestCase {
    private func makeTerminal(lines: [String], rows: Int) -> (NSWindow, TerminalTextView, TerminalScreen) {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        addTeardownBlock { window.close() }
        let scroll = TerminalScrollView(frame: window.contentView!.bounds)
        let view = TerminalTextView(frame: scroll.bounds)
        view.textContainerInset = NSSize(width: 18, height: 16)
        view.textContainer?.widthTracksTextView = false
        view.textContainer?.containerSize = NSSize(width: 100000, height: CGFloat.greatestFiniteMagnitude)
        scroll.documentView = view
        window.contentView?.addSubview(scroll)
        var options = TerminalOptions()
        options.rows = rows
        options.cols = 40
        let screen = TerminalScreen(options: options)
        view.screen = screen
        view.inputEnabled = true
        var renderer = TerminalLineRenderer(background: .black, foreground: .white, ansi: Array(
            repeating: .gray,
            count: 16
        )) { _, fallback, _ in fallback }
        let rendered = lines.map { text -> NSAttributedString in
            var cells = Array(repeating: Cell.blank, count: 40)
            for (index, character) in text.enumerated() { cells[index].character = character }
            return renderer.line(cells, cursorColumn: nil, cursorColor: nil)
        }
        view.showTerminalLines(rendered, dropped: 0, firstChanged: 0, cursorLine: lines.count - 1, cursorColumnOffset: 2)
        window.makeFirstResponder(view)
        return (window, view, screen)
    }

    func testCompositionStaysOutOfTheTranscriptAndKeepsReturn() throws {
        let (_, view, _) = makeTerminal(lines: ["$ "], rows: 1)
        var sent: [UInt8] = []
        view.input = { sent += $0 }
        let before = view.string
        view.setMarkedText(
            "ㄓㄨㄥ",
            selectedRange: NSRange(location: 3, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        XCTAssertTrue(view.hasMarkedText())
        XCTAssertEqual(view.markedRange().length, 3)
        XCTAssertEqual(view.string, before, "composition is drawn over the terminal, not typed into it")
        XCTAssertFalse(view.firstRect(forCharacterRange: view.markedRange(), actualRange: nil).isEmpty)
        // Return belongs to the input method while it composes.
        let enter = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "\r",
            charactersIgnoringModifiers: "\r",
            isARepeat: false,
            keyCode: 36
        ))
        view.keyDown(with: enter)
        XCTAssertFalse(sent.contains(13))
        view.insertText("中", replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertFalse(view.hasMarkedText())
        XCTAssertEqual(String(decoding: sent, as: UTF8.self), "中")
        view.keyDown(with: enter)
        XCTAssertEqual(sent.last, 13)
    }

    func testTheScreenStaysInViewBelowTheScrollbackAndTypingReturnsToIt() throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        addTeardownBlock { window.close() }
        let scroll = TerminalScrollView(frame: window.contentView!.bounds)
        scroll.hasVerticalScroller = true
        let view = TerminalTextView(frame: scroll.bounds)
        view.textContainerInset = NSSize(width: 18, height: 0)
        view.textContainer?.widthTracksTextView = false
        view.textContainer?.containerSize = NSSize(width: 100000, height: CGFloat.greatestFiniteMagnitude)
        scroll.documentView = view
        window.contentView?.addSubview(scroll)
        let lineHeight = view.fonts.lineHeight
        scroll.lineHeight = lineHeight
        let clip = scroll.contentView
        let above = scroll.isFlipped ? clip.frame.minY - scroll.bounds.minY : scroll.bounds.maxY - clip.frame.maxY
        let below = scroll.isFlipped ? scroll.bounds.maxY - clip.frame.maxY : clip.frame.minY - scroll.bounds.minY
        XCTAssertEqual(
            above,
            TerminalScrollView.padding,
            "The padding above is outside the scrolling area, and no more than that."
        )
        XCTAssertGreaterThanOrEqual(below, TerminalScrollView.padding, "Below it gets what is left over.")
        XCTAssertEqual(
            (clip.frame.height / lineHeight).truncatingRemainder(dividingBy: 1),
            0,
            accuracy: 0.001,
            "It is a whole number of lines tall."
        )
        var prompt = TerminalLineRenderer(background: .black, foreground: .white, ansi: Array(
            repeating: .gray,
            count: 16
        )) { _, fallback, _ in fallback }
        var cells = Array(repeating: Cell.blank, count: 40)
        for (index, character) in "$ ".enumerated() { cells[index].character = character }
        view.showTerminalLines(
            [prompt.line(cells, cursorColumn: nil, cursorColor: nil)],
            dropped: 0,
            firstChanged: 0,
            cursorLine: 0,
            cursorColumnOffset: 2
        )
        view.scrollToScreen()
        XCTAssertEqual(clip.bounds.minY, 0, "A short screen stays at the top, its first line whole.")
        let rows = Int(clip.bounds.height / lineHeight)
        var renderer = TerminalLineRenderer(background: .black, foreground: .white, ansi: Array(
            repeating: .gray,
            count: 16
        )) { _, fallback, _ in fallback }
        let lines = (0..<(200 + rows)).map { number -> NSAttributedString in
            var cells = Array(repeating: Cell.blank, count: 40)
            for (index, character) in "line \(number)".enumerated() { cells[index].character = character }
            return renderer.line(cells, cursorColumn: nil, cursorColor: nil)
        }
        // A program such as top leaves the cursor on the screen's first row.
        view.showTerminalLines(lines, dropped: 0, firstChanged: 0, cursorLine: 200, cursorColumnOffset: 0)
        window.makeFirstResponder(view)
        view.inputEnabled = true
        var sent: [UInt8] = []
        view.input = { sent += $0 }

        view.scrollToScreen()
        XCTAssertEqual(
            clip.bounds.minY,
            CGFloat(200) * lineHeight,
            accuracy: 1,
            "The screen's first row is at the top; no scrollback line shows above it."
        )
        XCTAssertEqual(
            clip.bounds.maxY,
            CGFloat(200 + rows) * lineHeight,
            accuracy: 1,
            "And its last row is whole at the bottom."
        )

        XCTAssertTrue(view.showsScreenBottom, "At the bottom, new output is followed, even with text selected")
        view.setSelectedRange(NSRange(location: 0, length: 4))
        XCTAssertTrue(view.showsScreenBottom)
        clip.scroll(to: NSPoint(x: 0, y: CGFloat(200) * lineHeight - lineHeight * 3))
        scroll.reflectScrolledClipView(clip)
        XCTAssertFalse(view.showsScreenBottom, "Scrolled up a few lines, the view stays where it is")

        // Scrolled up into the scrollback, with text selected, Return still brings the screen back.
        clip.scroll(to: NSPoint(x: 0, y: 0))
        scroll.reflectScrolledClipView(clip)
        view.setSelectedRange(NSRange(location: 0, length: 4))
        let enter = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "\r",
            charactersIgnoringModifiers: "\r",
            isARepeat: false,
            keyCode: 36
        ))
        view.keyDown(with: enter)
        XCTAssertEqual(sent, [13])
        XCTAssertEqual(clip.bounds.minY, CGFloat(200) * lineHeight, accuracy: 1)
        XCTAssertTrue(view.followsNextUpdate, "The output that answers the key is followed too.")
    }

    func testAssistiveTextIsTypedInsteadOfEditingTheTranscript() {
        let (_, view, _) = makeTerminal(lines: ["$ ls", "file"], rows: 2)
        var sent: [UInt8] = []
        view.input = { sent += $0 }
        let before = view.string
        view.setSelectedRange(NSRange(location: 0, length: 4))
        view.setAccessibilitySelectedText("echo hi\n")
        view.setAccessibilityValue("replaced")
        XCTAssertEqual(view.string, before, "The transcript is the remote program's")
        XCTAssertEqual(String(decoding: sent, as: UTF8.self), "echo hi\n")
    }

    func testFindNextAfterSameLengthEditRebuildsTheMatches() {
        let (_, view, _) = makeTerminal(lines: ["hit xxx hit"], rows: 1)
        let search = TerminalSearch(query: "hit")
        XCTAssertEqual(view.find(search, mode: .latest).total, 2)
        view.textStorage?.replaceCharacters(in: NSRange(location: 0, length: 3), with: "xxx")
        XCTAssertEqual(view.find(search, mode: .next).total, 1)
        XCTAssertEqual(view.findMatches.first?.location, 8)
    }

    func testFindHighlightsMatchesAndSteps() {
        let (_, view, _) = makeTerminal(lines: ["error one", "ok", "Error two", "error three"], rows: 4)
        var status = view.find(TerminalSearch(query: "error"), mode: .latest)
        XCTAssertEqual(status, TerminalSearchStatus(current: 3, total: 3))
        XCTAssertTrue(view.hasFindResult)
        XCTAssertNotNil(view.layoutManager?.temporaryAttribute(.backgroundColor, atCharacterIndex: 0, effectiveRange: nil))
        status = view.find(TerminalSearch(query: "error"), mode: .previous)
        XCTAssertEqual(status.current, 2)
        status = view.find(TerminalSearch(query: "error"), mode: .next)
        XCTAssertEqual(status.current, 3)
        status = view.find(TerminalSearch(query: "error"), mode: .next)
        XCTAssertEqual(status.current, 1, "Find Next wraps to the top")
        XCTAssertEqual(view.find(TerminalSearch(query: "error", caseSensitive: true), mode: .latest).total, 2)
        XCTAssertEqual(view.find(TerminalSearch(query: "e(rr|x)or (one|two)", regex: true), mode: .latest).total, 2)
        XCTAssertEqual(view.find(TerminalSearch(query: "(", regex: true), mode: .latest), TerminalSearchStatus(invalid: true))
        XCTAssertEqual(
            view.find(TerminalSearch(query: "(", regex: false), mode: .latest).total,
            0,
            "literal text is not a pattern"
        )
        view.find(TerminalSearch(query: "one"), mode: .latest)
        view.clearFind()
        XCTAssertFalse(view.hasFindResult)
        XCTAssertNil(view.layoutManager?.temporaryAttribute(.backgroundColor, atCharacterIndex: 0, effectiveRange: nil))
    }

    func testMouseGoesToTheProgramOnlyWhenItAsks() throws {
        let (window, view, screen) = makeTerminal(lines: ["abcdef", "ghijkl"], rows: 2)
        var replies: [String] = []
        view.reply = { replies.append(String(decoding: $0, as: UTF8.self)) }
        window.layoutIfNeeded()
        view.layoutManager?.ensureLayout(for: view.textContainer!)
        // The middle of "j": row 1, column 3. Each row holds all 40 cells and a line break.
        let manager = try XCTUnwrap(view.layoutManager)
        let glyph = manager.glyphRange(forCharacterRange: NSRange(location: 41 + 3, length: 1), actualCharacterRange: nil)
        var rect = manager.boundingRect(forGlyphRange: glyph, in: view.textContainer!)
        rect = rect.offsetBy(dx: view.textContainerOrigin.x, dy: view.textContainerOrigin.y)
        let point = view.convert(NSPoint(x: rect.midX, y: rect.midY), to: nil)
        func event(_ type: NSEvent.EventType, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
            NSEvent.mouseEvent(
                with: type,
                location: point,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: 1,
                pressure: 1
            )!
        }
        // Clicks that select text run AppKit's own tracking loop, so only the decision is checked for them.
        XCTAssertFalse(view.sendsMouse(event(.leftMouseDown)), "without a request, clicks select text")

        screen.feed("\u{1b}[?1000h\u{1b}[?1006h")
        view.mouseDown(with: event(.leftMouseDown))
        view.mouseUp(with: event(.leftMouseUp))
        XCTAssertEqual(replies, ["\u{1b}[<0;4;2M", "\u{1b}[<0;4;2m"])
        XCTAssertFalse(
            view.sendsMouse(event(.leftMouseDown, .option)),
            "Option selects text even while a program takes the mouse"
        )
        view.reportsMouse = false
        XCTAssertFalse(view.sendsMouse(event(.leftMouseDown)), "the setting turns reporting off")
    }

    func testCursorSitsOnItsCellAndFollowsFocus() {
        let (window, view, _) = makeTerminal(lines: ["$ ls"], rows: 1)
        view.updateCursor(shape: .bar, blinks: false, color: .green, visible: true, background: .black)
        let cursor = view.subviews.compactMap { $0 as? TerminalCursorView }.first
        XCTAssertNotNil(cursor)
        XCTAssertEqual(cursor?.shape, .bar)
        XCTAssertFalse(cursor?.isHidden ?? true)
        XCTAssertGreaterThan(cursor?.frame.minX ?? 0, view.textContainerOrigin.x, "column 2 is right of the first cell")
        XCTAssertEqual(cursor?.focused, window.isKeyWindow)
        view.updateCursor(shape: .block, blinks: true, color: .green, visible: false, background: .black)
        XCTAssertTrue(cursor?.isHidden ?? false)
    }

    func testCursorUsesTheLaidOutRowWithNonContiguousLayout() throws {
        let (_, view, _) = makeTerminal(lines: ["Welcome", "$ "] + Array(repeating: "", count: 48), rows: 50)
        let manager = try XCTUnwrap(view.layoutManager)
        let container = try XCTUnwrap(view.textContainer)
        manager.allowsNonContiguousLayout = true
        view.showTerminalLines([], startingAt: 50, dropped: 0, firstChanged: 50, cursorLine: 1, cursorColumnOffset: 2)
        view.updateCursor(shape: .block, blinks: false, color: .green, visible: true, background: .black)
        let cursor = try XCTUnwrap(view.subviews.compactMap { $0 as? TerminalCursorView }.first)
        let before = cursor.frame
        manager.ensureLayout(for: container)
        view.updateCursor(shape: .block, blinks: false, color: .green, visible: true, background: .black)
        XCTAssertEqual(before, cursor.frame, "Laying out the rest of the screen must not move the cursor")
    }

    func testFocusReportsWhenAsked() {
        let (window, view, screen) = makeTerminal(lines: ["$ "], rows: 1)
        var replies: [String] = []
        view.reply = { replies.append(String(decoding: $0, as: UTF8.self)) }
        window.makeFirstResponder(nil)
        window.makeFirstResponder(view)
        XCTAssertEqual(replies, [])
        screen.feed("\u{1b}[?1004h")
        window.makeFirstResponder(nil)
        window.makeFirstResponder(view)
        XCTAssertEqual(replies, ["\u{1b}[O", "\u{1b}[I"])
    }
}
