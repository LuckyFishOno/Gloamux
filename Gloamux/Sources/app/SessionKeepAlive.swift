import AppKit
import Foundation
import Network
import Ssh

/// Keeping SSH sessions alive: a check while idle, reconnecting after a lost connection, and a check after the Mac wakes.
extension WorkspaceModel {
    /// Every `TerminalPreferences.keepAliveInterval` seconds without output, asks the server for one round trip. A
    /// server that does not answer is treated as gone, and the session ends as lost.
    func startKeepAlive(_ tab: SessionTab, session: SSHSession, epoch: UUID) {
        tab.keepAliveTask?.cancel()
        tab.keepAliveTask = Task { @MainActor [weak tab] in
            var lastRevision = -1
            while !Task.isCancelled {
                let interval = TerminalPreferences.keepAliveInterval
                try? await Task.sleep(for: .seconds(interval > 0 ? interval : 30))
                guard let tab, !Task.isCancelled, tab.epoch == epoch, tab.connected else { return }
                guard interval > 0 else { continue }
                // Output arrived since the last check: the connection is clearly working.
                if tab.screenRevision != lastRevision {
                    lastRevision = tab.screenRevision
                    continue
                }
                _ = await session.checkAlive(timeoutSeconds: 15)
            }
        }
    }

    /// Input that the server does not answer within `echoWaitSeconds` checks the connection at once, so a connection
    /// that died, for example when a VPN went down, shows as lost a few seconds after a key press rather than at the
    /// next keep-alive round. Input that never echoes, such as a password, checks at most once per
    /// `echoCheckCooldown`.
    func watchForEcho(_ tab: SessionTab) {
        guard let session = tab.session, tab.connected, tab.ftpSecurity == nil else { return }
        if let last = tab.lastEchoCheck, Date().timeIntervalSince(last) < Self.echoCheckCooldown {
            return
        }
        // Each input moves the wait on, so it is the last key press that has to go unanswered.
        tab.awaitingEcho = (tab.bytesReceived, Date())
        guard tab.echoWatch == nil else { return }
        let epoch = tab.epoch
        tab.echoWatch = Task { @MainActor [weak tab] in
            guard let tab else { return }
            defer {
                if tab.epoch == epoch {
                    tab.echoWatch = nil
                }
            }
            while let input = tab.awaitingEcho, tab.epoch == epoch, !Task.isCancelled {
                let left = Self.echoWaitSeconds - Date().timeIntervalSince(input.at)
                if left > 0 {
                    try? await Task.sleep(for: .seconds(left))
                    continue
                }
                tab.awaitingEcho = nil
                guard tab.connected, tab.bytesReceived == input.received else { return }
                if await session.checkAlive(timeoutSeconds: Self.refreshCheckSeconds) {
                    tab.lastEchoCheck = Date()
                }
                return
            }
        }
    }

    /// Seconds without output after input before the connection is checked. Tests shorten it.
    static var echoWaitSeconds: Double = 3
    /// Seconds after a check the server answered before typing checks again.
    static var echoCheckCooldown: TimeInterval = 30

    /// Whether a lost connection connects again by itself, with Reconnect automatically on: saved or not. It signs in
    /// with its key, or with the password, passphrase or session key that worked, which Gloamux keeps. A session set
    /// to ask before each connection asks for Touch ID, and one whose session key is gone asks for it; cancelling
    /// either stops the attempts (`loginCancelled`).
    func reconnectsAutomatically(_ tab: SessionTab) -> Bool {
        TerminalPreferences.reconnects && !tab.isLocal && tab.transportLost
            && tab.container == nil && tab.desktop == nil && !tab.host.trimmingCharacters(in: .whitespaces).isEmpty
            && (tabs.contains(where: { $0.id == tab.id }) || sessionWindows[tab.id] != nil)
    }

    /// After a lost connection, the session connects again by itself: after 1, 5, 10, 15, then 30 seconds.
    func scheduleReconnect(_ tab: SessionTab) {
        guard reconnectsAutomatically(tab) else { return }
        let delays = Self.reconnectDelays
        guard tab.reconnectAttempts < delays.count else {
            tab.feed(T("Stopped reconnecting. Use Reconnect to try again.") + "\n")
            return
        }
        let delay = delays[tab.reconnectAttempts]
        tab.reconnectAttempts += 1
        tab.feed(Self.reconnectingText(delay) + "\n")
        tab.status = "Reconnecting"
        tab.reconnectTask?.cancel()
        tab.reconnectTask = Task { @MainActor [weak self, weak tab] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self, let tab else { return }
            await self.reconnectAttempt(tab)
        }
    }

