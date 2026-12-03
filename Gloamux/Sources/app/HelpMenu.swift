import AppKit
import SwiftUI

/// The user guide on GitHub, in the app's language where there is a translation (Traditional Chinese), else English.
/// It is the same page the website links to, so there is one guide to keep current.
public enum UserGuide {
    static func url(for code: String) -> URL? {
        let folder = code == AppLanguage.traditionalChinese.rawValue ? "zh-TW" : "en"
        return URL(string: "https://github.com/LuckyFishOno/Gloamux/blob/main/docs/\(folder)/USER-GUIDE.md")
    }

    @MainActor
    public static func open() {
        if let url = url(for: UIStrings.code(for: UIStrings.language)) {
            NSWorkspace.shared.open(url)
        }
    }
}

/// The Help menu: the user guide, then feedback. macOS keeps its own search field above them.
public struct HelpMenuItems: View {
    @Environment(\.openWindow) private var openWindow
    public init() { }
    public var body: some View {
        Button(T("Gloamux Help")) { UserGuide.open() }
            .keyboardShortcut("?", modifiers: .command)
        Divider()
        Button(T("Send Feedback")) { FeedbackWindow.show(.feedback, source: .menu, openWindow: openWindow) }
        Button(T("Report Problem")) { FeedbackWindow.show(.problem, source: .menu, openWindow: openWindow) }
    }
}
