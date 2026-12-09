import Foundation
import Observation

/// Owned by one Default workspace window so taking a detour to its terminal keeps the reader's place.
@Observable
final class HistoryReadingState {
    var query = ""
    var selection: UUID? {
        didSet {
            if selection != oldValue {
                detail = HistoryDetailState()
            }
        }
    }

    var showsDetail = false
    var detail = HistoryDetailState()

    func filter(by search: String) {
        query = search
        selection = nil
        showsDetail = false
    }
}

@Observable
final class HistoryDetailState {
    var shows = HistoryEventFilter.all
    @ObservationIgnored var scrollOffset: CGFloat = 0
}
