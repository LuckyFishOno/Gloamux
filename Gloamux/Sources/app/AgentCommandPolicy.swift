import Foundation

/// Which commands from an AI agent run without review, on a session where the user turned that on. Only programs
/// that read and report, called by name with plain words as arguments: no shell syntax (pipes, redirection,
/// variables, substitution, globs, or several commands), nothing that reaches the network, and no form that changes
/// anything. Production sessions always ask, whatever the setting.
enum AgentCommandPolicy {
    /// Programs whose arguments cannot make them write, run something else, or connect anywhere.
    static let readers: Set<String> = [
        "cat",
        "df",
        "du",
        "free",
        "grep",
        "groups",
        "head",
        "id",
        "ls",
        "lsblk",
        "lscpu",
        "nproc",
        "ps",
        "pwd",
        "stat",
        "tail",
        "uname",
        "uptime",
        "w",
        "wc",
        "which",
        "who",
        "whoami",
    ]

    /// `systemctl` subcommands that only report.
    static let systemctlReports: Set<String> = [
        "status",
        "show",
        "cat",
        "is-active",
        "is-enabled",
        "is-failed",
        "list-units",
        "list-unit-files",
        "list-timers",
    ]

    /// Every program that can run without review, for help text.
    static var programs: [String] {
        (readers.union(["date", "hostname", "systemctl"])).sorted()
    }

    /// Whether `command` may run without review in a session where read-only commands run on their own.
    static func readsOnly(_ command: String) -> Bool {
        guard let words = words(command), let program = words.first else { return false }
        let arguments = Array(words.dropFirst())
        switch program {
        case _ where readers.contains(program): return true
        // A date or hostname argument sets the clock or the name; only formats and plain forms report.
        case "date": return arguments.allSatisfy { $0.hasPrefix("+") || ["-u", "--utc", "-R", "--rfc-email"].contains($0) }
        case "hostname": return arguments.allSatisfy { ["-f", "--fqdn", "-s", "--short", "-d", "--domain"].contains($0) }
        case "systemctl":
            // -H and -M reach another host or container, also with the value attached (-Hhost) or in a cluster (-qH).
            guard !arguments.contains(where: Self.reachesElsewhere) else { return false }
            return arguments.first { !$0.hasPrefix("-") }.map(systemctlReports.contains) ?? false
        default: return false
        }
    }

    /// Whether a `systemctl` argument names another host or machine: `--host`, `--machine`, or a short option cluster
    /// with `H` or `M`. A cluster can end in an option's value, so one such as `-pMainPID` is also held for review.
    private static func reachesElsewhere(_ argument: String) -> Bool {
        if argument.hasPrefix("--") {
            return argument.hasPrefix("--host") || argument.hasPrefix("--machine")
        }
        return argument.hasPrefix("-") && argument.dropFirst().contains { $0 == "H" || $0 == "M" }
    }

    /// The words of a command as a POSIX shell would split them, or nil when it has anything else: unquoted shell
    /// characters, `$`, backquotes, backslashes or `!` inside double quotes, a line break, or an unclosed quote.
    /// Anything in single quotes is literal.
    static func words(_ command: String) -> [String]? {
        let special = Set(";&|<>$`\\(){}*?[]!~#\n\r")
        var words: [String] = []
        var current = ""
        var inWord = false
        var quote: Character?
        for character in command {
            if character.unicodeScalars.contains(where: { $0.value < 0x20 && $0 != "\t" || $0.value == 0x7F }) {
                return nil
            }
            switch quote {
            case "'":
                if character == "'" {
                    quote = nil
                } else {
                    current.append(character)
                }
            case "\"":
                if character == "\"" {
                    quote = nil
                } else if "$`\\!".contains(character) {
                    return nil
                } else {
                    current.append(character)
                }
            default:
                if character == " " || character == "\t" {
                    if inWord {
                        words.append(current)
                    }
                    current = ""
                    inWord = false
                } else if character == "'" || character == "\"" {
                    quote = character
                    inWord = true
                } else if special.contains(character) {
                    return nil
                } else {
                    current.append(character)
                    inWord = true
                }
            }
        }
        guard quote == nil else { return nil }
        if inWord {
            words.append(current)
        }
        return words
    }
}
