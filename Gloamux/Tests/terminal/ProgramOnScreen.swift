import Darwin
import LocalPTY
import Terminal
import XCTest

/// Runs a program on a pseudo-terminal and draws its output on a `TerminalScreen`, as Gloamux does, sending the
/// terminal's answers to the program's queries back to it.
final class ProgramOnScreen {
    let screen: TerminalScreen
    /// Everything the program wrote, for looking into a failure.
    private(set) var transcript: [UInt8] = []
    private let pid: Int32
    private let descriptor: Int32

    init(_ path: String, _ arguments: [String], environment: [String: String], directory: String, rows: Int, cols: Int) throws {
        var options = TerminalOptions()
        options.rows = rows
        options.cols = cols
        screen = TerminalScreen(options: options)
        let argv = ([path] + arguments).map { strdup($0) } + [nil]
        let env = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer {
            argv.forEach { free($0) }
            env.forEach { free($0) }
        }
        var descriptor: Int32 = -1
        pid = argv.withUnsafeBufferPointer { argv in
            env.withUnsafeBufferPointer { env in
                gloamux_spawn_command(path, argv.baseAddress, directory, env.baseAddress, Int32(rows), Int32(cols), &descriptor)
            }
        }
        guard pid > 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        self.descriptor = descriptor
    }

    deinit {
        gloamux_stop(pid)
        Darwin.close(descriptor)
    }

    /// The screen as text, one row per line, for failure messages.
    var text: String {
        (0..<screen.rows).map { screen.lineText($0) }.joined(separator: "\n")
    }

    func type(_ text: String) {
        write(Array(text.utf8))
    }

    private func write(_ bytes: [UInt8]) {
        var sent = 0
        while sent < bytes.count {
            let count = bytes[sent...].withUnsafeBufferPointer { Darwin.write(descriptor, $0.baseAddress, $0.count) }
            if count > 0 {
                sent += count
            } else if errno != EINTR, errno != EAGAIN {
                return
            }
        }
    }

    /// Reads output for up to `seconds`, until `done` is true for the screen.
    @discardableResult
    func read(for seconds: TimeInterval = 10, until done: (TerminalScreen) -> Bool = { _ in false }) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        var buffer = [UInt8](repeating: 0, count: 65536)
        while Date() < end {
            var poller = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
            if poll(&poller, 1, 50) > 0 {
                let count = Darwin.read(descriptor, &buffer, buffer.count)
                guard count > 0 else { return done(screen) }
                transcript += buffer.prefix(count)
                screen.feed(Array(buffer.prefix(count)))
                for case let .reply(bytes) in screen.takeEvents() {
                    write(bytes)
                }
            }
            if done(screen) {
                return true
            }
        }
        return done(screen)
    }

    /// Waits until a row of the screen contains `text`.
    func wait(
        for text: String,
        _ message: String = "",
        seconds: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let found = read(for: seconds) { screen in (0..<screen.rows).contains { screen.lineText($0).contains(text) } }
        XCTAssertTrue(found, "\(message) waiting for \(text) on:\n\(self.text)", file: file, line: line)
    }

    /// Waits until a row ends with a shell prompt's `$`.
    func waitForPrompt(file: StaticString = #filePath, line: UInt = #line) {
        let found = read { screen in (0..<screen.rows).contains { screen.lineText($0).hasSuffix("$") } }
        XCTAssertTrue(found, "waiting for a prompt on:\n\(text)", file: file, line: line)
    }

    /// The row that contains `text`, or nil.
    func row(containing text: String) -> Int? {
        (0..<screen.rows).first { screen.lineText($0).contains(text) }
    }

    func resize(rows: Int, cols: Int) {
        screen.resize(rows: rows, cols: cols)
        gloamux_resize(descriptor, Int32(rows), Int32(cols), 0, 0)
    }
}
