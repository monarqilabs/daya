import SwiftUI
import AppKit

@MainActor
final class Settings: ObservableObject {
    private let d: UserDefaults
    private func save(_ v: Any, _ k: String) { d.set(v, forKey: k) }

    static let sizePresets: [Double] = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2]
    static func snap(_ v: Double) -> Double { sizePresets.min { abs($0 - v) < abs($1 - v) }! }
    @Published var petSize: Double { didSet { save(petSize, "petSize") } }
    @Published var walkSpeed: Double { didSet { save(walkSpeed, "walkSpeed") } }
    @Published var screenChoice: String { didSet { save(screenChoice, "screenChoice") } }   // main | all | cursor
    @Published var roamWindows: Bool { didSet { save(roamWindows, "roamWindows") } }
    @Published var roamDesktop: Bool { didSet { save(roamDesktop, "roamDesktop") } }   // off: Rakun lives in the island only
    @Published var cursorChase: Bool { didSet { save(cursorChase, "cursorChase") } }
    @Published var sleepWhenIdle: Bool { didSet { save(sleepWhenIdle, "sleepWhenIdle") } }

    @Published var waterOn: Bool { didSet { save(waterOn, "waterOn") } }
    @Published var waterMin: Int { didSet { save(waterMin, "waterMin") } }
    @Published var stretchOn: Bool { didSet { save(stretchOn, "stretchOn") } }
    @Published var stretchMin: Int { didSet { save(stretchMin, "stretchMin") } }
    @Published var eyesOn: Bool { didSet { save(eyesOn, "eyesOn") } }
    @Published var eyesMin: Int { didSet { save(eyesMin, "eyesMin") } }
    @Published var postureOn: Bool { didSet { save(postureOn, "postureOn") } }
    @Published var postureMin: Int { didSet { save(postureMin, "postureMin") } }
    @Published var breathingOn: Bool { didSet { save(breathingOn, "breathingOn") } }
    @Published var breathingMin: Int { didSet { save(breathingMin, "breathingMin") } }
    @Published var pomodoroOn: Bool { didSet { save(pomodoroOn, "pomodoroOn") } }
    @Published var pomodoroMin: Int { didSet { save(pomodoroMin, "pomodoroMin") } }
    @Published var bedtimeOn: Bool { didSet { save(bedtimeOn, "bedtimeOn") } }
    @Published var bedtime: Int { didSet { save(bedtime, "bedtime") } }          // minutes after midnight
    @Published var prayerOn: Bool { didSet { save(prayerOn, "prayerOn") } }
    @Published var prayerCity: String { didSet { save(prayerCity, "prayerCity") } }
    @Published var calendarOn: Bool { didSet { save(calendarOn, "calendarOn") } }
    @Published var skin: String { didSet { save(skin, "skin") } }
    @Published var lyricsOn: Bool { didSet {
        save(lyricsOn, "lyricsOn"); Lyrics.enabled = lyricsOn
        if !lyricsOn {   // turning it off forgets what was looked up (the cache names songs you played)
            try? FileManager.default.removeItem(at: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Daya/lyrics"))
        }
    } }   // opt-in: fetches lyrics from lrclib.net

    @Published var quietOn: Bool { didSet { save(quietOn, "quietOn") } }
    @Published var quietStart: Int { didSet { save(quietStart, "quietStart") } }  // minutes after midnight
    @Published var quietEnd: Int { didSet { save(quietEnd, "quietEnd") } }

    @Published var language: String { didSet { save(language, "language"); L10n.language = language } }
    @Published var reduceMotionOverride: Bool { didSet { save(reduceMotionOverride, "reduceMotionOverride") } }
    @Published var openAtLogin: Bool { didSet { save(openAtLogin, "openAtLogin") } }
    @Published var onboarded: Bool { didSet { save(onboarded, "onboarded") } }
    @Published var loginError: String?

    init(defaults: UserDefaults = .standard) {
        d = defaults
        func v<T>(_ k: String, _ def: T) -> T {
            // Bools may arrive as strings ("YES"/"1") from launch arguments; UserDefaults.bool parses those.
            if T.self == Bool.self, defaults.object(forKey: k) != nil { return defaults.bool(forKey: k) as! T }
            return defaults.object(forKey: k) as? T ?? def
        }
        petSize = Settings.snap(v("petSize", 1.0)); walkSpeed = v("walkSpeed", 1.0); screenChoice = v("screenChoice", "main")
        roamWindows = v("roamWindows", true); roamDesktop = v("roamDesktop", false); cursorChase = v("cursorChase", true); sleepWhenIdle = v("sleepWhenIdle", true)
        waterOn = v("waterOn", true); waterMin = v("waterMin", 60)
        stretchOn = v("stretchOn", true); stretchMin = v("stretchMin", 45)
        eyesOn = v("eyesOn", true); eyesMin = v("eyesMin", 20)
        postureOn = v("postureOn", false); postureMin = v("postureMin", 30)
        breathingOn = v("breathingOn", false); breathingMin = v("breathingMin", 120)
        pomodoroOn = v("pomodoroOn", false); pomodoroMin = v("pomodoroMin", 25)
        bedtimeOn = v("bedtimeOn", false); bedtime = v("bedtime", 23 * 60)
        prayerOn = v("prayerOn", false); prayerCity = v("prayerCity", "Jakarta")
        calendarOn = v("calendarOn", false); lyricsOn = v("lyricsOn", false); skin = v("skin", "Classic")
        quietOn = v("quietOn", false); quietStart = v("quietStart", 22 * 60); quietEnd = v("quietEnd", 7 * 60)
        language = v("language", "system"); reduceMotionOverride = v("reduceMotionOverride", false)
        openAtLogin = v("openAtLogin", false); onboarded = v("onboarded", false)
        L10n.language = language
    }

    /// Pure logic, testable: override OR system flag.
    static func reduceMotion(override: Bool, system: Bool) -> Bool { override || system }
    var reduceMotionEffective: Bool {
        Self.reduceMotion(override: reduceMotionOverride, system: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    /// True when `minute` (0..<1440) falls in quiet hours; handles ranges crossing midnight.
    func isQuiet(minute: Int) -> Bool {
        guard quietOn, quietStart != quietEnd else { return false }
        return quietStart < quietEnd ? (quietStart..<quietEnd).contains(minute) : (minute >= quietStart || minute < quietEnd)
    }

    func setOpenAtLogin(_ on: Bool) {
        loginError = LoginItem.set(on)
        openAtLogin = LoginItem.isEnabled
    }
}

// MARK: - Views

private func minutesBinding(_ get: @escaping () -> Int, _ set: @escaping (Int) -> Void) -> Binding<Date> {
    Binding(get: { Calendar.current.date(bySettingHour: get() / 60, minute: get() % 60, second: 0, of: Date()) ?? Date() },
            set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); set((c.hour ?? 0) * 60 + (c.minute ?? 0)) })
}

