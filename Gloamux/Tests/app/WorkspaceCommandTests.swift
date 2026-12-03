@testable import App
import AppKit
import Formats
import GloamuxNetwork
@testable import Terminal
import XCTest

/// The operations behind `gloamux`, run the way the running app runs them for a CLI request.
@MainActor
final class WorkspaceCommandTests: XCTestCase {
    private var saved: UserDefaults!

    override func setUp() async throws {
        _ = NSApplication.shared
        saved = WorkspaceCommand.preferences
        WorkspaceCommand.preferences = try scratchDefaults("gloamux-test").defaults
    }

    override func tearDown() async throws {
        WorkspaceCommand.preferences = saved
    }

    private func workspace() throws -> WorkspaceModel {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("gloamux-test-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return try WorkspaceModel(storage: root)
    }

    @discardableResult
    private func run(
        _ argv: [String],
        _ model: WorkspaceModel,
        live: Bool = true,
        windows: [WorkspaceModel] = []
    ) async throws -> Any {
        let data = try await WorkspaceCommand.run(argv, model: model, live: live, windows: windows)
        return try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)
    }

    func testSettingsAreValidatedAndStoredInTheAppDomain() async throws {
        let model = try workspace()
        let size = try await run(["settings", "set", "terminal.font-size", "15"], model) as? [String: Any]
        XCTAssertEqual(size?["terminal.font-size"] as? Double, 15)
        XCTAssertEqual(WorkspaceCommand.preferences.double(forKey: TerminalPreferences.fontSizeKey), 15)
        try await run(["settings", "set", "terminal.bell", "sound"], model)
        try await run(["settings", "set", "ssh.reconnect", "off"], model)
        try await run(["settings", "set", "terminal.scrollback", "10000"], model)
        XCTAssertEqual(WorkspaceCommand.preferences.integer(forKey: TerminalPreferences.scrollbackKey), 10_000)
        try await run(["settings", "set", "safety.confirm-environments", "production,test"], model)
        let all = try await run(["settings", "list"], model) as? [String: Any]
        XCTAssertEqual(all?["terminal.bell"] as? String, "sound")
        XCTAssertEqual(all?["ssh.reconnect"] as? Bool, false)
        XCTAssertEqual(all?["safety.confirm-environments"] as? [String], ["production", "test"])
        XCTAssertNotNil(all?["language"])

        for bad in [
            ["terminal.font-size", "99"],
            ["terminal.bell", "loud"],
            ["ssh.reconnect", "maybe"],
            ["safety.confirm-environments", "prod"],
            ["safety.risky-patterns", "[\"(\"]"],
            ["nonexistent", "1"],
        ] {
            do { try await run(["settings", "set"] + bad, model)
                XCTFail("Accepted \(bad)")
            } catch is WorkspaceCommand.Usage {} catch WorkspaceError.invalid { }
        }
        let reset = try await run(["settings", "reset", "terminal.bell"], model) as? [String: Any]
        XCTAssertEqual(reset?["terminal.bell"] as? String, "flash")
        do { try await run(["settings", "set", "language", "en"], model, live: false)
            XCTFail("Language needs the app")
        } catch WorkspaceError.invalid { }
    }

    func testAutomaticUpdateChecksAreSparklesOwnPreference() async throws {
        let model = try workspace()
        let listed = try await run(["settings", "get", "updates.check-automatically"], model) as? [String: Any]
        XCTAssertEqual(listed?["updates.check-automatically"] as? Bool, true)
        try await run(["settings", "set", "updates.check-automatically", "off"], model)
        XCTAssertEqual(WorkspaceCommand.preferences.object(forKey: AppUpdates.automaticChecksKey) as? Bool, false)
        let reset = try await run(["settings", "reset", "updates.check-automatically"], model) as? [String: Any]
        XCTAssertEqual(reset?["updates.check-automatically"] as? Bool, true)
        XCTAssertNil(WorkspaceCommand.preferences.object(forKey: AppUpdates.automaticChecksKey))
    }

    func testTerminalOptionsFromITerm2AndTabbyAreSettings() async throws {
        let model = try workspace()
        for (name, value) in [
            ("terminal.copy-on-select", "on"),
            ("terminal.middle-click-paste", "off"),
            ("terminal.command-cursor", "off"),
            ("terminal.bell-bounces-dock", "off"),
            ("terminal.ambiguous-wide", "on"),
            ("terminal.word-characters", "/-_."),
            ("terminal.paste-trims", "on"),
            ("terminal.paste-joins-lines", "on"),
            ("terminal.line-spacing", "1.2"),
            ("terminal.character-spacing", "1.1"),
            ("terminal.ligatures", "on"),
            ("terminal.minimum-contrast", "4.5"),
        ] {
            try await run(["settings", "set", name, value], model)
        }
        let all = try await run(["settings", "list"], model) as? [String: Any]
        XCTAssertEqual(all?["terminal.copy-on-select"] as? Bool, true)
        XCTAssertEqual(all?["terminal.middle-click-paste"] as? Bool, false)
        XCTAssertEqual(all?["terminal.command-cursor"] as? Bool, false)
        XCTAssertEqual(all?["terminal.word-characters"] as? String, "/-_.")
        XCTAssertEqual(all?["terminal.minimum-contrast"] as? Double, 4.5)
        for bad in [["terminal.line-spacing", "3"], ["terminal.minimum-contrast", "0.5"], ["terminal.ligatures", "maybe"]] {
            do { try await run(["settings", "set"] + bad, model)
                XCTFail("Accepted \(bad)")
            } catch is WorkspaceCommand.Usage {} catch WorkspaceError.invalid { }
        }
    }

    private final class MemoryFile: ZmodemSource, ZmodemSink {
        let name: String
        var contents: Data
        var size: Int {
            contents.count
        }

        let modified = Date()
        var complete: Bool?
        init(_ name: String, _ contents: Data = Data()) {
            self.name = name
            self.contents = contents
        }

        func read(at offset: Int, count: Int) throws -> Data {
            contents.subdata(in: offset..<(offset + count))
        }

        func write(_ data: Data) throws {
            contents.append(data)
        }

        func close(complete: Bool) {
            self.complete = complete
        }
    }

