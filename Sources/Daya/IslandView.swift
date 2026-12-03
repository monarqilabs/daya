import SwiftUI

/// Black island with animatable top/bottom corner radii.
struct IslandShape: Shape {
    var top: CGFloat, bottom: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(top, bottom) }
        set { top = newValue.first; bottom = newValue.second }
    }
    func path(in r: CGRect) -> Path {
        let t = min(top, r.height / 2), b = min(bottom, r.height / 2, (r.width - 2 * t) / 2)
        // Body: continuous-curvature (squircle) bottom corners, like Apple's hardware and UI corners.
        var p = UnevenRoundedRectangle(bottomLeadingRadius: b, bottomTrailingRadius: b, style: .continuous)
            .path(in: CGRect(x: r.minX + t, y: r.minY, width: r.width - 2 * t, height: r.height))
        // Ears: concave flares that melt the island into the screen's top edge.
        for (edge, dir) in [(r.minX, 1.0), (r.maxX, -1.0)] {
            p.move(to: CGPoint(x: edge, y: r.minY))
            p.addQuadCurve(to: CGPoint(x: edge + dir * t, y: r.minY + t), control: CGPoint(x: edge + dir * t, y: r.minY))
            p.addLine(to: CGPoint(x: edge + dir * t, y: r.minY)); p.closeSubpath()
        }
        return p
    }
}

struct IslandView: View {
    @ObservedObject var model: IslandModel
    @State private var drag: CGFloat = 0

    var body: some View {
        let s = model.size
        let open = model.state == .expanded || model.state == .card
        let rm = model.reduceMotion
        ZStack(alignment: .top) {
            IslandShape(top: open ? 19 : 6, bottom: open ? Radius.island : 14)
                .fill(Color.black)
                .overlay(alignment: .bottom) {
                    // Ambient light rising from below the island, palette follows the page. Rendered once at the
                    // open size and scaled during the morph; the top stays pure black so it melts into the notch.
                    if let img = LightField.image(IslandLogic.expandedSize, model.ambient, UnitPoint(x: 0.5, y: 1.25), seed: 11) {
                        Image(decorative: img, scale: 1).resizable()
                            .frame(width: s.width, height: s.height)
                            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.45)], startPoint: .top, endPoint: .bottom))
                            .opacity(open ? 0.8 : 0)
                            .allowsHitTesting(false)
                    }
                }
                .clipShape(IslandShape(top: open ? 19 : 6, bottom: open ? Radius.island : 14))
                .overlay(alignment: .top) {   // 1 px inner top-edge highlight only
                    IslandShape(top: open ? 19 : 6, bottom: open ? Radius.island : 14)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                        .mask(Rectangle().frame(height: 2).frame(maxHeight: .infinity, alignment: .top))
                }
                .compositingGroup()
                .shadow(color: .black.opacity(0.7), radius: 6)
                .frame(width: s.width, height: s.height)
                .overlay { content(s).frame(width: s.width, height: s.height).clipped() }
                .scaleEffect(rm ? 1 : 1 + min(max(drag, 0) / 60, 1) * 0.01, anchor: .top)
                .gesture(DragGesture(minimumDistance: 6)
                    .onChanged { v in withAnimation(.interactiveSpring(response: 0.38, dampingFraction: 0.8)) { drag = v.translation.height } }
                    .onEnded { v in
                        if v.translation.height > 20, model.state != .expanded { model.apply(.tap) }
                        else if v.translation.height < -15 { model.apply(.panUp) }
                        withAnimation(.interactiveSpring(response: 0.38, dampingFraction: 0.8)) { drag = 0 }
                    })
                .onTapGesture { model.apply(.tap) }
        }
        .padding(.top, model.topGap)
        .frame(width: IslandLogic.windowSize.width, height: IslandLogic.windowSize.height, alignment: .top)
    }

    @ViewBuilder private func content(_ s: CGSize) -> some View {
        let rm = model.reduceMotion
        Group {
            switch model.state {
            case .idle: Row(model: model, size: 22) { EmptyView() }
            case .compact: Row(model: model, size: 22) { Wave(playing: model.playing) }
            case .expanded:
                if let app = model.app { Hub(model: model, app: app, monitor: app.monitor) } else { TodayView(model: model) }
            case .card: CardView(model: model)
            }
        }
        .id(model.state)
        .transition(rm ? .opacity : .materialize)   // starts with the shape morph: no empty black frames
        .animation(Motion.content, value: model.state)
    }
}

