import Foundation

struct ReminderConfig: Codable {
    var enabled: [String: Bool] = ["water": true, "stretch": true, "eyes": true]
    var intervalMin: [String: Int] = ["water": 60, "stretch": 50, "eyes": 20]  // stretch+posture merged
    var lastFired: [String: Date] = [:]
    var snoozedUntil: [String: Date] = [:]
    var since = Date()
    var quietStart = 22 * 60, quietEnd = 7 * 60   // minute of day; may wrap midnight
}

/// Everything persisted, one JSON file.
struct AppState: Codable {
    var rem = ReminderConfig()
    var water = WaterLog()
    var progress = ProgressState()
    var prayerEnabled = false
    var city = "Jakarta"
    var bedtimeMinute = 23 * 60
}

func dayKey(_ d: Date, _ cal: Calendar) -> String {
    let c = cal.dateComponents([.year, .month, .day], from: d)
    return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
}
func minuteOfDay(_ d: Date, _ cal: Calendar) -> Int {
    let c = cal.dateComponents([.hour, .minute], from: d); return c.hour! * 60 + c.minute!
}

@MainActor final class ReminderEngine {
    var s: AppState
    let url: URL
    var cal = Calendar.autoupdatingCurrent   // follows time zone changes
    private(set) var queue: [ReminderKind] = []
    weak var director: PetDirector?

    init(url: URL? = nil, now: Date = Date()) {
        self.url = url ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Daya/state.json")
        if let d = try? Data(contentsOf: self.url), let st = try? JSONDecoder().decode(AppState.self, from: d) { s = st }
        else { s = AppState(); s.rem.since = now }
    }

    func save() {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(s) { try? d.write(to: url, options: .atomic) }
    }

    func setEnabled(_ k: ReminderKind, _ on: Bool) { s.rem.enabled[k.rawValue] = on }
    func setInterval(_ k: ReminderKind, minutes: Int) { s.rem.intervalMin[k.rawValue] = minutes }

    func snooze(_ k: ReminderKind, minutes: Int, at now: Date) {
        s.rem.snoozedUntil[k.rawValue] = now.addingTimeInterval(Double(minutes) * 60)
        queue.removeAll { $0 == k }
    }

    func inQuietHours(at now: Date) -> Bool {
        let m = minuteOfDay(now, cal), a = s.rem.quietStart, b = s.rem.quietEnd
        if a == b { return false }
        return a < b ? (m >= a && m < b) : (m >= a || m < b)
    }

    /// Pure: kinds whose interval elapsed and are enabled and not snoozed. Ignores quiet hours.
    func due(at now: Date) -> [ReminderKind] {
        ReminderKind.allCases.filter { k in
            let r = s.rem
            guard r.enabled[k.rawValue] == true, let iv = r.intervalMin[k.rawValue], iv > 0 else { return false }
            if let u = r.snoozedUntil[k.rawValue] { return now >= u }   // "Later" brings it back at snooze time, not next interval
            return now >= (r.lastFired[k.rawValue] ?? r.since).addingTimeInterval(Double(iv) * 60)
        }
    }

    /// Call periodically. While quiet, due kinds queue (deduped); delivered once quiet ends.
    func tick(at now: Date, quiet: Bool = false) {
        for k in due(at: now) where !queue.contains(k) { queue.append(k) }
        if quiet || inQuietHours(at: now) { return }
        for k in queue {
            s.rem.lastFired[k.rawValue] = now
            s.rem.snoozedUntil[k.rawValue] = nil
            director?.deliver(card: .make(k))
        }
        queue = []
        save()
    }
}
