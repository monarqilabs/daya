#if DEBUG
import Foundation

/// Lane C self-test cases. Called from SelfTest.run().
extension SelfTest {
    @MainActor static func laneC(_ check: (Bool, String) -> Void) {
        let f2 = Frames.shared
        let bad = L10n.table.filter { $0.value.en.isEmpty || $0.value.id.isEmpty }.keys.sorted()
        check(bad.isEmpty && L10n.table.count > 20, "strings: \(L10n.table.count) keys, EN+ID complete" + (bad.isEmpty ? "" : " (\(bad))"))
        L10n.language = "id"; let id = L10n.t("tab.about")
        L10n.language = "en"; let en = L10n.t("tab.about")
        check(id == "Tentang" && en == "About" && L10n.t("nope") == "nope", "L10n picks language, falls back to key")
        L10n.language = "id"; let fid = L10n.f("hi.morning.n", "Sari") + "|" + L10n.f("togo", 3)
        L10n.language = "en"; let fen = L10n.f("hi.morning.n", "Sari") + "|" + L10n.f("togo", 3)
        check(fid == "Selamat pagi, Sari|Kurang 3 lagi" && fen == "Good morning, Sari|3 to go", "L10n.f formats %@ and %d")
        let obKeys = (1...3).flatMap { ["ob.\($0).title", "ob.\($0).body"] }
        check(obKeys.allSatisfy { L10n.table[$0] != nil }, "onboarding strings exist")

        let suite = "com.monarqilabs.daya.selftest.\(getpid())"
        let ud = UserDefaults(suiteName: suite)!
        let s = Settings(defaults: ud)
        check(!s.prayerOn && !s.calendarOn, "defaults: prayer off, calendar off")
        check(s.waterOn && s.petSize == 1.0 && s.screenChoice == "main" && !s.openAtLogin, "defaults: water on, size 1.0, main screen")
        s.petSize = 1.25; s.waterMin = 90; s.prayerOn = true; s.prayerCity = "Bandung"; s.quietStart = 23 * 60; s.language = "id"
        let s2 = Settings(defaults: ud)
        check(s2.petSize == 1.25 && s2.waterMin == 90 && s2.prayerOn && s2.prayerCity == "Bandung" && s2.quietStart == 1380 && s2.language == "id",
              "settings persist across instances")
        L10n.language = "system"
        ud.removePersistentDomain(forName: suite)
        check(Settings(defaults: ud).petSize == 1.0, "throwaway suite cleared")

        check(Settings.reduceMotion(override: true, system: false) && Settings.reduceMotion(override: false, system: true)
              && !Settings.reduceMotion(override: false, system: false), "reduceMotion = override OR system")
        let q = Settings(defaults: UserDefaults(suiteName: suite)!)
        q.quietOn = true; q.quietStart = 22 * 60; q.quietEnd = 7 * 60
        check(q.isQuiet(minute: 23 * 60) && q.isQuiet(minute: 60) && !q.isQuiet(minute: 12 * 60), "quiet hours wrap midnight")
        UserDefaults(suiteName: suite)!.removePersistentDomain(forName: suite)
        check(Settings.sizePresets == [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2] && Settings.snap(1.1) == 1 && Settings.snap(1.9) == 2, "size presets x0.25-x2, old values snap")
        let p2 = Pet.panelSize(f2.sizes, scale: 2), p1 = Pet.panelSize(f2.sizes, scale: 1)
        check(abs(p2.width - 2 * p1.width) <= 1, "panel scales with size preset")
    }
}
#endif
