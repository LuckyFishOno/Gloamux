import AppKit
import SwiftUI

/// "Allow AI agents" in a saved session's right-click menu.
struct AgentAccessToggle: View {
    @ObservedObject var agents: AgentAccess
    let item: SessionTreeNode

    var body: some View {
        Toggle(T("Allow AI agents"), isOn: Binding(get: { agents.allowedSessions.contains(item.id) }, set: { on in
            if on {
                agents.allow(item.id, name: item.name)
            } else {
                agents.revoke(item.id, name: item.name)
            }
        }))
    }
}

/// Shows a command an agent proposed for this tab, with where it would run, until the user runs or declines it.
struct AgentReview: ViewModifier {
    @ObservedObject var model: WorkspaceModel
    @ObservedObject var agents: AgentAccess
    @ObservedObject var tab: SessionTab
    var visible = true

    init(model: WorkspaceModel, tab: SessionTab, visible: Bool = true) {
        self.model = model
        self.agents = model.agents
        self.tab = tab
        self.visible = visible
    }

    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { visible ? agents.waiting(in: tab.id) : nil }, set: { _ in })) { proposal in
            let stale = proposal.terminalID != tab.terminalID || !tab.connected
            VStack(alignment: .leading, spacing: 14) {
                Label(T("Run this command from an AI agent?"), systemImage: "sparkles").appFont(.title2.bold())
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                    GridRow { Text(T("Agent")).foregroundStyle(.secondary)
                        Text(proposal.client)
                    }
                    GridRow { Text(T("Session")).foregroundStyle(.secondary)
                        Text(proposal.session)
                    }
                    GridRow { Text(T("Runs on")).foregroundStyle(.secondary)
                        Text(proposal.destination).textSelection(.enabled)
                    }
                    if let reason = proposal.reason {
                        GridRow { Text(T("Reason")).foregroundStyle(.secondary)
                            Text(reason).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                ScrollView {
                    Text(proposal.command)
                        .appFont(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                // As tall as the command, up to 220 points; without fixedSize a sheet squeezed it to a sliver.
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: 220)
                .fixedSize(horizontal: false, vertical: true)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                .accessibilityIdentifier("agentCommand")
                if proposal.kind == .run {
                    // A security confirmation: what leaves Gloamux stays in view.
                    Text(T("It runs beside your terminal, and its output and exit status go back to the agent."))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if stale {
                    Label(
                        T("This session reconnected or closed, so the command can no longer run."),
                        systemImage: "exclamationmark.triangle"
                    )
                    .foregroundStyle(.orange)
                }
                DialogActions(
                    cancelTitle: T("Decline"),
                    cancel: { model.answerAgentProposal(tab, run: false) },
                    title: T("Run"),
                    enabled: !(stale || tab.readOnly),
                    returnConfirms: false,
                    identifier: "agentRunButton"
                ) {
                    model.answerAgentProposal(tab, run: true)
                }
            }
            .padding(24)
            .frame(width: 560)
        }
    }
}

/// A note over a pane while an agent's `run_command` command runs on its connection, and for a few seconds after, so
/// a command that ran beside the terminal is still seen. The full list is in Settings › Agents.
struct AgentRunNote: View {
    @ObservedObject var agents: AgentAccess
    let tab: UUID
    static let shownFor: TimeInterval = 8

    var body: some View {
        if let run = agents.latestRun(in: tab), run.status == .running || recent(run, at: Date()) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                if run.status == .running || recent(run, at: context.date) {
                    Label {
                        Text(summary(run)).lineLimit(1).truncationMode(.middle)
                    } icon: {
                        Image(systemName: run.status == .failed ? "exclamationmark.triangle" : "sparkles")
                    }
                    .appFont(.system(size: 11))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.regularMaterial, in: Capsule())
                    .frame(maxWidth: 420, alignment: .trailing)
                    .padding(10)
                    .help(run.command)
                    .allowsHitTesting(true)
                    .accessibilityIdentifier("agentRunNote")
                }
            }
        }
    }

    private func recent(_ run: AgentAccess.Proposal, at date: Date) -> Bool {
        run.finished.map { date.timeIntervalSince($0) < Self.shownFor } ?? false
    }

    private func summary(_ run: AgentAccess.Proposal) -> String {
        switch run.status {
        case .running: return String(format: T("%@ is running: %@"), run.client, run.command)
        case .failed: return String(format: T("%@ could not run: %@"), run.client, run.command)
        default:
            guard let status = run.result?.status
            else { return String(format: T("%@ ran: %@ · stopped"), run.client, run.command) }
            return String(format: T("%@ ran: %@ · exit %ld"), run.client, run.command, status)
        }
    }
}

/// Settings › Agents: whether agents may connect, which sessions they see, and what they did.
struct AgentSettings: View {
    @ObservedObject var model: WorkspaceModel
    @ObservedObject var agents: AgentAccess
    @State private var confirmingRevoke = false

    init(model: WorkspaceModel) {
        self.model = model
        self.agents = model.agents
    }

