import Foundation

/// Masks likely secrets in recorded output. Matches are found across chunk boundaries: the mask goes in the chunk
/// where the secret starts, and the rest of the secret is removed from the following chunks.
enum SecretRedaction {
    static let mask = "[REDACTED]"
    private static let patterns: [(NSRegularExpression, String)] = [
        (#"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z0-9 ]*PRIVATE KEY-----"#, mask),
        (#"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b"#, mask),
        (#"\bgh[pousr]_[A-Za-z0-9]{30,}\b"#, mask),
        (#"\bgithub_pat_[A-Za-z0-9_]{22,}"#, mask),
        (#"\bxox[abprs]-[A-Za-z0-9-]{10,}"#, mask),
        (#"\bsk-[A-Za-z0-9_-]{20,}"#, mask),
        (#"\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}"#, mask),
        (#"(?i)\b(bearer)\s+[A-Za-z0-9._~+/-]{8,}=*"#, "$1 " + mask),
        (#"(?i)\b(password|passwd|pwd|secret|token|api[_-]?key|access[_-]?key)(\s*[:=]\s*)[^\s'"]{3,}"#, "$1$2" + mask),
    ].map { (try! NSRegularExpression(pattern: $0.0), $0.1) }

    /// Secrets given to commands as arguments: `--password x`, `-u user:x`, `sshpass -p x`, `mysql -px`, `https://user:x@host`.
    private static let arguments: [(NSRegularExpression, String)] = [
        (
            #"(?i)(--?[a-z-]*(?:password|passwd|passphrase|secret|token|api-?key|access-?key)[ =])('[^']*'|"[^"]*"|\S+)"#,
            "$1" + mask
        ),
        (#"(?i)\b([a-z_]*(?:password|passwd|secret|token|api_?key|access_?key)=)('[^']*'|"[^"]*"|[^\s;&|]+)"#, "$1" + mask),
        (#"(\bsshpass\s+-p\s*)('[^']*'|"[^"]*"|\S+)"#, "$1" + mask),
        (#"(\b(?:mysql|mysqldump|mysqladmin|mariadb)\b[^|;&]*?\s-p)('[^']*'|"[^"]*"|[^\s]+)"#, "$1" + mask),
        (#"(\bcurl\b[^|;&]*?\s(?:-u|--user)[ =]?['"]?[^\s:'"]+:)[^\s'"]+"#, "$1" + mask),
        (#"(://[^\s/:@]+:)[^\s/@]+(?=@)"#, "$1" + mask),
    ].map { (try! NSRegularExpression(pattern: $0.0), $0.1) }

    static func redactArguments(_ text: String) -> String {
        arguments.reduce(text) { text, rule in
            rule.0.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: rule.1)
        }
    }

    static func redact(_ text: String) -> String {
        redact([(0, text)]).first?.1 ?? text
    }

    /// Redacts `text` as part of what surrounds it, so a part of a secret is removed too.
    static func redact(_ text: String, before: String, after: String) -> String {
        redact([(0, before), (0, text), (0, after)], marksContinued: true)[1].1
    }

    /// `marksContinued` also writes the mask in a chunk that holds only a later part of a secret.
    static func redact(_ chunks: [(TimeInterval, String)], marksContinued: Bool = false) -> [(TimeInterval, String)] {
        let joined = chunks.map(\.1).joined() as NSString
        // Replacements as (range in the joined text, replacement), without overlaps.
        var replacements: [(NSRange, String)] = []
        for (pattern, template) in patterns {
            for match in pattern.matches(in: joined as String, range: NSRange(location: 0, length: joined.length)) {
                guard !replacements.contains(where: { NSIntersectionRange($0.0, match.range).length > 0 }) else { continue }
                replacements.append((
                    match.range,
                    pattern.replacementString(for: match, in: joined as String, offset: 0, template: template)
                ))
            }
        }
        guard !replacements.isEmpty else { return chunks }
        replacements.sort { $0.0.location < $1.0.location }
        var result: [(TimeInterval, String)] = []
        var offset = 0
        for (time, text) in chunks {
            let chunk = text as NSString
            let range = NSRange(location: offset, length: chunk.length)
            var output = ""
            var position = range.location
            for (secret, replacement) in replacements
                where NSMaxRange(secret) > range.location && secret.location < NSMaxRange(range)
            {
                if secret.location > position {
                    output += joined.substring(with: NSRange(
                        location: position,
                        length: secret.location - position
                    ))
                }
                if secret.location >= range.location {
                    output += replacement
                } else if marksContinued {
                    output += mask
                }
                position = max(position, min(NSMaxRange(secret), NSMaxRange(range)))
            }
            if position < NSMaxRange(range) {
                output += joined.substring(with: NSRange(
                    location: position,
                    length: NSMaxRange(range) - position
                ))
            }
            result.append((time, output))
            offset += chunk.length
        }
        return result
    }
}
