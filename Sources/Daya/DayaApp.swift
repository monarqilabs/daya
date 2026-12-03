import Combine
import SwiftUI

@main
enum Main {
    static func main() {
        let args = CommandLine.arguments
        #if DEBUG
        if args.contains("--selftest") { MainActor.assumeIsolated { exit(SelfTest.run()) } }
        if let i = args.firstIndex(of: "--render-gif"), i + 2 < args.count {
            MainActor.assumeIsolated { exit(GifRender.render(clip: args[i + 1], to: args[i + 2])) }
        }
        if let i = args.firstIndex(of: "--render-cards"), i + 1 < args.count {
            MainActor.assumeIsolated { exit(SelfTest.renderCards(to: args[i + 1])) }
        }
        if let i = args.firstIndex(of: "--render"), i + 1 < args.count {
            MainActor.assumeIsolated { exit(SelfTest.render(to: args[i + 1])) }
        }
        #endif
        DayaApp.main()
    }
}

struct DayaApp: App {
    @NSApplicationDelegateAdaptor private var app: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            PanelHost(app: app)
        } label: {
            if let g = NSImage(named: "glyph") {   // Rakun head, traced; template = adapts to light/dark
                Image(nsImage: { g.isTemplate = true; g.accessibilityDescription = "Daya"; return g }())
            } else {
                Image(systemName: "pawprint.fill")
            }
        }
        .menuBarExtraStyle(.window)
        SwiftUI.Settings { SettingsView(s: app.settings) }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject, PetDirector {
    let monitor = SystemMonitor()
    let settings = Settings()
    private var sizeWatch: Any?
    let engine = ReminderEngine()
    let island = Island()
    @Published var waterToday = 0
    @Published var focus: Int?            // seconds left in a focus session, nil when none
    private var pomodoro = Pomodoro()
    private var todayWatch: Any?
    private var minuteTimer: Timer?, focusTimer: Timer?
    lazy var pet = Pet(monitor: monitor)
    @Published var petShown = true
    var roaming: Bool { settings.roamDesktop }
    var progressState: ProgressState { engine.s.progress }

    /// Rakun lives in the island; roaming the desktop is opt-in.
    func setRoaming(_ on: Bool) {
        settings.roamDesktop = on; petShown = on
        on ? pet.show() : pet.hide()
        objectWillChange.send()
    }

    /// Spend one treat; false when there are none.
    func feed() -> Bool {
        guard engine.s.progress.treats > 0 else { return false }
        engine.s.progress.treats -= 1; engine.save(); objectWillChange.send(); return true
    }
    private var moodWatch: Any?

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.accessory)
        _ = StayAwake.shared   // create before any view reads it: its init runs pmset and must not re-enter SwiftUI
        if StayAwake.shared.leftOver {   // a crash or force quit left sleep disabled: say so first thing
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                self?.island.present(Card(id: "stay-left", kind: .mac, title: L10n.t("stay.left.title"), subtitle: L10n.t("stay.left.body"), actions: [.skip], clip: "worried"))
            }
        }
        monitor.start()
        moodWatch = monitor.$mood.removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.pet.moodChanged() }
        }
        pet.scale = settings.petSize
        sizeWatch = settings.$petSize.sink { [weak self] v in DispatchQueue.main.async { self?.pet.scale = v } }
        petShown = settings.roamDesktop
        if petShown { pet.show() }
        island.model.app = self
        Lyrics.enabled = settings.lyricsOn
        Onboarding.showIfNeeded(settings: settings)
        #if DEBUG
        if CommandLine.arguments.contains("--card") {   // test hook: show a reminder card, pinned
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.island.model.pinned = true; self.engine.director?.deliver(card: .make(.water)) }
        }
        if let i = CommandLine.arguments.firstIndex(of: "--hub-page"), i + 1 < CommandLine.arguments.count,
           let n = Int(CommandLine.arguments[i + 1]), let p = HubPage(rawValue: n) {   // test hook: open the hub on a page
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.island.model.page = p; self.island.model.pinned = true; self.island.model.apply(.hoverDwell) }
        }
        if CommandLine.arguments.contains("--open-panel") {   // test hook: open the menu bar panel for capture
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                for w in NSApp.windows where String(describing: type(of: w)).contains("StatusBar") {
                    func find(_ v: NSView) -> NSStatusBarButton? { (v as? NSStatusBarButton) ?? v.subviews.lazy.compactMap(find).first }
                    if let c = w.contentView, let b = find(c) { b.performClick(nil); return }
                }
            }
        }
        #endif
        engine.director = self
        island.model.onCardAction = { [weak self] c, a in self?.handle(c, a) }
        island.model.today.logWater = { [weak self] in self?.logWater() }
        island.model.today.startFocus = { [weak self] in self?.startFocus() }
        todayWatch = Publishers.CombineLatest($waterToday, $focus).sink { [weak self] w, f in
            guard let self else { return }
            island.model.today.water = w; island.model.today.goal = engine.s.water.goal; island.model.today.focus = f
            island.model.today.streak = engine.s.water.streak(at: Date(), engine.cal)
            island.model.today.sessions = pomodoro.completedFocus
        }
        island.show()
        refreshWater()
        // Reminders + Stay Awake safety check once a minute; nothing runs per frame.
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.minute() } }
        t.tolerance = 10; RunLoop.main.add(t, forMode: .common); minuteTimer = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.minute() }   // first pass soon after launch
    }

    /// Quitting with Stay Awake on: turn sleep back on first; if that fails, say how, so the Mac never stays sleepless silently.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        engine.save()
        guard StayAwake.shared.isOn, !StayAwake.shared.disableOnQuit() else { return .terminateNow }
        let a = NSAlert(); a.messageText = L10n.t("stay.quit.title"); a.informativeText = L10n.t("stay.quit.body")
        a.addButton(withTitle: L10n.t("stay.quit.retry")); a.addButton(withTitle: L10n.t("stay.quit.anyway"))
        if a.runModal() == .alertFirstButtonReturn { return StayAwake.shared.disableOnQuit() ? .terminateNow : .terminateCancel }
        return .terminateNow
    }

    private let calendarWatcher = CalendarWatcher()
    /// Per-day one-shot cards survive relaunch (UserDefaults, pruned to the last 2 days).
    private var once = Set(UserDefaults.standard.stringArray(forKey: "onceKeys") ?? []) {
        didSet {
            let keep = [dayKey(Date(), engine.cal), dayKey(Date().addingTimeInterval(-86_400), engine.cal)]
            UserDefaults.standard.set(once.filter { k in keep.contains { k.hasSuffix($0) } }.sorted(), forKey: "onceKeys")
        }
    }
    private var calendarDeniedAt: Date?
    private var caredThisRun = false

    private func minute() {
        let now = Date(), cal = engine.cal, m = minuteOfDay(now, cal), day = dayKey(now, cal)
        // Settings own quiet hours (off by default); mirror them into the engine so it never keeps hidden ones.
        engine.s.rem.quietStart = settings.quietOn ? settings.quietStart : 0
        engine.s.rem.quietEnd = settings.quietOn ? settings.quietEnd : 0
        let quiet = shouldBeQuiet(frontmostCoversScreen: Self.frontmostIsFullScreen(), screenSharing: false,
                                  focusOn: false, inQuietHours: settings.isQuiet(minute: m))
        engine.tick(at: now, quiet: quiet)   // quiet: reminders queue and arrive after (full screen, quiet hours)
        StayAwake.shared.check(monitor.vitals)
        Lyrics.enabled = settings.lyricsOn
        guard !quiet else { return }
        habit(m: m, day: day, now: now)
        if m % 60 == 0 || !caredThisRun { macCare(day: day); caredThisRun = true }
        if settings.bedtimeOn, !Wellness.bedtimeClips(minute: m, bedtimeMinute: settings.bedtime).isEmpty, once.insert("bed-\(dayKey(now.addingTimeInterval(-5 * 3600), engine.cal))").inserted   /* night counts as the evening it began */ {
            island.present(.make(.bedtime)); island.model.act("sleepy", fps: 0.4)
        }
        if settings.prayerOn, let c = Prayer.city(settings.prayerCity) {
            let d = cal.dateComponents([.year, .month, .day], from: now)
            let t = Prayer.times(year: d.year!, month: d.month!, day: d.day!, city: c)
            for (name, at) in [("Subuh", t.fajr), ("Dzuhur", t.dhuhr), ("Ashar", t.asr), ("Maghrib", t.maghrib), ("Isya", t.isha)]
            where (0..<3).contains(m - at) && once.insert("p-\(name)-\(day)").inserted { island.present(Prayer.card(name: name)) }
        }
        if settings.calendarOn {
            if !calendarWatcher.isEnabled, calendarDeniedAt.map({ now.timeIntervalSince($0) > 3600 }) ?? true {   // asks for access only now
                Task { if !(await calendarWatcher.enable()) { calendarDeniedAt = Date() } }
            }
            else if let c = calendarWatcher.poll(now: now) { island.present(c) }
        } else if calendarWatcher.isEnabled { calendarWatcher.disable() }
    }

    /// Hourly at most: one disk card per day when free space < 8%, one trash card per day over 1 GB.
    private func macCare(day: String) {
        let lowDisk = monitor.vitals.diskFree < 0.08
        let wantDisk = lowDisk && !once.contains("disk-\(day)"), wantTrash = !once.contains("trash-\(day)")
        guard wantDisk || wantTrash else { return }
        DispatchQueue.global(qos: .utility).async {
            let top = wantDisk ? MacCare.bigFolders() : [], trash = wantTrash ? MacCare.trashBytes() : nil
            DispatchQueue.main.async { [self] in
                if wantDisk, let c = MacCare.folderCard(top), once.insert("disk-\(day)").inserted { island.present(c) }
                if let t = trash, t > 1_000_000_000, once.insert("trash-\(day)").inserted { island.present(MacCare.trashCard(t)) }
            }
        }
    }

    /// Daily rhythm: greet in the morning (gently after a missed day), recap in the evening. Never guilt.
    private func habit(m: Int, day: String, now: Date) {
        let name = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        if (6 * 60..<11 * 60).contains(m), once.insert("morning-\(day)").inserted {
            let y = dayKey(engine.cal.date(byAdding: .day, value: -1, to: now)!, engine.cal)
            let missed = engine.s.water.perDay[y] == nil && !engine.s.water.perDay.isEmpty
            island.present(Card(id: "morning", kind: .water,
                                title: name.isEmpty ? L10n.t(missed ? "hi.back" : "hi.morning") : L10n.f(missed ? "hi.back.n" : "hi.morning.n", name),
                                subtitle: missed ? L10n.t("hi.back.s") : L10n.f("hi.morning.s", engine.s.water.goal),
                                actions: [], clip: "wave"))
        }
        if (20 * 60..<23 * 60).contains(m), once.insert("evening-\(day)").inserted {
            let r = engine.s.progress.days[day]
            island.present(Card(id: "evening", kind: .water, title: L10n.t("eve.title"),
                                subtitle: name.isEmpty ? L10n.f("eve.s", L10n.f(waterToday == 1 ? "glass.n.one" : "glass.n.many", waterToday), r?.focus ?? 0, r?.xp ?? 0) : L10n.f("eve.s.n", L10n.f(waterToday == 1 ? "glass.n.one" : "glass.n.many", waterToday), r?.focus ?? 0, r?.xp ?? 0, name),
                                actions: [], clip: "proud"))
        }
    }

    /// The frontmost app has a normal window covering a whole screen: full screen video, slides, games.
    static func frontmostIsFullScreen() -> Bool {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
        let screens = NSScreen.screens.map(\.frame.size)
        return list.contains { w in
            guard (w[kCGWindowOwnerPID as String] as? pid_t) == pid, (w[kCGWindowLayer as String] as? Int) == 0,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            return screens.contains { abs($0.width - (b["Width"] ?? 0)) < 1 && abs($0.height - (b["Height"] ?? 0)) < 1 }
        }
    }

    // MARK: PetDirector
    func deliver(card: Card) { island.present(card); pet.perform(clip: card.clip); island.model.react(.open) }
    func play(clip: String) { pet.perform(clip: clip) }
    func quiet(_ on: Bool) { on ? pet.hide() : (petShown ? pet.show() : ()) }

    private func handle(_ c: Card, _ a: CardAction) {
        let now = Date()
        switch (c.kind, a) {
        case (.water, .log): logWater()
        case (.stretch, .log), (.posture, .log): award(.stretch); pet.perform(clip: "stretch"); island.model.act(clip: "stretch")
        case (.eyes, .start): pet.perform(clip: "eyeBreak"); island.model.act(clip: "eyeBreak")   // 20 s: cover, peek, far, blink
        case (.pomodoro, .start): startFocus()
        case (.mac, .start) where c.id.hasPrefix("open:"):   // read-only: just show the folder in Finder
            NSWorkspace.shared.open(URL(fileURLWithPath: String(c.id.dropFirst(5))))
        case (_, .snooze): engine.snooze(c.kind, minutes: 10, at: now)
        default: break
        }
        engine.save()
    }

    private func award(_ e: XPEvent) {
        let day = dayKey(Date(), engine.cal)
        let before = engine.s.progress.level
        engine.s.progress.award(e, day: day); objectWillChange.send()
        let after = engine.s.progress.level
        if after > before {   // level-up moment: a card, a celebration, and the skin it unlocks
            let skin = ProgressState.skins.first { $0.level == after }?.name
            island.present(Card(id: "level-\(after)", kind: .water, title: after >= ProgressState.maxLevel ? "Digdaya" : L10n.f("lvl.title", after),
                                subtitle: skin.map { L10n.f("lvl.skin", $0) } ?? L10n.t("lvl.grew"), actions: [], clip: "celebrate"))
            island.model.act("celebrate", fps: 0.6)
        }
    }

    private func refreshWater() { waterToday = engine.s.water.count(Date(), engine.cal) }

    func logWater() {
        engine.s.water.log(Date(), engine.cal)
        if engine.s.water.count(Date(), engine.cal) <= 12 { award(.water) }   // XP and treats for real glasses, not tapping
        engine.s.progress.checkHealthyDay(Date(), engine.cal, water: engine.s.water)
        refreshWater(); engine.save()
        if waterToday == engine.s.water.goal {   // reward moment: goal hit once per day
            award(.healthyDay)
            let st = engine.s.water.streak(at: Date(), engine.cal)
            island.present(Card(id: "water-goal", kind: .water, title: L10n.t("goal.title"),
                                subtitle: st > 1 ? L10n.f("goal.s.streak", st) : L10n.t("goal.s"), actions: [], clip: "celebrate"))
            pet.perform(clip: "celebrate")
        } else { pet.perform(clip: "drink") }
    }

    func startFocus() {
        pomodoro.startFocus(); focus = pomodoro.remaining
        focusTimer?.invalidate()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.focusTick() } }
        t.tolerance = 0.2; RunLoop.main.add(t, forMode: .common); focusTimer = t
        pet.perform(clip: "coffee")
    }

    private func focusTick() {
        if pomodoro.tick(1) {
            award(.focus); engine.save()
            island.present(Card(id: "focus-done", kind: .pomodoro, title: L10n.t("fd.title"), subtitle: L10n.t("fd.s"), actions: [], clip: "book_sleep"))
            island.model.act("book_sleep", fps: 0.3)
        }
        if pomodoro.phase == .rest && pomodoro.remaining == pomodoro.breakLen { focus = nil; focusTimer?.invalidate(); focusTimer = nil; return }
        focus = pomodoro.remaining
    }

    func togglePet() { setRoaming(!roaming) }
}

/// Observes the app so the panel's water and focus stay live (the scene body alone only reads them once).
struct PanelHost: View {
    @ObservedObject var app: AppDelegate
    var body: some View {
        PanelView(monitor: app.monitor, app: app, water: app.waterToday, waterGoal: app.engine.s.water.goal,
                  focusRemaining: app.focus, logWater: { app.logWater() }, startFocus: { app.startFocus() })
    }
}
