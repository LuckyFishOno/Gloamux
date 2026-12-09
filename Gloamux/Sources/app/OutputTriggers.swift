import AppKit
import Foundation
import SwiftUI

/// A rule that watches terminal output: when a line matches, Gloamux notifies, plays a sound, or marks the tab.
struct OutputTrigger: Codable, Equatable, Identifiable, Sendable {
    enum Action: String, Codable, CaseIterable, Sendable {
        case notify
        case sound
        case mark
        var title: String {
            switch self {
            case .notify: return "Show a notification"
            case .sound: return "Play a sound"
            case .mark: return "Mark the tab"
            }
        }
    }

    var id = UUID()
    var name: String
    var pattern: String
    var regex = false
    var caseSensitive = false
    var action = Action.notify
    var enabled = true

    /// Patterns longer than this are refused, and lines are matched up to this length.
    static let maximumPattern = 512
    static let maximumLine = 4096

    func validate() throws {
        guard !pattern.isEmpty, pattern.count <= Self.maximumPattern else {
            throw WorkspaceError.invalid("Enter a pattern of up to 512 characters.")
        }
        if regex {
            _ = try compiled()
        }
    }

    func compiled() throws -> NSRegularExpression {
        do {
            return try NSRegularExpression(
                pattern: regex ? pattern : NSRegularExpression.escapedPattern(for: pattern),
                options: caseSensitive ? [] : [.caseInsensitive]
            )
        } catch { throw WorkspaceError.invalid("This regular expression is not valid.") }
    }
}

/// The saved triggers, in `<storage>/triggers.json`.
@MainActor
final class OutputTriggerStore: ObservableObject {
    let url: URL
    @Published private(set) var triggers: [OutputTrigger] = []
    /// Why `triggers.json` could not be used, or nil when it was read or does not exist yet. While this is set nothing
    /// is written, so an unreadable or damaged file is never replaced.
    @Published private(set) var loadError: String?
    /// At most this many rules, so matching stays cheap on fast output.
    static let limit = 32
    private static let maximumFileBytes = 1024 * 1024
    static let unreadable = "Couldn’t read triggers.json in the workspace folder. Check its permissions, then try again."
    static let damaged = "triggers.json in the workspace folder is damaged. Repair or restore it, then try again."

    init(url: URL) {
        self.url = url
        reload()
    }

    /// Reads `triggers.json` again, as after it was repaired or restored.
    func reload() {
        let data: Data
        do {
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }
            data = try file.read(upToCount: Self.maximumFileBytes + 1) ?? Data()
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            triggers = []
            loadError = nil
            return
        } catch {
            triggers = []
            loadError = Self.unreadable
            return
        }
        guard
            data.count <= Self.maximumFileBytes, let saved = try? JSONDecoder().decode([OutputTrigger].self, from: data),
            saved.count <= Self.limit, Set(saved.map(\.id)).count == saved.count
        else {
            triggers = []
            loadError = Self.damaged
            return
        }
        triggers = saved
        loadError = nil
    }

    func save(_ trigger: OutputTrigger) throws {
        try trigger.validate()
        var updated = triggers
        if let index = updated.firstIndex(where: { $0.id == trigger.id }) {
            updated[index] = trigger
        } else {
            guard updated.count < Self.limit else { throw WorkspaceError.invalid("You can keep up to 32 triggers.") }
            updated.append(trigger)
        }
        try write(updated)
    }

    func remove(_ id: UUID) throws {
        try write(triggers.filter { $0.id != id })
    }

    private func write(_ updated: [OutputTrigger]) throws {
        if let loadError {
            throw WorkspaceError.invalid(loadError)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try writePrivate(encoder.encode(updated), to: url)
        triggers = updated
    }
}

/// Matches one terminal's output against the triggers, a whole line at a time. Each rule fires at most once every
/// ten seconds per terminal, so a flood of matching lines makes one notification.
struct OutputTriggerMatcher {
    private var stripper = EscapeStripper()
    private var line: [UInt8] = []
    private var lastFired: [UUID: Date] = [:]
    static let quietPeriod: TimeInterval = 10

    /// Takes decoded UTF-8 output and returns the rules that matched a finished line, with that line.
    mutating func feed(_ bytes: [UInt8], triggers: [(OutputTrigger, NSRegularExpression)], now: Date = Date()) -> [(
        OutputTrigger,
        String
    )] {
        guard !triggers.isEmpty else { line.removeAll()
            return []
        }
        var fired: [(OutputTrigger, String)] = []
        for byte in stripper.strip(bytes) {
            if byte == 0x0A {
                fired += match(String(decoding: line, as: UTF8.self), triggers: triggers, now: now)
                line.removeAll(keepingCapacity: true)
            } else if line.count < OutputTrigger.maximumLine {
                line.append(byte)
            }
        }
        return fired
    }

    private mutating func match(_ text: String, triggers: [(OutputTrigger, NSRegularExpression)], now: Date) -> [(
        OutputTrigger,
        String
    )] {
        guard !text.isEmpty else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        var fired: [(OutputTrigger, String)] = []
        for (trigger, expression) in triggers where expression.firstMatch(in: text, range: range) != nil {
            if let last = lastFired[trigger.id], now.timeIntervalSince(last) < Self.quietPeriod {
                continue
            }
            lastFired[trigger.id] = now
            fired.append((trigger, text.trimmingCharacters(in: .whitespaces)))
        }
        return fired
    }
}

