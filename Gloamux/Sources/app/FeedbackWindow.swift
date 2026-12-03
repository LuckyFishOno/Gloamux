import AppKit
import SwiftUI

/// Two small windows that send with `FeedbackClient`: Send Feedback (stars, words, or both) and Report Problem.
/// The Help menu, the command palette, and the occasional reminder open them.
public enum FeedbackWindow {
    public static let feedbackID = "feedback"
    public static let problemID = "report-problem"

    public static func id(for kind: FeedbackDraft.Kind) -> String {
        kind == .feedback ? feedbackID : problemID
    }

    /// Shows one of the windows, keeping anything already typed in it.
    @MainActor
    public static func show(_ kind: FeedbackDraft.Kind, source: FeedbackSubmission.Source, openWindow: OpenWindowAction) {
        let draft = FeedbackDraft.draft(kind)
        if case .sent = draft.state {
            draft.reset()
        }
        draft.source = source
        openWindow(id: id(for: kind))
    }
}

/// What one feedback window holds. It outlives the window, so closing it keeps a draft until it is sent or cancelled.
@MainActor
public final class FeedbackDraft: ObservableObject {
    public enum Kind: Hashable { case feedback, problem }

    enum State: Equatable {
        case editing
        case sending
        case sent(String)
        case failed(String)
    }

    static let feedback = FeedbackDraft(kind: .feedback)
    static let problem = FeedbackDraft(kind: .problem)

    public static func draft(_ kind: Kind) -> FeedbackDraft {
        kind == .feedback ? feedback : problem
    }

    /// Room for the description and the steps together, as the service counts it (UTF-16).
    static let messageLimit = 10000
    static let steps = "\n\nSteps to reproduce:\n"

    public let kind: Kind
    @Published var source: FeedbackSubmission.Source = .menu
    @Published var rating = 0
    @Published var comments = ""
    @Published var area: FeedbackSubmission.Area?
    @Published var problem = ""
    @Published var reproduction = ""
    @Published var email = ""
    @Published var state: State = .editing
    private let client: FeedbackClient
    private let reminder: FeedbackReminder

    init(kind: Kind, client: FeedbackClient = FeedbackClient(), reminder: FeedbackReminder = .standard) {
        self.kind = kind
        self.client = client
        self.reminder = reminder
    }

    /// The report text, with the optional steps after the description as `gloamux feedback --steps` sends them.
    var message: String {
        switch kind {
        case .feedback: return comments
        case .problem:
            let steps = reproduction.trimmingCharacters(in: .whitespacesAndNewlines)
            return steps.isEmpty ? problem : problem + Self.steps + steps
        }
    }

    var tooLong: Bool {
        message.utf16.count > Self.messageLimit
    }

    /// Only a problem report asks for an email, for a reply.
    var emailInvalid: Bool {
        guard kind == .problem else { return false }
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && (try? FeedbackSubmission(rating: 1, email: trimmed, source: source)) == nil
    }

    /// The report as it would be sent, or nil while the form is incomplete. In the App, general feedback needs a
    /// rating; the comment is optional.
    var submission: FeedbackSubmission? {
        guard kind == .problem || rating > 0 else { return nil }
        let about = FeedbackAbout.current
        return try? FeedbackSubmission(
            category: kind == .feedback ? .feedback : .bug,
            message: message,
            rating: kind == .feedback && rating > 0 ? rating : nil,
            area: kind == .problem ? area : nil,
            email: kind == .problem ? email : nil,
            source: source,
            appVersion: about.version,
            appBuild: about.build,
            osVersion: about.system,
            architecture: about.architecture
        )
    }

    var canSend: Bool {
        state != .sending && submission != nil
    }

    func send() async {
        guard state != .sending, let submission else { return }
        state = .sending
        do {
            let receipt = try await client.submit(submission)
            reminder.sent()
            clearFields()
            state = .sent(receipt.id)
        } catch is CancellationError {
            state = .editing
        } catch {
            state = .failed(Self.describe(error))
        }
    }

    /// The App's words for what went wrong; the shared client's own messages are for the command line.
    static func describe(_ error: Error) -> String {
        switch error as? FeedbackError {
        case .server(429): T("Too many reports from this network. Try again in a minute.")
        case .notSent: T("Could not reach the feedback service. Nothing was sent. Check the network and try again.")
        case .unconfirmed: T(
                "Could not confirm that the report arrived. It may have been saved, so send it again only if needed."
            )
        case let .rejected(reason): String(format: T("The feedback service refused the report: %@"), reason)
        case let .server(status): String(
                format: T("The feedback service could not take the report (HTTP %ld). Try again later."),
                status
            )
        case .invalid,
             nil: T("Check the form and try again.")
        }
    }

