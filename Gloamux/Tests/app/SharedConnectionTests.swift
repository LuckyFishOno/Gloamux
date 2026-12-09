@testable import App
import Foundation
import Ssh
import XCTest

/// Duplicating a connection that was not saved, Refresh on a connection that stopped answering, the session controls
/// (Send signal, Restart session), and noticing a dead connection after typing or a network change, against a local
/// OpenSSH server.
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

    /// Kills every process under `pid` at once, so none is left holding the connection.
    private func killDescendants(of pid: pid_t) throws {
        let script = "walk() { for c in $(/usr/bin/pgrep -P $1); do echo $c; walk $c; done; }; kill -KILL $(walk \(pid))"
        try LocalSSHD.run("/bin/sh", ["-c", script])
    }

    private func waitUntil(seconds: Double = 15, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() {
            guard Date() < deadline else { return XCTFail("timed out") }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    func testTransferConnectionReturnsToFilesAfterSuccessfulRetry() async throws {
        let (sshd, key) = try server()
        let model = try model()
        await model.localBrowser.load(model.storage).value
        model.openFileTransfer(for: nil)
        model.newTransferConnection()
        let tab = try XCTUnwrap(model.selected)
        tab.localFolder = FileManager.default.temporaryDirectory.path
        await model.connect(tab)
        XCTAssertEqual(model.workspaceMode, .terminal)
        tab.host = "127.0.0.1"
        tab.port = String(sshd.port)
        tab.username = sshd.user
        tab.identityPath = key.path
        tab.confirmsEachConnection = false
        let connecting = Task { await model.connect(tab) }
        try await waitUntil { tab.hostKeyPrompt != nil || tab.connected }
        if tab.hostKeyPrompt != nil {
            model.answerHostKey(tab, approve: true)
        }
        await connecting.value
        XCTAssertTrue(tab.connected, tab.error ?? "")
        XCTAssertEqual(model.workspaceMode, .files)
        XCTAssertEqual(model.transferTab?.id, tab.id)
        XCTAssertEqual(model.preservedLocalFolderTab, tab.id)
        XCTAssertEqual(model.localBrowser.folder.standardizedFileURL.path, model.storage.standardizedFileURL.path)
        let sftp = try await model.sftp(for: tab)
        _ = try await sftp.readDirectory(".")
        await model.disconnect(tab)
    }

    func testLeavingTransferConnectionFormCancelsAutomaticReturn() throws {
        let model = try model()
        model.newTransferConnection()
        let tab = try XCTUnwrap(model.selected)
        let other = model.addTab()
        tab.connected = true
        model.finishTransferConnection(tab)
        XCTAssertEqual(model.workspaceMode, .terminal)
        XCTAssertEqual(model.selection, other.id)
        model.selectTab(tab.id)
        model.finishTransferConnection(tab)
        XCTAssertEqual(model.workspaceMode, .terminal)
    }

    func testSSHExitRemovesTabBeforeItCanShowTheConnectionForm() async throws {
        let (sshd, key) = try server()
        let model = try model()
        let tab = try await connectedTab(model, sshd, key: key)
        let ssh = try XCTUnwrap(tab.session)
        let watcher = tab.$connectionState.sink { state in
            if state == .disconnected || state == .lost {
                XCTAssertEqual(state, .disconnected)
                XCTAssertFalse(model.tabs.contains { $0 === tab })
            }
        }
        defer { watcher.cancel() }
        model.sendTerminal(tab, bytes: Array("exit\r".utf8))
        try await waitUntil { !model.tabs.contains { $0 === tab } }
        XCTAssertNotEqual(model.selection, tab.id)
        try await waitUntil { !ssh.isOpen }
    }

    /// As with `ssh`, exit waits for connections still open through a port forward, then closes the tab.
    func testSSHExitWaitsForForwardedConnectionsBeforeClosing() async throws {
        let (sshd, key) = try server()
        let model = try model()
        WorkspaceModel.forwardWaitSeconds = 0.2
        defer { WorkspaceModel.forwardWaitSeconds = 1 }
        let tab = try await connectedTab(model, sshd, key: key)
        try await waitUntil { tab.terminalReady }
        // A forward nothing uses does not keep the tab, so start one and open a connection through it to the server's
        // own SSH port, which answers with its banner and then waits.
        let forward = try await model.startForward(tab, localPort: 0, host: "127.0.0.1", port: sshd.port)
        let local = try XCTUnwrap(forward.handle as? SSHLocalForward)
        let client = socket(AF_INET, SOCK_STREAM, 0)
        XCTAssertGreaterThanOrEqual(client, 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = in_port_t(UInt16(local.port).bigEndian)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let connected = withUnsafePointer(to: &address) {
            $0
                .withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    connect(client, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
        }
        XCTAssertEqual(connected, 0)
        var banner = [UInt8](repeating: 0, count: 64)
        XCTAssertGreaterThan(read(client, &banner, banner.count), 0, "the forward reached the server")

        model.sendTerminal(tab, bytes: Array("exit\r".utf8))
        try await waitUntil { tab.status == "Shell closed. Waiting for forwarded connections to finish" }
        try await Task.sleep(for: .seconds(0.6))
        XCTAssertTrue(model.tabs.contains { $0 === tab }, "the tab waits for the forwarded connection")
        XCTAssertTrue(tab.connected)

        close(client)
        try await waitUntil { !model.tabs.contains { $0 === tab } }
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

    /// Shortens the waits for one test.
    private func quickChecks() {
        let saved = (WorkspaceModel.refreshCheckSeconds, WorkspaceModel.echoWaitSeconds, WorkspaceModel.echoCheckCooldown)
        WorkspaceModel.refreshCheckSeconds = 2
        WorkspaceModel.echoWaitSeconds = 0.5
        WorkspaceModel.echoCheckCooldown = 30
        addTeardownBlock { @MainActor in
            (WorkspaceModel.refreshCheckSeconds, WorkspaceModel.echoWaitSeconds, WorkspaceModel.echoCheckCooldown) = saved
        }
    }

    /// Waits until the shell has printed its prompt and gone quiet.
    private func waitForQuiet(_ tab: SessionTab) async throws {
        try await waitUntil { tab.terminalReady && tab.bytesReceived > 0 }
        var last = -1
        while tab.bytesReceived != last {
            last = tab.bytesReceived
            try await Task.sleep(for: .milliseconds(700))
        }
    }

    func testTypingIntoADeadConnectionShowsItLostWithinSeconds() async throws {
        let (sshd, key) = try server()
        let model = try model()
        quickChecks()
        let tab = try await connectedTab(model, sshd, key: key)
        try await waitForQuiet(tab)

        // The network under the connection goes away, as when a VPN goes down: nothing answers and nothing is refused.
        let listener = sshd.processIdentifier
        try signalDescendants(of: listener, "STOP")
        let typed = Date()
        model.sendTerminal(tab, bytes: [0x0D])
        try await waitUntil(seconds: 10) { tab.transportLost }
        XCTAssertLessThan(Date().timeIntervalSince(typed), 5, "the echo wait and the check, not the keep-alive round")
        XCTAssertFalse(tab.connected)
        try signalDescendants(of: listener, "CONT")
        for tab in model.tabs { await model.closeTab(tab) }
    }

    func testTypingOnAWorkingConnectionChecksOnlyWhenNothingComesBack() async throws {
        let (sshd, key) = try server()
        let model = try model()
        quickChecks()
        let tab = try await connectedTab(model, sshd, key: key)
        try await waitForQuiet(tab)

        model.sendTerminal(tab, bytes: Array("echo typed-$((2+2))\r".utf8))
        try await waitUntil { model.outputText(tab).contains("typed-4") }
        try await Task.sleep(for: .seconds(1))
        XCTAssertNil(tab.lastEchoCheck, "output answered the input, so nothing was checked")

        // Input that never echoes, like a password, checks once and then waits out the cooldown.
        model.sendTerminal(tab, bytes: Array("read -s secret\r".utf8))
        try await Task.sleep(for: .seconds(1))
        model.sendTerminal(tab, bytes: Array("x".utf8))
        try await waitUntil { tab.lastEchoCheck != nil }
        XCTAssertTrue(tab.connected)
        XCTAssertNil(tab.echoWatch)
        model.sendTerminal(tab, bytes: Array("y".utf8))
        XCTAssertNil(tab.echoWatch, "no second check during the cooldown")
        for tab in model.tabs { await model.closeTab(tab) }
    }

    func testANetworkChangeChecksEveryConnection() async throws {
        let (sshd, key) = try server()
        let model = try model()
        quickChecks()
        let tab = try await connectedTab(model, sshd, key: key)
        let listener = sshd.processIdentifier
        try signalDescendants(of: listener, "STOP")
        let changed = Date()
        model.networkChanged()
        try await waitUntil(seconds: 10) { tab.transportLost }
        XCTAssertLessThan(Date().timeIntervalSince(changed), 5)
        try signalDescendants(of: listener, "CONT")
        for tab in model.tabs { await model.closeTab(tab) }
    }

    func testAQuickConnectionReconnectsByItself() async throws {
        guard TerminalPreferences.reconnects else { throw XCTSkip("Automatic reconnect is turned off in this account") }
        let (sshd, key) = try server()
        let model = try model()
        let delays = WorkspaceModel.reconnectDelays
        WorkspaceModel.reconnectDelays = [0, 0, 0, 0, 0]
        defer { WorkspaceModel.reconnectDelays = delays }
        let tab = try await connectedTab(model, sshd, key: key)
        XCTAssertNil(tab.savedSessionID)
        let first = try XCTUnwrap(tab.session)

        // The connection's server process ends; the server itself still takes new connections.
        try killDescendants(of: sshd.processIdentifier)
        try await waitUntil { tab.connected && tab.session !== first }
        XCTAssertFalse(tab.transportLost)
        XCTAssertNil(tab.hostKeyPrompt, "the host key was trusted the first time")
        for tab in model.tabs { await model.closeTab(tab) }
    }

    func testDisablingReconnectDuringTheSSHCountdownKeepsTheConnectionLost() async throws {
        let restore = overridePreference(TerminalPreferences.reconnectKey, with: true)
        defer { restore() }
        let (sshd, key) = try server()
        let model = try model()
        let tab = try await connectedTab(model, sshd, key: key)
        try killDescendants(of: sshd.processIdentifier)
        try await waitUntil { tab.status == "Reconnecting" }
        let pending = try XCTUnwrap(tab.reconnectTask)
        let restoreEnabled = overridePreference(TerminalPreferences.reconnectKey, with: false)
        defer { restoreEnabled() }
        await pending.value
        XCTAssertTrue(tab.transportLost)
        XCTAssertFalse(tab.connected)
        XCTAssertEqual(tab.status, "Connection lost")
        XCTAssertEqual(tab.reconnectAttempts, 0)
        await model.connect(tab)
        XCTAssertTrue(tab.connected, "Manual reconnect stays available")
        for tab in model.tabs { await model.closeTab(tab) }
    }

    func testASavedSessionThatAsksReconnectsByItself() async throws {
        try await checkReconnectConfirmation(asksAtFirst: true)
    }

    func testReconnectUsesTheCurrentSavedConfirmationPolicy() async throws {
        try await checkReconnectConfirmation(asksAtFirst: false)
    }

    private func checkReconnectConfirmation(asksAtFirst: Bool) async throws {
        guard TerminalPreferences.reconnects else { throw XCTSkip("Automatic reconnect is turned off in this account") }
        let (sshd, key) = try server()
        let model = try model()
        let delays = WorkspaceModel.reconnectDelays
        WorkspaceModel.reconnectDelays = [0, 0, 0, 0, 0]
        defer { WorkspaceModel.reconnectDelays = delays }
        var asked = 0
        model.confirmOwner = { _ in asked += 1 }
        var settings = SavedConnection(host: "127.0.0.1", port: sshd.port, username: sshd.user, identityPath: key.path)
        settings.confirmsEachConnection = asksAtFirst
        let item = try XCTUnwrap(model.sessionTree.node(try model.sessionTree.add(
            name: "Asks",
            parent: nil,
            connection: settings
        )))
        let tab = model.addTab()
        model.configureSaved(tab, item, settings)
        let connecting = Task { await model.connect(tab) }
        try await waitUntil { tab.hostKeyPrompt != nil || tab.connected || tab.error != nil }
        if tab.hostKeyPrompt != nil {
            model.answerHostKey(tab, approve: true)
        }
        await connecting.value
        XCTAssertTrue(tab.connected, tab.error ?? "")
        let first = try XCTUnwrap(tab.session)
        XCTAssertEqual(asked, asksAtFirst ? 1 : 0)
        let askedBefore = asked
        if !asksAtFirst {
            settings.confirmsEachConnection = true
            try model.sessionTree.updateConnection(item.id, name: item.name, connection: settings)
        }

        try killDescendants(of: sshd.processIdentifier)
        try await waitUntil { tab.connected && tab.session !== first }
        XCTAssertEqual(asked, askedBefore + 1, "the reconnect asks for Touch ID once")
        for tab in model.tabs { await model.closeTab(tab) }
    }

    func testADroppedConnectionShowsAsLostWithoutTheShellsOwnError() async throws {
        let (sshd, key) = try server()
        let model = try model()
        let delays = WorkspaceModel.reconnectDelays
        WorkspaceModel.reconnectDelays = [60]
        defer { WorkspaceModel.reconnectDelays = delays }
        let tab = try await connectedTab(model, sshd, key: key)
        try await waitForQuiet(tab)
        var errors: [String] = []
        let watch = tab.$error.sink {
            if let text = $0 {
                errors.append(text)
            }
        }
        defer { watch.cancel() }
        try killDescendants(of: sshd.processIdentifier)
        try await waitUntil { tab.transportLost }
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(tab.transportLost)
        XCTAssertEqual(errors, [], "the lost connection explains itself; the broken shell stream adds nothing")
        for tab in model.tabs { await model.closeTab(tab) }
    }

    func testRestartDoesNotWaitForAConnectionThatStoppedAnswering() async throws {
        let (sshd, key) = try server()
        let model = try model()
        let tab = try await connectedTab(model, sshd, key: key)
        try await waitForQuiet(tab)
        let first = try XCTUnwrap(tab.session)
        // The old connection's server process stops answering, as after a VPN change; the server takes new ones.
        let listener = sshd.processIdentifier
        try signalDescendants(of: listener, "STOP")
        let started = Date()
        let restart = try XCTUnwrap(model.restartSession(tab))
        try await waitUntil { tab.busy || tab.connected && tab.session !== first }
        XCTAssertLessThan(Date().timeIntervalSince(started), 1, "the new connection starts at once")
        await restart.value
        XCTAssertTrue(tab.connected, tab.error ?? "")
        XCTAssertFalse(tab.session === first)
        try signalDescendants(of: listener, "CONT")
        for tab in model.tabs { await model.closeTab(tab) }
    }

    func testClosingATabWhoseServerStoppedAnsweringDoesNotWaitForIt() async throws {
        let (sshd, key) = try server()
        let model = try model()
        let tab = try await connectedTab(model, sshd, key: key)
        try await waitForQuiet(tab)
        let listener = sshd.processIdentifier
        try signalDescendants(of: listener, "STOP")
        let started = Date()
        await model.closeTab(tab)
        XCTAssertFalse(model.tabs.contains { $0 === tab })
        XCTAssertLessThan(Date().timeIntervalSince(started), 6, "closing gives up on a server that does not confirm")
        try signalDescendants(of: listener, "CONT")
    }
}
