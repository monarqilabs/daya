import SwiftUI
import Charts

/// Pages of the expanded island. Swipe (two-finger scroll or drag) or tap a tab.
enum HubPage: Int, CaseIterable, Identifiable {
    case today, music, mac, week, rakun
    var id: Int { rawValue }
    var title: String { L10n.t(["tab.today", "tab.music", "tab.mac", "tab.week", "tab.rakun"][rawValue]) }
    var icon: String { ["sun.max.fill", "music.note", "cpu", "chart.bar.fill", "pawprint.fill"][rawValue] }
}

/// The expanded island: tabs + quick toggles on the menu-bar line, one page below.
/// Every card lights from its own direction and palette, so the island never reads as one flat gradient.
struct Hub: View {
    @ObservedObject var model: IslandModel
    @ObservedObject var app: AppDelegate
    @ObservedObject var monitor: SystemMonitor
    @Namespace private var tabs
    @State private var dragX: CGFloat = 0
    private let spring = Animation.spring(response: 0.38, dampingFraction: 0.82)

    var body: some View {
        VStack(spacing: 10) {
            header
            ZStack {
                page(model.page)
                    .id(model.page)
                    .transition(.asymmetric(
                        insertion: .offset(x: 40 * model.pageDir).combined(with: .opacity),
                        removal: .offset(x: -40 * model.pageDir).combined(with: .opacity)))
            }
            .offset(x: dragX)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 12)
                .onChanged { v in
                    guard abs(v.translation.width) > abs(v.translation.height) else { return }
                    dragX = Motion.rubber(v.translation.width, 300)   // rubber band: resists more the further you pull
                }
                .onEnded { v in
                    // decide by projected momentum, not release position (a quick flick pages)
                    let p = v.predictedEndTranslation.width
                    if p < -90 { model.turn(+1) } else if p > 90 { model.turn(-1) }
                    withAnimation(Motion.fling) { dragX = 0 }
                })
        }
        .padding(.horizontal, 19 + Radius.pad)   // 19 = open flare: the island body starts there
        .padding(.top, 6).padding(.bottom, Radius.pad)
    }

    // MARK: header

    private var header: some View {
        HStack(spacing: 6) {
            ForEach(HubPage.allCases) { p in
                Button { model.go(p) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: p.icon).font(.system(size: 10, weight: .semibold))
                        if model.page == p { Text(p.title).font(Typo.caption) }
                    }
                    .padding(.horizontal, 10).frame(height: 24)
                    .foregroundStyle(.white.opacity(model.page == p ? 1 : 0.5))
                    .background {
                        if model.page == p {
                            Capsule().fill(.white.opacity(0.14))
                                .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
                                .matchedGeometryEffect(id: "tab", in: tabs)
                        }
                    }
                }
                .buttonStyle(Press())
                .accessibilityLabel(p.title)
            }
            Spacer(minLength: 8)
            Toggle2(on: app.roaming, icon: "figure.walk", tip: L10n.t(app.roaming ? "tip.roaming" : "tip.roam")) { app.setRoaming(!app.roaming) }
            Toggle2(on: StayAwake.shared.isOn, icon: "moon.zzz.fill", tip: L10n.t("tip.awake")) { StayAwake.shared.set(!StayAwake.shared.isOn) }
        }
        .frame(height: 26)
    }

    // MARK: pages

    @ViewBuilder private func page(_ p: HubPage) -> some View {
        switch p {
        case .today: today
        case .music: music
        case .mac: mac
        case .week: week
        case .rakun: rakun
        }
    }

    private var today: some View {
        HStack(spacing: 10) {
            RakunView(model: model, height: 84).frame(width: 84)
            LightCard(light: .water, source: .bottomTrailing, fill: true) {
                VStack(alignment: .leading, spacing: 6) {
                    CardLabel(text: L10n.t("water"))
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(model.today.water)").font(Typo.display).displayTracking().rolls(model.today.water)
                        Text("/\(model.today.goal)").font(Typo.caption).foregroundStyle(.white.opacity(0.5))
                        Spacer()
                        RoundAction(icon: "plus", tip: L10n.t("water.log")) { model.today.logWater(); model.react(.water) }
                    }
                    Segments(filled: model.today.water, total: model.today.goal)
                    Spacer(minLength: 0)
                    Text(model.today.streak > 1 ? L10n.f("streak", model.today.streak) : model.today.water >= model.today.goal ? L10n.t("goal.reached") : L10n.f("togo", model.today.goal - model.today.water))
                        .font(Typo.caption).foregroundStyle(.white.opacity(0.55))
                }
            }
            LightCard(light: .focus, source: UnitPoint(x: 1.1, y: 1.05), fill: true) {   // light from the lower right, away from the timer
                VStack(alignment: .leading, spacing: 6) {
                    CardLabel(text: L10n.t("focus"))
                    if let f = model.today.focus {
                        Text(String(format: "%d:%02d", f / 60, f % 60)).font(Typo.display).displayTracking().rolls(f)
                        Spacer(minLength: 0)
                        Text(L10n.t("focus.until")).font(Typo.caption).foregroundStyle(.white.opacity(0.55))
                    } else {
                        Text("25:00").font(Typo.display).displayTracking().foregroundStyle(.white.opacity(0.4))
                        Spacer(minLength: 0)
                        PillAction(title: L10n.t("focus.start"), tint: Light.focus.mid) { model.today.startFocus(); model.react(.focus) }
                    }
                }
            }
            LightCard(light: .rakun, source: .bottom, fill: true) {
                VStack(alignment: .leading, spacing: 6) {
                    CardLabel(text: L10n.t("breathe"))
                    if model.breathing { BreathView { model.breathing = false } }
                    else {
                        Text(L10n.t("min1")).font(Typo.title).foregroundStyle(.white.opacity(0.85))
                        Spacer(minLength: 0)
                        PillAction(title: L10n.t("start"), tint: Light.rakun.edge) { model.breathing = true }
                    }
                }
            }
            .frame(width: 128)
        }
    }

    @ViewBuilder private var music: some View {
        if model.nowPlaying.track != nil {
            Expanded(model: model)
        } else {
            HStack(spacing: 10) {
                RakunView(model: model, height: 84).frame(width: 84)
                LightCard(light: .focus, source: UnitPoint(x: 1.05, y: 0.15), fill: true) {
                    VStack(alignment: .leading, spacing: 6) {
                        CardLabel(text: L10n.t("np.label"))
                        Text(L10n.t("np.none")).font(Typo.title)
                        Text(L10n.t("np.hint")).font(Typo.caption).foregroundStyle(.white.opacity(0.55))
                        Spacer(minLength: 0)
                        HStack(spacing: 8) {
                            PillAction(title: L10n.t("np.spotify"), tint: .white.opacity(0.22)) { open("com.spotify.client") }
                            PillAction(title: L10n.t("np.music"), tint: .white.opacity(0.22)) { open("com.apple.Music") }
                        }
                    }
                }
            }
        }
    }

    private func open(_ id: String) {
        if let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            NSWorkspace.shared.openApplication(at: u, configuration: .init())
        }
    }

    private var mac: some View {
        let v = monitor.vitals
        let cpuHot = v.cpu > 0.85, diskLow = v.diskFree < 0.08
        return HStack(spacing: 10) {
            LightCard(light: cpuHot ? .warn : .ok, source: .topTrailing, fill: true) {
                VStack(alignment: .leading, spacing: 4) {
                    CardLabel(text: L10n.t("cpu"))
                    Text("\(Int(v.cpu * 100))%").font(Typo.display).displayTracking().rolls(Int(v.cpu * 100))
                    Spacer(minLength: 0)
                    Text(L10n.t(cpuHot ? "cpu.hot" : "cpu.ok")).font(Typo.caption).foregroundStyle(.white.opacity(0.55))
                }
            }
            LightCard(light: .rakun, source: UnitPoint(x: 1.1, y: 0.35), fill: true) {
                VStack(alignment: .leading, spacing: 4) {
                    CardLabel(text: L10n.t("mem"))
                    Text("\(Int(v.memoryUsed * 100))%").font(Typo.display).displayTracking().rolls(Int(v.memoryUsed * 100))
                    Spacer(minLength: 0)
                    Text(L10n.t(v.memoryPressure == .normal ? "mem.ok" : "mem.tight")).font(Typo.caption).foregroundStyle(.white.opacity(0.55))
                }
            }
            LightCard(light: diskLow ? .danger : .water, source: UnitPoint(x: 0.85, y: 1.12), fill: true) {
                VStack(alignment: .leading, spacing: 4) {
                    CardLabel(text: L10n.t("disk.free"))
                    Text("\(Int(v.diskFree * 100))%").font(Typo.display).displayTracking().rolls(Int(v.diskFree * 100))
                    Spacer(minLength: 0)
                    Text(L10n.t(diskLow ? "disk.low" : "disk.ok")).font(Typo.caption).foregroundStyle(.white.opacity(0.55))
                }
            }
            LightCard(light: (v.battery ?? 1) < 0.2 && !v.charging ? .danger : .warn, source: UnitPoint(x: 1.12, y: 0.85), fill: true) {
                VStack(alignment: .leading, spacing: 4) {
                    CardLabel(text: L10n.t(v.charging ? "charging" : "battery"))
                    Text(v.battery.map { "\(Int($0 * 100))%" } ?? L10n.t("ac")).font(Typo.display).displayTracking()
                    Spacer(minLength: 0)
                    Text(L10n.t(StayAwake.shared.isOn ? "awake.on" : "awake.off")).font(Typo.caption).foregroundStyle(.white.opacity(0.55))
                }
            }
        }
    }

    private var week: some View {
        let h = app.progressState.history(endingAt: Date(), app.engine.cal)
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"
        let day = DateFormatter(); day.dateFormat = "EEEEE"
        let healthy = h.filter(\.healthy).count, glasses = h.map(\.water).reduce(0, +), focus = h.map(\.focus).reduce(0, +)
        return HStack(spacing: 10) {
            LightCard(light: .water, source: UnitPoint(x: 0.15, y: 1.2), fill: true) {
                VStack(alignment: .leading, spacing: 6) {
                    CardLabel(text: L10n.t("week.last7"))
                    Chart(h, id: \.day) { r in
                        BarMark(x: .value(L10n.t("week.day"), r.day), y: .value(L10n.t("week.glasses"), r.water))   // unique key: T and S repeat
                            .foregroundStyle(LinearGradient(colors: [Light.water.mid, Light.water.accent], startPoint: .bottom, endPoint: .top))
                            .cornerRadius(4)
                    }
                    .chartYAxis(.hidden)
                    .chartXAxis {
                        AxisMarks { v in
                            AxisValueLabel { Text(v.as(String.self).flatMap(fmt.date(from:)).map(day.string(from:)) ?? "") }
                                .font(Typo.caption).foregroundStyle(.white.opacity(0.5))
                        }
                    }
                }
            }
            VStack(spacing: 10) {
                LightCard(light: .ok, source: UnitPoint(x: 1.1, y: 0.2), fill: true) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(healthy)").font(Typo.display).displayTracking()
                        Text(L10n.t("week.healthy")).font(Typo.caption).foregroundStyle(.white.opacity(0.6))
                    }
                }
                LightCard(light: .focus, source: UnitPoint(x: 1.1, y: 1.1), fill: true) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(glasses)").font(Typo.title)
                        Text(L10n.t(glasses == 1 ? "glass.one" : "glass.many")).font(Typo.caption).foregroundStyle(.white.opacity(0.6))
                        Spacer()
                        Text("\(focus)").font(Typo.title)
                        Text(L10n.t(focus == 1 ? "fsess.one" : "fsess.many")).font(Typo.caption).foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
            .frame(width: 220)
        }
    }

    private var rakun: some View {
        let p = app.progressState
        let lvl = p.level, lo = ProgressState.threshold(lvl), hi = ProgressState.threshold(lvl + 1)
        let next = ProgressState.skins.first { $0.level > lvl }
        return HStack(spacing: 10) {
            RakunView(model: model, height: 112).frame(width: 112)
            LightCard(light: p.isDigdaya ? .warn : .focus, source: UnitPoint(x: 0.95, y: -0.1), fill: true) {
                VStack(alignment: .leading, spacing: 6) {
                    CardLabel(text: p.isDigdaya ? "Digdaya" : L10n.t("level"))
                    Text("\(lvl)").font(Typo.display).displayTracking().rolls(lvl)
                    ProgressView(value: Double(p.xp - lo), total: Double(max(hi - lo, 1))).tint(.white).controlSize(.small)
                    Spacer(minLength: 0)
                    HStack(spacing: 6) {   // skins: tap an unlocked one to wear it
                        ForEach(Skin.allCases) { k in
                            let open = lvl >= k.level, on = app.settings.skin == k.rawValue
                            Button { if open { withAnimation(Motion.settle) { app.settings.skin = k.rawValue }; model.react(.page) } } label: {
                                Circle().fill(LinearGradient(colors: [k.tint, Color(hex: 0x8C9BE0)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .skin(k).frame(width: 16, height: 16)
                                    .overlay(Circle().strokeBorder(.white.opacity(on ? 0.95 : 0.15), lineWidth: on ? 1.5 : 0.5))
                                    .overlay { if !open { Image(systemName: "lock.fill").font(.system(size: 7, weight: .bold)).foregroundStyle(.white.opacity(0.8)) } }
                                    .opacity(open ? 1 : 0.45)
                            }
                            .buttonStyle(Press()).help(open ? k.rawValue : L10n.f("skin.lvl", k.rawValue, k.level))
                        }
                    }
                    Text(next.map { L10n.f("skin.next", $0.name, $0.level) } ?? L10n.t("skin.all")).font(Typo.caption).foregroundStyle(.white.opacity(0.55))
                }
            }
            LightCard(light: .ok, source: .bottomTrailing, fill: true) {
                VStack(alignment: .leading, spacing: 8) {
                    CardLabel(text: L10n.t("play"))
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                        PillAction(title: L10n.t("pet"), tint: .white.opacity(0.25)) { model.act("petted", fps: 0.8) }
                        PillAction(title: L10n.t("wave"), tint: .white.opacity(0.25)) { model.act("wave", fps: 0.7) }
                        PillAction(title: p.treats > 0 ? L10n.f("treat.n", p.treats) : L10n.t("treat.none"), tint: Light.warn.mid.opacity(p.treats > 0 ? 0.6 : 0.2)) {
                            if app.feed() { model.react(.treat) }
                        }
                        PillAction(title: L10n.t("stretch"), tint: .white.opacity(0.25)) { model.act(clip: "stretch") }
                    }
                    Spacer(minLength: 0)
                    Text(L10n.t(p.treats > 0 ? "treat.have" : "treat.earn")).font(Typo.caption).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                }
            }
        }
    }
}

// MARK: small controls

struct PillAction: View {
    let title: String
    var tint: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(Typo.caption).fontWeight(.semibold).lineLimit(1)
                .padding(.horizontal, 12).frame(height: 26).frame(maxWidth: .infinity)
                .background(tint.opacity(0.55), in: Capsule())
                .background(.black.opacity(0.25), in: Capsule())   // keeps the label readable over hot light
                .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
        }
        .buttonStyle(Press()).fixedSize(horizontal: false, vertical: true)
    }
}

