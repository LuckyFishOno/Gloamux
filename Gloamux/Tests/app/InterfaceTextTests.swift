@testable import App
import XCTest

/// Interface text never ends with an ellipsis, in any shipped language.
final class InterfaceTextTests: XCTestCase {
    private func values(_ language: String) throws -> [String: String] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/app/Resources/\(language).lproj/Localizable.strings")
        let table = try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String], url.path)
        XCTAssertFalse(table.isEmpty)
        return table
    }

    func testNoTranslationEndsWithAnEllipsis() throws {
        for language in AppLanguage.supported {
            for (key, value) in try values(language) where value.hasSuffix("…") || value.hasSuffix("...") {
                XCTFail("\(language): \"\(key)\" = \"\(value)\"")
            }
        }
    }

    /// A `T("…")` whose text is not a catalog key shows in English in every language.
    func testEveryInterfaceTextInTheSourceHasATranslation() throws {
        let catalog = try values("en")
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources")
        let pattern = try NSRegularExpression(pattern: #"\bT\(\s*"((?:[^"\\\n]|\\.)*)"\s*[,)]"#)
        let files = try XCTUnwrap(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var checked = 0
        for case let file as URL in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let range = Range(match.range(at: 1), in: text) else { continue }
                // The catalog stores the text with its escapes undone; interpolated text is looked up by its format.
                let key = String(text[range]).replacingOccurrences(of: #"\""#, with: "\"")
                    .replacingOccurrences(of: #"\\"#, with: "\\").replacingOccurrences(of: #"\n"#, with: "\n")
                guard !key.contains(#"\("#) else { continue }
                checked += 1
                XCTAssertNotNil(catalog[key], "\(file.lastPathComponent): \(key)")
            }
        }
        XCTAssertGreaterThan(checked, 500)
    }

    func testLookupDropsTheEllipsisEvenWithoutATranslation() {
        XCTAssertEqual(UIStrings.withoutTrailingEllipsis("Saved passwords…"), "Saved passwords")
        XCTAssertEqual(UIStrings.withoutTrailingEllipsis("連線中 ..."), "連線中")
        XCTAssertEqual(UIStrings.withoutTrailingEllipsis("a … b"), "a … b")
        for language in AppLanguage.allCases where language != .system {
            for key in ["Saved passwords…", "Connecting…", "A key with no translation…"] {
                XCTAssertFalse(UIStrings.text(key, language: language).hasSuffix("…"), key)
            }
        }
    }
}
