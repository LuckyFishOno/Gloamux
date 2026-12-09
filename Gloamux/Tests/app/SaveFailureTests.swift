@testable import App
import AppKit
import XCTest

/// Saved data that cannot be read or written: the problem is shown, nothing is reported as saved, and the data
/// waits to be saved again.
@MainActor
final class SaveFailureTests: XCTestCase {
    private func folder() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("gloamux-save-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o700],
                ofItemAtPath: root.appendingPathComponent("triggers.json").path
            )
            try? FileManager.default.removeItem(at: root)
        }
        return root
    }

    func testTriggerFileStatesAreToldApart() throws {
        let root = try folder()
        let url = root.appendingPathComponent("triggers.json")

        let missing = OutputTriggerStore(url: url)
        XCTAssertNil(missing.loadError, "No file yet is a normal start")
        XCTAssertEqual(missing.triggers, [])

        try Data("[]".utf8).write(to: url)
        let empty = OutputTriggerStore(url: url)
        XCTAssertNil(empty.loadError, "An empty list is valid")

        try Data("{\"version\": 9}".utf8).write(to: url)
        let damaged = OutputTriggerStore(url: url)
        XCTAssertEqual(damaged.loadError, OutputTriggerStore.damaged)
        XCTAssertThrowsError(try damaged.save(OutputTrigger(name: "x", pattern: "x")))
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "{\"version\": 9}")

        let tooMany = (0..<(OutputTriggerStore.limit + 1)).map { OutputTrigger(name: "\($0)", pattern: "p\($0)") }
        try JSONEncoder().encode(tooMany).write(to: url)
        XCTAssertEqual(OutputTriggerStore(url: url).loadError, OutputTriggerStore.damaged, "Extra rules are not dropped silently")

        try Data("[]".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: url.path)
        let unreadable = OutputTriggerStore(url: url)
        XCTAssertEqual(unreadable.loadError, OutputTriggerStore.unreadable)
        XCTAssertThrowsError(try unreadable.remove(UUID()))

        // Once the file can be read again, reloading clears the problem.
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        unreadable.reload()
        XCTAssertNil(unreadable.loadError)
        try unreadable.save(OutputTrigger(name: "Errors", pattern: "ERROR"))
        XCTAssertEqual(OutputTriggerStore(url: url).triggers.map(\.name), ["Errors"])
    }

    func testAFailedTriggerSaveIsNotShownAsSaved() throws {
        let root = try folder()
        let url = root.appendingPathComponent("triggers.json")
        let store = OutputTriggerStore(url: url)
        // A folder where the file should be makes the write fail.
        try FileManager.default.createDirectory(at: url.appendingPathComponent("occupied"), withIntermediateDirectories: true)
        XCTAssertThrowsError(try store.save(OutputTrigger(name: "Errors", pattern: "ERROR")))
        XCTAssertEqual(store.triggers, [], "The list still shows what is on disk")
    }
}