struct RoundAction: View {
    let icon: String, tip: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).frame(width: 30, height: 30)
                .background(.white.opacity(0.14), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.16), lineWidth: 0.5))
        }
        .buttonStyle(Press()).help(tip).accessibilityLabel(tip)
    }
}

/// Small round toggle for the menu-bar line of the island.
struct Toggle2: View {
    let on: Bool, icon: String, tip: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(on ? .black : .white.opacity(0.6))
                .frame(width: 26, height: 24)
                .background(on ? AnyShapeStyle(.white.opacity(0.9)) : AnyShapeStyle(.white.opacity(0.08)), in: Capsule())
        }
        .buttonStyle(Press()).help(tip).accessibilityLabel(tip).accessibilityValue(L10n.t(on ? "on" : "off"))
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: on)
    }
}

/// Box breathing 4-4-4-4 for one minute: a soft orb grows on inhale, holds, shrinks on exhale.
struct BreathView: View {
    let done: () -> Void
    @State private var start = Date()
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
            let t = ctx.date.timeIntervalSince(start)
            let (ph, k) = breathPhase(t)
            let scale: Double = switch ph { case .inhale: 0.55 + 0.45 * k; case .hold: 1; case .exhale: 1 - 0.45 * k; case .holdEmpty: 0.55 }
            let label = switch ph { case .inhale: L10n.t("breathe.in"); case .hold, .holdEmpty: L10n.t("breathe.hold"); case .exhale: L10n.t("breathe.out") }
            VStack(spacing: 6) {
                Circle().fill(RadialGradient(colors: [Light.rakun.core, Light.rakun.mid.opacity(0.7), .clear], center: .center, startRadius: 2, endRadius: 30))
                    .frame(width: 56, height: 56).scaleEffect(scale)
                Text(label).font(Typo.caption).foregroundStyle(.white.opacity(0.8))
            }
            .frame(maxWidth: .infinity)
            .onChange(of: t >= 64) { _, end in if end { done() } }
        }
    }
}
