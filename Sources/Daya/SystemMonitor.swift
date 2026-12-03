import Foundation
import IOKit.ps

/// Reads Mac vitals. Event-driven where macOS offers events (memory pressure, thermal, power);
/// CPU, RAM and disk are sampled on a slow, tolerant timer so the app stays near 0% CPU.
@MainActor
final class SystemMonitor: ObservableObject {
    @Published private(set) var vitals = Vitals()
    @Published private(set) var mood: Mood = .calm

    private var timer: Timer?
    private var pressureSource: DispatchSourceMemoryPressure?
    private var powerSource: CFRunLoopSource?
    private var lastTicks: [UInt32]?
    private var diskCheckedAt = Date.distantPast

    func start() {
        let src = DispatchSource.makeMemoryPressureSource(eventMask: [.normal, .warning, .critical], queue: .main)
        src.setEventHandler { [weak self, weak src] in
            guard let self, let e = src?.data else { return }
            MainActor.assumeIsolated {
                self.vitals.memoryPressure = e.contains(.critical) ? .critical : e.contains(.warning) ? .warning : .normal
                self.publish()
            }
        }
        src.resume(); pressureSource = src

        NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample() }
        }

        let ctx = Unmanaged.passUnretained(self).toOpaque()
        if let rl = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let me = Unmanaged<SystemMonitor>.fromOpaque(ctx).takeUnretainedValue()
            MainActor.assumeIsolated { me.sample() }
        }, ctx)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), rl, .defaultMode)
            powerSource = rl
        }

        sample()
        let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.sample() } }
        t.tolerance = 2  // lets macOS coalesce wakeups
        RunLoop.main.add(t, forMode: .common); timer = t
    }

    func sample() {
        var v = vitals
        v.cpu = cpuLoad() ?? v.cpu
        v.memoryUsed = Self.memoryUsed() ?? v.memoryUsed
        v.thermal = ProcessInfo.processInfo.thermalState
        (v.battery, v.charging) = Self.battery()
        if Date().timeIntervalSince(diskCheckedAt) > 60 {
            v.diskFree = Self.diskFree() ?? v.diskFree; diskCheckedAt = Date()
        }
        if Vitals.differs(v, vitals) { vitals = v }   // publish only real changes: every subscriber redraws
        publish()
    }

    private func publish() {
        let m = Mood.mood(for: vitals)
        if m != mood { mood = m }
    }

    /// Whole-machine CPU busy fraction since the previous call.
    private func cpuLoad() -> Double? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return nil }
        let t = [info.cpu_ticks.0, info.cpu_ticks.1, info.cpu_ticks.2, info.cpu_ticks.3] // user, system, idle, nice
        defer { lastTicks = t }
        guard let p = lastTicks else { return nil }
        let d = zip(t, p).map { Double($0 &- $1) }
        let total = d.reduce(0, +)
        return total > 0 ? (total - d[2]) / total : nil
    }

    static func memoryUsed() -> Double? {
        var s = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &s) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return nil }
        // Activity Monitor's "Memory Used" = app (internal - purgeable) + wired + compressed
        let pages = Double(s.internal_page_count) - Double(s.purgeable_count) + Double(s.wire_count)
            + Double(s.compressor_page_count)
        return min(1, pages * Double(vm_kernel_page_size) / Double(ProcessInfo.processInfo.physicalMemory))
    }

    static func battery() -> (Double?, Bool) {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return (nil, false) }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let cur = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0
            else { continue }
            let onAC = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            return (Double(cur) / Double(max), onAC)
        }
        return (nil, false)
    }

    static func diskFree() -> Double? {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
        guard let r = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys),
              let free = r.volumeAvailableCapacityForImportantUsage, let total = r.volumeTotalCapacity, total > 0
        else { return nil }
        return Double(free) / Double(total)
    }
}