struct ReminderRow: View {
    let title: String
    @Binding var on: Bool
    var minutes: Binding<Int>? = nil
    var range: ClosedRange<Int> = 5...240
    var step = 5
    var body: some View {
        HStack {
            Toggle(title, isOn: $on).accessibilityLabel(title)
            if let m = minutes, on {
                Spacer()
                Stepper("\(m.wrappedValue) \(L10n.t("unit.min"))", value: m, in: range, step: step)
                    .accessibilityLabel("\(title), \(L10n.t("rem.every")) \(m.wrappedValue) \(L10n.t("unit.min"))")
            }
        }
    }
}

struct SettingsView: View {
    @ObservedObject var s: Settings
    var body: some View {
        TabView {
            general.tabItem { Label(L10n.t("tab.general"), systemImage: "slider.horizontal.3") }
            wellness.tabItem { Label(L10n.t("tab.wellness"), systemImage: "drop") }
            quiet.tabItem { Label(L10n.t("tab.quiet"), systemImage: "moon") }
            about.tabItem { Label(L10n.t("tab.about"), systemImage: "info.circle") }
        }
        .frame(width: 460, height: 400)
        .id(s.language)
    }

    private var general: some View {
        Form {
            Picker(L10n.t("pet.size"), selection: $s.petSize) {
                ForEach(Settings.sizePresets, id: \.self) { Text("×\($0.formatted())").tag($0) }
            }.pickerStyle(.segmented).accessibilityLabel(L10n.t("pet.size"))
            Slider(value: $s.walkSpeed, in: 0.5...1.5) { Text(L10n.t("pet.speed")) }.accessibilityLabel(L10n.t("pet.speed"))
            Picker(L10n.t("pet.screen"), selection: $s.screenChoice) {
                ForEach(["main", "all", "cursor"], id: \.self) { Text(L10n.t("screen.\($0)")).tag($0) }
            }
            Toggle(L10n.t("beh.roam"), isOn: $s.roamWindows).accessibilityLabel(L10n.t("beh.roam"))
            Toggle(L10n.t("beh.chase"), isOn: $s.cursorChase).accessibilityLabel(L10n.t("beh.chase"))
            Toggle(L10n.t("beh.sleep"), isOn: $s.sleepWhenIdle).accessibilityLabel(L10n.t("beh.sleep"))
            Picker(L10n.t("lang"), selection: $s.language) {
                ForEach(["system", "en", "id"], id: \.self) { Text(L10n.t("lang.\($0)")).tag($0) }
            }
            Toggle(L10n.t("reduce"), isOn: $s.reduceMotionOverride).accessibilityLabel(L10n.t("reduce")).accessibilityHint(L10n.t("reduce.hint"))
            Toggle(L10n.t("login"), isOn: Binding(get: { s.openAtLogin }, set: { s.setOpenAtLogin($0) })).accessibilityLabel(L10n.t("login"))
            if let e = s.loginError { Text(e).font(Typo.caption).foregroundStyle(.secondary) }
        }
        .formStyle(.grouped)
    }

