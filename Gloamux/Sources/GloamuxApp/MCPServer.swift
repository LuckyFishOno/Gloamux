import App
import Foundation

/// `gloamux mcp`: a Model Context Protocol server on standard input and output for AI agents. It holds no secrets
/// and decides nothing itself: each tool call goes to the running Gloamux, which checks Settings › Agents, records
/// the request, and shows proposed commands to the user before anything runs.
enum MCPServer {
    static let versions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]

    static let instructions = """
    Gloamux is an SSH and terminal app on this Mac. The user decides which saved sessions you can see. You never \
    receive passwords or keys. Open a session with open_session; sign-in happens in Gloamux. On an SSH session, \
    run_command runs a command beside the user's terminal and returns its output and exit status. It waits for the \
    user's review in Gloamux, unless the user lets read-only commands run on their own in that session; production \
    sessions always ask. When run_command answers waiting or running, check again with get_proposal. \
    propose_command types a command into the user's terminal after review instead; ask the user to share what it \
    printed (Terminal › Share with Agents) and read it with read_shared_output. Recognized secrets are removed from \
    output.
    """

    static let tools: [[String: Any]] = [
        tool(
            "list_sessions",
            "List the saved sessions the user allows agents to use, with their destinations and open tabs.",
            [:],
            required: []
        ),
        tool(
            "open_session",
            "Open an allowed session in Gloamux, or bring forward the tab where it is already open. Sign-in happens in Gloamux.",
            ["session": ["type": "string", "description": "Session name or ID from list_sessions."]],
            required: ["session"]
        ),
        tool(
            "read_shared_output",
            "Read terminal text the user shared with agents from Gloamux, oldest first.",
            ["after": ["type": "string", "description": "Only excerpts after this excerpt ID."]],
            required: []
        ),
        tool(
            "propose_command",
            "Propose one command for a connected session. Gloamux shows the full command and destination, and the user decides whether it runs.",
            [
                "session": ["type": "string", "description": "Session name or ID from list_sessions."],
                "command": ["type": "string", "description": "The exact command line to run."],
                "reason": ["type": "string", "description": "Why, in one sentence, shown to the user."],
                "tab": [
                    "type": "string",
                    "description": "A tab ID from list_sessions when the session is open in more than one tab.",
                ],
            ],
            required: ["session", "command"]
        ),
        tool(
            "run_command",
            "Run one command on a connected SSH session, beside the user's terminal, and return its output and exit status. It waits for the user's review in Gloamux unless the user lets read-only commands such as ls, cat, df, or ps run on their own in this session. If the answer says waiting or running, check later with get_proposal.",
            [
                "session": ["type": "string", "description": "Session name or ID from list_sessions."],
                "command": ["type": "string", "description": "The exact command line to run."],
                "reason": ["type": "string", "description": "Why, in one sentence, shown to the user."],
                "tab": [
                    "type": "string",
                    "description": "A tab ID from list_sessions when the session is open in more than one tab.",
                ],
                "timeout_seconds": [
                    "type": "integer",
                    "minimum": 1,
                    "maximum": 600,
                    "description": "Stop the command after this many seconds. 30 when left out.",
                ],
            ],
            required: ["session", "command"]
        ),
        tool(
            "get_proposal",
            "Check a command from propose_command or run_command: waiting, sent, declined, expired, revoked, running, finished, or failed. A finished run_command includes its output and exit status.",
            ["proposal": ["type": "string", "description": "The ID propose_command returned."]],
            required: ["proposal"]
        ),
    ]

    private static func tool(
        _ name: String,
        _ description: String,
        _ properties: [String: Any],
        required: [String]
    ) -> [String: Any] {
        [
            "name": name,
            "description": description,
            "inputSchema": ["type": "object", "properties": properties, "required": required, "additionalProperties": false],
        ]
    }

    @MainActor
    static func run(_ arguments: [String]) async throws {
        if CLICatalog.asksForHelp(arguments) {
            print("""
            Usage: gloamux mcp [--workspace PATH]

            Serves the Model Context Protocol on standard input and output for an AI agent. Add this command to the
            agent's MCP settings. Gloamux must be open, with agent access turned on in Settings › Agents.
            """)
            return
        }
        let args = try CLIArguments(arguments, values: ["--workspace"], switches: [])
        guard args.operands.isEmpty else { throw CLIUsageError("Usage: gloamux mcp [--workspace PATH]") }
        let workspace = args.workspace ?? WorkspaceModel.defaultStorage
        var client = "Agent"
        // Each tool call is answered in its own task, so a command waiting for review does not hold up the agent's
        // other calls. Standard input is read without blocking the main actor those tasks run on.
        await withDiscardingTaskGroup { calls in
            func handle(_ line: String) {
                guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                guard let message = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else {
                    write(["jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "Parse error"]])
                    return
                }
                // A message without a method is a response to us; none are expected. Notifications, such as
                // notifications/initialized, need no answer.
                guard let method = message["method"] as? String, let id = message["id"] else { return }
                let params = message["params"] as? [String: Any] ?? [:]
                switch method {
                case "initialize":
                    if let info = params["clientInfo"] as? [String: Any], let name = info["name"] as? String, !name.isEmpty {
                        client = String(name.prefix(80))
                    }
                    let requested = params["protocolVersion"] as? String ?? versions[0]
                    reply(id, [
                        "protocolVersion": versions.contains(requested) ? requested : versions[0],
                        "capabilities": ["tools": ["listChanged": false]],
                        "serverInfo": ["name": "gloamux", "title": "Gloamux", "version": "1"],
                        "instructions": instructions,
                    ])
                case "ping": reply(id, [:])
                case "tools/list": reply(id, ["tools": tools])
                case "tools/call":
                    guard let name = params["name"] as? String, tools.contains(where: { $0["name"] as? String == name }) else {
                        write(["jsonrpc": "2.0", "id": id, "error": ["code": -32602, "message": "Unknown tool"]])
                        return
                    }
                    let request = ToolCall(
                        id: id,
                        name: name,
                        input: params["arguments"] as? [String: Any] ?? [:],
                        client: client
                    )
                    calls.addTask { @MainActor in
                        reply(request.id, await call(request.name, request.input, client: request.client, workspace: workspace))
                    }
                default:
                    write(["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "Method not found"]])
                }
            }
            do {
                for try await line in FileHandle.standardInput.bytes.lines {
                    handle(line)
                }
            } catch {
                // Reading failed, as at the end of input: the calls already started still get their answers.
            }
        }
    }

    /// One tool call from the agent. JSON values are immutable once parsed, so the call can be answered in its own task.
    private struct ToolCall: @unchecked Sendable {
        let id: Any
        let name: String
        let input: [String: Any]
        let client: String
    }

    /// Sends one tool call to the running app and turns its answer into a tool result.
    @MainActor
    static func call(_ name: String, _ input: [String: Any], client: String, workspace: URL) async -> [String: Any] {
        func result(_ text: String, error: Bool) -> [String: Any] {
            ["content": [["type": "text", "text": text]], "isError": error]
        }
        do {
            let json = String(decoding: try JSONSerialization.data(withJSONObject: input), as: UTF8.self)
            let channel = try WorkspaceCommandChannel(workspace: workspace)
            if try channel.claim() {
                channel.release()
                return result(
                    "Gloamux is not open. Ask the user to open Gloamux and turn on agent access in Settings › Agents.",
                    error: true
                )
            }
            guard let reply = try await channel.send(["agent", name, json, client]) else {
                channel.release()
                return result(
                    "Gloamux is not open. Ask the user to open Gloamux and turn on agent access in Settings › Agents.",
                    error: true
                )
            }
            var output = result(reply.text, error: reply.code != 0)
            if reply.code == 0, let object = try? JSONSerialization.jsonObject(with: Data(reply.text.utf8)) as? [String: Any] {
                output["structuredContent"] = object
            }
            return output
        } catch {
            return result(error.localizedDescription, error: true)
        }
    }

    private static func reply(_ id: Any?, _ result: [String: Any]) {
        write(["jsonrpc": "2.0", "id": id ?? NSNull(), "result": result])
    }

    private static func write(_ message: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: message, options: [.withoutEscapingSlashes]) else { return }
        FileHandle.standardOutput.write(data + Data("\n".utf8))
    }
}