    /// The command an agent's MCP settings run.
    static var command: String {
        let bundle = Bundle.main.bundleURL
        let tool = bundle.pathExtension == "app"
            ? bundle.appendingPathComponent("Contents/Resources/bin/gloamux").path
            : "gloamux"
        return (tool.contains(" ") ? "\"\(tool)\"" : tool) + " mcp"
    }

    private var sessions: [SessionTreeNode] {
        model.sessionTree.nodes.filter { !$0.isFolder }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { agents.enabled }, set: { agents.setEnabled($0) })) {
                    HStack(spacing: 6) {
                        Text(T("Allow AI agents"))
                        InfoButton(
                            T(
                                "Agents such as Claude Code or Codex connect by running the MCP command below. They see only the sessions allowed here and never receive passwords or keys. They can open those sessions, read what you share with Terminal › Share with Agents, and run commands. A command runs only after you review it in Gloamux, unless you let read-only commands run on their own in a session. Turning this off stops all of it at once."
                            )
                        )
                    }
                }
                .accessibilityIdentifier("agentsEnabled")
                LabeledContent(T("MCP command")) {
                    HStack(spacing: 6) {
                        Text(Self.command).appFont(.system(size: 11, design: .monospaced)).lineLimit(1).truncationMode(.head)
                            .textSelection(.enabled)
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(Self.command, forType: .string)
                        } label: { Image(systemName: "doc.on.doc") }
                            .buttonStyle(.borderless)
                            .help(T("Copy"))
                    }
                }
            }
            Section {
                HStack(spacing: 6) {
                    Text(T("Allowed sessions"))
                    InfoButton(
                        T("You can also allow a session from its right-click menu in the session list.") + "\n\n"
                            + String(
                                format: T(
                                    "With Read-only commands on, a command an agent runs on that SSH session runs at once and its output goes back to the agent, if it is one of these programs with plain arguments: %@. Pipes, redirection, variables, and several commands at once still wait for your review, and so does every command in a production session."
                                ),
                                AgentCommandPolicy.programs.joined(separator: ", ")
                            )
                    )
                    Spacer()
                    Menu(T("Add")) {
                        ForEach(sessions.filter { !agents.allowedSessions.contains($0.id) }) { node in
                            Button(node.name) { agents.allow(node.id, name: node.name) }
                        }
                    }
                    .fixedSize()
                    .disabled(sessions.allSatisfy { agents.allowedSessions.contains($0.id) })
                }
                if agents.allowedSessions.isEmpty {
                    Text(T("No sessions")).foregroundStyle(.secondary)
                }
                ForEach(agents.allowedSessions, id: \.self) { id in
                    if let node = model.sessionTree.node(id) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(node.name)
                                Text(WorkspaceCommand.destination(node)).appFont(.system(size: 11)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            let production = model.sessionTree.effectiveEnvironment(id) == .production
                            Toggle(T("Read-only commands"), isOn: Binding(
                                get: { agents.runsReadOnly(id) && !production },
                                set: { agents.setReadOnlyRuns(id, name: node.name, $0) }
                            ))
                            .toggleStyle(.checkbox)
                            .controlSize(.small)
                            .disabled(production)
                            .help(T(production
                                    ? "Production sessions always wait for your review."
                                    : "Run read-only commands without review"))
                                .accessibilityIdentifier("agentReadOnlyRuns")
                            Button(T("Remove")) { agents.revoke(id, name: node.name) }.controlSize(.small)
                        }
                    }
                }
            }
            Section {
                HStack {
                    Text(T("Activity"))
                    Spacer()
                    Button(T("Clear")) { agents.clearHistory() }.controlSize(.small).disabled(agents.history.isEmpty)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        if agents.history.isEmpty {
                            Text(T("Nothing yet")).foregroundStyle(.secondary)
                        }
                        ForEach(agents.history.reversed()) { event in
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 6) {
                                    Text(event.date, format: .dateTime.month().day().hour().minute().second())
                                        .foregroundStyle(.secondary)
                                    Text(event.client).bold()
                                    Text(T(event.action))
                                    if let repeats = event.repeats {
                                        Text("×\(repeats)").foregroundStyle(.secondary)
                                    }
                                    if let session = event.session {
                                        Text("· " + session).foregroundStyle(.secondary)
                                    }
                                }
                                if let detail = event.detail {
                                    Text(detail).appFont(.system(size: 11, design: .monospaced)).lineLimit(2)
                                        .textSelection(.enabled)
                                }
                                Text(T(event.outcome)).appFont(.system(size: 11)).foregroundStyle(.secondary)
                            }
                            .appFont(.system(size: 12))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .frame(height: 150)
                HStack {
                    Spacer()
                    Button(T("Revoke all access"), role: .destructive) { confirmingRevoke = true }
                        .disabled(!agents.enabled && agents.allowedSessions.isEmpty)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .scrollDisabled(true)
        .padding(-8)
        .confirmationDialog(T("Revoke all agent access?"), isPresented: $confirmingRevoke) {
            Button(T("Revoke all access"), role: .destructive) { agents.revokeAll() }
            Button(T("Cancel"), role: .cancel) { }
        } message: {
            Text(
                T("Agent access turns off, every allowed session is removed, and commands waiting for review can no longer run.")
            )
        }
    }
}
