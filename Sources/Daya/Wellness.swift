import Foundation

struct WaterLog: Codable {
    var perDay: [String: Int] = [:]
    var goal = 8
    @discardableResult mutating func log(_ d: Date, _ cal: Calendar, n: Int = 1) -> Int {
        perDay[dayKey(d, cal), default: 0] += n; return count(d, cal)
    }
    func count(_ d: Date, _ cal: Calendar) -> Int { perDay[dayKey(d, cal)] ?? 0 }
    /// Consecutive days meeting goal; today not yet met does not break the streak.
    func streak(at d: Date, _ cal: Calendar) -> Int {
        var day = d
        if count(day, cal) < goal { day = cal.date(byAdding: .day, value: -1, to: day)! }
        var n = 0
        while count(day, cal) >= goal { n += 1; day = cal.date(byAdding: .day, value: -1, to: day)! }
        return n
    }
}

enum BreathPhase: String { case inhale, hold, exhale, holdEmpty }
/// Box breathing 4-4-4-4; t in seconds since start (loops every 16 s). Progress 0...1 within phase.
func breathPhase(_ t: Double) -> (phase: BreathPhase, progress: Double) {
    let c = t.truncatingRemainder(dividingBy: 16), x = c < 0 ? c + 16 : c
    let p: [BreathPhase] = [.inhale, .hold, .exhale, .holdEmpty]
    return (p[Int(x / 4)], x.truncatingRemainder(dividingBy: 4) / 4)
}

enum Wellness {
    static let eyesEveryMin = 20, eyesCountdownSec = 20, stretchEveryMin = 50
    /// Bedtime wind-down: after the user's time (until 05:00) the pet plays these clips in order.
    static func bedtimeClips(minute m: Int, bedtimeMinute: Int) -> [String] {
        (m >= bedtimeMinute || m < 5 * 60) ? ["sleepy", "yawn", "curl"] : []
    }
}

struct Pomodoro: Codable {
    enum Phase: String, Codable { case focus, rest }
    var phase = Phase.focus
    var remaining = 25 * 60
    var focusLen = 25 * 60, breakLen = 5 * 60
    var skippedBreak = false
    var completedFocus = 0
    /// "sad" after a skipped break until the next focus finishes.
    var petClip: String? { skippedBreak ? "sad" : nil }
    /// Advance time; returns true when a focus session just completed.
    @discardableResult mutating func tick(_ sec: Int) -> Bool {
        remaining -= sec
        guard remaining <= 0 else { return false }
        if phase == .focus {
            phase = .rest; remaining = breakLen; completedFocus += 1; return true
        }
        phase = .focus; remaining = focusLen; return false
    }
    mutating func skipBreak() {
        guard phase == .rest else { return }
        phase = .focus; remaining = focusLen; skippedBreak = true
    }
    mutating func startFocus() { phase = .focus; remaining = focusLen; skippedBreak = false }
}

func shouldBeQuiet(frontmostCoversScreen: Bool, screenSharing: Bool, focusOn: Bool, inQuietHours: Bool) -> Bool {
    frontmostCoversScreen || screenSharing || focusOn || inQuietHours
}
