import AppKit
import Ssh

/// What AI agents may do through `gloamux mcp`, for one workspace folder. Nothing is allowed until the user turns
/// agent access on in Settings › Agents and allows a saved session. Agents see allowed sessions by name and
/// destination, open them in Gloamux, read only what the user shares, and propose commands that run only after the
/// user reviews them in Gloamux, or read-only commands where the user lets those run on their own. Passwords and keys
/// never leave Gloamux.
@MainActor
public final class AgentAccess: ObservableObject {
    struct Settings: Codable, Equatable {
        var enabled = false
        var sessions: [UUID] = []
        /// Allowed sessions where read-only commands from `run_command` run without review.
        var readOnlyRuns: [UUID] = []

        init() { }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
            sessions = try container.decodeIfPresent([UUID].self, forKey: .sessions) ?? []
            readOnlyRuns = try container.decodeIfPresent([UUID].self, forKey: .readOnlyRuns) ?? []
        }
    }

    /// One thing an agent asked for, and what happened.
    public struct Event: Codable, Identifiable, Equatable {
        public var id = UUID()
        public var date: Date
        public let client: String
        public let action: String
        public var session: String?
        public var detail: String?
        public let outcome: String
        /// How many times in a row the same request had the same outcome; nil for once. The date is the latest.
        public var repeats: Int?
    }

    /// Terminal text the user chose to show agents.
    public struct Excerpt: Identifiable, Equatable {
        public let id: UUID
        public let date: Date
        public let session: String
        public let text: String
    }

    /// A command an agent wants to run, held until the user answers in Gloamux. It belongs to one live terminal:
    /// once that terminal reconnects or closes, the proposal can no longer run. `propose_command` types it into the
    /// terminal; `run_command` runs it on a channel of its own on the same connection and keeps what it printed.
    public struct Proposal: Identifiable, Equatable {
        public enum Status: String { case waiting, sent, declined, expired, revoked, running, finished, failed }
        public enum Kind: String { case terminal, run }
        /// What a command from `run_command` printed, with recognized secrets removed, and how it ended.
        public struct Result: Equatable {
            public var status: Int?
            public var output: String
            public var errors: String
            public var truncated = false
            public var timedOut = false
        }

        public let id: UUID
        public var kind = Kind.terminal
        public let date: Date
        public let client: String
        public let tabID: UUID
        let terminalID: UUID
        public let sessionID: UUID
        public let session: String
        public let destination: String
        public let command: String
        public let reason: String?
        public var status: Status
        /// Seconds a `run_command` command may run.
        var timeout: Int64 = 30
        /// Whether it ran without review.
        public var automatic = false
        public var result: Result?
        /// Why a `run_command` command could not run.
        public var failure: String?
        public var finished: Date?
    }

    static let historyLimit = 500
    /// Bytes of output and error text together that `run_command` keeps for an agent.
    static let outputLimit = 65536
    static let excerptLimit = 20
    static let proposalLimit = 50
    /// Commands waiting for review at once, from every agent. More are refused, so a flood never pushes one out.
    static let waitingLimit = 20
    /// How long a command waits for review before it expires unread.
    nonisolated(unsafe) static var reviewLifetime: TimeInterval = 15 * 60
    /// Requests that only read what agents may see. When the history is full, these go first, so a flood of them
    /// cannot push out refusals or commands.
    static let routineActions: Set<String> = ["Listed sessions", "Read shared output", "Found open session"]

    @Published private(set) var settings = Settings()
    @Published public private(set) var history: [Event] = []
    @Published public private(set) var excerpts: [Excerpt] = []
    @Published public private(set) var proposals: [Proposal] = []

    private let settingsURL: URL
    private let historyURL: URL
    private static var shared: [URL: AgentAccess] = [:]

    /// The one store for a workspace folder, so every window of it sees the same permissions and requests.
    static func store(for storage: URL) -> AgentAccess {
        let key = storage.standardizedFileURL
        if let existing = shared[key] {
            return existing
        }
        let store = AgentAccess(storage: key)
        shared[key] = store
        return store
    }

    private init(storage: URL) {
        settingsURL = storage.appendingPathComponent("agent-access.json")
        historyURL = storage.appendingPathComponent("agent-activity.json")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if
            let data = try? Data(contentsOf: settingsURL),
            let value = try? decoder.decode(Settings.self, from: data)
        {
            settings = value
        }
        if
            let data = try? Data(contentsOf: historyURL),
            let value = try? decoder.decode([Event].self, from: data)
        {
            history = value
        }
    }

    public var enabled: Bool {
        settings.enabled
    }

    public var allowedSessions: [UUID] {
        settings.sessions
    }

    public func allows(_ session: UUID) -> Bool {
        settings.enabled && settings.sessions.contains(session)
    }

    /// Whether read-only commands run without review in this session, before its environment is considered.
    public func runsReadOnly(_ session: UUID) -> Bool {
        allows(session) && settings.readOnlyRuns.contains(session)
    }

    // MARK: Permissions

    public func setEnabled(_ on: Bool) {
        settings.enabled = on
        save()
        if !on {
            revokeProposals { _ in true }
        }
        record(client: "Gloamux", action: on ? "Agent access turned on" : "Agent access turned off", outcome: "done")
    }

    public func allow(_ session: UUID, name: String) {
        guard !settings.sessions.contains(session) else { return }
        settings.sessions.append(session)
        save()
        record(client: "Gloamux", action: "Session allowed", session: name, outcome: "done")
    }

    public func revoke(_ session: UUID, name: String) {
        settings.sessions.removeAll { $0 == session }
        settings.readOnlyRuns.removeAll { $0 == session }
        save()
        revokeProposals { $0.sessionID == session }
        record(client: "Gloamux", action: "Session access removed", session: name, outcome: "done")
    }

    /// Lets read-only commands from agents run without review in an allowed session, or makes every command wait for
    /// review again.
    public func setReadOnlyRuns(_ session: UUID, name: String, _ on: Bool) {
        guard settings.sessions.contains(session), on != settings.readOnlyRuns.contains(session) else { return }
        if on {
            settings.readOnlyRuns.append(session)
        } else {
            settings.readOnlyRuns.removeAll { $0 == session }
        }
        save()
        record(
            client: "Gloamux",
            action: on ? "Read-only commands run without review" : "Every command waits for review",
            session: name,
            outcome: "done"
        )
    }

    /// Turns access off and forgets every allowed session; waiting proposals can no longer run.
    public func revokeAll() {
        settings = Settings()
        save()
        excerpts = []
        revokeProposals { _ in true }
        record(client: "Gloamux", action: "All agent access revoked", outcome: "done")
    }

    /// Drops sessions that no longer exist in the tree.
    func prune(existing: Set<UUID>) {
        let kept = settings.sessions.filter(existing.contains)
        let runs = settings.readOnlyRuns.filter(kept.contains)
        if kept != settings.sessions || runs != settings.readOnlyRuns {
            settings.sessions = kept
            settings.readOnlyRuns = runs
            save()
        }
    }

    private func revokeProposals(_ matching: (Proposal) -> Bool) {
        for index in proposals.indices where proposals[index].status == .waiting && matching(proposals[index]) {
            proposals[index].status = .revoked
        }
    }

    // MARK: Shared text and proposals

    /// Keeps `text` for agents with recognized secrets removed. It is redacted whole, before it is shortened, because a
    /// cut could take away the part that makes a secret recognizable.
    @discardableResult
    func share(_ text: String, session: String) -> Excerpt? {
        let trimmed = SecretRedaction.redact(text).trimmingCharacters(in: .newlines)
        guard !trimmed.isEmpty else { return nil }
        let excerpt = Excerpt(id: UUID(), date: Date(), session: session, text: String(trimmed.utf8.suffix(65536)) ?? trimmed)
        excerpts.append(excerpt)
        if excerpts.count > Self.excerptLimit {
            excerpts.removeFirst(excerpts.count - Self.excerptLimit)
        }
        record(client: "Gloamux", action: "Output shared with agents", session: session, outcome: "done")
        return excerpt
    }

    public func clearExcerpts() {
        excerpts = []
    }

    /// Whether another command may wait for review.
    var acceptsReview: Bool {
        expireUnreviewed()
        return proposals.filter { $0.status == .waiting }.count < Self.waitingLimit
    }

    func propose(_ proposal: Proposal) {
        expireUnreviewed()
        proposals.append(proposal)
        // Only answered commands are forgotten; waiting and running ones stay until they end.
        while
            proposals.count > Self.proposalLimit,
            let index = proposals.firstIndex(where: { ![.waiting, .running].contains($0.status) })
        {
            proposals.remove(at: index)
        }
    }

    /// Ends commands that waited for review longer than `reviewLifetime`, so one found much later cannot run.
    func expireUnreviewed(now: Date = Date()) {
        for index in proposals.indices
            where proposals[index].status == .waiting && now.timeIntervalSince(proposals[index].date) > Self.reviewLifetime
        {
            proposals[index].status = .expired
            record(
                client: proposals[index].client,
                action: "Command not run",
                session: proposals[index].session,
                detail: proposals[index].command,
                outcome: "not reviewed within 15 minutes"
            )
        }
    }

    func proposal(_ id: UUID) -> Proposal? {
        proposals.first { $0.id == id }
    }

    /// The proposal waiting in a tab, oldest first.
    public func waiting(in tab: UUID) -> Proposal? {
        proposals.first { $0.tabID == tab && $0.status == .waiting }
    }

    func setStatus(_ id: UUID, _ status: Proposal.Status) {
        guard let index = proposals.firstIndex(where: { $0.id == id }) else { return }
        proposals[index].status = status
    }

    /// Records how a `run_command` command ended.
    func finish(_ id: UUID, result: Proposal.Result?, failure: String? = nil) {
        guard let index = proposals.firstIndex(where: { $0.id == id }) else { return }
        proposals[index].result = result
        proposals[index].failure = failure
        proposals[index].status = result == nil ? .failed : .finished
        proposals[index].finished = Date()
    }

    /// The latest command an agent ran in this tab with `run_command`, for the note the tab shows.
    public func latestRun(in tab: UUID) -> Proposal? {
        proposals.last { $0.tabID == tab && $0.kind == .run && [.running, .finished, .failed].contains($0.status) }
    }

    // MARK: History

    func record(client: String, action: String, session: String? = nil, detail: String? = nil, outcome: String) {
        let event = Event(date: Date(), client: client, action: action, session: session, detail: detail, outcome: outcome)
        if
            var last = history.last, last.client == client, last.action == action, last.session == session,
            last.detail == detail, last.outcome == outcome
        {
            // An agent that polls adds one line, not one per call.
            last.date = event.date
            last.repeats = (last.repeats ?? 1) + 1
            history[history.count - 1] = last
        } else {
            history.append(event)
        }
        while history.count > Self.historyLimit {
            let index = history.firstIndex { Self.routineActions.contains($0.action) } ?? 0
            history.remove(at: index)
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(history) {
            try? writePrivate(data, to: historyURL)
        }
    }

    public func clearHistory() {
        history = []
        try? FileManager.default.removeItem(at: historyURL)
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(settings) {
            try? writePrivate(data, to: settingsURL)
        }
    }
}

