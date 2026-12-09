@testable import App
import XCTest

/// Large work that used to run on the main actor: listing a folder on this Mac. The windows
/// keep answering meanwhile, and the results are the same as before.
@MainActor
final class BackgroundWorkTests: XCTestCase {
    private func folder() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("gloamux-background-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root
    }

    /// The longest the main actor went without running a 5 ms ticker while `work` ran.
    private func longestStall(_ work: () async -> Void) async -> Double {
        var last = DispatchTime.now().uptimeNanoseconds, longest: UInt64 = 0
        let ticker = Task { @MainActor in
            while !Task.isCancelled {
                let now = DispatchTime.now().uptimeNanoseconds
                longest = max(longest, now - last)
                last = now
                try? await Task.sleep(nanoseconds: 5_000_000)
            }
        }
        await work()
        ticker.cancel()
        return Double(longest) / 1e6
    }

    /// Output near the size limit, with a secret every so often.
    func testListingALargeFolderLeavesTheWindowsFree() async throws {
        let big = try folder()
        for i in 0..<20_000 { FileManager.default.createFile(
            atPath: big.appendingPathComponent("file-\(i).txt").path,
            contents: nil
        ) }
        let state = LocalBrowserState()
        var called = 0.0
        let stall = await longestStall {
            let start = DispatchTime.now().uptimeNanoseconds
            let loading = state.load(big)
            called = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
            XCTAssertTrue(state.loading)
            await loading.value
        }
        XCTAssertLessThan(called, 20)
        XCTAssertLessThan(stall, 100)
        XCTAssertFalse(state.loading)
        XCTAssertEqual(state.items.count, 20_000)
        XCTAssertEqual(state.folder, big.standardizedFileURL)
    }

    func testOnlyTheLatestFolderIsShown() async throws {
        let big = try folder(), small = try folder()
        for i in 0..<20_000 { FileManager.default.createFile(
            atPath: big.appendingPathComponent("file-\(i).txt").path,
            contents: nil
        ) }
        for name in ["a", "b", "c"] { FileManager.default.createFile(
            atPath: small.appendingPathComponent(name).path,
            contents: nil
        ) }
        let state = LocalBrowserState()
        let slow = state.load(big)
        let fast = state.load(small)
        await fast.value
        await slow.value
        XCTAssertEqual(state.folder, small.standardizedFileURL, "The earlier, slower listing does not replace the latest")
        XCTAssertEqual(Set(state.items.map(\.name)), ["a", "b", "c"])
        XCTAssertFalse(state.loading)

        // A folder that cannot be read reports an error and keeps the last listing.
        await state.load(small.appendingPathComponent("missing")).value
        XCTAssertNotNil(state.error)
        XCTAssertEqual(state.folder, small.standardizedFileURL)
    }
}
