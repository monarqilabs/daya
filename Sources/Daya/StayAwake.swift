import Foundation
import IOKit.pwr_mgt

/// Keeps the Mac awake with the lid closed (`pmset disablesleep`). Needs admin; macOS shows its own prompt.
@MainActor
final class StayAwake: ObservableObject {
    static let shared = StayAwake()
    @Published private(set) var isOn = false
    @Published private(set) var warning: String?
    private var assertion: IOPMAssertionID = 0
    private var declinedAt: Date?   // user cancelled the admin prompt: no auto retries for 5 min
    /// We turned it on (persisted). On launch, SleepDisabled=1 without this flag means a crash left it set.
    private static let ownedKey = "stayAwakeOwned"
    var leftOver: Bool { isOn && !UserDefaults.standard.bool(forKey: Self.ownedKey) }

    init() { isOn = Self.parse(Self.run("/usr/bin/pmset", ["-g"])) }

    /// True when `pmset -g` output says SleepDisabled 1.
    nonisolated static func parse(_ out: String) -> Bool {
        out.split(separator: "\n").contains { $0.split(whereSeparator: \.isWhitespace) == ["SleepDisabled", "1"] }
    }

    nonisolated static func shouldAutoOff(battery: Double?, charging: Bool, thermal: ProcessInfo.ThermalState) -> Bool {
        ((battery.map { $0 < 0.20 } ?? false) && !charging) || thermal.rawValue >= ProcessInfo.ThermalState.serious.rawValue
    }

    func set(_ on: Bool) {
        if setSleepDisabled(on) {
            isOn = on; warning = nil; declinedAt = nil
            UserDefaults.standard.set(on, forKey: Self.ownedKey)
            on ? hold() : release()
        } else {
            warning = "Needs your password to change"; declinedAt = Date()
            release()   // never keep the assertion without the pmset change
            isOn = Self.parse(Self.run("/usr/bin/pmset", ["-g"]))
        }
    }

    /// Call at ~1 Hz from the monitor.
    func check(_ v: Vitals) {
        if let d = declinedAt, Date().timeIntervalSince(d) < 300 { return }   // never re-prompt in a loop
        if isOn, Self.shouldAutoOff(battery: v.battery, charging: v.charging, thermal: v.thermal) {
            set(false)
            if isOn { warning = "Battery or heat is risky. Turn off Stay Awake" }
        }
    }

    /// For applicationWillTerminate.
    /// Returns false when sleep is still disabled (prompt cancelled): the caller warns before quitting.
    @discardableResult func disableOnQuit() -> Bool { if isOn { set(false) }; release(); return !isOn }

    private func hold() {
        guard assertion == 0 else { return }
        IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                    "Daya Stay Awake" as CFString, &assertion)
    }
    private func release() { if assertion != 0 { IOPMAssertionRelease(assertion); assertion = 0 } }

    private func setSleepDisabled(_ on: Bool) -> Bool {
        let src = "do shell script \"/usr/bin/pmset -a disablesleep \(on ? 1 : 0)\" with administrator privileges"
        var err: NSDictionary?
        return NSAppleScript(source: src)?.executeAndReturnError(&err) != nil && err == nil
    }

    nonisolated private static func run(_ path: String, _ args: [String]) -> String {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: path); p.arguments = args; p.standardOutput = pipe
        guard (try? p.run()) != nil else { return "" }
        let d = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        return String(decoding: d, as: UTF8.self)
    }
}
