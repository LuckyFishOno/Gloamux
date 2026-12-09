import AppKit
import SwiftUI

/// Which tabs the tab bar shows when they do not all fit at a readable width. The bar shows as many as fit, from
/// `start`; the mouse wheel or a trackpad swipe over the bar moves by one tab, and choosing a tab, such as one + just
/// opened, brings it into view. Nothing else changes: there is no list or sidebar of tabs.
@MainActor
final class TabStripScroll: ObservableObject {
    struct Fit: Equatable {
        var width: CGFloat
        var visible: Int
    }

    /// Narrowest a tab gets before the bar scrolls instead: wide enough for its title.
    nonisolated static let readableWidth: CGFloat = 110

    @Published private(set) var start = 0
    /// The view behind the tabs: the wheel turns the bar only over it.
    fileprivate weak var area: NSView?

    private var count = 0
    private var visible = 0
    private var width = readableWidth
    private var carry: CGFloat = 0
    private var monitor: Any?

    /// Tabs share `available` evenly, up to `StripTab.maximumWidth`, while each stays at least `readableWidth`;
    /// otherwise as many as fit share it.
    nonisolated static func layout(available: CGFloat, count: Int) -> Fit {
        guard count > 0 else { return Fit(width: StripTab.maximumWidth, visible: 0) }
        let even = available / CGFloat(count)
        if even >= readableWidth {
            return Fit(width: min(StripTab.maximumWidth, even), visible: count)
        }
        let visible = max(1, Int(available / readableWidth))
        return Fit(width: available / CGFloat(visible), visible: visible)
    }

    /// `start` within what the bar can show, for drawing before `update` has run.
    func clamped(count: Int, visible: Int) -> Int {
        min(start, max(0, count - visible))
    }

    func update(count: Int, visible: Int, width: CGFloat) {
        self.count = count
        self.visible = visible
        self.width = width
        move(to: start)
        if scrolls {
            listen()
        }
    }

    /// Scrolls just far enough that the tab at `index` is shown.
    func reveal(_ index: Int?) {
        guard let index, visible > 0 else { return }
        if index < start {
            move(to: index)
        } else if index >= start + visible {
            move(to: index - visible + 1)
        }
    }

    /// Moves by whole tabs; a positive `tabs` shows later ones.
    func scroll(by tabs: Int) {
        move(to: start + tabs)
    }

    var scrolls: Bool {
        count > visible
    }

    private func move(to index: Int) {
        let next = min(max(index, 0), max(0, count - visible))
        if next != start {
            start = next
        }
    }

    /// The wheel turns the bar only while the pointer is over the tabs and some are out of view; otherwise the event
    /// goes on as usual.
    private func listen() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            // Up (or a swipe toward the right) shows earlier tabs, as a list scrolled up shows what is above.
            let delta = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) ? event.scrollingDeltaX : event.scrollingDeltaY
            let precise = event.hasPreciseScrollingDeltas
            let window = event.window
            let point = event.locationInWindow
            let handled = MainActor.assumeIsolated {
                guard
                    let self, let area = self.area, area.window === window,
                    area.bounds.contains(area.convert(point, from: nil))
                else { return false }
                return self.handle(delta: delta, precise: precise)
            }
            return handled ? nil : event
        }
    }

    /// Moves the bar for one wheel or trackpad event over it.
    func handle(delta: CGFloat, precise: Bool) -> Bool {
        guard scrolls else {
            carry = 0
            return false
        }
        guard delta != 0 else { return true }
        if precise {
            // A trackpad reports points: a tab's width of movement is one tab.
            carry += delta
            let tabs = Int(carry / max(width / 2, 1))
            guard tabs != 0 else { return true }
            carry -= CGFloat(tabs) * max(width / 2, 1)
            scroll(by: -tabs)
        } else {
            scroll(by: delta > 0 ? -1 : 1)
        }
        return true
    }

    deinit {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
    }
}

/// Marks where the tabs are for `TabStripScroll`; it takes no clicks.
struct TabStripScrollArea: NSViewRepresentable {
    let scroll: TabStripScroll

    final class Area: NSView {
        override func hitTest(_: NSPoint) -> NSView? {
            nil
        }
    }

    func makeNSView(context _: Context) -> NSView {
        let view = Area()
        scroll.area = view
        return view
    }

    func updateNSView(_ view: NSView, context _: Context) {
        scroll.area = view
    }
}