    /// A message in the person's own mail app with what they wrote, for when the service cannot be reached.
    var mailURL: URL? {
        let about = FeedbackAbout.current
        var body = message
        if kind == .feedback, rating > 0 {
            body = String(repeating: "★", count: rating) + String(repeating: "☆", count: 5 - rating) + "\n\n" + body
        }
        if kind == .problem, let area {
            body = "Area: \(area.rawValue)\n\n" + body
        }
        body += "\n\n— " + about.summary
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = "support@gloamkit.net"
        components.queryItems = [
            URLQueryItem(name: "subject", value: kind == .feedback ? "Gloamux feedback" : "Gloamux problem report"),
            URLQueryItem(name: "body", value: body),
        ]
        return components.url
    }

    func reset() {
        clearFields()
        state = .editing
    }

    private func clearFields() {
        rating = 0
        comments = ""
        area = nil
        problem = ""
        reproduction = ""
        email = ""
    }
}

/// The app and system details a report carries, shown in the form before it is sent.
struct FeedbackAbout {
    let version: String?
    let build: String?
    let system: String
    let architecture: String

    static var current: FeedbackAbout {
        let info = Bundle.main.infoDictionary
        let os = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let architecture = "arm64"
        #else
        let architecture = "x86_64"
        #endif
        return FeedbackAbout(
            version: info?["CFBundleShortVersionString"] as? String,
            build: info?["CFBundleVersion"] as? String,
            system: "macOS \(os.majorVersion).\(os.minorVersion)" + (os.patchVersion > 0 ? ".\(os.patchVersion)" : ""),
            architecture: architecture
        )
    }

    var summary: String {
        let app = ["Gloamux", version, build.map { "(\($0))" }].compactMap { $0 }.joined(separator: " ")
        return [app, system, architecture].joined(separator: " · ")
    }
}

/// When to ask for feedback, kept on this Mac only: never in the first 14 days or before Gloamux was used on 7
/// different days, at most twice, 60 days apart, and never again once the person sent a report or said not to ask.
/// Showing or answering the reminder sends nothing.
/// UserDefaults is safe to use from any thread.
struct FeedbackReminder: @unchecked Sendable {
    static let standard = FeedbackReminder(defaults: .standard)

    private let defaults: UserDefaults
    private let prefix = "Gloamux.feedback."

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    static let firstWait: TimeInterval = 14 * 86400
    static let daysOfUse = 7
    static let laterWait: TimeInterval = 60 * 86400
    static let maximumAsks = 2

    private var firstUse: Date? {
        defaults.object(forKey: prefix + "firstUse") as? Date
    }

    private var days: Int {
        defaults.integer(forKey: prefix + "days")
    }

    private var asks: Int {
        defaults.integer(forKey: prefix + "asks")
    }

    private var nextAsk: Date? {
        defaults.object(forKey: prefix + "nextAsk") as? Date
    }

    private var stopped: Bool {
        defaults.bool(forKey: prefix + "stopped")
    }

    /// Counts today as a day of use, once.
    func recordUse(now: Date = Date(), calendar: Calendar = .current) {
        if firstUse == nil {
            defaults.set(now, forKey: prefix + "firstUse")
        }
        let components = calendar.dateComponents([.year, .month, .day], from: now)
        let day = String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
        guard defaults.string(forKey: prefix + "lastDay") != day else { return }
        defaults.set(day, forKey: prefix + "lastDay")
        defaults.set(days + 1, forKey: prefix + "days")
    }

    func isDue(now: Date = Date()) -> Bool {
        guard !stopped, asks < Self.maximumAsks, let firstUse, days >= Self.daysOfUse else { return false }
        guard now.timeIntervalSince(firstUse) >= Self.firstWait else { return false }
        return nextAsk.map { now >= $0 } ?? true
    }

    func asked(now: Date = Date()) {
        defaults.set(asks + 1, forKey: prefix + "asks")
        defaults.set(now.addingTimeInterval(Self.laterWait), forKey: prefix + "nextAsk")
    }

    /// "Don't ask again", or a report was sent.
    func stop() {
        defaults.set(true, forKey: prefix + "stopped")
    }

    func sent() {
        stop()
    }
}

/// The reminder itself: a sheet on the workspace window, offered once per launch when the reminder is due, the
/// window is in front, and nothing is connected or waiting for an answer.
@MainActor
public enum FeedbackPrompt {
    private static var considered = false
    static var reminder = FeedbackReminder.standard

    /// Counts a day of use. Called when the app becomes active.
    public static func recordUse() {
        reminder.recordUse()
    }