/// How `run_command` reaches a session's server; tests replace it.
struct AgentRunner {
    /// Whether the tab's connection can run a command beside its terminal: SSH connections can.
    var available: @MainActor (SessionTab) -> Bool
    var run: @MainActor (SessionTab, String, Int64) async throws -> SSHCommandOutput

    static let ssh = AgentRunner(available: { $0.session != nil }) { tab, command, timeout in
        guard let session = tab.session else { throw WorkspaceError.disconnected }
        return try await session.capture(command, limit: AgentAccess.outputLimit, timeoutSeconds: timeout)
    }
}

extension WorkspaceModel {
    public var agents: AgentAccess {
        AgentAccess.store(for: storage)
    }

    static var agentRunner = AgentRunner.ssh

    /// The text selected in the focused terminal, if any, with recognized secrets removed. Only a terminal counts: the
    /// focused text view can also belong to a password field.
    static func terminalSelection() -> String? {
        guard let view = NSApp?.keyWindow?.firstResponder as? TerminalTextView else { return nil }
        return view.redactedSelection()
    }

    /// Lines read above the screen to recognize a secret that starts there. They are not shared.
    static let sharedContextLines = 200

    /// Shares a terminal's selection, or else the output of its last command, or else the screen, with agents.
    func shareWithAgents(_ tab: SessionTab, selection: String? = nil) {
        let screen = tab.screen
        var text = selection ?? ""
        if
            text.isEmpty, let mark = screen.commandMarks.last(where: { $0.outputLine != nil && $0.endLine != nil }),
            let output = mark.outputLine, let end = mark.endLine, end > output
        {
            text = (mark.command.map { "$ " + $0 + "\n" } ?? "") + screen.unwrappedText(lines: output..<end)
        }
        if text.isEmpty {
            let top = screen.absoluteLine(ofRow: 0)
            // The screen can start inside a key or a wrapped token, which only the lines above it reveal.
            let above = max(screen.trimmedLines, top - Self.sharedContextLines)..<top
            text = SecretRedaction.redact(
                screen.unwrappedText(lines: top..<(top + screen.rows)),
                before: screen.unwrappedText(lines: above),
                after: ""
            )
        }
        agents.share(text, session: tab.title)
    }

