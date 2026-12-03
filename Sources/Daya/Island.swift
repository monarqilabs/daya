import AppKit
import SwiftUI
import Combine

enum IslandState: Equatable { case idle, compact, expanded, card }
enum IslandEvent { case playbackStarted, playbackStopped, hoverDwell, hoverExit, tap, panUp, esc, cardArrived, cardTimeout }

/// Pure rules, unit-tested.
enum IslandLogic {
    static let windowSize = CGSize(width: 720, height: 270)
    static let expandedSize = CGSize(width: 700, height: 248)
    static let compactWidth: CGFloat = 380
    static let cardSize = CGSize(width: 460, height: 112)
    static let cardLife: TimeInterval = 5

    /// Closed size and the gap below the screen top. Notch screens hug the notch; others get a floating pill.
    static func closed(safeTop: CGFloat, left: CGRect?, right: CGRect?, screenWidth: CGFloat) -> (size: CGSize, topGap: CGFloat) {
        if safeTop > 0, let l = left, let r = right {
            return (CGSize(width: max(100, screenWidth - l.width - r.width), height: safeTop), 0)
        }
        return (CGSize(width: 185, height: 32), 6)
    }

    static func base(playing: Bool) -> IslandState { playing ? .compact : .idle }

    static func next(_ s: IslandState, _ e: IslandEvent, playing: Bool) -> IslandState {
        let home = base(playing: playing)
        switch (s, e) {
        case (_, .cardArrived): return .card
        case (.card, .cardTimeout), (.card, .tap), (.card, .esc), (.card, .panUp): return home
        case (.card, _): return .card
        case (.idle, .playbackStarted): return .compact
        case (.compact, .playbackStopped): return .idle
        case (.idle, .hoverDwell), (.compact, .hoverDwell): return .expanded
        case (.expanded, .hoverExit), (.expanded, .panUp), (.expanded, .esc): return home
        case (.expanded, .playbackStopped), (.expanded, .playbackStarted): return .expanded
        case (.expanded, .tap): return home
        case (_, .tap): return .expanded
        default: return s
        }
    }

    static func cardShouldCollapse(shownAt: Date, now: Date, hovered: Bool) -> Bool {
        !hovered && now.timeIntervalSince(shownAt) >= cardLife
    }

    static func size(_ s: IslandState, closed: CGSize) -> CGSize {
        switch s {
        case .idle: return closed
        case .compact: return CGSize(width: max(compactWidth, closed.width), height: closed.height)
        case .expanded: return expandedSize
        case .card: return cardSize
        }
    }
}

@MainActor
final class IslandModel: ObservableObject {
    @Published var state: IslandState = .idle
    @Published var card: Card?
    @Published var closed = CGSize(width: 185, height: 32)
    @Published var topGap: CGFloat = 6
    @Published var glow = Color(red: 0.663, green: 0.706, blue: 0.855)   // Rakun silver-blue #A9B4DA
    @Published var lyrics: [LyricLine] = []
    @Published var plainLyrics: String?
    @Published var petBump = 0
    let nowPlaying = NowPlaying()
    var onCardAction: ((Card, CardAction) -> Void)?
    struct Today { var water = 0, goal = 8, streak = 0, sessions = 0; var focus: Int?; var logWater: () -> Void = {}; var startFocus: () -> Void = {} }
    @Published var today = Today()
    // Hub
    @Published var page: HubPage = .today
    @Published var pageDir: CGFloat = 1
    @Published var breathing = false
    /// Rakun's animation state lives in its own object: only RakunView redraws when he moves,
    /// not the whole island (that cost 0.5% CPU at idle).
    final class Life: ObservableObject {
        @Published var act: (frames: [String], fps: Double, start: Date)?
        @Published var hopY: CGFloat = 0
    }
    let life = Life()
    var act: (frames: [String], fps: Double, start: Date)? { get { life.act } set { life.act = newValue } }
    weak var app: AppDelegate?
    /// Island ambient light palette: the page's own color, music art glow when playing.
    var ambient: Light {
        if state == .card { return .water }
        switch page { case .today: return .rakun; case .music: return .focus; case .mac: return .ok; case .week: return .water; case .rakun: return .focus }
    }