/// Rakun pose picker; bobs to a ~2 Hz beat with a spring offset while music plays.
struct RakunView: View {
    @ObservedObject var model: IslandModel
    @ObservedObject private var life: IslandModel.Life
    init(model: IslandModel, height: CGFloat) { self.model = model; self.height = height; life = model.life }
    var height: CGFloat
    @State private var hop: CGFloat = 0
    @State private var petted = false

    private func pose(beat: Int) -> String {
        if petted { return "petted" }
        if model.state == .card { return "hold_card" }
        if model.nowPlaying.track != nil && !model.playing { return "sleepy" }
        return model.playing ? (beat == 0 ? "sit" : "sit_beg") : "sit"
    }

    var body: some View {
        if let a = life.act {
            TimelineView(.periodic(from: a.start, by: 1 / max(a.fps, 1))) { ctx in
                let i = Int(ctx.date.timeIntervalSince(a.start) * a.fps)
                img(a.frames[min(i, a.frames.count - 1)])
                    .onChange(of: i >= a.frames.count) { _, end in if end { life.act = nil } }
            }
        } else if model.playing && !model.reduceMotion {
            TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                let beat = Int(ctx.date.timeIntervalSinceReferenceDate / 0.5) % 2
                img(pose(beat: beat)).offset(y: (beat == 0 ? 0 : -2) + hop)
                    .animation(.interactiveSpring(response: 0.38, dampingFraction: 0.8), value: beat)
            }
        } else { img(pose(beat: 0)).offset(y: hop) }
    }

    private func img(_ name: String) -> some View {
        Group {
            if let cg = Frames.shared.image(name) {
                Image(decorative: cg, scale: 2).resizable().interpolation(.high).scaledToFit()
                    .skin(Skin(rawValue: model.app?.settings.skin ?? "") ?? .classic)
            } else { Color.clear }
        }
        .frame(height: height)
        .offset(y: life.hopY * height / 84)
        .onTapGesture { pet() }
    }

    private func pet() {
        model.petBump += 1; petted = true
        withAnimation(Motion.hop) { hop = -6 }
        Task {
            try? await Task.sleep(nanoseconds: 180_000_000)
            withAnimation(Motion.settle) { hop = 0 }
            try? await Task.sleep(nanoseconds: 900_000_000)
            petted = false
        }
    }
}

struct Row<Trailing: View>: View {
    @ObservedObject var model: IslandModel
    var size: CGFloat
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack {
            RakunView(model: model, height: size).padding(.leading, 14)
            Spacer(minLength: 0)
            trailing.padding(.trailing, 16)
        }
    }
}

struct Wave: View {
    var playing: Bool
    var body: some View {
        if !playing {   // paused: still bars, no timeline ticking
            HStack(spacing: 2) { ForEach(0..<4, id: \.self) { _ in Capsule().fill(Color.white.opacity(0.5)).frame(width: 2, height: 4) } }
                .frame(height: 14).accessibilityHidden(true)
        } else { live }
    }
    private var live: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(Color.white.opacity(0.7)).frame(width: 2, height: playing ? 4 + 8 * abs(sin(t * 2.4 + Double(i))) : 4)
                        .animation(.smooth(duration: 0.25), value: Int(t * 4))
                }
            }.frame(height: 14)
        }
    }
}

