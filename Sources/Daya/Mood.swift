import Foundation

/// One reading of the Mac's health. All values are plain numbers so mood logic is testable.
struct Vitals: Equatable {
    /// Worth telling the UI: a 2-point swing in CPU/memory/disk/battery, or any state change.
    static func differs(_ a: Vitals, _ b: Vitals) -> Bool {
        abs(a.cpu - b.cpu) >= 0.02 || abs(a.memoryUsed - b.memoryUsed) >= 0.02 || abs(a.diskFree - b.diskFree) >= 0.002
            || abs((a.battery ?? -1) - (b.battery ?? -1)) >= 0.01 || a.charging != b.charging
            || a.memoryPressure != b.memoryPressure || a.thermal != b.thermal
    }
    var cpu: Double = 0              // 0...1, all cores
    var memoryUsed: Double = 0       // 0...1 of physical RAM (app + wired + compressed)
    var memoryPressure: Pressure = .normal
    var thermal: ProcessInfo.ThermalState = .nominal
    var battery: Double? = nil       // 0...1, nil on Macs without one
    var charging = false
    var diskFree: Double = 1         // 0...1 of the boot volume

    enum Pressure: Int { case normal, warning, critical }
}

/// What Daya shows. Order of `mood(for:)` checks = priority: the most urgent problem wins.
enum Mood: String, CaseIterable {
    case calm, busy, stressed, overheated, chubby, lowBattery, charging, proud

    /// Pose name in frames.json.
    var pose: String {
        switch self {
        case .calm: "calm"
        case .busy: "busy"
        case .stressed: "stressed"
        case .overheated: "overheated"
        case .chubby: "chubby"
        case .lowBattery: "low_battery"
        case .charging: "charging"
        case .proud: "proud"
        }
    }

    var label: String {
        switch self {
        case .calm: "All good"
        case .busy: "Working hard"
        case .stressed: "Memory is tight"
        case .overheated: "Running hot"
        case .chubby: "Disk almost full"
        case .lowBattery: "Battery low"
        case .charging: "Charging"
        case .proud: "Everything healthy"
        }
    }

    /// Whether this mood should interrupt roaming and make Daya sit and show it.
    var urgent: Bool { [.stressed, .overheated, .chubby, .lowBattery].contains(self) }

    static func mood(for v: Vitals) -> Mood {
        if v.thermal == .serious || v.thermal == .critical { return .overheated }
        if v.memoryPressure != .normal { return .stressed }
        if let b = v.battery, b < 0.15, !v.charging { return .lowBattery }
        if v.diskFree < 0.08 { return .chubby }
        if v.cpu > 0.75 { return .busy }
        if v.charging, let b = v.battery, b < 0.99 { return .charging }
        if v.cpu < 0.15 && v.memoryUsed < 0.6 && v.diskFree > 0.25 { return .proud }
        return .calm
    }
}
