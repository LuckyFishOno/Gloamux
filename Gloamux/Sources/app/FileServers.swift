import FileTransfer
import Foundation

extension WorkspaceModel {
    /// Signs in to an FTP or FTPS server. The tab then has files and no terminal: the file sidebar, the SFTP rail, and
    /// the File Transfer window browse it. Passwords come from the vault like SSH passwords, under `ftp:user@host:port`.
    func connectFTP(_ tab: SessionTab, host: String, port: Int, security: FTPSecurity) async {
        let epoch = UUID()
        tab.epoch = epoch
        tab.busy = true
        tab.status = "Connecting…"
        tab.error = nil
        tab.host = host
        if !tab.opensAutomatically && !tab.renamed {
            tab.title = (tab.username.isEmpty ? "" : tab.username + "@") + host
        }
        let target = tab.ftpTarget(host: host, port: port, security: security)
        let typed = tab.password
        tab.password = ""
        defer {
            if tab.epoch == epoch {
                tab.busy = false
            }
        }
        beginHistory(tab)
        do {
            let transfer = try await connections.openFTP(
                host: host,
                port: port,
                username: target.username,
                typedPassword: typed,
                security: security,
                fingerprint: target.ftpFingerprint,
                asksEachConnection: tab.savedSessionID.map { sessionTree.node($0)?.connection?.asksEachConnection ?? true } ?? tab
                    .confirmsEachConnection,
                handler: TabSignIn(model: self, tab: tab, epoch: epoch)
            )
            guard tab.epoch == epoch else {
                try? await transfer.close()
                return
            }
            tab.transferRoute = [ConnectionEndpoint(target)]
            tab.transfer = transfer
            tab.connected = true
            tab.transportLost = false
            tab.showsFiles = true
            tab.status = "Connected"
            noteHistory(tab, .connected)
            tab.feed(T("Connected to") + " \(KnownHosts.endpoint(host: host, port: port)) (\(transfer.protocolName))\n")
            tab.feed(T(security == .none
                    ? "Plain FTP: the password and files are not encrypted. Browse the files in Remote files or the File Transfer window."
                    : "Browse the files in Remote files or the File Transfer window.") + "\n")
        } catch {
            guard tab.epoch == epoch else { return }
            tab.status = "Connection failed"
            tab.error = message(for: error, fallback: "Connection failed")
            if error is OwnerNotConfirmed {
                tab.loginCancelled = true
            }
            endHistory(tab, .failed, detail: tab.error)
        }
    }
}

extension SessionTab {
    func ftpTarget(host: String, port: Int, security: FTPSecurity) -> SavedConnection {
        var target = SavedConnection(host: host, port: port, username: username)
        target.ftpSecurity = security
        target.ftpFingerprint = ftpFingerprint
        return target
    }
}
