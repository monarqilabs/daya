import Foundation
import EventKit

struct CalEvent: Equatable { var id: String; var title: String; var start: Date }

/// Pure: card for the soonest event starting within the next 5 minutes (not already started).
func nextCard(events: [CalEvent], now: Date) -> Card? {
    guard let e = events.filter({ $0.start > now && $0.start.timeIntervalSince(now) <= 300 })
        .min(by: { $0.start < $1.start }) else { return nil }
    var c = Card.make(.calendar, id: "cal-\(e.id)")
    c.title = e.title
    c.subtitle = "Starts in \(Int((e.start.timeIntervalSince(now) / 60).rounded(.up))) min"
    return c
}

/// Opt-in EventKit wrapper. Nothing touches EventKit until enable() is called.
@MainActor final class CalendarWatcher {
    private var store: EKEventStore?
    private var shown = Set<String>()
    var isEnabled: Bool { store != nil }

    func enable() async -> Bool {
        let st = EKEventStore()
        guard (try? await st.requestFullAccessToEvents()) == true else { return false }
        store = st; return true
    }
    func disable() { store = nil }

    /// Next not-yet-shown card from real events in the next 6 minutes.
    func poll(now: Date = Date()) -> Card? {
        guard let st = store else { return nil }
        let p = st.predicateForEvents(withStart: now, end: now.addingTimeInterval(360), calendars: nil)
        let evs = st.events(matching: p).filter { !$0.isAllDay }
            .map { CalEvent(id: ($0.eventIdentifier ?? $0.title ?? "") + "@\(Int($0.startDate.timeIntervalSince1970))", title: $0.title ?? "Event", start: $0.startDate) }
        guard let c = nextCard(events: evs, now: now), shown.insert(c.id).inserted else { return nil }
        return c
    }
}
