#if DEBUG
import Foundation
/// Lane B self-test cases. Called from SelfTest.run().
@MainActor final class FakeDirector: PetDirector {
    var cards: [Card] = []; var clips: [String] = []; var q = false
    func deliver(card: Card) { cards.append(card) }
    func play(clip: String) { clips.append(clip) }
    func quiet(_ on: Bool) { q = on }
}

extension SelfTest {
    @MainActor static func laneB(_ check: (Bool, String) -> Void) {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(secondsFromGMT: 7 * 3600)!
        func at(_ d: Int, _ h: Int, _ mi: Int = 0) -> Date {
            cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: mi))!
        }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("daya-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let url = tmp.appendingPathComponent("state.json")

        // reminders: due / snooze / quiet wrap / queue+dedupe
        let dir = FakeDirector()
        let e = ReminderEngine(url: url, now: at(3, 9)); e.cal = cal; e.director = dir
        check(e.due(at: at(3, 9, 19)).isEmpty, "reminders: nothing due before interval")
        check(e.due(at: at(3, 9, 20)) == [.eyes], "reminders: eyes due at 20 min")
        check(Set(e.due(at: at(3, 10))) == [.eyes, .water, .stretch], "reminders: eyes+water+stretch due at 60 min")
        e.setEnabled(.eyes, false)
        check(e.due(at: at(3, 9, 30)).isEmpty, "reminders: disabled kind not due")
        e.setEnabled(.eyes, true)
        e.snooze(.eyes, minutes: 10, at: at(3, 9, 20))
        check(e.due(at: at(3, 9, 29)).isEmpty && e.due(at: at(3, 9, 30)) == [.eyes], "reminders: snooze 10 min")
        check(e.inQuietHours(at: at(3, 23)) && e.inQuietHours(at: at(3, 3)) && e.inQuietHours(at: at(3, 22))
              && !e.inQuietHours(at: at(3, 7)) && !e.inQuietHours(at: at(3, 12)), "reminders: quiet hours wrap midnight")
        let e2 = ReminderEngine(url: tmp.appendingPathComponent("q.json"), now: at(3, 20)); e2.cal = cal; e2.director = dir
        dir.cards = []
        e2.tick(at: at(3, 22, 30)); e2.tick(at: at(3, 23)); e2.tick(at: at(4, 2))
        check(dir.cards.isEmpty && Set(e2.queue) == [.eyes, .water, .stretch] && e2.queue.count == 3, "reminders: queued while quiet, deduped")
        e2.tick(at: at(4, 7, 0))
        check(dir.cards.count == 3 && e2.queue.isEmpty, "reminders: queue delivered once after quiet")
        e2.tick(at: at(4, 7, 1))
        check(dir.cards.count == 3, "reminders: not re-delivered right after")
        e2.tick(at: at(4, 12), quiet: true)
        check(dir.cards.count == 3 && !e2.queue.isEmpty, "reminders: external quiet queues")

        // persistence
        e.s.water.log(at(3, 9), cal, n: 3); e.s.progress.award(.focus, day: "2026-12-03"); e.s.prayerEnabled = true; e.save()
        let e3 = ReminderEngine(url: url, now: at(9, 9))
        check(e3.s.water.count(at(3, 9), cal) == 3 && e3.s.progress.xp == 20 && e3.s.prayerEnabled
              && e3.s.rem.since == at(3, 9) && e3.s.rem.snoozedUntil["eyes"] != nil, "persistence: JSON round-trip")
        check(ReminderEngine(url: tmp.appendingPathComponent("none.json"), now: at(3, 9)).s.water.goal == 8, "persistence: missing file defaults")

        // water streak
        var w = WaterLog()
        for d in [1, 2, 3] { w.log(at(d, 10), cal, n: 8) }
        check(w.streak(at: at(3, 12), cal) == 3, "water: 3-day streak")
        w.perDay[dayKey(at(3, 10), cal)] = 5
        check(w.streak(at: at(3, 12), cal) == 2, "water: today unmet keeps yesterday streak")
        w.perDay[dayKey(at(2, 10), cal)] = 0
        check(w.streak(at: at(3, 12), cal) == 0, "water: gap breaks streak")

        // breath
        func bp(_ t: Double) -> String { let r = breathPhase(t); return "\(r.phase.rawValue)\(Int(r.progress * 100))" }
        check(bp(0) == "inhale0" && bp(2) == "inhale50" && bp(4) == "hold0" && bp(8) == "exhale0" && bp(14) == "holdEmpty50" && bp(16) == "inhale0" && bp(-1) == "holdEmpty75", "breath: box 4-4-4-4 phases")

        // pomodoro
        var p = Pomodoro()
        check(!p.tick(25 * 60 - 1) && p.phase == .focus, "pomodoro: still focus")
        check(p.tick(1) && p.phase == .rest && p.remaining == 300 && p.completedFocus == 1, "pomodoro: focus -> break")
        p.tick(300)
        check(p.phase == .focus && p.remaining == 1500 && p.petClip == nil, "pomodoro: break -> focus")
        p.tick(1500); p.skipBreak()
        check(p.phase == .focus && p.skippedBreak && p.petClip == "sad", "pomodoro: skip break -> sad")
        p.startFocus()
        check(p.petClip == nil, "pomodoro: new focus clears sad")

        // bedtime + quiet truth table
        check(Wellness.bedtimeClips(minute: 23 * 60 + 30, bedtimeMinute: 23 * 60) == ["sleepy", "yawn", "curl"] && Wellness.bedtimeClips(minute: 12 * 60, bedtimeMinute: 23 * 60).isEmpty, "bedtime: wind-down sequence")
        var tt = true
        for i in 0..<16 {
            let a = i & 1 != 0, b = i & 2 != 0, c = i & 4 != 0, d = i & 8 != 0
            if shouldBeQuiet(frontmostCoversScreen: a, screenSharing: b, focusOn: c, inQuietHours: d) != (i != 0) { tt = false }
        }
        check(tt, "quiet: truth table (any input -> quiet)")

        // prayer (Dec 3 2026). Reference: standard sun-position formula (PrayTimes-style) with Kemenag params
        // (Fajr 20, Isha 18, Asr x1, Maghrib 0.833, +2 min ihtiyat). Kemenag published tables for these cities
        // fall within ~2 min of this method; values below are the formula output, sanity-checked for plausibility.
        func hm(_ m: Int) -> String { String(format: "%02d:%02d", m / 60, m % 60) }
        func pt(_ n: String) -> [String] {
            let t = Prayer.times(year: 2026, month: 12, day: 3, city: Prayer.city(n)!)
            return [t.fajr, t.dhuhr, t.asr, t.maghrib, t.isha].map(hm)
        }
        func near(_ got: [String], _ exp: [String]) -> Bool {
            zip(got, exp).allSatisfy { abs((Int($0.0.prefix(2))! * 60 + Int($0.0.suffix(2))!) - (Int($0.1.prefix(2))! * 60 + Int($0.1.suffix(2))!)) <= 2 }
        }
        check(near(pt("Jakarta"), ["04:06", "11:45", "15:10", "17:58", "19:14"]), "prayer: Jakarta 2026-12-03")
        check(near(pt("Surabaya"), ["03:41", "11:21", "14:47", "17:36", "18:52"]), "prayer: Surabaya 2026-12-03")
        check(near(pt("Makassar"), ["04:18", "11:54", "15:20", "18:06", "19:21"]), "prayer: Makassar 2026-12-03")
        check(Prayer.cities.count >= 30 && !AppState().prayerEnabled, "prayer: 30 cities, off by default")

        // calendar card
        let ev = [CalEvent(id: "a", title: "Standup", start: at(3, 10, 5)), CalEvent(id: "b", title: "Later", start: at(3, 11))]
        check(nextCard(events: ev, now: at(3, 9, 54)) == nil, "calendar: >5 min away -> no card")
        let cc = nextCard(events: ev, now: at(3, 10, 0))
        check(cc?.id == "cal-a" && cc?.title == "Standup" && cc?.kind == .calendar, "calendar: card 5 min before")
        check(nextCard(events: ev, now: at(3, 10, 5)) == nil, "calendar: started event no card")

        // progress
        var pr = ProgressState()
        pr.award(.water, day: "d"); pr.award(.stretch, day: "d"); pr.award(.focus, day: "d")
        check(pr.xp == 35 && pr.treats == 3 && pr.days["d"]?.xp == 35, "progress: xp 5+10+20, 3 treats")
        var pw = WaterLog(); pw.log(at(3, 9), cal, n: 8)
        pr.checkHealthyDay(at(3, 9), cal, water: pw); pr.checkHealthyDay(at(3, 10), cal, water: pw)
        check(pr.xp == 65 && pr.streakDays == 1 && pr.treats == 3, "progress: healthy day +30 once, no treat")
        pw.log(at(4, 9), cal, n: 8); pr.checkHealthyDay(at(4, 9), cal, water: pw)
        check(pr.streakDays == 2, "progress: streak days")
        check(ProgressState.level(forXP: 0) == 1 && ProgressState.level(forXP: 99) == 1 && ProgressState.level(forXP: 100) == 2
              && ProgressState.level(forXP: 300) == 3, "progress: level curve")
        var lv = ProgressState(); lv.xp = ProgressState.threshold(5)
        check(lv.unlockedSkins == ["Nebula"], "skins: Nebula at L5")
        lv.xp = ProgressState.threshold(25)
        check(lv.unlockedSkins == ["Nebula", "Bara", "Giok", "Mawar", "Salju"] && !lv.isDigdaya, "skins: unlock order")
        lv.xp = ProgressState.threshold(30) + 999
        check(lv.level == 30 && lv.isDigdaya && lv.currentSkinTitle == "Digdaya", "progress: max level Digdaya")
        let h = pr.history(endingAt: at(4, 9), cal)
        check(h.count == 7 && h.last?.healthy == true && h.first?.xp == 0 && h[5].day == "2026-12-03", "progress: 7-day history")
    }
}
#endif