struct Expanded: View {
    @ObservedObject var model: IslandModel
    @ObservedObject private var np: NowPlaying
    init(model: IslandModel) { self.model = model; np = model.nowPlaying }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 14) {
                art
                VStack(alignment: .leading, spacing: 3) {
                    Text(np.track?.title ?? L10n.t("np.nothing")).font(Typo.title).foregroundStyle(.white).lineLimit(1)
                    Text(np.track?.artist ?? L10n.t("np.open")).font(Typo.body).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    Spacer(minLength: 0)
                    scrubber
                    controls
                }.frame(height: 90)
                RakunView(model: model, height: 64).frame(width: 70)
            }
            lyric
        }
        .padding(.horizontal, 24).padding(.top, 18)
    }

    private var art: some View {
        RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(Color.white.opacity(0.08)).frame(width: 90, height: 90)
            .overlay {
                if Lyrics.enabled, let u = np.track?.artworkURL {   // album art is part of the online opt-in
                    AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
    }

    private var scrubber: some View {
        let dur = np.track?.duration ?? 0
        return Group {
            if np.playing {
                TimelineView(.periodic(from: .now, by: 0.25)) { ctx in bar(np.position(at: ctx.date), dur) }
            } else { bar(np.position(), dur) }
        }
    }
    private func bar(_ pos: Double, _ dur: Double) -> some View {
        HStack(spacing: 8) {
            Text(fmt(pos)).font(Typo.mono).foregroundStyle(.white.opacity(0.5))
            Capsule().fill(Color.white.opacity(0.15)).frame(height: 3)
                .overlay(alignment: .leading) {
                    GeometryReader { g in Capsule().fill(Color.white.opacity(0.85)).frame(width: g.size.width * (dur > 0 ? min(pos / dur, 1) : 0)) }
                }
            Text(fmt(dur)).font(Typo.mono).foregroundStyle(.white.opacity(0.5))
        }
    }
    private func fmt(_ s: Double) -> String { String(format: "%d:%02d", Int(s) / 60, Int(s) % 60) }

    private var controls: some View {
        HStack(spacing: 22) {
            btn("backward.fill", 13) { np.previous() }
            btn(np.playing ? "pause.fill" : "play.fill", 17) { np.playPause() }
            btn("forward.fill", 13) { np.next() }
        }.frame(maxWidth: .infinity)
    }
    private func btn(_ n: String, _ sz: CGFloat, _ a: @escaping () -> Void) -> some View {
        Button(action: a) { Image(systemName: n).font(.system(size: sz)).foregroundStyle(.white) }.buttonStyle(Press())
            .accessibilityLabel(n.contains("backward") ? L10n.t("ax.prev") : n.contains("forward") ? L10n.t("ax.next") : L10n.t("ax.playpause"))
    }

    @ViewBuilder private var lyric: some View {
        if Lyrics.enabled, !model.lyrics.isEmpty {
            TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                let i = Lyrics.currentIndex(model.lyrics, at: np.position(at: ctx.date))
                Text(i.map { model.lyrics[$0].text } ?? "").font(Typo.headline).foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1).frame(maxWidth: .infinity)
            }
        } else if Lyrics.enabled, let p = model.plainLyrics {
            Text(p.split(separator: "\n").first.map(String.init) ?? "").font(Typo.body).foregroundStyle(.white.opacity(0.5))
                .lineLimit(1).frame(maxWidth: .infinity)
        }
    }
}

