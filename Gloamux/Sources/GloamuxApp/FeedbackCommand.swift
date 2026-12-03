import App
import Foundation

enum FeedbackCommand {
    static func run(_ arguments: [String]) async throws {
        if arguments.isEmpty || CLICatalog.asksForHelp(arguments) {
            print(CLICatalog.command("feedback")?.help ?? "")
            return
        }
        let args = try CLIArguments(
            arguments,
            values: ["--category", "--rating", "--area", "--message", "--steps", "--email"],
            switches: ["--message-stdin", "--dry-run", "--json"]
        )
        guard args.operands.isEmpty else { throw CLIUsageError("Run gloamux feedback --help for usage.") }
        guard let category = FeedbackSubmission.Category(rawValue: args.option("--category") ?? "feedback") else {
            throw CLIUsageError("Category must be feedback, bug, feature, or other.")
        }
        var rating: Int?
        if let value = args.option("--rating") {
            guard let number = Int(value), (1...5).contains(number) else {
                throw CLIUsageError("Rating must be an integer from 1 to 5.")
            }
            rating = number
        }
        var area: FeedbackSubmission.Area?
        if let value = args.option("--area") {
            guard let parsed = FeedbackSubmission.Area(rawValue: value) else {
                throw CLIUsageError("Area must be connection, terminal, file_transfer, remote_desktop, or other.")
            }
            area = parsed
        }
        // Name the option, which the shared checks cannot.
        if category == .bug, area == nil {
            throw CLIUsageError("A bug report needs --area connection|terminal|file_transfer|remote_desktop|other.")
        }
        if category != .bug, area != nil {
            throw CLIUsageError("--area applies to bug reports only (--category bug).")
        }
        if category != .feedback, rating != nil {
            throw CLIUsageError("--rating applies to general feedback only.")
        }
        var message = args.option("--message") ?? ""
        if args.has("--message-stdin") {
            guard args.option("--message") == nil else {
                throw CLIUsageError("Use --message or --message-stdin, not both.")
            }
            var data = Data()
            while let chunk = try FileHandle.standardInput.read(upToCount: 4096), !chunk.isEmpty {
                data.append(chunk)
                guard data.count <= 65_536 else { throw CLIUsageError("Message is too large.") }
            }
            guard let text = String(data: data, encoding: .utf8) else { throw CLIUsageError("Message must be UTF-8.") }
            message = text
        }
        if let steps = args.option("--steps") {
            guard category == .bug else { throw CLIUsageError("--steps applies to bug reports only.") }
            guard !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw CLIUsageError("Describe the problem with --message or --message-stdin.")
            }
            message += "\n\nSteps to reproduce:\n" + steps
        }
        let submission: FeedbackSubmission
        do {
            submission = try FeedbackSubmission(
                category: category,
                message: message,
                rating: rating,
                area: area,
                email: args.option("--email"),
                source: .cli,
                appVersion: ProductCLI.version
            )
        } catch let FeedbackError.invalid(detail) {
            throw CLIUsageError(detail)
        }
        if args.has("--dry-run") {
            print(String(decoding: try submission.encoded(), as: UTF8.self))
            return
        }
        let receipt = try await FeedbackClient().submit(submission)
        var result: [String: Any] = ["ok": receipt.ok, "id": receipt.id]
        if let notification = receipt.notification {
            result["notification"] = notification
        }
        try ProductCLI.json(result)
    }
}
