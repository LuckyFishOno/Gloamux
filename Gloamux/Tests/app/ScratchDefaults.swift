import Foundation
import XCTest

extension XCTestCase {
    /// Preferences of their own for one test, kept in a temporary folder that teardown removes.
    ///
    /// A suite named by an absolute path is stored at that path. A suite with a plain name lives in
    /// ~/Library/Preferences, and removing its domain still leaves an empty file there, one per test run.
    /// Other domains named `name` plus a suffix are stored in the same folder.
    func scratchDefaults(_ label: String) throws -> (name: String, defaults: UserDefaults) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("\(label)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = folder.appendingPathComponent("preferences").path
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock {
            UserDefaults().removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: folder)
        }
        return (name, defaults)
    }
}
