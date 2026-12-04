@testable import App
import Foundation
import XCTest

/// Duplicating a connection that was not saved, Refresh on a connection that stopped answering, and the session
/// controls (Send signal, Restart session), against a local OpenSSH server.
@MainActor
final class SharedConnectionTests: XCTestCase {
    private func model() throws -> WorkspaceModel {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("shared-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return try WorkspaceModel(storage: dir)
    }

    private func server() throws -> (LocalSSHD, URL) {
        guard LocalSSHD.available else { throw XCTSkip("OpenSSH is not installed.") }
        let sshd = try LocalSSHD()
        addTeardownBlock { sshd.stop() }
        return (sshd, try sshd.addKey("client", type: "ed25519"))
    }

    /// A quick connection: a form tab with no saved session, signed in with a key.
    private func connectedTab(_ model: WorkspaceModel, _ sshd: LocalSSHD, key: URL) async throws -> SessionTab {
        let tab = model.newConnectionTab(.ssh)
        tab.host = "127.0.0.1"
        tab.port = String(sshd.port)
        tab.username = sshd.user
        tab.identityPath = key.path
        tab.confirmsEachConnection = false
        let connecting = Task { await model.connect(tab) }
        try await waitUntil { tab.hostKeyPrompt != nil || tab.connected || tab.error != nil }
        if tab.hostKeyPrompt != nil {
            model.answerHostKey(tab, approve: true)
        }
        await connecting.value
        XCTAssertTrue(tab.connected, tab.error ?? "not connected")
        // The terminal view starts the shell once it is on screen.
        await model.startTerminal(tab)
        return tab
    }

    /// Sends a signal to every process under `pid`: sshd hands each connection to a child of a child.
    private func signalDescendants(of pid: pid_t, _ signal: String) throws {
        let script = "walk() { for c in $(/usr/bin/pgrep -P $1); do kill -\(signal) $c; walk $c; done; }; walk \(pid)"
        try LocalSSHD.run("/bin/sh", ["-c", script])
    }

    private func waitUntil(seconds: Double = 15, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() {
            guard Date() < deadline else { return XCTFail("timed out") }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    func testDuplicateOpensAShellOnTheSameConnection() async throws {
        let (sshd, key) = try server()
        let model = try model()
        let original = try await connectedTab(model, sshd, key: key)
        let ssh = try XCTUnwrap(original.session)
        try await waitUntil { original.terminalReady }
        XCTAssertTrue(model.canDuplicate(original), "a connected quick connection can be duplicated")

        let copy = try XCTUnwrap(model.duplicateTab(original))
        XCTAssertTrue(copy.session === ssh, "the duplicate uses the signed-in connection")
        XCTAssertTrue(copy.connected)
        XCTAssertEqual(copy.password, "", "no password is kept")
        XCTAssertEqual(model.tabs.firstIndex { $0.id == copy.id }, model.tabs.firstIndex { $0.id == original.id }.map { $0 + 1 })
        try await waitUntil { copy.terminalReady }
        XCTAssertFalse(copy.shell === original.shell, "each tab has its own shell")

        await model.closeTab(original)
        let alive = await ssh.checkAlive(timeoutSeconds: 5)
        XCTAssertTrue(alive, "the connection stays open while the duplicate uses it")
        XCTAssertTrue(copy.connected)
        let reply = try await ssh.runCommand("printf shared", maxResponseBytes: 64, timeoutSeconds: 10)
        XCTAssertEqual(reply, "shared")

        await model.closeTab(copy)
        let afterLast = await ssh.checkAlive(timeoutSeconds: 5)
        XCTAssertFalse(afterLast, "the connection closes with its last tab")
        for tab in model.tabs { await model.closeTab(tab) }
    }

    func testDuplicateOfAnEndedConnectionOpensItsFormWithoutThePassword() async throws {
        let model = try model()
        let original = model.newConnectionTab(.ssh)
        original.host = "server.example.com"
        original.port = "2222"
        original.username = "deploy"
        original.password = "typed"
        original.connected = true
        original.transportLost = true
        XCTAssertTrue(model.canDuplicate(original))

        let copy = try XCTUnwrap(model.duplicateTab(original))
        XCTAssertFalse(copy.connected)
        XCTAssertNil(copy.session)
        XCTAssertNil(copy.savedSessionID)
        XCTAssertEqual(copy.newConnectionType, .ssh)
        XCTAssertEqual([copy.host, copy.port, copy.username], ["server.example.com", "2222", "deploy"])
        XCTAssertEqual(copy.password, "", "the password is asked for again")
        XCTAssertEqual(model.selection, copy.id)
        for tab in model.tabs { await model.closeTab(tab) }
    }

    func testRefreshEndsAConnectionThatStoppedAnswering() async throws {
        let (sshd, key) = try server()
        let model = try model()
        let saved = WorkspaceModel.refreshCheckSeconds
        WorkspaceModel.refreshCheckSeconds = 2
        defer { WorkspaceModel.refreshCheckSeconds = saved }
        let tab = try await connectedTab(model, sshd, key: key)
        try await model.checkConnection(tab)

        // The connection's server process stops answering, as when the network drops without either side noticing.
        let listener = sshd.processIdentifier
        try signalDescendants(of: listener, "STOP")
        defer { try? signalDescendants(of: listener, "CONT") }
        let started = Date()
        do {
            try await model.checkConnection(tab)
            XCTFail("a connection that does not answer is not accepted")
        } catch { }
        XCTAssertLessThan(Date().timeIntervalSince(started), 6, "the check gives up after a few seconds")
        try await waitUntil { tab.transportLost }
        XCTAssertFalse(tab.connected)
        XCTAssertTrue(model.canDuplicate(tab), "the ended quick connection can be duplicated into its form")
        for tab in model.tabs { await model.closeTab(tab) }
    }

    func testSignalReachesTheShellAndRestartConnectsAgain() async throws {
        let (sshd, key) = try server()
        let model = try model()
        let tab = try await connectedTab(model, sshd, key: key)
        try await waitUntil { tab.terminalReady }
        XCTAssertTrue(model.canSendSignal(tab))
        XCTAssertTrue(model.canRestartSession(tab))
        try await model.sendSignal(WorkspaceModel.breakSignal, to: tab)

        // The shell becomes `sleep`, which a TERM ends; OpenSSH signals the session's own process.
        model.sendTerminal(tab, bytes: Array("exec sleep 300\r".utf8))
        try await waitUntil { model.outputText(tab).contains("exec sleep 300") }
        try await Task.sleep(for: .milliseconds(500))
        try await model.sendSignal("TERM", to: tab)
        try await waitUntil { tab.shell == nil }
        XCTAssertTrue(model.tabs.contains { $0 === tab }, "a shell ended by a signal keeps its tab")
        XCTAssertFalse(model.canSendSignal(tab))

        let firstConnection = tab.session
        await model.restartSession(tab)?.value
        XCTAssertTrue(tab.connected, tab.error ?? "not connected")
        XCTAssertFalse(tab.session === firstConnection, "restart signs in again")
        try await waitUntil { tab.terminalReady }
        model.sendTerminal(tab, bytes: Array("echo back-$((1+1))\r".utf8))
        try await waitUntil { model.outputText(tab).contains("back-2") }
        for tab in model.tabs { await model.closeTab(tab) }
    }

    func testSessionControlsOnALocalTerminal() async throws {
        let model = try model()
        let local = model.addLocalTab()
        XCTAssertFalse(model.canRestartSession(local), "a local terminal has no connection to restart")
        XCTAssertFalse(model.canSendSignal(local))
        do {
            try await model.sendSignal("INT", to: local)
            XCTFail("signals go only to an SSH shell")
        } catch { }
        local.screen.feed("one\r\ntwo")
        model.clearScrollback(local)
        model.resetTerminal(local)
        XCTAssertEqual(local.screen.scrollback.count, 2, "reset keeps the text in the scrollback")
        model.clearScrollback(local)
        XCTAssertTrue(local.screen.scrollback.isEmpty)
        for tab in model.tabs { await model.closeTab(tab) }
    }
}