struct CardView: View {
    @ObservedObject var model: IslandModel
    /// Plain words for card buttons, per reminder kind.
    static func label(_ a: CardAction, _ k: ReminderKind?) -> String {
        switch (a, k) {
        case (.log, .water?): L10n.t("act.water")
        case (.log, _): L10n.t("act.done")
        case (.start, .eyes?): L10n.t("act.eyes")
        case (.start, .breathe?): L10n.t("act.breathe")
        case (.start, .pomodoro?): L10n.t("focus.start")
        case (.start, .mac?): L10n.t("care.open")
        case (.start, _): L10n.t("start")
        case (.snooze, _): L10n.t("act.later")
        case (.skip, _): L10n.t("act.skip")
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            RakunView(model: model, height: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text(model.card?.title ?? "").font(Typo.title).foregroundStyle(.white)
                if let s = model.card?.subtitle, !s.isEmpty { Text(s).font(Typo.caption).foregroundStyle(.white.opacity(0.6)).lineLimit(2) }
                HStack(spacing: 8) {
                    ForEach(model.card?.actions ?? [], id: \.self) { a in
                        Button { model.cardAction(a) } label: {
                            Text(Self.label(a, model.card?.kind)).font(Typo.caption).fontWeight(.semibold).foregroundStyle(.white)
                                .padding(.horizontal, 10).padding(.vertical, 4)
                                .background(Capsule().fill(Color.white.opacity(a == .skip || a == .snooze ? 0.08 : 0.18)))
                        }.buttonStyle(Press())
                    }
                }.padding(.top, 4)
            }
            Spacer(minLength: 0)
        }.padding(.horizontal, 22).padding(.top, 6)
    }
}

/// Expanded island with no music: today's water and focus, Rakun large. One tap each.
struct TodayView: View {
    @ObservedObject var model: IslandModel
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RakunView(model: model, height: 72).frame(width: 72)
            GlowCard(bloom: Theme.water, fill: true) {
                VStack(alignment: .leading, spacing: 6) {
                    CardLabel(text: L10n.t("water"))
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(model.today.water)").font(Typo.display).monospacedDigit().rolls(model.today.water)
                        Text("/\(model.today.goal)").font(Typo.body).foregroundStyle(.white.opacity(0.5))
                        Spacer()
                        Button { model.today.logWater() } label: { Image(systemName: "plus").font(Typo.headline).frame(width: 28, height: 28) }
                            .buttonStyle(Press()).background(.white.opacity(0.1), in: Circle()).accessibilityLabel(L10n.t("water.log"))
                    }
                    Segments(filled: model.today.water, total: model.today.goal)
                    Spacer(minLength: 0)
                    Text(model.today.streak > 1 ? L10n.f("streak", model.today.streak) : model.today.water >= model.today.goal ? L10n.t("goal.reached") : L10n.f("togo.sips", model.today.goal - model.today.water))
                        .font(Typo.caption).foregroundStyle(model.today.streak > 1 ? Theme.water : .white.opacity(0.45))
                }.foregroundStyle(.white)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            GlowCard(bloom: Theme.focus, fill: true) {
                VStack(alignment: .leading, spacing: 6) {
                    CardLabel(text: L10n.t("focus"))
                    if let f = model.today.focus {
                        Text(String(format: "%d:%02d", f / 60, f % 60)).font(Typo.display).monospacedDigit().rolls(f)
                        Text(L10n.t("focus.until.short")).font(Typo.caption).foregroundStyle(.white.opacity(0.5))
                    } else {
                        Text("25:00").font(Typo.display).monospacedDigit().foregroundStyle(.white.opacity(0.35))
                        Button(L10n.t("focus.start")) { model.today.startFocus() }.buttonStyle(Press())
                            .font(Typo.headline).padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Theme.focus.opacity(0.35), in: Capsule())
                    }
                    Spacer(minLength: 0)
                    Text(model.today.sessions == 0 ? L10n.t("focus.plan") : L10n.f(model.today.sessions == 1 ? "session.one" : "session.many", model.today.sessions))
                        .font(Typo.caption).foregroundStyle(.white.opacity(0.45))
                }.foregroundStyle(.white)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: 190 - 36 - Radius.pad)   // cards fill to an even 14 pt inset on sides and bottom
        // 19 = open top flare: the shape body starts there; Radius.pad keeps cards concentric with the island
        .padding(.horizontal, 19 + Radius.pad).padding(.top, 36).padding(.bottom, Radius.pad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