    /// Connects a lost session again now, instead of at the end of its wait, and starts the waits over if that fails.
    func reconnectNow(_ tab: SessionTab) {
        guard reconnectsAutomatically(tab), !tab.connected, !tab.busy, !tab.loginCancelled else { return }
        tab.reconnectAttempts = 0
        tab.reconnectTask?.cancel()
        tab.reconnectTask = Task { @MainActor [weak self, weak tab] in
            guard let self, let tab else { return }
            await self.reconnectAttempt(tab)
        }
    }

    private func reconnectAttempt(_ tab: SessionTab) async {
        guard !Task.isCancelled, tab.transportLost, !tab.connected, !tab.busy else { return }
        guard reconnectsAutomatically(tab) else {
            tab.status = "Connection lost"
            tab.reconnectAttempts = 0
            tab.reconnectTask = nil
            return
        }
        await connect(tab)
        // Disconnecting or closing the tab cancels this task; the attempt it ended is not a reason to try again.
        guard !Task.isCancelled else { return }
        guard !tab.connected, tab.hostKeyChange == nil, tab.hostKeyPrompt == nil else { return }
        // Cancelling Touch ID or the server's questions stops the attempts: asking again and again would not stop.
        if tab.loginCancelled {
            tab.feed(T("Stopped reconnecting. Use Reconnect to try again.") + "\n")
            return
        }
        tab.transportLost = true
        scheduleReconnect(tab)
    }

    /// "Reconnecting in 1 second" or "in N seconds", in the interface language.
    static func reconnectingText(_ seconds: Int) -> String {
        seconds == 1 ? T("Reconnecting in 1 second…") : String(format: T("Reconnecting in %d seconds…"), seconds)
    }

    /// Seconds before each attempt. Tests shorten them.
    static var reconnectDelays = [1, 5, 10, 15, 30]

    /// After sleep, a connection may be dead without either side knowing. Checks each one at once so a dead one is
    /// reconnected now rather than after the next keystroke times out.
    func checkSessionsAfterWake() {
        for tab in allTabs where tab.connected && !tab.isLocal {
            guard let session = tab.session else { continue }
            Task { _ = await session.checkAlive(timeoutSeconds: Self.refreshCheckSeconds) }
        }
    }

    /// The Mac's network changed and can reach the internet again, for example a VPN went down or came up or Wi-Fi
    /// changed: every connection is checked at once, as after sleep, and sessions waiting to reconnect, or
    /// that stopped trying, try again now.
    func networkChanged() {
        checkSessionsAfterWake()
        for tab in allTabs where tab.transportLost && !tab.connected {
            reconnectNow(tab)
        }
    }

    func observeNetwork() {
        networkWatch = NetworkWatch { [weak self] in self?.networkChanged() }
    }

    /// Workspace tabs and sessions in their own windows.
    var allTabs: [SessionTab] {
        tabs + sessionWindows.values.map(\.tab).filter { tab in !tabs.contains { $0.id == tab.id } }
    }

    func observeWake() {
        NSWorkspace.shared.notificationCenter
            .addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkSessionsAfterWake() }
            }
    }
}

/// Calls `changed` on the main thread when the Mac's network changes while it can reach the internet: an interface
/// such as a VPN tunnel came or went, or the network came back. A change that leaves no network is not reported, since
/// nothing could be checked or reconnected then. Bursts of changes are reported once, a second after they settle.
@MainActor
final class NetworkWatch {
    private let monitor = NWPathMonitor()
    private var signature: String?
    private var pending: Task<Void, Never>?

    init(changed: @escaping @MainActor () -> Void) {
        monitor.pathUpdateHandler = { [weak self] path in
            let signature = Self.signature(of: path)
            let usable = path.status == .satisfied
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.update(signature, usable: usable, changed: changed) }
            }
        }
        monitor.start(queue: DispatchQueue(label: "Gloamux network watch"))
    }

    deinit {
        monitor.cancel()
    }

    private func update(_ next: String, usable: Bool, changed: @escaping @MainActor () -> Void) {
        // The first report is the network as it is when Gloamux starts, not a change.
        guard let previous = signature else {
            signature = next
            return
        }
        signature = next
        guard previous != next else { return }
        pending?.cancel()
        guard usable else { return }
        pending = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            changed()
        }
    }

    /// What a change is judged by: whether the network is usable and which interfaces it has.
    nonisolated static func signature(of path: NWPath) -> String {
        let interfaces = path.availableInterfaces.map(\.name).sorted().joined(separator: ",")
        return "\(path.status) \(interfaces)"
    }
}