    func testZmodemSavesSzFilesAndAnswersRzFromTheCommandLine() async throws {
        let model = try workspace()
        let tab = model.addLocalTab()
        tab.screen = TerminalScreen()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("zmodem-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("older".utf8).write(to: folder.appendingPathComponent("report.txt"))
        UserDefaults.standard.set(folder.path, forKey: TerminalPreferences.zmodemFolderKey)
        var toRemote: [[UInt8]] = []
        ZmodemTransfer.writeForTesting = { _, bytes in toRemote.append(bytes)
            return true
        }
        ZmodemTransfer.choosesFiles = false
        addTeardownBlock {
            await MainActor.run { ZmodemTransfer.writeForTesting = nil
                ZmodemTransfer.choosesFiles = true
            }
            UserDefaults.standard.removeObject(forKey: TerminalPreferences.zmodemFolderKey)
            try? FileManager.default.removeItem(at: folder)
        }

        // sz on the server: the file lands in the folder under a free name, and the terminal shows only text.
        let contents = Data((0..<70_000).map { UInt8($0 % 256) })
        let sz = ZmodemSession(start: .upload)
        var toApp: [[UInt8]] = [Array("$ sz report.txt\r\nrz\r".utf8) + Zmodem.hexHeader(.rqinit)]
        sz.output = { toApp.append($0) }
        sz.send([MemoryFile("report.txt", contents)])
        while !toApp.isEmpty || !toRemote.isEmpty {
            if !toApp.isEmpty {
                model.terminalReceived(tab, bytes: toApp.removeFirst())
            }
            if !toRemote.isEmpty {
                sz.receive(toRemote.removeFirst())
            }
        }
        model.terminalReceived(tab, bytes: Array("$ done".utf8))
        XCTAssertEqual(tab.zmodem?.outcome, .finished)
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("report 2.txt")), contents)
        XCTAssertEqual(
            try Data(contentsOf: folder.appendingPathComponent("report.txt")),
            Data("older".utf8),
            "An existing file is kept"
        )
        let shown = tab.screen.text(lines: 0..<tab.screen.rows)
        XCTAssertTrue(shown.contains("$ sz report.txt"))
        XCTAssertTrue(shown.contains("$ done"))
        XCTAssertFalse(shown.contains("OO") || shown.contains("B0"), shown)
        let status = try await run(["tabs", "zmodem", tab.id.uuidString], model) as? [String: Any]
        XCTAssertEqual((status?["zmodem"] as? [String: Any])?["state"] as? String, "finished")

        // rz on the server waits; gloamux tabs zmodem send answers it.
        do { try await run(["tabs", "zmodem", tab.id.uuidString, "send", "/tmp"], model)
            XCTFail("Sent with nothing waiting")
        } catch { }
        let upload = folder.appendingPathComponent("upload.bin")
        try contents.prefix(9000).write(to: upload)
        let rz = ZmodemSession(start: .download)
        let received = MemoryFile("upload.bin")
        rz.accept = { name, _ in name == "upload.bin" ? received : nil }
        rz.output = { toApp.append($0) }
        model.terminalReceived(tab, bytes: Array("rz waiting to receive.".utf8) + Zmodem.hexHeader(.rinit, [0, 0, 0, 0x23]))
        let waiting = try await run(["tabs", "zmodem", tab.id.uuidString], model) as? [String: Any]
        XCTAssertEqual((waiting?["zmodem"] as? [String: Any])?["state"] as? String, "waiting")
        model.typeTerminal(tab, bytes: Array("x".utf8))
        XCTAssertTrue(toRemote.isEmpty, "Typing does not reach a running transfer")
        do { try await run(["tabs", "zmodem", tab.id.uuidString, "send", folder.appendingPathComponent("missing").path], model)
            XCTFail("Sent a missing file")
        } catch { }
        try await run(["tabs", "zmodem", tab.id.uuidString, "send", upload.path], model)
        while !toApp.isEmpty || !toRemote.isEmpty {
            if !toRemote.isEmpty {
                rz.receive(toRemote.removeFirst())
            }
            if !toApp.isEmpty {
                model.terminalReceived(tab, bytes: toApp.removeFirst())
            }
        }
        XCTAssertEqual(received.contents, contents.prefix(9000))
        XCTAssertEqual(received.complete, true)
        XCTAssertEqual(tab.zmodem?.outcome, .finished)

