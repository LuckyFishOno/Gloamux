@testable import App
import AppKit
import XCTest

@MainActor
final class PastePreviewTests: XCTestCase {
    func testSheetKeepsPreviewTextInsideTheEditor() async throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.orderBack(nil)

        let shortLines = "first line\nsecond line\n  indented line\n"
        let text = shortLines + String(repeating: "long-line-", count: 20)
        PastePreview.confirm(text, in: window) { _ in XCTFail("The preview was cancelled") }
        let sheet = try XCTUnwrap(window.attachedSheet)
        defer { window.endSheet(sheet, returnCode: .alertSecondButtonReturn) }
        sheet.contentView?.layoutSubtreeIfNeeded()
        sheet.displayIfNeeded()
        let scroll = try XCTUnwrap(scrollView(in: sheet.contentView))
        let editor = try XCTUnwrap(scroll.documentView as? NSTextView)
        let manager = try XCTUnwrap(editor.layoutManager)
        let container = try XCTUnwrap(editor.textContainer)
        manager.ensureLayout(for: container)
        func glyphRect(at offset: Int) -> NSRect {
            let range = NSRange(location: offset, length: 1)
            let glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            return manager.boundingRect(forGlyphRange: glyphs, in: container)
                .offsetBy(dx: editor.textContainerOrigin.x, dy: editor.textContainerOrigin.y)
        }
        let firstGlyph = glyphRect(at: 0)
        let lastGlyph = glyphRect(at: text.utf16.count - 1)
        XCTAssertGreaterThanOrEqual(firstGlyph.minX - editor.visibleRect.minX, 8)
        XCTAssertGreaterThanOrEqual(firstGlyph.minY - editor.visibleRect.minY, 6)
        XCTAssertGreaterThan(lastGlyph.minY, glyphRect(at: shortLines.utf16.count).minY)
        XCTAssertTrue(editor.visibleRect.contains(lastGlyph))
        XCTAssertEqual(editor.string, text)
    }

    private func scrollView(in view: NSView?) -> NSScrollView? {
        guard let view else {
            return nil
        }
        if let scroll = view as? NSScrollView {
            return scroll
        }
        return view.subviews.lazy.compactMap { self.scrollView(in: $0) }.first
    }
}
