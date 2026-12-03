import SwiftUI
import AppKit

enum PanelText {
    static func gb(_ bytes: Int64) -> String { String(format: "%.1f GB", Double(bytes) / 1e9) }

    static func freeBytes() -> Int64? {
        let u = URL(fileURLWithPath: NSHomeDirectory())
        return (try? u.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
    }

    /// Plain-words sentence for the header.
    static func sentence(_ m: Mood, freeBytes: Int64?) -> String {
        switch m {
        case .calm: L10n.t("mood.calm")
        case .busy: L10n.t("mood.busy")
        case .stressed: L10n.t("mood.stressed")
        case .overheated: L10n.t("mood.hot")
        case .chubby: freeBytes.map { L10n.f("mood.chubby", gb($0)) } ?? L10n.t("mood.chubby.n")
        case .lowBattery: L10n.t("mood.lowbat")
        case .charging: L10n.t("mood.charging")
        case .proud: L10n.t("mood.proud")
        }
    }

    static func action(_ m: Mood) -> String? {
        switch m {
        case .chubby: L10n.t("act.folders")
        case .lowBattery: L10n.t("act.battery")
        default: nil
        }
    }

    static func mmss(_ s: Int) -> String { String(format: "%d:%02d", max(s, 0) / 60, max(s, 0) % 60) }
}

struct PanelView: View {
    @ObservedObject var monitor: SystemMonitor
    @ObservedObject var app: AppDelegate
    @ObservedObject var stay = StayAwake.shared
    var water: Int = 0
    var waterGoal: Int = 8
    var focusRemaining: Int? = nil          // nil = no session running
    var logWater: () -> Void = {}
    var startFocus: () -> Void = {}

    @State private var ticks = 0
    @State private var free = PanelText.freeBytes()
    @Environment(\.accessibilityReduceMotion) private var reduce
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()   // 1 Hz

    var body: some View {
        let v = monitor.vitals
        VStack(spacing: 10) {
            header
            // equal-height rows: every card fills its row
            HStack(spacing: 10) { health(v); disk(v) }.frame(height: 140)
            HStack(spacing: 10) { waterCard; focusCard }.frame(height: 140)
            awake
            footer
        }
        .padding(14).frame(width: 340)
        .background {   // panel ambient: one soft light from the upper left behind the cards
            GeometryReader { g in
                if let img = LightField.image(g.size, .rakun, UnitPoint(x: -0.1, y: -0.15), seed: 5) {
                    Image(decorative: img, scale: 1).resizable().opacity(0.35)
                }
            }.ignoresSafeArea()
        }
        .background(Color(hex: 0x0A0B0F).ignoresSafeArea())   // same dark glass in Light and Dark mode
        .environment(\.colorScheme, .dark)
        .background(Theme.base)
        .preferredColorScheme(.dark)
        .onReceive(tick) { _ in
            ticks += 1
            if ticks % 30 == 0 { free = PanelText.freeBytes() }   // ~12 ms disk query: every 30 s, not every second
        }
        // No looping animation in the panel: a repeatForever re-ran SwiftUI layout every frame (14% CPU)
        // and, started in onAppear, slid the menu window. Rakun breathes on the desktop instead.
    }

