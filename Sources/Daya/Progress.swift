import Foundation

enum XPEvent {
    case water, stretch, focus, healthyDay
    var xp: Int { switch self { case .water: 5; case .stretch: 10; case .focus: 20; case .healthyDay: 30 } }
}

struct DayRecap: Codable, Equatable {
    var day: String
    var water = 0, stretch = 0, focus = 0, xp = 0
    var healthy = false
}

struct ProgressState: Codable {
    var xp = 0, treats = 0, streakDays = 0
    var lastHealthyDay: String?
    var days: [String: DayRecap] = [:]

    static let maxLevel = 30
    static let skins: [(name: String, level: Int)] = [("Nebula", 5), ("Bara", 10), ("Giok", 15), ("Mawar", 20), ("Salju", 25)]
    static func threshold(_ level: Int) -> Int { 50 * level * (level - 1) }   // xp needed to reach level
    static func level(forXP x: Int) -> Int {
        var l = 1
        while l < maxLevel && x >= threshold(l + 1) { l += 1 }
        return l
    }
    var level: Int { Self.level(forXP: xp) }
    var unlockedSkins: [String] { Self.skins.filter { level >= $0.level }.map(\.name) }
    var isDigdaya: Bool { level >= Self.maxLevel }
    /// Max level shows the gold "Digdaya" skin.
    var currentSkinTitle: String { isDigdaya ? "Digdaya" : (unlockedSkins.last ?? "Default") }

    /// Awards XP; every completed reminder (not the daily bonus) also earns one treat.
    mutating func award(_ e: XPEvent, day: String) {
        var r = days[day] ?? DayRecap(day: day)
        xp += e.xp; r.xp += e.xp
        switch e {
        case .water: r.water += 1; treats += 1
        case .stretch: r.stretch += 1; treats += 1
        case .focus: r.focus += 1; treats += 1
        case .healthyDay: r.healthy = true
        }
        days[day] = r
        if days.count > 30 { for k in days.keys.sorted().dropLast(30) { days[k] = nil } }
    }

    /// Call after logging water: grants the healthy-day bonus once per day and updates the streak.
    mutating func checkHealthyDay(_ d: Date, _ cal: Calendar, water: WaterLog) {
        let day = dayKey(d, cal)
        guard water.count(d, cal) >= water.goal, days[day]?.healthy != true else { return }
        award(.healthyDay, day: day)
        let prev = dayKey(cal.date(byAdding: .day, value: -1, to: d)!, cal)
        streakDays = lastHealthyDay == prev ? streakDays + 1 : 1
        lastHealthyDay = day
    }

    /// Last 7 days oldest-first (empty recaps filled in) for a chart.
    func history(endingAt d: Date, _ cal: Calendar) -> [DayRecap] {
        (0..<7).reversed().map { i in
            let k = dayKey(cal.date(byAdding: .day, value: -i, to: d)!, cal)
            return days[k] ?? DayRecap(day: k)
        }
    }
}