extension WorkspaceModel {
    /// The enabled triggers, compiled once per change.
    var compiledTriggers: [(OutputTrigger, NSRegularExpression)] {
        if let cached = triggerCache, cached.source == triggers.triggers {
            return cached.compiled
        }
        let compiled = triggers.triggers.filter(\.enabled)
            .compactMap { trigger in (try? trigger.compiled()).map { (trigger, $0) } }
        triggerCache = (triggers.triggers, compiled)
        return compiled
    }

    func runTriggers(_ tab: SessionTab, bytes: [UInt8]) {
        let compiled = compiledTriggers
        guard !compiled.isEmpty || tab.triggerMatcher != nil else { return }
        var matcher = tab.triggerMatcher ?? OutputTriggerMatcher()
        let fired = matcher.feed(bytes, triggers: compiled)
        tab.triggerMatcher = compiled.isEmpty ? nil : matcher
        for (trigger, line) in fired {
            switch trigger.action {
            case .notify:
                CommandNotifier.shared.model = self
                CommandNotifier.shared.notify(
                    title: trigger.name.isEmpty ? trigger.pattern : trigger.name,
                    body: String(line.prefix(200)) + " · " + UIStrings.text(
                        tab.title,
                        language: language
                    ),
                    tab: tab.id
                )
            case .sound:
                NSSound(named: "Glass")?.play()
            case .mark:
                if selection != tab.id {
                    tab.attention = true
                }
            }
        }
    }
}

/// Settings › Triggers: the rules, with switches to turn each one off, and a form to add or edit one.
struct OutputTriggerSettings: View {
    @ObservedObject var store: OutputTriggerStore
    /// The trigger the editor sheet shows, a new one or a copy of a saved one. The sheet takes it as its own state, so
    /// it never opens with the previous draft.
    @State private var editing: OutputTrigger?
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                if let problem = store.loadError {
                    HStack {
                        Text(T(problem)).foregroundStyle(.red)
                        Spacer()
                        Button(T("Try again")) { store.reload() }
                    }
                } else if store.triggers.isEmpty {
                    Text(T("No triggers yet")).foregroundStyle(.secondary)
                }
                ForEach(store.triggers) { trigger in
                    HStack(spacing: 8) {
                        Toggle("", isOn: Binding(get: { trigger.enabled }, set: { on in
                            var changed = trigger
                            changed.enabled = on
                            perform { try store.save(changed) }
                        })).labelsHidden().toggleStyle(.switch).controlSize(.mini)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(trigger.name.isEmpty ? trigger.pattern : trigger.name)
                            Text((trigger.regex ? "/\(trigger.pattern)/" : "“\(trigger.pattern)”") + " · " +
                                T(trigger.action.title))
                                .appFont(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        Button(T("Edit")) { editing = trigger }.buttonStyle(.borderless)
                        Button { perform { try store.remove(trigger.id) } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless).accessibilityLabel(T("Remove trigger"))
                    }
                }
                Button(T("Add trigger")) { editing = OutputTrigger(name: "", pattern: "") }
                    .disabled(store.loadError != nil || store.triggers.count >= OutputTriggerStore.limit)
            } header: {
                HStack(spacing: 6) {
                    Text(T("Output triggers"))
                    InfoButton(
                        T(
                            "When a line of output in any terminal matches, Gloamux shows a notification, plays a sound, or marks the tab. Each rule fires at most once every 10 seconds per terminal. Triggers never type anything."
                        )
                    )
                }
            }
            if let error {
                Text(T(error)).foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
        .sheet(item: $editing) { OutputTriggerEditor(store: store, draft: $0) }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action()
            error = nil
        } catch { self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription }
    }
}

/// The sheet that adds a trigger or changes a saved one.
private struct OutputTriggerEditor: View {
    @ObservedObject var store: OutputTriggerStore
    @State var draft: OutputTrigger
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(T(store.triggers.contains { $0.id == draft.id } ? "Edit trigger" : "Add trigger")).appFont(.headline)
            Form {
                TextField(T("Name"), text: $draft.name, prompt: Text(T("Optional")))
                TextField(T("Pattern"), text: $draft.pattern).appFont(.body.monospaced())
                Toggle(T("Regular expression"), isOn: $draft.regex)
                Toggle(T("Match case"), isOn: $draft.caseSensitive)
                AppPicker(T("Action"), selection: $draft.action, current: T(draft.action.title)) {
                    ForEach(OutputTrigger.Action.allCases, id: \.self) { Text(T($0.title)).tag($0) }
                }
            }
            if let error {
                Text(T(error)).foregroundStyle(.red).appFont(.callout)
            }
            DialogActions(cancel: { dismiss() }, title: T("Save"), enabled: !draft.pattern.isEmpty) {
                do { try store.save(draft)
                    dismiss()
                } catch { self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription }
            }
        }
        .padding(20).frame(width: 440)
    }
}