    private var header: some View {
        HStack(spacing: 12) {
            if let img = Frames.shared.image(monitor.mood.pose) {
                Image(decorative: img, scale: 2).resizable().scaledToFit().frame(width: 56, height: 56)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Daya").font(Typo.headline)
                Text(PanelText.sentence(monitor.mood, freeBytes: free)).font(Typo.body).foregroundStyle(.secondary)
                if let a = PanelText.action(monitor.mood) {
                    Button(a) { primaryAction() }.controlSize(.small).accessibilityLabel(a)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }

    private func primaryAction() {
        if monitor.mood == .chubby { NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser) }
        else if let u = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") { NSWorkspace.shared.open(u) }
    }

    private func health(_ v: Vitals) -> some View {
        GlowCard(bloom: v.cpu > 0.85 ? Theme.warn : Theme.ok, fill: true) {
            VStack(alignment: .leading, spacing: 8) {
                CardLabel(text: L10n.t("panel.health"))
                ZStack {
                    Ring(value: v.cpu, tint: v.cpu > 0.85 ? Theme.warn : Theme.ok)
                    Text("\(Int(v.cpu * 100))%").font(Typo.title).monospacedDigit().rolls(Int(v.cpu * 100))
                }.frame(width: 56, height: 56)
                Spacer(minLength: 0)
                Text(L10n.f("panel.mem", Int(v.memoryUsed * 100))).font(Typo.caption).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.f("panel.health.a11y", Int(v.cpu * 100), Int(v.memoryUsed * 100)))
    }

    private func disk(_ v: Vitals) -> some View {
        GlowCard(bloom: v.diskFree < 0.08 ? Theme.danger : v.diskFree < 0.15 ? Theme.warn : Theme.ok, fill: true) {
            VStack(alignment: .leading, spacing: 8) {
                CardLabel(text: L10n.t("disk.free"))
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    BigNumber(text: free.map { String(format: "%.1f", Double($0) / 1e9) } ?? "-")
                    Text("GB").font(Typo.headline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Text(L10n.f("panel.free", Int(v.diskFree * 100))).font(Typo.caption).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.f("panel.disk.a11y", free.map(PanelText.gb) ?? L10n.t("unknown")))
    }

    private var waterCard: some View {
        GlowCard(bloom: Theme.water, fill: true) {
            VStack(alignment: .leading, spacing: 8) {
                CardLabel(text: L10n.t("water.today"))
                BigNumber(text: "\(water)/\(waterGoal)")
                Segments(filled: water, total: waterGoal)
                Button { logWater() } label: { Label("+1", systemImage: "plus") }
                    .controlSize(.small).accessibilityLabel(L10n.t("water.log")).help(L10n.t("water.log"))
            }
        }
    }

    private var focusCard: some View {
        GlowCard(bloom: Theme.focus, fill: true) {
            VStack(alignment: .leading, spacing: 8) {
                CardLabel(text: L10n.t("focus"))
                if let r = focusRemaining {
                    BigNumber(text: PanelText.mmss(r))
                    Text(L10n.t("focus.remaining")).font(Typo.caption).foregroundStyle(.secondary)
                } else {
                    BigNumber(text: "25:00").foregroundStyle(.secondary)
                    Button(L10n.t("focus.start")) { startFocus() }.controlSize(.small).accessibilityLabel(L10n.t("focus.start.a11y"))
                }
            }
        }
    }

    private var awake: some View {
        GlowCard(bloom: stay.warning != nil ? Theme.warn : stay.isOn ? Theme.ok : Theme.focus.opacity(0.4)) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    CardLabel(text: L10n.t("awake.title"))
                    Text(stay.warning ?? L10n.t("awake.sub")).font(Typo.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Toggle(L10n.t("awake.title"), isOn: Binding(get: { stay.isOn }, set: { stay.set($0) }))
                    .labelsHidden().toggleStyle(.switch).accessibilityLabel(L10n.t("awake.title"))
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            iconButton(L10n.t(app.petShown ? "pet.hide" : "pet.show"), app.petShown ? "eye.slash" : "eye") { app.togglePet() }
            iconButton(L10n.t("ax.island"), "rectangle.topthird.inset.filled") { app.island.openFromKeyboard() }
                .keyboardShortcut("i", modifiers: [.command])
            iconButton(L10n.t("settings"), "gearshape") {
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil); NSApp.activate(ignoringOtherApps: true)
            }
            Spacer()
            iconButton(L10n.t("quit"), "power") { NSApp.terminate(nil) }
        }
    }

    private func iconButton(_ label: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 28, height: 22) }
            .buttonStyle(Press()).help(label).accessibilityLabel(label)
    }
}