    /// Runs or declines the command an agent proposed in this tab, after the user has read it.
    func answerAgentProposal(_ tab: SessionTab, run: Bool) {
        agents.expireUnreviewed()
        guard let proposal = agents.waiting(in: tab.id) else { return }
        guard run else {
            agents.setStatus(proposal.id, .declined)
            agents.record(
                client: proposal.client,
                action: "Command declined",
                session: proposal.session,
                detail: proposal.command,
                outcome: "declined"
            )
            return
        }
        guard !workspaceLocked else { return }
        if proposal.kind == .run {
            guard
                agents.allows(proposal.sessionID), tab.terminalID == proposal.terminalID, tab.connected,
                Self.agentRunner.available(tab)
            else {
                agents.setStatus(proposal.id, .expired)
                agents.record(
                    client: proposal.client,
                    action: "Command not run",
                    session: proposal.session,
                    detail: proposal.command,
                    outcome: "the session changed"
                )
                return
            }
            startAgentRun(proposal, in: tab)
            return
        }
        guard
            agents.allows(proposal.sessionID), tab.terminalID == proposal.terminalID, tab.connected, tab.terminalReady,
            !tab.readOnly,
            let bytes = TerminalKeyboard.pasteBytes(proposal.command, bracketed: tab.screen.bracketedPaste),
            enqueueTerminalInput(tab, bytes: bytes + tab.returnKey)
        else {
            agents.setStatus(proposal.id, .expired)
            agents.record(
                client: proposal.client,
                action: "Command not sent",
                session: proposal.session,
                detail: proposal.command,
                outcome: "the session changed"
            )
            return
        }
        trackTyping(tab, bytes + tab.returnKey)
        agents.setStatus(proposal.id, .sent)
        agents.record(
            client: proposal.client,
            action: "Command run after review",
            session: proposal.session,
            detail: proposal.command,
            outcome: "sent"
        )
    }