    /// Waits a little after launch, then asks if the reminder is due and the moment is quiet.
    public static func considerAfterLaunch(
        window: NSWindow,
        workspaces: @escaping @MainActor () -> [WorkspaceModel],
        openWindow: OpenWindowAction
    ) {
        guard !considered else { return }
        considered = true
        reminder.recordUse()
        guard reminder.isDue() else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(20))
            let models = workspaces()
            let quiet = models.allSatisfy { model in
                !model.workspaceLocked && model.tabs.allSatisfy { !$0.connected && !$0.busy }
            }
            guard
                quiet,
                NSApp.isActive,
                window.isKeyWindow,
                window.attachedSheet == nil,
                NSApp.modalWindow == nil,
                reminder.isDue()
            else { return }
            ask(on: window, openWindow: openWindow)
        }
    }

    /// Shows the reminder now; `--show-feedback-prompt` calls it for screenshots and checks.
    public static func ask(on window: NSWindow, openWindow: OpenWindowAction) {
        reminder.asked()
        let alert = NSAlert()
        alert.messageText = T("How is Gloamux working for you?")
        alert.informativeText = T("A rating or a few words helps decide what to improve. Nothing is sent unless you send it.")
        alert.addButton(withTitle: T("Send Feedback"))
        alert.addButton(withTitle: T("Not Now"))
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = T("Don't ask again")
        alert.beginSheetModal(for: window) { response in
            MainActor.assumeIsolated {
                if alert.suppressionButton?.state == .on {
                    reminder.stop()
                }
                if response == .alertFirstButtonReturn {
                    FeedbackWindow.show(.feedback, source: .prompt, openWindow: openWindow)
                }
            }
        }
    }
}

/// The Feedback window's content, in the workspace's theme like Settings.
public struct FeedbackView: View {
    private let model: WorkspaceModel?
    private let kind: FeedbackDraft.Kind

    public init(_ kind: FeedbackDraft.Kind, model: WorkspaceModel?) {
        self.kind = kind
        self.model = model
    }

    public var body: some View {
        if let model {
            ThemedFeedback(model: model, draft: .draft(kind))
        } else {
            FeedbackForm(draft: .draft(kind))
        }
    }
}

private struct ThemedFeedback: View {
    @ObservedObject var model: WorkspaceModel
    let draft: FeedbackDraft
    var body: some View {
        FeedbackForm(draft: draft)
            .background(model.theme.background.color)
            .foregroundStyle(model.theme.foreground.color)
            .background(ThemeTitlebar(theme: model.theme))
            .background(WindowControlsVisible())
            .background(WindowAppearance(dark: model.theme.isDark))
            .preferredColorScheme(model.theme.isDark ? .dark : .light)
            .tint(model.theme.accent.color)
    }
}

/// Gives the window the theme's light or dark look as it is put on screen. `preferredColorScheme` reaches the window
/// only after its first drawing, so a native control such as the Problem type menu showed the system look for a moment.
private struct WindowAppearance: NSViewRepresentable {
    let dark: Bool

    func makeNSView(context: Context) -> AppearanceView {
        let view = AppearanceView()
        view.dark = dark
        return view
    }

    func updateNSView(_ view: AppearanceView, context: Context) {
        view.dark = dark
        if let window = view.window {
            view.apply(to: window)
        }
    }

    final class AppearanceView: NSView {
        var dark = false

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            if let newWindow {
                apply(to: newWindow)
            }
        }

        func apply(to window: NSWindow) {
            let name: NSAppearance.Name = dark ? .darkAqua : .aqua
            if window.appearance?.name != name {
                window.appearance = NSAppearance(named: name)
            }
        }
    }
}

