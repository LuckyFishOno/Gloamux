@testable import App
import AppKit
import XCTest

/// Native menus take the theme's menu color and light or dark look; their items stay the system's.
@MainActor
final class MenuTintTests: XCTestCase {
    func testMenusFollowTheAppTextSizeAndDrawLatinSymbols() throws {
        let menu = NSMenu()
        let font = NSMenu()
        let symbol = try XCTUnwrap(NSImage(systemSymbolName: "textformat", accessibilityDescription: nil))
        font.addItem(withTitle: "Show Fonts", action: #selector(NSFontManager.orderFrontFontPanel(_:)), keyEquivalent: "")
            .image = symbol
        let parent = menu.addItem(withTitle: "Font", action: nil, keyEquivalent: "")
        parent.image = symbol
        parent.submenu = font
        menu.addItem(withTitle: "Copy", action: nil, keyEquivalent: "")

        let large = MenuTint.font(scale: 20.0 / AppTextSize.defaultSize)
        XCTAssertGreaterThan(large.pointSize, NSFont.menuFont(ofSize: 0).pointSize)
        XCTAssertEqual(MenuTint.font(scale: 1).pointSize, NSFont.menuFont(ofSize: 0).pointSize)
        MenuTint.prepare(menu, font: large)
        XCTAssertEqual(menu.font, large)
        XCTAssertEqual(font.font, large, "Submenus take the size too")
        XCTAssertEqual(parent.image?.locale?.identifier, "en", "The Font item shows Aa, not 格式")
        XCTAssertEqual(font.items.first?.image?.locale?.identifier, "en")
        XCTAssertNil(menu.items.last?.image, "Items without a symbol stay without one")
    }

    func testAnOpenMenuTakesTheThemeAndKeepsItsItems() throws {
        let window = NSWindow(
            contentRect: NSRect(x: 200, y: 200, width: 300, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        addTeardownBlock { window.close() }
        window.orderFrontRegardless()
        let style = MenuTint.Style(color: NSColor(srgbRed: 0.23, green: 0.12, blue: 0.37, alpha: 1), dark: true)
        MenuTint.use(style, for: window)
        XCTAssertEqual(MenuTint.style(for: window), style)

        let menu = NSMenu()
        for title in ["Open", "Rename", "Delete"] { menu.addItem(withTitle: title, action: nil, keyEquivalent: "") }
        var appearances: [NSAppearance.Name] = []
        var tints: [NSColor?] = []
        // A test process in the background sometimes gets no menu tracking, and popUp returns at once without
        // showing the menu. Try again then; once the menu is open, everything below is checked as usual.
        for _ in 0..<5 where appearances.isEmpty {
            let check = Timer(timeInterval: 0.3, repeats: false) { _ in
                MainActor.assumeIsolated {
                    MenuTint.apply(style)
                    let open = NSApp.windows.filter(\.isVisible)
                    appearances = open.filter { String(describing: type(of: $0)).contains("Menu") }
                        .compactMap { $0.appearance?.name }
                    if #available(macOS 26, *) {
                        tints = open.filter { String(describing: type(of: $0)).contains("GlassEffectWindow") }
                            .flatMap { Self.glass(in: $0.contentView?.superview) }.map(\.tintColor)
                    }
                    menu.cancelTracking()
                }
            }
            RunLoop.main.add(check, forMode: .common)
            RunLoop.main.add(check, forMode: .eventTracking)
            menu.popUp(positioning: nil, at: NSPoint(x: 20, y: 150), in: window.contentView)
            check.invalidate()
        }

        XCTAssertFalse(appearances.isEmpty, "The menu opened")
        XCTAssertTrue(appearances.allSatisfy { $0 == .darkAqua }, "A dark theme's menu is dark")
        if #available(macOS 26, *) {
            XCTAssertFalse(tints.isEmpty)
            XCTAssertTrue(tints.allSatisfy { $0 == style.tint }, "The glass takes the theme's menu color")
        }
        XCTAssertEqual(menu.items.map(\.title), ["Open", "Rename", "Delete"])
    }

    func testTheMenuBarKeepsTheSystemsLook() {
        let main = NSMenu(), file = NSMenu(), recent = NSMenu()
        main.addItem(withTitle: "File", action: nil, keyEquivalent: "").submenu = file
        file.addItem(withTitle: "Recent", action: nil, keyEquivalent: "").submenu = recent
        let saved = NSApp.mainMenu
        NSApp.mainMenu = main
        defer { NSApp.mainMenu = saved }
        XCTAssertTrue(MenuTint.inMenuBar(recent))
        XCTAssertFalse(MenuTint.inMenuBar(NSMenu()))
    }

    @available(macOS 26, *)
    private static func glass(in view: NSView?) -> [NSGlassEffectView] {
        guard let view else { return [] }
        return (view as? NSGlassEffectView).map { [$0] } ?? view.subviews.flatMap { glass(in: $0) }
    }
}
