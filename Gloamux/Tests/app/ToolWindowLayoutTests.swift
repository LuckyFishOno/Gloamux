@testable import App
import AppKit
import SwiftUI
import Terminal
import XCTest

/// The Runbooks window puts a list beside a detail pane in a split view. With nothing to list, the left
/// column held only its header and an empty message, and the whole split view shrank to that height and sat at the
/// bottom of the window.
@MainActor
final class ToolWindowLayoutTests: XCTestCase {
    private func workspace() throws -> WorkspaceModel {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("gloamux-test-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return try WorkspaceModel(storage: root)
    }

    private func host(_ view: some View, kind: ToolWindowKind) async throws -> NSView {
        let window = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: -4000, y: -4000), size: kind.size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = NSHostingView(rootView: view.frame(maxWidth: .infinity, maxHeight: .infinity).appTextSize())
        window.orderBack(nil)
        addTeardownBlock { window.orderOut(nil) }
        for _ in 0..<20 { try await Task.sleep(for: .milliseconds(10)) }
        let content = try XCTUnwrap(window.contentView)
        content.layoutSubtreeIfNeeded()
        return content
    }

    private func find<V: NSView>(_ type: V.Type, in view: NSView) -> V? {
        if let match = view as? V {
            return match
        }
        for child in view.subviews {
            if let match = find(type, in: child) {
                return match
            }
        }
        return nil
    }

    /// The split view fills the window, and the column header (its "!" button) is at the top, not the bottom.
    private func assertFills(_ content: NSView, file: StaticString = #filePath, line: UInt = #line) throws {
        let split = try XCTUnwrap(find(NSSplitView.self, in: content), file: file, line: line)
        let frame = split.convert(split.bounds, to: content)
        XCTAssertEqual(
            frame.height,
            content.bounds.height,
            accuracy: 1,
            "The split view fills the window",
            file: file,
            line: line
        )
        let info = try XCTUnwrap(find(InfoButtonView.self, in: content), file: file, line: line)
        let button = info.convert(info.bounds, to: nil)
        let height = try XCTUnwrap(content.window).contentLayoutRect.height
        XCTAssertGreaterThan(button.minY, height - 60, "The header is at the top of the window", file: file, line: line)
    }

    func testOpeningAndReopeningSessionLogReadsHistoryOnceEach() async throws {
        let model = try workspace()
        var reloads = 0
        let observer = model.history.$records.dropFirst().sink { _ in reloads += 1 }
        defer { observer.cancel() }
        model.showConnectionHistory()
        _ = try await host(
            ConnectionHistoryView(model: model, history: model.history, workspaceReading: model.historyReading),
            kind: .connectionHistory
        )
        XCTAssertEqual(reloads, 1)
        model.showConnectionHistory()
        XCTAssertEqual(reloads, 2)
    }

    func testReadingPositionResumesInTheDefaultSessionLog() async throws {
        let model = try workspace()
        let id = try XCTUnwrap(model.history.begin(name: "Example", kind: "ssh", host: "example.test", port: 22, user: "u"))
        for index in 0..<90 {
            model.history.add(.command, to: id, detail: "echo \(index)")
        }
        model.historyReading.query = "Example"
        model.showConnectionHistory()
        let reader = ConnectionHistoryView(model: model, history: model.history, workspaceReading: model.historyReading)
        let content = try await host(reader, kind: .connectionHistory)
        XCTAssertEqual(model.historyReading.selection, id)
        func detailScroll(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView, scroll.documentView?.bounds.height ?? 0 > 1200 {
                return scroll
            }
            return view.subviews.lazy.compactMap(detailScroll).first
        }
        let scroll = try XCTUnwrap(detailScroll(content))
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 450))
        scroll.reflectScrolledClipView(scroll.contentView)
        try await Task.sleep(for: .milliseconds(200))
        let offset = scroll.contentView.bounds.minY
        XCTAssertGreaterThan(offset, 100)
        content.window?.contentView = nil
        model.showTerminal()
        model.showConnectionHistory()
        let resumed = try await host(reader, kind: .connectionHistory)
        let restored = try XCTUnwrap(detailScroll(resumed))
        XCTAssertEqual(restored.contentView.bounds.minY, offset, accuracy: 35)
    }

    func testChoosingAnExistingTransferTargetKeepsTheLocalFolder() async throws {
        let model = try workspace()
        let remote = model.addTab(select: false)
        remote.host = "example.test"
        remote.localFolder = FileManager.default.temporaryDirectory.path
        remote.connected = true
        let folder = model.storage.appendingPathComponent("downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        await model.localBrowser.load(folder).value
        XCTAssertNil(model.localBrowser.error)
        model.openFileTransfer(for: nil)
        XCTAssertNil(model.transferTab.flatMap { $0.connected ? $0 : nil })
        XCTAssertEqual(model.remoteTabs.map(\.id), [remote.id])
        _ = try await host(
            FileTransferView(model: model, local: model.localBrowser, queue: model.transfers, target: model.mainTransferTarget),
            kind: .connectionHistory
        )
        model.openFileTransfer(for: remote, keepingLocalFolder: true)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(model.transferTab?.id, remote.id)
        XCTAssertEqual(model.localBrowser.folder.standardizedFileURL.path, folder.standardizedFileURL.path)
    }

    func testAnEmptyRunbooksWindowFillsItsWindow() async throws {
        let model = try workspace()
        let content = try await host(RunbooksView(model: model, library: model.runbooks), kind: .runbooks)
        XCTAssertTrue(model.runbooks.files.isEmpty)
        try assertFills(content)
    }

    func testARunbooksWindowWithAFileStillFillsItsWindow() async throws {
        let model = try workspace()
        _ = try model.runbooks.create(named: "Probe")
        let content = try await host(RunbooksView(model: model, library: model.runbooks), kind: .runbooks)
        XCTAssertFalse(model.runbooks.files.isEmpty)
        try assertFills(content)
    }

    func testCreatingRunbooksKeepsTheNewRowSelectedAcrossEmptyTransitions() async throws {
        let model = try workspace()
        let content = try await host(RunbooksView(model: model, library: model.runbooks), kind: .runbooks)
        for index in 0..<3 {
            let url = try model.runbooks.create(named: "New \(index)")
            model.runbooks.selected = url
            for _ in 0..<30 { try await Task.sleep(for: .milliseconds(10)) }
            XCTAssertEqual(model.runbooks.selected, url)
            XCTAssertTrue(
                model.runbooks.files.contains(url),
                "created=\(url.absoluteString), listed=\(model.runbooks.files.map(\.absoluteString))"
            )
            try assertFills(content)
            try model.runbooks.delete(url)
            model.runbooks.selected = nil
            for _ in 0..<10 { try await Task.sleep(for: .milliseconds(10)) }
        }
    }
}