/// A short form: stars and a comment, or an area, what happened, the steps, and an optional email; then Cancel and
/// Send. What else goes with the report is under the info button.
struct FeedbackForm: View {
    @ObservedObject var draft: FeedbackDraft
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.openURL) private var openURL
    @Environment(\.appTextScale) private var textScale

    var body: some View {
        Group {
            if case let .sent(id) = draft.state {
                sent(id)
            } else {
                form
            }
        }
        // Wider with larger app text, as Settings is.
        .frame(width: (440 * max(1, textScale)).rounded())
        .fixedSize(horizontal: false, vertical: true)
        .navigationTitle(draft.kind == .feedback ? T("Send Feedback") : T("Report Problem"))
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 12) {
            if draft.kind == .feedback {
                StarRating(rating: $draft.rating)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                FeedbackTextArea(
                    placeholder: T("Add a comment (optional)"),
                    text: $draft.comments,
                    height: 84,
                    identifier: "feedbackComments"
                )
            } else {
                Picker(T("Problem type"), selection: $draft.area) {
                    Text(T("Problem type")).tag(FeedbackSubmission.Area?.none)
                    Divider()
                    ForEach(FeedbackSubmission.Area.allCases, id: \.self) { area in
                        Text(FeedbackForm.title(area)).tag(FeedbackSubmission.Area?.some(area))
                    }
                }
                .labelsHidden()
                .fixedSize()
                .accessibilityIdentifier("feedbackArea")
                FeedbackTextArea(
                    placeholder: T("What happened"),
                    text: $draft.problem,
                    height: 96,
                    identifier: "feedbackProblem"
                )
                FeedbackTextArea(
                    placeholder: T("Steps to reproduce (optional)"),
                    text: $draft.reproduction,
                    height: 60,
                    identifier: "feedbackSteps"
                )
                TextField(T("Email (optional)"), text: $draft.email, prompt: Text(T("Email (optional)")))
                    .textFieldStyle(.plain)
                    .textContentType(.emailAddress)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 7))
                    .accessibilityIdentifier("feedbackEmail")
            }

            if let problem = formProblem {
                Label(problem, systemImage: "exclamationmark.circle")
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("feedbackError")
            }
            if case let .failed(reason) = draft.state {
                HStack(alignment: .firstTextBaseline) {
                    Label(reason, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("feedbackError")
                    Spacer(minLength: 8)
                    Button(T("Email Instead")) {
                        if let url = draft.mailURL {
                            openURL(url)
                        }
                    }
                    .controlSize(.small)
                }
            }

            HStack {
                InfoButton(about)
                Spacer()
                if draft.state == .sending {
                    ProgressView().controlSize(.small).accessibilityLabel(T("Sending"))
                }
                Button(T("Cancel")) {
                    draft.reset()
                    dismissWindow(id: FeedbackWindow.id(for: draft.kind))
                }
                .keyboardShortcut(.cancelAction)
                .disabled(draft.state == .sending)
                Button(T("Send")) { Task { await draft.send() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!draft.canSend)
                    .accessibilityIdentifier("feedbackSend")
            }
            .padding(.top, 4)
        }
        .padding(20)
    }

    private var about: String {
        draft.kind == .feedback
            ? T(
                "Sends your rating, your comment if any, and the app and macOS versions to the Gloamux feedback service. Nothing from terminals, hosts, files, or logs is attached."
            )
            : T(
                "Sends the problem type, what you write, your email if given, and the app and macOS versions to the Gloamux feedback service. Nothing from terminals, hosts, files, or logs is attached."
            )
    }

    /// Something to fix before sending, shown once there is something typed to check.
    private var formProblem: String? {
        if draft.emailInvalid {
            return T("Enter a valid email address or leave it empty.")
        }
        if draft.tooLong {
            return String(format: T("Too long: %ld of %ld characters."), draft.message.utf16.count, FeedbackDraft.messageLimit)
        }
        return nil
    }

    private func sent(_ id: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text(T("Thanks. Your report was sent.")).font(.headline)
            HStack(spacing: 6) {
                Text(String(format: T("Report ID %@"), id))
                    .textSelection(.enabled)
                    .accessibilityIdentifier("feedbackReportID")
                Button(T("Copy")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(id, forType: .string)
                }
                .buttonStyle(.link)
            }
            .foregroundStyle(.secondary)
            Button(T("Done")) {
                draft.reset()
                dismissWindow(id: FeedbackWindow.id(for: draft.kind))
            }
            .keyboardShortcut(.defaultAction)
            .padding(.top, 8)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }

    static func title(_ area: FeedbackSubmission.Area) -> String {
        switch area {
        case .connection: T("Connection")
        case .terminal: T("Terminal")
        case .fileTransfer: T("File transfer")
        case .remoteDesktop: T("Remote desktop")
        case .other: T("Something else")
        }
    }
}

/// One to five stars. Click a star to choose it, click it again to clear. Each star is a button, so Full Keyboard
/// Access and VoiceOver reach them, and nothing takes focus when the window opens.
struct StarRating: View {
    @Binding var rating: Int

    var body: some View {
        HStack(spacing: 10) {
            ForEach(1...5, id: \.self) { star in
                let title = String(format: T("%ld of 5 stars"), star)
                Button { rating = rating == star ? 0 : star } label: {
                    Image(systemName: star <= rating ? "star.fill" : "star")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(star <= rating ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(title)
                .accessibilityLabel(title)
                .accessibilityAddTraits(star == rating ? .isSelected : [])
                .accessibilityIdentifier("feedbackStar\(star)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(T("Rating"))
        .accessibilityValue(rating == 0 ? T("No rating") : String(format: T("%ld of 5 stars"), rating))
    }
}

/// A few lines of text on a soft fill in the theme's colors, with a hint while it is empty.
private struct FeedbackTextArea: View {
    let placeholder: String
    @Binding var text: String
    let height: CGFloat
    let identifier: String

    var body: some View {
        TextEditor(text: $text)
            .font(.body)
            .scrollContentBackground(.hidden)
            // A few lines at most; an empty scroll bar track would only clutter the small field.
            .scrollIndicators(.never)
            .padding(.horizontal, 4)
            .padding(.vertical, 6)
            .frame(height: height)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 7))
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel(placeholder)
            .accessibilityIdentifier(identifier)
    }
}