    func go(_ p: HubPage, fling: Bool = false) {
        guard p != page else { return }
        pageDir = p.rawValue >= page.rawValue ? 1 : -1
        withAnimation(fling ? Motion.fling : Motion.page) { page = p }
        react(.page)
    }
    func turn(_ d: Int) {
        guard let p = HubPage(rawValue: page.rawValue + d) else { return }
        go(p, fling: true)
    }

    // MARK: Rakun's life in the island
    enum Cue { case open, page, water, focus, treat }
    @Published var hopY: CGFloat = 0
    private var lifeTask: Task<Void, Never>?

    /// Reaction to something the user did: anticipation dip, hop, then a pose that fits.
    func react(_ c: Cue) {
        guard !reduceMotion else { return }
        Task { @MainActor in
            withAnimation(.spring(response: 0.16, dampingFraction: 1)) { life.hopY = 3 }      // anticipation: crouch
            try? await Task.sleep(nanoseconds: 110_000_000)
            withAnimation(Motion.hop) { life.hopY = -9 }                                       // take-off
            try? await Task.sleep(nanoseconds: 170_000_000)
            withAnimation(Motion.settle) { life.hopY = 0 }                                     // land with follow-through
        }
        switch c {
        case .open: act("wave", fps: 0.8)
        case .page: act(page == .mac ? "think" : "point", fps: 0.9)
        case .water: act(clip: "drink")
        case .focus: act("coffee", fps: 0.5)
        case .treat: act(clip: "eat")
        }
    }