        // Cancelling sz hides the data it had already sent; the shell's text after it shows once the line is quiet.
        toRemote = []
        toApp = []
        let big = ZmodemSession(start: .upload)
        big.output = { toApp.append($0) }
        big.send([MemoryFile("letters.bin", Data(repeating: 0x41, count: 400_000))])
        model.terminalReceived(tab, bytes: Array("$ sz letters.bin\r\n".utf8) + Zmodem.hexHeader(.rqinit))
        // Stop halfway through the first batch of data: the rest of it is still on the way when cancel is sent.
        var inFlight: [UInt8] = []
        while inFlight.isEmpty, !toApp.isEmpty || !toRemote.isEmpty {
            if !toRemote.isEmpty {
                big.receive(toRemote.removeFirst())
            }
            guard !toApp.isEmpty else { continue }
            let chunk = toApp.removeFirst()
            if chunk.count > 20_000 {
                model.terminalReceived(tab, bytes: Array(chunk.prefix(10_000)))
                inFlight = Array(chunk.dropFirst(10_000))
            } else {
                model.terminalReceived(tab, bytes: chunk)
            }
        }
        try await run(["tabs", "zmodem", tab.id.uuidString, "cancel"], model)
        XCTAssertEqual(tab.zmodem?.outcome, .cancelled)
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: folder.appendingPathComponent("letters.bin").path),
            "A partial file is removed"
        )
        model.terminalReceived(tab, bytes: inFlight)
        model.terminalReceived(
            tab,
            bytes: Zmodem.subpacket(Array(repeating: 0x41, count: 900), end: .g, crc32: true, escapesControls: false)
                + Array(repeating: 0x18, count: 10) + Array(repeating: 0x08, count: 10) + Array("$ after-cancel".utf8)
        )
        XCTAssertFalse(tab.screen.text(lines: 0..<1_000_000).contains("AAAA"), "Transfer data never reaches the screen")
        try await Task.sleep(nanoseconds: 600_000_000)
        let afterCancel = tab.screen.text(lines: 0..<1_000_000)
        XCTAssertTrue(afterCancel.contains("$ after-cancel"), afterCancel)
        XCTAssertFalse(afterCancel.contains("AAAA"), afterCancel)
        XCTAssertEqual(tab.zmodem?.discarding, false)
        model.terminalReceived(tab, bytes: Array(" next-output".utf8))
        XCTAssertTrue(tab.screen.text(lines: 0..<1_000_000).contains(" next-output"), "Later output is the terminal's again")
        toRemote = []
        toApp = []

        // cancel stops a waiting rz, and the setting turns detection off.
        model.terminalReceived(tab, bytes: Zmodem.hexHeader(.rinit, [0, 0, 0, 0x23]))
        try await run(["tabs", "zmodem", tab.id.uuidString, "cancel"], model)
        XCTAssertEqual(tab.zmodem?.outcome, .cancelled)
        XCTAssertEqual(toRemote.last, Zmodem.abortSequence)
        XCTAssertEqual(ZmodemDownload.safeName("../../etc/passwd"), "passwd")
        XCTAssertEqual(ZmodemDownload.safeName(".."), "download")
    }

    func testDropdownHotkeyIsASettingAndTheWindowNeedsTheApp() async throws {
        let model = try workspace()
        try await run(["settings", "set", "dropdown-hotkey", "control-grave"], model)
        let shown = try await run(["settings", "get", "dropdown-hotkey"], model) as? [String: Any]
        XCTAssertEqual(shown?["dropdown-hotkey"] as? String, "control-grave")
        do { try await run(["settings", "set", "dropdown-hotkey", "command-q"], model)
            XCTFail("Accepted an unknown key")
        } catch is WorkspaceCommand.Usage {} catch WorkspaceError.invalid { }
        do { try await run(["layout", "dropdown"], model, live: false)
            XCTFail("The dropdown window needs the app")
        } catch WorkspaceError.invalid { }
        do { try await run(["layout", "dropdown", "extra"], model)
            XCTFail("Accepted an argument")
        } catch { }
        XCTAssertEqual(DropdownHotkey.allCases.map(\.rawValue), ["off", "control-grave", "option-grave", "option-space", "f12"])
    }

    func testPasteHistoryKeepsRecentTextWithoutSecretsAndPastesByNumber() async throws {
        let history = PasteHistory.shared
        history.clear()
        defer { history.clear() }
        history.add("ls -la")
        history.add("  \n")
        history.add("export GITHUB_TOKEN=ghp_abcdefghijklmnopqrstuvwxyz0123456789")
        history.add("cd /tmp")
        history.add("ls -la")
        XCTAssertEqual(history.entries, ["ls -la", "cd /tmp"], "Newest first, once each, blanks and secrets left out")
        for index in 0..<30 { history.add("echo \(index)") }
        XCTAssertEqual(history.entries.count, PasteHistory.limit)
        XCTAssertEqual(history.entries.first, "echo 29")

        let model = try workspace()
        let listed = try await run(["tabs", "paste-history"], model) as? [[String: Any]]
        XCTAssertEqual(listed?.first?["index"] as? Int, 1)
        XCTAssertEqual(listed?.first?["text"] as? String, "echo 29")
        let tab = model.addLocalTab()
        for bad in [
            ["tabs", "paste-history", tab.id.uuidString, "0"],
            ["tabs", "paste-history", tab.id.uuidString, "21"],
            ["tabs", "paste-history", tab.id.uuidString],
        ] {
            do { try await run(bad, model)
                XCTFail("Accepted \(bad)")
            } catch is WorkspaceCommand.Usage { }
        }
        tab.readOnly = true
        do { try await run(["tabs", "paste-history", tab.id.uuidString, "1"], model)
            XCTFail("Read-only")
        } catch WorkspaceError.invalid { }
    }

    func testLinesRememberWhenTheyChangedAndTimestampsToggleFromTheCommandLine() async throws {
        let model = try workspace()
        let tab = model.addLocalTab()
        tab.screen = TerminalScreen()
        tab.screen.resize(rows: 3, cols: 20)
        model.terminalReceived(tab, bytes: Array("one\r\n".utf8))
        let first = try XCTUnwrap(tab.lineTimes.time(of: 0))
        model.terminalReceived(tab, bytes: Array("two\r\nthree\r\nfour\r\n".utf8))
        XCTAssertEqual(tab.lineTimes.time(of: 0), first, "A line that scrolled keeps its time")
        XCTAssertNotNil(tab.lineTimes.time(of: 3))
        XCTAssertGreaterThanOrEqual(tab.lineTimes.time(of: 3)!, first)
        XCTAssertEqual(LineTimes.label(Date(timeIntervalSince1970: 0), now: Date(timeIntervalSince1970: 0)).count, 8)

        let on = try await run(["tabs", "timestamps", tab.id.uuidString, "on"], model) as? [String: Any]
        XCTAssertEqual(on?["timestamps"] as? Bool, true)
        XCTAssertTrue(tab.showsTimestamps)
        model.toggleTimestamps(tab)
        XCTAssertFalse(tab.showsTimestamps)
        do { try await run(["tabs", "timestamps", tab.id.uuidString, "maybe"], model)
            XCTFail("Accepted maybe")
        } catch is WorkspaceCommand.Usage { }
    }

    func testNewTabSettingTakesLocalFormOrASavedSession() async throws {
        let model = try workspace()
        let get = try await run(["settings", "get", "terminal.new-tab"], model) as? [String: Any]
        XCTAssertEqual(get?["terminal.new-tab"] as? String, "local", "The default is a local terminal")
        let web = try model.sessionTree.add(
            name: "web",
            parent: nil,
            connection: SavedConnection(host: "web.test", username: "u")
        )
        let byName = try await run(["settings", "set", "terminal.new-tab", "web"], model) as? [String: Any]
        XCTAssertEqual(byName?["terminal.new-tab"] as? String, web.uuidString, "A name is stored as the session's ID")
        try await run(["settings", "set", "terminal.new-tab", web.uuidString.lowercased()], model)
        XCTAssertEqual(WorkspaceCommand.preferences.string(forKey: TerminalPreferences.newTabKey), web.uuidString)
        try await run(["settings", "set", "terminal.new-tab", "form"], model)
        XCTAssertEqual(WorkspaceCommand.preferences.string(forKey: TerminalPreferences.newTabKey), "form")

        let folder = try model.sessionTree.add(name: "Folder", parent: nil)
        _ = try model.sessionTree.add(name: "web", parent: folder, connection: SavedConnection(host: "web2.test", username: "u"))
        for bad in ["web", "Folder", folder.uuidString, "nowhere"] {
            do { try await run(["settings", "set", "terminal.new-tab", bad], model)
                XCTFail("Accepted \(bad)")
            } catch is WorkspaceCommand.Usage {} catch WorkspaceError.invalid { }
        }
        let reset = try await run(["settings", "reset", "terminal.new-tab"], model) as? [String: Any]
        XCTAssertEqual(reset?["terminal.new-tab"] as? String, "local")
    }

    func testTriggersCanBeAddedEditedDisabledAndRemoved() async throws {
        let model = try workspace()
        let added = try await run(
            ["triggers", "add", "Build done", "BUILD (OK|FAILED)", "sound", "regex", "match-case"],
            model
        ) as? [String: Any]
        let id = try XCTUnwrap(added?["id"] as? String)
        XCTAssertEqual(added?["regex"] as? Bool, true)
        XCTAssertEqual(added?["caseSensitive"] as? Bool, true)
        try await run(["triggers", "disable", id], model)
        XCTAssertEqual(model.triggers.triggers.first?.enabled, false)
        try await run(["triggers", "edit", id, "Renamed", "done"], model)
        XCTAssertEqual(model.triggers.triggers.first?.name, "Renamed")
        XCTAssertEqual(model.triggers.triggers.first?.pattern, "done")
        do { try await run(["triggers", "add", "Bad", "(", "notify", "regex"], model)
            XCTFail("Accepted a broken pattern")
        } catch WorkspaceError.invalid { }
        try await run(["triggers", "remove", id], model)
        XCTAssertTrue(model.triggers.triggers.isEmpty)
    }

    func testSessionEnvironmentLayoutAndVaultWithoutTheApp() async throws {
        let model = try workspace()
        let added = try await run(
            ["sessions", "add", "Web", "ssh", "web.example", "tester"],
            model,
            live: false
        ) as? [String: Any]
        let id = try XCTUnwrap(added?["id"] as? String)
        try await run(["sessions", "env", id, "production"], model, live: false)
        let shown = try await run(["sessions", "show", "Web"], model, live: false) as? [String: Any]
        XCTAssertEqual(shown?["environment"] as? String, "production")
        try await run(["sessions", "env", "Web", "-"], model, live: false)
        XCTAssertNil(model.sessionTree.nodes.first?.environment)

        let layout = try await run(["layout", "set", "workbench"], model, live: false) as? [String: Any]
        XCTAssertEqual(layout?["layout"] as? String, "workbench")
        XCTAssertEqual(WorkspaceLayout(argument: "mobaxterm"), .transfer, "Names from earlier versions still work")
        XCTAssertEqual(WorkspaceLayout(argument: "xshell"), .terminal)
        XCTAssertEqual(try WorkspaceLayout.load(from: model.storage), .transfer)
        let vault = try await run(["vault", "status"], model, live: false) as? [String: Any]
        XCTAssertEqual(vault?["vault"] as? String, "Not configured")
        do { try await run(["vault", "lock"], model, live: false)
            XCTFail("Locking needs the app")
        } catch WorkspaceError.invalid { }
    }

    func testTabsFromEveryWindowCanBeListedRenamedAndRead() async throws {
        let first = try workspace()
        let second = try WorkspaceModel(sharing: first)
        let tab = second.tabs[0]
        tab.feed("hello from the second window\r\n")
        do { try await run(["tabs", "list"], first, live: false)
            XCTFail("Tabs need the app")
        } catch WorkspaceError.invalid { }

        let listed = try await run(["tabs", "list"], first, windows: [first, second]) as? [[String: Any]]
        XCTAssertEqual(listed?.count, 2)
        XCTAssertEqual(listed?.last?["id"] as? String, tab.id.uuidString)
        XCTAssertEqual(listed?.last?["window"] as? Int, 2)

        try await run(["tabs", "rename", tab.id.uuidString, "Build box"], first, windows: [first, second])
        XCTAssertEqual(tab.title, "Build box")
        XCTAssertTrue(tab.renamed)
        let read = try await run(["tabs", "read", tab.id.uuidString], first, windows: [first, second]) as? [String: Any]
        XCTAssertTrue((read?["text"] as? String)?.contains("hello from the second window") == true)
        // The empty rows below the cursor are not output: LINES counts back from the last printed line.
        tab.feed("second line\r\n")
        let tail = try await run(["tabs", "read", tab.id.uuidString, "1"], first, windows: [first, second]) as? [String: Any]
        XCTAssertEqual(tail?["text"] as? String, "second line")
        do { try await run(["tabs", "send", tab.id.uuidString, "ls"], first, windows: [first, second])
            XCTFail("Not ready")
        } catch WorkspaceError.invalid { }
        do { try await run(["tabs", "rename", UUID().uuidString, "x"], first, windows: [first, second])
            XCTFail("Unknown tab")
        } catch WorkspaceError.invalid { }
    }

    func testMultiExecAndTheTunnelListCoverEveryWindow() async throws {
        let first = try workspace()
        let second = try WorkspaceModel(sharing: first)
        let local = second.tabs[0]
        let turnedOn = try await run(["tabs", "multiexec", local.id.uuidString, "on"], first, windows: [
            first,
            second,
        ]) as? [String: Any]
        XCTAssertEqual(turnedOn?["multiExec"] as? Bool, true)
        XCTAssertTrue(second.multiExec)
        XCTAssertFalse(first.multiExec, "MultiExec belongs to the tab's own window")
        let shown = try await run(["tabs", "show", local.id.uuidString], first, windows: [first, second]) as? [String: Any]
        XCTAssertEqual(shown?["multiExec"] as? Bool, true)
        try await run(["tabs", "multiexec", local.id.uuidString, "off"], first, windows: [first, second])
        XCTAssertFalse(second.multiExec)
        do { try await run(["tabs", "multiexec", local.id.uuidString, "maybe"], first, windows: [first, second])
            XCTFail("Bad switch")
        } catch is WorkspaceCommand.Usage { }

        // A blank new-connection tab, a local terminal, and an SSH tab: only the SSH session counts once connected.
        let ssh = second.addTab()
        ssh.host = "127.0.0.1"
        var tunnels = try await run(["forwards", "live-list"], first, windows: [first, second]) as? [[String: Any]]
        XCTAssertEqual(tunnels?.count, 0, "Tabs still showing the connection form are not sessions")
        ssh.connected = true
        tunnels = try await run(["forwards", "live-list"], first, windows: [first, second]) as? [[String: Any]]
        XCTAssertEqual(tunnels?.map { $0["id"] as? String }, [ssh.id.uuidString])
        XCTAssertEqual(tunnels?.first?["window"] as? Int, 2)
        XCTAssertEqual((tunnels?.first?["forwards"] as? [Any])?.count, 0)
        do { try await run(["forwards", "live-list"], first, live: false)
            XCTFail("Live forwards need the app")
        } catch WorkspaceError.invalid { }
        ssh.connected = false
    }

    func testRiskyCommandFromTheCommandLineWaitsForConfirmation() async throws {
        let model = try workspace()
        let tab = model.tabs[0]
        tab.terminalReady = true
        tab.environment = .production
        let result = try await run(["tabs", "run", tab.id.uuidString, "rm -rf /srv/data"], model) as? [String: Any]
        XCTAssertEqual(result?["status"] as? String, "waiting for confirmation in Gloamux")
        XCTAssertEqual(tab.riskyCommand?.command, "rm -rf /srv/data")
        XCTAssertEqual(tab.riskyCommand?.bytes.suffix(2), [Character("a").asciiValue!, 13])

        // `run` presses Return as the Return key does: with a line feed while the program has newline mode on.
        tab.riskyCommand = nil
        tab.screen.feed("\u{1b}[20h")
        try await run(["tabs", "run", tab.id.uuidString, "rm -rf /srv/data"], model)
        XCTAssertEqual(tab.riskyCommand?.command, "rm -rf /srv/data")
        XCTAssertEqual(tab.riskyCommand?.bytes.suffix(2), [13, 10])
        tab.screen.feed("\u{1b}[20l")

        tab.riskyCommand = nil
        tab.readOnly = true
        do { try await run(["tabs", "run", tab.id.uuidString, "ls"], model)
            XCTFail("Read-only")
        } catch WorkspaceError.invalid { }
        XCTAssertNil(tab.riskyCommand)

        tab.readOnly = false
        // run with no text presses Return alone; a risky line typed earlier still waits.
        tab.typedLine = "rm -rf /srv/data"
        let pressed = try await run(["tabs", "run", tab.id.uuidString, ""], model) as? [String: Any]
        XCTAssertEqual(pressed?["status"] as? String, "waiting for confirmation in Gloamux")
        XCTAssertEqual(tab.riskyCommand?.command, "rm -rf /srv/data")
        XCTAssertEqual(tab.riskyCommand?.bytes, [13])
        tab.riskyCommand = nil
        tab.typedLine = ""
        do { try await run(["tabs", "send", tab.id.uuidString, ""], model)
            XCTFail("send needs text")
        } catch is WorkspaceCommand.Usage { }

        let command = try await run(["commands", "add", "Wipe", "rm -rf /srv/data"], model) as? [String: Any]
        let id = try XCTUnwrap(command?["id"] as? String)
        try await run(["commands", "run", id, tab.id.uuidString], model)
        XCTAssertEqual(tab.riskyCommand?.command, "rm -rf /srv/data")
    }

    func testRunbooksHostHistoryAndQuickConnect() async throws {
        let model = try workspace()
        let created = try await run(["runbooks", "create", "Deploy"], model, live: false) as? [String: Any]
        XCTAssertEqual(created?["name"] as? String, "Deploy.md")
        let listed = try await run(["runbooks", "list"], model, live: false) as? [[String: Any]]
        XCTAssertEqual(listed?.first?["blocks"] as? Int, 2)
        let shown = try await run(["runbooks", "show", "Deploy"], model, live: false) as? [String: Any]
        XCTAssertEqual((shown?["blocks"] as? [[String: Any]])?.first?["code"] as? String, "uname -a")
        do { try await run(["runbooks", "run", "Deploy", UUID().uuidString], model, live: false)
            XCTFail("Running needs the app")
        } catch WorkspaceError.invalid { }
        let tab = model.tabs[0]
        tab.terminalReady = true
        tab.environment = .production
        do { try await run(["runbooks", "run", "Deploy", tab.id.uuidString], model)
            XCTFail("Production runbooks are reviewed in Gloamux")
        } catch WorkspaceError.invalid { }

        let history = try await run(["hosts", "history"], model, live: false) as? [Any]
        XCTAssertEqual(history?.count, 0)
        do { try await run(["tabs", "connect", "not a target"], model)
            XCTFail("Accepted a bad target")
        } catch is WorkspaceCommand.Usage { }
        let before = model.tabs.count
        let opened = try await run(["tabs", "connect", "tester@127.0.0.1:9"], model) as? [String: Any]
        XCTAssertEqual(model.tabs.count, before + 1)
        XCTAssertEqual(model.tabs.last?.id.uuidString, opened?["id"] as? String)
        XCTAssertEqual(model.tabs.last?.host, "127.0.0.1")

        // The rest of the tab's connection form: a key or the agent, a jump host, a proxy.
        try await run(["sessions", "add", "Bastion", "ssh", "198.51.100.5", "ops"], model)
        try await run(
            ["tabs", "connect", "tester@127.0.0.1:9", "key=/tmp/id_test", "jump=Bastion", "forward-agent=on", "encoding=big5"],
            model
        )
        let keyed = try XCTUnwrap(model.tabs.last)
        XCTAssertEqual(keyed.identityPath, "/tmp/id_test")
        XCTAssertFalse(keyed.useAgent)
        XCTAssertEqual(keyed.jumpPath.count, 1)
        XCTAssertTrue(keyed.forwardsAgent)
        XCTAssertEqual(keyed.encoding, .big5)
        try await run(["tabs", "connect", "tester@127.0.0.1:9", "agent=on", "proxy=http", "proxy-host=127.0.0.1"], model)
        let agent = try XCTUnwrap(model.tabs.last)
        XCTAssertTrue(agent.useAgent)
        XCTAssertNil(agent.identityPath)
        XCTAssertTrue(agent.useProxy)
        XCTAssertEqual(agent.proxyKind, .http)
        XCTAssertEqual(agent.proxyPort, "1080")
        try await run(["tabs", "connect", "tester@127.0.0.1:9", "agent=on", "key=/tmp/id_test"], model)
        let both = try XCTUnwrap(model.tabs.last)
        XCTAssertTrue(both.useAgent, "As in the form, the agent and a key file go together")
        XCTAssertEqual(both.identityPath, "/tmp/id_test")
        let count = model.tabs.count
        for bad in [["confirm=on"], ["key=relative/key"], ["agent=maybe"], ["jump=Nowhere"], ["colour=red"]] {
            do { try await run(["tabs", "connect", "tester@127.0.0.1:9"] + bad, model)
                XCTFail("Accepted \(bad)")
            } catch is WorkspaceCommand.Usage { } catch WorkspaceError.invalid { }
        }
        XCTAssertEqual(model.tabs.count, count, "A refused connect opens no tab")
        XCTAssertEqual(model.sessionTree.nodes.filter { $0.connection != nil }.count, 1, "connect saves nothing")
        await model.closeAll()
    }

    /// tabs show reports what the Terminal menu shows checked, and tabs colors - is Use default colors.
    func testTabShowsTerminalMenuStateAndColorsReset() async throws {
        let model = try workspace()
        let tab = model.tabs[0]
        tab.terminalReady = true
        let id = tab.id.uuidString
        var shown = try await run(["tabs", "show", id], model) as? [String: Any]
        XCTAssertEqual(shown?["timestamps"] as? Bool, false)
        XCTAssertEqual(shown?["copyMode"] as? Bool, false)
        XCTAssertEqual(shown?["recording"] as? Bool, false)
        XCTAssertTrue(shown?["colors"] is NSNull)
        XCTAssertTrue(shown?["highlights"] is NSNull)
        XCTAssertNil(shown?["broadcast"], "Only a split has broadcast")
        XCTAssertEqual(shown?["view"] as? String, "terminal", "The window shows the selected tab's terminal")
        try await run(["tabs", "view", id, "session-log"], model)
        shown = try await run(["tabs", "show", id], model) as? [String: Any]
        XCTAssertEqual(shown?["view"] as? String, "session-log")
        try await run(["tabs", "view", id, "terminal"], model)

        model.toggleTimestamps()
        let names = ColorScheme.ansiNames
        let keys = ["text", "text(bold)", "background"] + names + names.map { "\($0)(bold)" }
        let scheme = FileManager.default.temporaryDirectory.appendingPathComponent("Dusk-\(UUID()).xcs")
        try Data(("[Color Scheme]\r\n" + keys.map { "\($0)=102030\r\n" }.joined()).utf8).write(to: scheme)
        defer { try? FileManager.default.removeItem(at: scheme) }
        try await run(["tabs", "colors", id, scheme.path], model)
        shown = try await run(["tabs", "show", id], model) as? [String: Any]
        XCTAssertEqual(shown?["timestamps"] as? Bool, true, "Set in the menu, read at the command line")
        XCTAssertEqual(shown?["colors"] as? String, scheme.deletingPathExtension().lastPathComponent)

        try await run(["tabs", "colors", id, "-"], model)
        XCTAssertNil(tab.colorScheme)
        shown = try await run(["tabs", "show", id], model) as? [String: Any]
        XCTAssertTrue(shown?["colors"] is NSNull)
        do { try await run(["tabs", "colors", id, "dark.xcs"], model)
            XCTFail("Relative paths are made absolute by the command line")
        } catch is WorkspaceCommand.Usage { }
    }

    /// A quick connection names no saved session: Save rule keeps the rule on the tab, and tabs show lists no session.
    func testQuickConnectionKeepsForwardingRulesOnTheTab() async throws {
        let model = try workspace()
        let opened = try await run(["tabs", "connect", "tester@127.0.0.1:9"], model) as? [String: Any]
        let tab = try XCTUnwrap(model.tabs.last)
        XCTAssertNotNil(tab.savedSessionID, "Reconnecting relies on it")
        let shown = try await run(["tabs", "show", try XCTUnwrap(opened?["id"] as? String)], model) as? [String: Any]
        XCTAssertNil(shown?["session"])
        let rule = ForwardingRule(kind: .local, listenPort: 0, host: "127.0.0.1", port: 80)
        try model.changeForwardingRules(tab) { $0.append(rule) }
        XCTAssertEqual(tab.forwardingRules, [rule])
        XCTAssertTrue(model.sessionTree.nodes.isEmpty, "Nothing is saved")
        await model.closeAll()
    }

    func testFTPSCertificateIsSetShownAndForgotten() async throws {
        let model = try workspace()
        try await run(["sessions", "add", "Files", "ftps", "198.51.100.9", "ops", "21"], model)
        let fingerprint = String(repeating: "ab", count: 32)
        var shown = try await run(["sessions", "show", "Files"], model, live: false) as? [String: Any]
        XCTAssertTrue(shown?["certificate"] is NSNull)
        try await run(["sessions", "cert", "Files", fingerprint], model, live: false)
        shown = try await run(["sessions", "show", "Files"], model, live: false) as? [String: Any]
        XCTAssertEqual(shown?["certificate"] as? String, fingerprint)
        for bad in ["SHA256:abc", "", String(repeating: "z", count: 64)] {
            do { try await run(["sessions", "cert", "Files", bad], model, live: false)
                XCTFail("Accepted \(bad)")
            } catch is WorkspaceCommand.Usage { }
        }
        try await run(["sessions", "cert", "Files", "-"], model, live: false)
        shown = try await run(["sessions", "show", "Files"], model, live: false) as? [String: Any]
        XCTAssertTrue(shown?["certificate"] is NSNull)
        try await run(["sessions", "add", "Plain", "ftp", "198.51.100.9", "ops", "21"], model)
        shown = try await run(["sessions", "show", "Plain"], model, live: false) as? [String: Any]
        XCTAssertNil(shown?["certificate"], "Plain FTP has no certificate")
        do { try await run(["sessions", "cert", "Plain", "-"], model, live: false)
            XCTFail("Plain FTP has no certificate")
        } catch is WorkspaceCommand.Usage { }
    }

    func testOtherConnectionsAreCreatedAndEditedLikeTheForm() async throws {
        let model = try workspace()
        let folder = try await run(["sessions", "mkdir", "Lab"], model) as? [String: String]
        let added = try await run(
            [
                "sessions",
                "add-other",
                "Switch",
                "serial",
                "/dev/cu.usbserial-1",
                "baud=115200",
                "data-bits=7",
                "parity=even",
                "stop-bits=2",
                "flow=dtr-dsr",
                "encoding=big5",
                "folder=Lab",
            ],
            model
        ) as? [String: String]
        let id = try XCTUnwrap(added?["id"])
        let node = try XCTUnwrap(model.sessionTree.node(try XCTUnwrap(UUID(uuidString: id))))
        XCTAssertEqual(node.parent?.uuidString, folder?["id"])
        XCTAssertEqual(node.container?.serialSettings, SerialPort.Settings(baud: 115200, format: "7E2", flow: .dtrDsr))
        XCTAssertEqual(node.container?.encoding, .big5)
        let shown = try await run(["sessions", "show", "Switch"], model) as? [String: Any]
        XCTAssertEqual(shown?["parity"] as? String, "even")
        XCTAssertEqual(shown?["flow"] as? String, "dtr-dsr")
        XCTAssertEqual(shown?["encoding"] as? String, "big5")

        try await run(
            ["sessions", "edit-other", "Switch", "parity=-", "flow=xon-xoff", "encoding=-", "target=/dev/cu.usbmodem2"],
            model
        )
        let edited = try XCTUnwrap(model.sessionTree.node(try XCTUnwrap(UUID(uuidString: id)))?.container)
        XCTAssertEqual(edited.serialSettings.format, "7N2")
        XCTAssertEqual(edited.serialSettings.flow, .software)
        XCTAssertNil(edited.encoding)
        XCTAssertEqual(edited.target, "/dev/cu.usbmodem2")

        try await run(
            ["sessions", "add-other", "Pod", "kubectl", "web-0", "context=prod", "namespace=shop", "container=app"],
            model
        )
        let pod = try XCTUnwrap(model.sessionTree.nodes.first { $0.name == "Pod" }?.container)
        XCTAssertEqual(pod.commandLine, "kubectl --context prod -n shop exec -it web-0 -c app -- /bin/sh")
        try await run(["sessions", "add-other", "Old router", "telnet", "10.0.0.1", "port=2323"], model)
        XCTAssertEqual(model.sessionTree.nodes.first { $0.name == "Old router" }?.container?.effectivePort, 2323)

        for bad in [
            ["Bad", "serial", "/dev/cu.x", "baud=12345"],
            ["Bad", "serial", "/dev/cu.x", "region=us"],
            ["Bad", "rdp", "host"],
            ["Bad", "serial", "/etc/passwd"],
            ["Bad", "docker", "web", "shell"],
        ] {
            do { try await run(["sessions", "add-other"] + bad, model)
                XCTFail("\(bad) was accepted")
            } catch { }
        }
        let ports = try await run(["sessions", "serial-ports"], model)
        XCTAssertNotNil(ports as? [String])
    }

    func testConnectionOptionsMatchTheEditForm() async throws {
        let model = try workspace()
        try await run(["sessions", "add", "Bastion", "ssh", "bastion.example.com", "ops"], model)
        try await run(["sessions", "add", "Web", "ssh", "web.example.com", "ops", "2222"], model)
        try await run([
            "sessions",
            "options",
            "Web",
            "jump=Bastion",
            "startup=cd /srv\\nls",
            "x11=on",
            "forward-agent=on",
            "open-files=on",
            "files=sftp",
            "algorithms=compatible",
            "encoding=big5",
        ], model)
        var web = try XCTUnwrap(model.sessionTree.nodes.first { $0.name == "Web" }?.connection)
        XCTAssertEqual(web.jumpSessionID, model.sessionTree.nodes.first { $0.name == "Bastion" }?.id)
        XCTAssertEqual(web.startupCommands, "cd /srv\nls")
        XCTAssertEqual(web.forwardsX11, true)
        XCTAssertEqual(web.forwardsAgent, true)
        XCTAssertEqual(web.opensFiles, true)
        XCTAssertEqual(web.fileProtocol, .sftp)
        XCTAssertEqual(web.encoding, .big5)
        XCTAssertEqual(web.sshAlgorithms, .compatible)
        XCTAssertEqual(ConnectionService.sshTarget(web).sshAlgorithms, .compatible, "The connection uses the saved algorithms.")
        let shown = try await run(["sessions", "show", "Web"], model) as? [String: Any]
        XCTAssertEqual(shown?["jump"] as? String, "Bastion")
        XCTAssertEqual(shown?["x11"] as? Bool, true)
        XCTAssertEqual(shown?["algorithms"] as? String, "compatible")
        XCTAssertEqual(shown?["agent"] as? Bool, false)

        // The form's SSH agent box goes with a key file: both are tried, and turning it off keeps the key.
        try await run(["sessions", "auth", "Web", "key", "/tmp/id_web"], model)
        try await run(["sessions", "options", "Web", "agent=on"], model)
        web = try XCTUnwrap(model.sessionTree.nodes.first { $0.name == "Web" }?.connection)
        XCTAssertEqual(web.identityPath, "/tmp/id_web")
        XCTAssertEqual(web.usesAgent, true)
        let both = try await run(["sessions", "show", "Web"], model) as? [String: Any]
        XCTAssertEqual(both?["auth"] as? String, "key")
        XCTAssertEqual(both?["agent"] as? Bool, true)
        try await run(["sessions", "options", "Web", "agent=off"], model)
        web = try XCTUnwrap(model.sessionTree.nodes.first { $0.name == "Web" }?.connection)
        XCTAssertEqual(web.identityPath, "/tmp/id_web")
        XCTAssertNil(web.usesAgent)
        try await run(["sessions", "auth", "Web", "questions"], model)
        do { try await run(["sessions", "options", "Web", "agent=on"], model)
            XCTFail("The agent box belongs to password or key sign-in")
        } catch is WorkspaceCommand.Usage { }
        try await run(["sessions", "auth", "Web", "password"], model)

        do { try await run(["sessions", "options", "Web", "algorithms=legacy"], model)
            XCTFail("An unknown algorithm set was accepted")
        } catch { }

        // A loop through jump hosts, and a proxy beside a jump host, are refused as the form refuses them.
        do { try await run(["sessions", "options", "Bastion", "jump=Web"], model)
            XCTFail("A jump loop was accepted")
        } catch { }
        do { try await run(["sessions", "options", "Web", "proxy=http", "proxy-host=proxy.example.com"], model)
            XCTFail("Proxy and jump host were both set")
        } catch { }
        try await run(
            [
                "sessions",
                "options",
                "Web",
                "jump=-",
                "proxy=http",
                "proxy-host=proxy.example.com",
                "startup=-",
                "x11=off",
                "algorithms=modern",
                "encoding=utf8",
            ],
            model
        )
        web = try XCTUnwrap(model.sessionTree.nodes.first { $0.name == "Web" }?.connection)
        XCTAssertNil(web.sshAlgorithms, "Modern is the default and is not stored.")
        XCTAssertEqual(web.proxy, ProxyConfiguration(kind: .http, host: "proxy.example.com", port: 1080))
        XCTAssertNil(web.jumpSessionID)

        // Several jump hosts, first dialed first; a repeated one is refused.
        try await run(["sessions", "add", "Inner", "ssh", "inner.example.com", "ops"], model)
        try await run(["sessions", "options", "Web", "jump=Bastion,Inner"], model)
        web = try XCTUnwrap(model.sessionTree.nodes.first { $0.name == "Web" }?.connection)
        let ids = ["Bastion", "Inner"].compactMap { name in model.sessionTree.nodes.first { $0.name == name }?.id }
        XCTAssertEqual(web.jumpPath, ids)
        XCTAssertNil(web.proxyHost, "The proxy belongs on the jump host")
        let listed = try await run(["sessions", "show", "Web"], model) as? [String: Any]
        XCTAssertEqual(listed?["jump"] as? String, "Bastion,Inner")
        do { try await run(["sessions", "options", "Web", "jump=Bastion,Bastion"], model)
            XCTFail("A repeated hop was accepted")
        } catch { }
        try await run(["sessions", "options", "Web", "jump=-"], model)
        web = try XCTUnwrap(model.sessionTree.nodes.first { $0.name == "Web" }?.connection)
        XCTAssertTrue(web.jumpPath.isEmpty)
        XCTAssertNil(web.earlierJumpSessionIDs)
        XCTAssertNil(web.startupCommands)
        XCTAssertNil(web.forwardsX11)
        XCTAssertNil(web.encoding)
        try await run(["sessions", "options", "Web", "proxy=-"], model)
        XCTAssertNil(model.sessionTree.nodes.first { $0.name == "Web" }?.connection?.proxyHost)

        // Whether a session asks on every connection needs the owner, in the running app.
        XCTAssertEqual(shown?["confirm"] as? Bool, true, "A new session confirms each connection, as from the form")
        do { try await run(["sessions", "options", "Web", "confirm=off"], model, live: false)
            XCTFail("confirm changed without the app")
        } catch { }
        do { try await run(["sessions", "options", "Web", "bogus=1"], model)
            XCTFail("An unknown option was accepted")
        } catch { }
        try await run(["sessions", "add", "Files", "ftp", "ftp.example.com", "-"], model)
        do { try await run(["sessions", "options", "Files", "x11=on"], model)
            XCTFail("FTP took an SSH option")
        } catch { }
    }

    func testRemoteDesktopOptionsAndGatewayMatchTheForm() async throws {
        let model = try workspace()
        try await run(["sessions", "add", "Bastion", "ssh", "bastion.example.com", "ops"], model)
        try await run(["sessions", "add", "Desk", "rdp", "10.0.0.5", "admin"], model)
        try await run(
            [
                "sessions",
                "edit-other",
                "Desk",
                "gateway=Bastion",
                "resolution=1920x1080",
                "retina=on",
                "quality=low",
                "clipboard=off",
            ],
            model
        )
        var desk = try XCTUnwrap(model.sessionTree.nodes.first { $0.name == "Desk" }?.container)
        XCTAssertEqual(desk.gatewaySessionID, model.sessionTree.nodes.first { $0.name == "Bastion" }?.id)
        XCTAssertEqual(desk.desktopResolution, DesktopResolution(width: 1920, height: 1080))
        XCTAssertEqual(desk.desktopQuality, .low)
        XCTAssertEqual(desk.sharesClipboard, false)
        let shown = try await run(["sessions", "show", "Desk"], model) as? [String: Any]
        XCTAssertEqual(shown?["gateway"] as? String, "Bastion")
        XCTAssertEqual(shown?["resolution"] as? String, "1920x1080")
        // Retina applies only when the desktop follows the window.
        XCTAssertEqual(shown?["retina"] as? Bool, false)
        try await run(["sessions", "edit-other", "Desk", "gateway=-", "resolution=fit", "quality=lan", "clipboard=-"], model)
        desk = try XCTUnwrap(model.sessionTree.nodes.first { $0.name == "Desk" }?.container)
        XCTAssertNil(desk.gatewaySessionID)
        XCTAssertNil(desk.desktopResolution)
        XCTAssertNil(desk.desktopQuality)
        XCTAssertNil(desk.sharesClipboard)
        for bad in ["resolution=1000x1000", "quality=best", "retina=maybe", "gateway=Desk"] {
            do { try await run(["sessions", "edit-other", "Desk", bad], model)
                XCTFail("\(bad) was accepted")
            } catch { }
        }
        try await run(["sessions", "add", "Mac", "vnc", "mac.local", "-"], model)
        do { try await run(["sessions", "edit-other", "Mac", "quality=low"], model)
            XCTFail("VNC took an RDP setting")
        } catch { }
        XCTAssertEqual(DesktopResolution("2560x1440"), DesktopResolution(width: 2560, height: 1440))
        XCTAssertNil(DesktopResolution("1234x567"))
    }

    func testHostKeysRecordingsAndAgentHistoryMatchTheirWindows() async throws {
        let model = try workspace()
        let key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl"
        try model.knownHosts.trust(endpoint: "[web.example.com]:22", key: key)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("gloamux-known-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        try await run(["hosts", "export", file.path], model)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "web.example.com " + key + "\n")
        try await run(["hosts", "remove", "[web.example.com]:22"], model)
        XCTAssertTrue(model.knownHosts.trusted.isEmpty)
        XCTAssertFalse(model.knownHosts.history.isEmpty)
        try await run(["hosts", "clear-history"], model)
        XCTAssertTrue(model.knownHosts.history.isEmpty)
        do { try await run(["hosts", "discover", "nowhere"], model)
            XCTFail("An unknown source was accepted")
        } catch { }

        let folder = model.recordings.folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let cast = folder.appendingPathComponent("2026-11-23 10.00.00 web.cast")
        try Data(
            "{\"version\":2,\"width\":80,\"height\":24,\"title\":\"web\",\"timestamp\":1795000000,\"duration\":1.5}\n[0.5,\"o\",\"hi\"]\n"
                .utf8
        ).write(to: cast)
        let listed = try await run(["recordings", "list"], model) as? [[String: Any]]
        XCTAssertEqual(listed?.first?["file"] as? String, cast.lastPathComponent)
        XCTAssertEqual(listed?.first?["title"] as? String, "web")
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("gloamux-cast-\(UUID()).cast")
        addTeardownBlock { try? FileManager.default.removeItem(at: copy) }
        try await run(["recordings", "export", cast.lastPathComponent, copy.path], model)
        XCTAssertEqual(try Data(contentsOf: copy), try Data(contentsOf: cast))
        do { try await run(["recordings", "export", cast.lastPathComponent, copy.path], model)
            XCTFail("An existing file was overwritten")
        } catch { }
        try await run(["recordings", "remove", cast.lastPathComponent], model)
        XCTAssertTrue(model.recordings.saved.isEmpty)

        model.agents.record(client: "test", action: "Listed sessions", outcome: "0 shown")
        XCTAssertFalse(model.agents.history.isEmpty)
        try await run(["agents", "clear-history"], model)
        XCTAssertTrue(model.agents.history.isEmpty)
    }
}
