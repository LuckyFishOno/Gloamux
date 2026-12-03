@testable import Ssh
import XCTest

/// `SSHSession.capture`, behind the agents' run_command: output and errors apart, the exit status even when it is not
/// zero, standard input closed, a limit on what is kept, and a deadline.
final class CommandOutputTests: XCTestCase {
    func testCaptureKeepsOutputErrorsAndStatusWithLimitsAndADeadline() async throws {
        try XCTSkipUnless(LocalSSHD.available, "OpenSSH is not installed")
        let server = try LocalSSHD()
        defer { server.stop() }
        let key = try server.addKey("capture", type: "ed25519")
        let session = try await SSHSession.connect(
            settings: SSHConnectionSettings(host: "127.0.0.1", port: server.port, username: server.user),
            credential: SSHCredential.privateKeyFile(at: key, passphrase: ""),
            connectTimeoutSeconds: 15
        )

        let mixed = try await session.capture("echo out; echo err >&2; exit 3")
        XCTAssertEqual(mixed.status, 3)
        XCTAssertEqual(String(decoding: mixed.output, as: UTF8.self), "out\n")
        XCTAssertEqual(String(decoding: mixed.errors, as: UTF8.self), "err\n")
        XCTAssertFalse(mixed.truncated || mixed.timedOut)

        // Standard input is closed, so a command that reads it ends.
        let reader = try await session.capture("cat; echo done", timeoutSeconds: 10)
        XCTAssertEqual(reader.status, 0)
        XCTAssertEqual(String(decoding: reader.output, as: UTF8.self), "done\n")

        // Past the limit the rest is dropped, but the command still finishes.
        let long = try await session.capture("head -c 100000 /dev/zero | tr '\\0' x; echo; exit 0", limit: 1000)
        XCTAssertEqual(long.output.count, 1000)
        XCTAssertTrue(long.truncated)
        XCTAssertEqual(long.status, 0)

        // At the deadline the command's channel closes and what it printed so far comes back; the connection stays.
        let slow = try await session.capture("echo started; exec sleep 30", timeoutSeconds: 1)
        XCTAssertTrue(slow.timedOut)
        XCTAssertNil(slow.status)
        XCTAssertEqual(String(decoding: slow.output, as: UTF8.self), "started\n")
        // The answer does not wait for the command. (This unprivileged test server refuses the stop signal, which
        // servers running as root honor.)
        let after = try await session.capture("echo still")
        XCTAssertEqual(String(decoding: after.output, as: UTF8.self), "still\n")
        try await session.close()
    }
}
