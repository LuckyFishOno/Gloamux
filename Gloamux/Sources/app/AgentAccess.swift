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
        public let date: Date
        public let client: String
        public let action: String
        public var session: String?
        public var detail: String?
        public let outcome: String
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

    func propose(_ proposal: Proposal) {
        proposals.append(proposal)
        if proposals.count > Self.proposalLimit {
            proposals.removeFirst(proposals.count - Self.proposalLimit)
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
        history.append(Event(date: Date(), client: client, action: action, session: session, detail: detail, outcome: outcome))
        if history.count > Self.historyLimit {
            history.removeFirst(history.count - Self.historyLimit)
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
                    output: SecretRedaction.redact(String(decoding: output.output, as: UTF8.self)),
                    errors: SecretRedaction.redact(String(decoding: output.errors, as: UTF8.self)),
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

    /// Tells the user that an agent waits for review while Gloamux is in the background. The notification names the
    /// agent and the session but not the command, since it can appear on the lock screen.
    func notifyAgentReview(_ proposal: AgentAccess.Proposal) {
        guard NSApp?.isActive != true else { return }
        CommandNotifier.shared.model = self
        CommandNotifier.shared.notify(
            title: T("An AI agent is waiting for your review"),
            body: String(format: T("%@ wants to run a command on %@."), proposal.client, proposal.session),
            tab: proposal.tabID
        )
    }
}