    /// Idle life: every few seconds Rakun does something that fits the page and the Mac's state.
    func startLife() {
        lifeTask?.cancel()
        guard !UserDefaults.standard.bool(forKey: "noLife") else { return }   // debug: measure without idle life
        lifeTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                let closed = self?.state == .idle
                try? await Task.sleep(nanoseconds: UInt64(Double.random(in: closed ? 40...80 : 5...9) * 1e9))   // closed: rare and quiet
                guard let self, act == nil, !playing, !breathing else { continue }
                if state == .idle { act("ear_twitch", fps: 2); continue }
                let v = app?.monitor.vitals
                var pool = ["ear_twitch", "think", "sit_beg", "yawn", "point"]
                if page == .mac, let v { pool = v.cpu > 0.7 ? ["busy", "worried"] : v.diskFree < 0.08 ? ["chubby", "worried"] : ["proud", "think"] }
                if page == .rakun { pool = ["wave", "petted", "sit_beg", "celebrate"] }
                if (today.focus ?? 0) > 0 { pool = ["coffee", "think"] }
                act(pool.randomElement()!, fps: 0.7)
            }
        }
    }

    func act(_ pose: String, fps: Double) { act = ([pose], fps, Date()) }
    func act(clip: String) { let c = Frames.shared.clip(clip); act = (c.frames, c.fps, Date()) }
    var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private var bag = Set<AnyCancellable>()
    private var hoverTask: Task<Void, Never>?
    private var cardTask: Task<Void, Never>?
    private var cardShownAt = Date()
    @Published private(set) var hovering = false
    private var lastArt: URL?
    private var lyricsKey = ""

    var size: CGSize {
        let s = IslandLogic.size(state, closed: closed)
        // lean-in: the closed pill swells slightly under the pointer before it opens
        return (state == .idle || state == .compact) && hovering ? CGSize(width: s.width + 18, height: s.height + 4) : s
    }
    var playing: Bool { nowPlaying.playing }

    init() {
        nowPlaying.$playing.removeDuplicates().sink { [weak self] p in
            DispatchQueue.main.async { self?.apply(p ? .playbackStarted : .playbackStopped) }
        }.store(in: &bag)
        nowPlaying.$track.removeDuplicates().sink { [weak self] t in
            DispatchQueue.main.async { self?.trackChanged(t) }
        }.store(in: &bag)
    }

    func apply(_ e: IslandEvent) {
        let n = IslandLogic.next(state, e, playing: playing)
        guard n != state else { return }
        let opening = n == .expanded || n == .card
        let anim: Animation = reduceMotion ? .easeInOut(duration: 0.2)
            : (opening ? Motion.open : Motion.close)
        withAnimation(anim) { state = n }
        nowPlaying.slowPoll = n != .expanded; if playing { nowPlaying.refresh() }   // 1 Hz only while someone looks
        if n == .expanded { react(.open) }
        if n != .card, !pending.isEmpty {   // next card after the island settles
            let next = pending.removeFirst()
            Task { @MainActor [weak self] in try? await Task.sleep(nanoseconds: 700_000_000); self?.present(next) }
        }
        if n != .card { cardTask?.cancel() }
    }

    var pinned = false   // debug captures: ignore hover so the hub stays open
    func hoverChanged(_ h: Bool) {
        guard h != hovering, !pinned else { return }
        withAnimation(Motion.lean) { hovering = h }   // lean-in
        hoverTask?.cancel()
        if state == .card { if !h { checkCard() }; return }
        hoverTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: h ? 250_000_000 : 100_000_000)
            guard !Task.isCancelled else { return }
            self?.apply(h ? .hoverDwell : .hoverExit)
        }
    }

    private var pending: [Card] = []   // cards wait their turn: one at a time, never replaced unseen

    func present(_ c: Card) {
        if state == .card, let cur = card, cur.id != c.id {
            if !pending.contains(where: { $0.id == c.id }) { pending.append(c) }
            return
        }
        card = c; cardShownAt = Date()
        apply(.cardArrived)
        cardTask?.cancel()
        cardTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(IslandLogic.cardLife * 1e9))
            guard !Task.isCancelled else { return }
            self?.checkCard()
        }
    }

    private func checkCard() {
        guard state == .card else { return }
        if IslandLogic.cardShouldCollapse(shownAt: cardShownAt, now: Date(), hovered: hovering) { apply(.cardTimeout) }
    }

    func cardAction(_ a: CardAction) {
        if let c = card { onCardAction?(c, a) }
        apply(.cardTimeout)
    }

    private func trackChanged(_ t: Track?) {
        lyrics = []; plainLyrics = nil
        guard let t else { lastArt = nil; glow = Color(red: 0.663, green: 0.706, blue: 0.855); return }
        guard Lyrics.enabled else { lastArt = nil; glow = Color(red: 0.663, green: 0.706, blue: 0.855); return }   // offline: no art, no lyrics
        if t.artworkURL != lastArt { lastArt = t.artworkURL; loadGlow(t.artworkURL) }
        lyricsKey = t.artist + "|" + t.title
        let key = lyricsKey
        Task { [weak self] in
            let r = await Lyrics.fetch(t)
            guard let self, self.lyricsKey == key, let r else { return }
            if let s = r.synced { self.lyrics = Lyrics.parse(s) }
            self.plainLyrics = r.plain
        }
    }

    private func loadGlow(_ url: URL?) {
        guard let url else { glow = Color(red: 0.663, green: 0.706, blue: 0.855); return }
        Task { [weak self] in
            guard let (d, _) = try? await URLSession.shared.data(from: url), let img = NSImage(data: d),
                  let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
            var px = [UInt8](repeating: 0, count: 4)
            let ok = px.withUnsafeMutableBytes { p -> Bool in
                guard let ctx = CGContext(data: p.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
                ctx.interpolationQuality = .medium
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1)); return true
            }
            if ok { self?.glow = Color(red: Double(px[0]) / 255, green: Double(px[1]) / 255, blue: Double(px[2]) / 255) }
        }
    }
}