    /// Runs a `run_command` command on the tab's connection, beside its terminal, and keeps what it printed, with
    /// recognized secrets removed, for the agent.
    func startAgentRun(_ proposal: AgentAccess.Proposal, in tab: SessionTab) {
        let agents = agents
        agents.setStatus(proposal.id, .running)
        agents.record(
            client: proposal.client,
            action: proposal.automatic ? "Read-only command run without review" : "Command run after review",
            session: proposal.session,
            detail: proposal.command,
            outcome: "running"
        )
        Task { @MainActor in
            do {
                let output = try await Self.agentRunner.run(tab, proposal.command, proposal.timeout)
                agents.finish(proposal.id, result: AgentAccess.Proposal.Result(
                    status: output.status,
                    output: SecretRedaction.redact(Self.plainText(output.output)),
                    errors: SecretRedaction.redact(Self.plainText(output.errors)),
                    truncated: output.truncated,
                    timedOut: output.timedOut
                ))
                agents.record(
                    client: proposal.client,
                    action: "Command finished",
                    session: proposal.session,
                    detail: proposal.command,
                    outcome: output.timedOut
                        ? "stopped at the time limit"
                        : output.status.map { "exit \($0)" } ?? "no exit status"
                )
            } catch {
                let reason = message(for: error)
                agents.finish(proposal.id, result: nil, failure: reason)
                agents.record(
                    client: proposal.client,
                    action: "Command could not run",
                    session: proposal.session,
                    detail: proposal.command,
                    outcome: reason
                )
            }
        }
    }

    /// Output for an agent without terminal control: escape sequences and other control characters are removed, so
    /// they cannot hide or rewrite text where the agent shows it, or split a secret that redaction would recognize.
    /// Line breaks and tabs stay; CR LF becomes LF.
    nonisolated static func plainText(_ data: Data) -> String {
        var text = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n")
        let sequences = [
            "\u{1B}\\[[0-?]*[ -/]*[@-~]", // CSI, such as colours and cursor movement
            "\u{1B}\\][^\u{07}\u{1B}]*(\u{07}|\u{1B}\\\\)?", // OSC, such as window titles and links
            "\u{1B}[P^_X][^\u{1B}]*(\u{1B}\\\\)?", // DCS, PM, APC and SOS strings
            "\u{1B}[ -/]*[0-~]?", // other escapes
        ]
        for pattern in sequences {
            text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        text.unicodeScalars.removeAll { scalar in
            scalar != "\n" && scalar != "\t" && (scalar.value < 0x20 || (0x7F...0x9F).contains(scalar.value))
        }
        return text
    }

    /// Shows a command waiting for review. In front, Gloamux brings its tab forward. In the background, it selects
    /// the tab without taking focus from the app the user is in, and a notification names the agent and the session
    /// but not the command, since it can appear on the lock screen. Choosing the notification brings the tab forward.
    func presentAgentReview(_ proposal: AgentAccess.Proposal) {
        guard NSApp?.isActive != true else {
            reveal(tab: proposal.tabID)
            return
        }
        if sessionWindows[proposal.tabID] == nil, tabs.contains(where: { $0.id == proposal.tabID }) {
            selectTab(proposal.tabID)
            showTerminal()
        }
        CommandNotifier.shared.model = self
        CommandNotifier.shared.notify(
            title: T("An AI agent is waiting for your review"),
            body: String(format: T("%@ wants to run a command on %@."), proposal.client, proposal.session),
            tab: proposal.tabID
        )
    }
}