    private var wellness: some View {
        Form {
            ReminderRow(title: L10n.t("rem.water"), on: $s.waterOn, minutes: $s.waterMin)
            ReminderRow(title: L10n.t("rem.stretch"), on: $s.stretchOn, minutes: $s.stretchMin)
            ReminderRow(title: L10n.t("rem.eyes"), on: $s.eyesOn, minutes: $s.eyesMin)
            ReminderRow(title: L10n.t("rem.posture"), on: $s.postureOn, minutes: $s.postureMin)
            ReminderRow(title: L10n.t("rem.breathing"), on: $s.breathingOn, minutes: $s.breathingMin)
            ReminderRow(title: L10n.t("rem.pomodoro"), on: $s.pomodoroOn, minutes: $s.pomodoroMin, range: 10...90)
            HStack {
                Toggle(L10n.t("rem.bedtime"), isOn: $s.bedtimeOn).accessibilityLabel(L10n.t("rem.bedtime"))
                if s.bedtimeOn {
                    DatePicker("", selection: minutesBinding({ s.bedtime }, { s.bedtime = $0 }), displayedComponents: .hourAndMinute)
                        .labelsHidden().accessibilityLabel(L10n.t("rem.bedtime"))
                }
            }
            Toggle(L10n.t("rem.prayer"), isOn: $s.prayerOn).accessibilityLabel(L10n.t("rem.prayer")).accessibilityHint(L10n.t("rem.prayer.hint"))
            if s.prayerOn { TextField(L10n.t("rem.city"), text: $s.prayerCity).accessibilityLabel(L10n.t("rem.city")) }
            Toggle(L10n.t("rem.calendar"), isOn: $s.calendarOn).accessibilityLabel(L10n.t("rem.calendar")).accessibilityHint(L10n.t("rem.calendar.hint"))
            Toggle(L10n.t("lyrics"), isOn: $s.lyricsOn).accessibilityHint(L10n.t("lyrics.hint"))
        }
        .formStyle(.grouped)
    }

    private var quiet: some View {
        Form {
            Toggle(L10n.t("quiet.on"), isOn: $s.quietOn).accessibilityLabel(L10n.t("quiet.on"))
            if s.quietOn {
                DatePicker(L10n.t("quiet.from"), selection: minutesBinding({ s.quietStart }, { s.quietStart = $0 }), displayedComponents: .hourAndMinute)
                DatePicker(L10n.t("quiet.to"), selection: minutesBinding({ s.quietEnd }, { s.quietEnd = $0 }), displayedComponents: .hourAndMinute)
            }
            Text(L10n.t("quiet.hint")).font(Typo.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }

    private var about: some View {
        VStack(spacing: 8) {
            Spacer()
            Text(L10n.t("about.title")).font(.title3.weight(.semibold))
            Text(L10n.t("about.tag")).foregroundStyle(.secondary)
            Link(L10n.t("about.repo"), destination: URL(string: "https://github.com/monarqilabs/daya")!)
                .accessibilityLabel("\(L10n.t("about.repo")), github.com/monarqilabs/daya")
            Text(L10n.t("about.license")).font(Typo.caption).foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

/// Compact panel for the menu bar extra.
struct QuickSettingsView: View {
    @ObservedObject var s: Settings
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.t("quick.title")).font(Typo.headline)
            Toggle(L10n.t("rem.water"), isOn: $s.waterOn).accessibilityLabel(L10n.t("rem.water"))
            Toggle(L10n.t("rem.stretch"), isOn: $s.stretchOn).accessibilityLabel(L10n.t("rem.stretch"))
            Toggle(L10n.t("rem.eyes"), isOn: $s.eyesOn).accessibilityLabel(L10n.t("rem.eyes"))
            Toggle(L10n.t("quick.quiet"), isOn: $s.quietOn).accessibilityLabel(L10n.t("quick.quiet"))
            Picker(L10n.t("pet.size"), selection: $s.petSize) {
                ForEach(Settings.sizePresets, id: \.self) { Text("×\($0.formatted())").tag($0) }
            }.pickerStyle(.segmented).accessibilityLabel(L10n.t("pet.size"))
        }
        .toggleStyle(.switch).controlSize(.small)
        .padding(12).frame(width: 240)
        .id(s.language)
    }
}