/// Click-through borderless panel; becomes key only for Esc while open.
final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class Island {
    let model = IslandModel()
    private var panel: IslandPanel?
    private var monitors: [Any] = []
    private var bag = Set<AnyCancellable>()

    init() {}

    func show() {
        guard panel == nil else { return }
        layoutMetrics()
        model.startLife()
        let p = IslandPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.ignoresMouseEvents = true
        p.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: IslandView(model: model))
        host.frame = CGRect(origin: .zero, size: IslandLogic.windowSize)
        p.contentView = host
        p.setFrame(windowFrame(), display: false)   // fixed; never animated
        p.orderFrontRegardless()
        panel = p
        model.nowPlaying.start()
        let move: (NSEvent) -> Void = { [weak self] _ in Task { @MainActor in self?.pointerMoved() } }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: move) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { move($0); return $0 }) { monitors.append(l) }
        if let k = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] e in
            if e.keyCode == 53, self?.model.state != .idle { self?.model.pinned = false; self?.model.apply(.esc); return nil }
            return e
        }) { monitors.append(k) }
        // Two-finger horizontal swipe pages the hub; one page per gesture, like iOS widget stacks.
        var acc: CGFloat = 0
        if let w = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel, handler: { [weak self] e in
            guard let self, model.state == .expanded, abs(e.scrollingDeltaX) > abs(e.scrollingDeltaY) else { return e }
            if e.phase == .began { acc = 0 }
            acc += e.scrollingDeltaX
            if abs(acc) > 40 { model.turn(acc < 0 ? 1 : -1); acc = acc < 0 ? -1e9 : 1e9 }   // latch: one page per gesture
            if e.phase == .ended || e.phase == .cancelled { acc = 0 }
            return nil
        }) { monitors.append(w) }
        model.$state.sink { [weak self] s in
            DispatchQueue.main.async {
                self?.pointerMoved()
                if s == .expanded || s == .card { self?.panel?.makeKey() }
            }
        }.store(in: &bag)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification).sink { [weak self] _ in
            self?.layoutMetrics(); self?.panel?.setFrame(self?.windowFrame() ?? .zero, display: false)
        }.store(in: &bag)
    }

    func hide() {
        monitors.forEach { NSEvent.removeMonitor($0) }; monitors = []
        bag.removeAll(); model.nowPlaying.stop()
        panel?.orderOut(nil); panel = nil
    }

    func present(_ card: Card) { model.present(card) }

    /// Keyboard / VoiceOver way in: opens the hub and keeps it open (no hover needed) until Esc.
    func openFromKeyboard() {
        model.pinned = true; model.apply(.hoverDwell)
        panel?.makeKeyAndOrderFront(nil)
    }

    private func layoutMetrics() {
        guard let s = NSScreen.main else { return }
        let c = IslandLogic.closed(safeTop: s.safeAreaInsets.top, left: s.auxiliaryTopLeftArea, right: s.auxiliaryTopRightArea, screenWidth: s.frame.width)
        model.closed = c.size; model.topGap = c.topGap
        if c.topGap > 0 {   // no notch: hang from the top like a notch, menu-bar tall, so it reads as one object with the bar
            model.closed.height = max(22, s.frame.maxY - s.visibleFrame.maxY); model.topGap = 0
        }
    }

    private func windowFrame() -> CGRect {
        guard let f = (NSScreen.main ?? NSScreen.screens.first)?.frame else { return .zero }   // no screens: lid closed, no display
        let w = IslandLogic.windowSize
        return CGRect(x: f.midX - w.width / 2, y: f.maxY - w.height, width: w.width, height: w.height)
    }

    /// Hit area = current shape rect (+4 pt slop); outside it clicks fall through to windows below.
    private func pointerMoved() {
        guard let p = panel else { return }
        let sz = model.size, wf = p.frame
        let rect = CGRect(x: wf.midX - sz.width / 2, y: wf.maxY - model.topGap - sz.height, width: sz.width, height: sz.height).insetBy(dx: -4, dy: -4)
        let inside = rect.contains(NSEvent.mouseLocation)
        if p.ignoresMouseEvents == inside { p.ignoresMouseEvents = !inside }
        model.hoverChanged(inside)
    }
}
