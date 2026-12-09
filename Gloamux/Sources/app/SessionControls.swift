import Foundation
import Ssh
import SwiftUI
import Terminal

/// PuTTY's session controls: Reset terminal, Clear scrollback, Send signal and Restart session.
extension WorkspaceModel {
    /// The name Send signal uses for a BREAK, which is not a signal.
    static let breakSignal = "BREAK"
    /// What Send signal offers.
    static let signalNames = SSHInteractiveShell.signals + [breakSignal]

    /// The tab's terminal starts again as a full reset leaves it. Only this side changes: the connection and the program
    /// on the other end keep running, so nothing is asked again.
    func resetTerminal(_ tab: SessionTab? = nil) {
        guard let tab = tab ?? selected, canResetTerminal(tab) else { return }
        tab.screen.resetTerminal()
        tab.decoder = TerminalDecoder(encoding: tab.encoding)
        tab.lineTimes = LineTimes()
        tab.screenRevision += 1
    }

    func canResetTerminal(_ tab: SessionTab) -> Bool {
        tab.desktop == nil && (tab.terminalReady || tab.isLocal || tab.connected)
    }

    /// Forgets the lines above the screen.
    func clearScrollback(_ tab: SessionTab? = nil) {
        guard let tab = tab ?? selected, tab.desktop == nil else { return }
        tab.screen.clearScrollback()
        tab.screenRevision += 1
    }

    /// Sends a signal (INT, TERM, HUP, QUIT, KILL) or BREAK over the tab's SSH shell. The server decides what it does.
    func sendSignal(_ name: String, to tab: SessionTab? = nil) async throws {
        guard let tab = tab ?? selected else { throw WorkspaceError.invalid("Select an SSH session.") }
        guard let shell = tab.shell, tab.connected else {
            throw WorkspaceError.invalid("Signals go to an SSH session's shell. Connect first.")
        }
        if name == Self.breakSignal {
            try await shell.sendBreak()
        } else {
            guard SSHInteractiveShell.signals.contains(name) else { throw WorkspaceError.invalid("Unknown signal \(name).") }
            try await shell.signal(name)
        }
    }

    func canSendSignal(_ tab: SessionTab) -> Bool {
        tab.shell != nil && tab.connected
    }

    /// An SSH or file connection that can connect again with its own settings.
    func canRestartSession(_ tab: SessionTab) -> Bool {
        !tab.isLocal && tab.container == nil && tab.desktop == nil && !tab.busy
            && !tab.host.trimmingCharacters(in: .whitespaces).isEmpty
            && (tab.ftpSecurity != nil || NewConnectionType.usesSSHForm(tab.newConnectionType))
    }

    /// Restart session: ends this tab's connection, if it still has one, and connects again with the same settings.
    /// A key, or a password or passphrase the vault kept after it worked, signs in by itself; anything else is asked
    /// again. A connection a duplicate shares stays open for the duplicate.
    @discardableResult
    func restartSession(_ tab: SessionTab? = nil) -> Task<Void, Never>? {
        guard let tab = tab ?? selected, canRestartSession(tab) else { return nil }
        return Task { @MainActor [weak self, weak tab] in
            guard let self, let tab else { return }
            if tab.connected || tab.transportLost {
                await self.disconnect(tab, waitsForServer: false)
            }
            await self.connect(tab)
            if tab.connected, !tab.showsFiles, tab.ftpSecurity == nil {
                await self.startTerminal(tab)
            }
        }
    }
}

/// The Send signal submenu, for the focused tab (`tab` nil) or the tab a context menu belongs to.
struct SendSignalMenu: View {
    let model: WorkspaceModel
    let tab: SessionTab?

    var body: some View {
        Menu(T("Send signal")) {
            Button(T("Break")) { send(WorkspaceModel.breakSignal) }
            Divider()
            ForEach(SSHInteractiveShell.signals, id: \.self) { name in
                Button { send(name) } label: { Text(verbatim: "SIG\(name)") }
            }
        }
    }

    private func send(_ name: String) {
        guard let tab = tab ?? model.selected else { return }
        Task { @MainActor in
            do {
                try await model.sendSignal(name, to: tab)
            } catch {
                tab.error = message(for: error, fallback: "Could not send the signal.")
            }
        }
    }
}
