import AppKit
import QuartzCore

/// Daya on the desktop: a transparent panel sized to the current frame, walking along the
/// top of the Dock. The frame timer only runs while something moves; idle and sleep poses
/// animate on the GPU (Core Animation breathing), so a resting pet costs ~0% CPU.
@MainActor
final class Pet: NSObject {
    private let panel: NSPanel
    private let view = PetView()
    private let sprite = CALayer()
    private let ghost = CALayer()      // previous frame, fading out over the new one (child of sprite)
    private let monitor: SystemMonitor

    private enum Mode { case idle, walk(to: CGFloat), sequence([String], fps: Double, then: () -> Void),
                        sleep, drag, fall(vy: CGFloat), jump(from: CGPoint, to: CGPoint, onto: Surface), climb(top: CGFloat) }
    // Window list is costly: poll 1 Hz while walking, 4 Hz while climbing, 0.5 Hz otherwise.
    private var mode: Mode = .idle { didSet { setPoll({ if case .walk = mode { return 1 }; if climbWin != nil { return 0.25 }; return 2 }()) } }
    // Window roaming: ledges on the current screen, polled 1 Hz (10 Hz walking); standID/standRect = window we ride.
    private var surfs: [Surface] = [], wins: [Surface.Win] = []
    private var standID: CGWindowID?, standRect: CGRect?
    private var screenRef: NSScreen?
    private var pollTimer: Timer?, pollInterval = 0.0
    private var afterWalk: (() -> Void)?
    private var x: CGFloat = 0, y: CGFloat = 0          // bottom-center of the pet, screen coords
    private var facingRight = true
    private var frameName = ""
    private var link: CADisplayLink?
    private var lastTime: CFTimeInterval = 0
    private var phase = 0.0                              // seconds into the current animation
    private var idleTask: DispatchWorkItem?
    private var awakeCycles = 0
    private var lastOffset = CGPoint.zero
    private var offset = CGPoint.zero, ghostOffset = CGPoint.zero   // head-steadying shift of the current/previous frame
    private var fadeCap = Pet.crossfade   // never fade longer than 80% of the current clip's frame
    private var events: [String: String] = [:], lastIndex = -1   // current clip events, last frame index fired
    // Climbing: window we climb (CG id + its bounds at the start; any change = fall), plan from Surface.climbPlan.
    private var climbWin: CGWindowID?, climbRect = CGRect.zero, climbPts: [CGPoint] = []
    // Cursor chase: mouse polled 5 Hz while visible.
    private var mouseTimer: Timer?, lastMouse = CGPoint.zero, restSince = 0.0, lastPounce = -1000.0, pouncing = false
    #if DEBUG
    private static let probe = CommandLine.arguments.contains("--frame-probe")
    private var probeLast = 0.0, probeStart = 0.0, probeFrames = 0, probeDropped = 0, probeDone = false
    #endif
    var scale: CGFloat = 1 { didSet { if scale != oldValue { place() } } }

    init(monitor: SystemMonitor) {
        self.monitor = monitor
        panel = NSPanel(contentRect: .init(x: 0, y: 0, width: 10, height: 10),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        UserDefaults.standard.register(defaults: ["cursorChase": true])
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        view.wantsLayer = true
        view.layer?.addSublayer(sprite)
        sprite.addSublayer(ghost)
        ghost.anchorPoint = CGPoint(x: 0.5, y: 0); ghost.contentsGravity = .resizeAspect; ghost.opacity = 0
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
        sprite.contentsGravity = .resizeAspect
        sprite.shadowOpacity = 0.25; sprite.shadowRadius = 3; sprite.shadowOffset = CGSize(width: 0, height: -1)
        view.pet = self
        panel.contentView = view
    }

    // MARK: public

    var isVisible: Bool { panel.isVisible }

    func show() {
        let f = ground
        x = f.midX; y = f.minY; standID = nil; refresh(Surface.read())
        panel.orderFrontRegardless()
        mouseTimer?.invalidate()
        mouseTimer = .scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.mouseTick() }
        }
        idle(for: 2)
    }

    func hide() { mouseTimer?.invalidate(); mouseTimer = nil; climbWin = nil; stopTick(); idleTask?.cancel(); pollTimer?.invalidate(); pollTimer = nil; pollInterval = 0; panel.orderOut(nil) }

    /// Play a named clip from outside (reminders, island). Single poses hold for 2 s.
    func perform(clip name: String) {
        guard isVisible else { return }
        if Frames.shared.clips[name] != nil { play(clip: name) { [weak self] in self?.idle(for: 3) } }
        else if Frames.shared.sizes[name] != nil { play([name], fps: 0.5) { [weak self] in self?.idle(for: 2) } }
    }

    func wave() { play(clip: "wave") { [weak self] in self?.idle(for: 2) } }

    /// Called when the system mood changes: urgent moods interrupt roaming.
    func moodChanged() {
        guard panel.isVisible else { return }   // hidden pet never wakes its display link
        if case .idle = mode { set(monitor.mood.pose) }
        if monitor.mood.urgent, case .walk = mode { urgentShownAt = Date(); idle(for: 10) }
    }

    // MARK: brain

    private var screen: NSScreen { screenRef ?? NSScreen.main ?? NSScreen.screens.first ?? NSScreen() }   // never trap with no displays
    private var ground: NSRect { screen.visibleFrame }
    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    // MARK: surfaces

    private func setPoll(_ every: Double) {
        guard panel.isVisible, every != pollInterval else { return }
        pollTimer?.invalidate(); pollInterval = every
        pollTimer = .scheduledTimer(withTimeInterval: every, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
    }

    private func refresh(_ w: [Surface.Win]) {
        wins = w
        surfs = Surface.surfaces(windows: w, screen: screen.frame, visible: screen.visibleFrame, ownPID: getpid())
    }

    private func stand(on s: Surface?) {
        standID = s?.windowID
        standRect = standID.flatMap { id in wins.first { $0.id == id }?.bounds }
    }

    /// The ledge under the pet's feet (the floor spans the whole screen width, so peeks off the edge stay supported).
    private func under() -> Surface? {
        let m = surfs.filter { abs($0.y - y) <= 2 && ($0.windowID == nil || (x >= $0.minX - 2 && x <= $0.maxX + 2)) }
        return m.first { $0.windowID == standID } ?? m.first
    }

    private func startFall() {
        idleTask?.cancel(); afterWalk = nil; breathe(false); stand(on: nil); climbWin = nil; pouncing = false
        mode = .fall(vy: 0); phase = 0; startTick()
    }

    private func poll() {
        if let id = climbWin {   // climbing: the wall must stay exactly where it was
            refresh(Surface.read())
            if wins.first(where: { $0.id == id })?.bounds != climbRect { startFall() }
            return
        }
        switch mode { case .drag, .jump, .fall: return; default: break }
        refresh(Surface.read())
        if let id = standID {
            guard let r = wins.first(where: { $0.id == id })?.bounds else { startFall(); return }   // closed / minimized
            if let st = standRect, r != st {
                if let d = Surface.rideDelta(old: st, new: r) {   // window dragged: carry the pet
                    x += d.x; y += d.y
                    if case .walk(let t) = mode { mode = .walk(to: t + d.x) }
                    place()
                }
                standRect = r
            }
        }
        guard let u = under() else { startFall(); return }
        if u.windowID != standID { stand(on: u) }
    }

    /// Mouse screen decides where we live; if the pet is not on it, teleport to its floor.
    private func pickScreen() {
        let m = NSEvent.mouseLocation
        screenRef = NSScreen.screens.first { $0.frame.contains(m) } ?? NSScreen.main
        if !screen.frame.contains(CGPoint(x: x, y: y + 1)) {
            let g = ground
            x = min(max(x, g.minX + 80), g.maxX - 80); y = g.minY; stand(on: nil)
            place()
        }
    }

    private func walkTarget() -> CGFloat {
        let s = under() ?? surfs.last ?? Surface(y: y, minX: ground.minX, maxX: ground.maxX, windowID: nil)
        let m = min(80, (s.maxX - s.minX) / 4)
        return .random(in: s.minX + m...s.maxX - m)
    }

    private func jump(to s: Surface) {
        let tx = s.maxX - s.minX < 40 ? (s.minX + s.maxX) / 2 : min(max(x, s.minX + 20), s.maxX - 20)
        let c = Frames.shared.clip("jump")
        idleTask?.cancel(); breathe(false); stand(on: nil)
        if tx != x { facingRight = tx > x }
        events = c.events
        mode = .jump(from: CGPoint(x: x, y: y), to: CGPoint(x: tx, y: s.y), onto: s)
        phase = 0; lastIndex = -1; fadeCap = 0.8 * 0.7 / Double(c.frames.count); startTick()
    }

    /// Walk to a screen edge (no neighbouring display there), half the sprite hangs off-screen, peek, walk back.
    private func peek() -> Bool {
        let f = screen.frame
        let sides = [true, false].filter { left in
            let p = CGPoint(x: left ? f.minX - 5 : f.maxX + 5, y: y + 1)
            return !NSScreen.screens.contains { $0.frame.contains(p) }
        }
        guard standID == nil, let left = sides.randomElement() else { return false }
        afterWalk = { [weak self] in
            guard let self else { return }
            facingRight = left
            play(clip: "peek") { [weak self] in
                guard let self else { return }
                walk(to: left ? f.minX + 150 : f.maxX - 150)
            }
        }
        walk(to: left ? f.minX : f.maxX - 1)
        return true
    }

    // MARK: climb

    /// Walk to the side of a window whose top is out of hop reach, then climb it.
    private func climbTrip() -> Bool {
        let H = NSScreen.screens.first?.frame.height ?? screen.frame.maxY, g = ground
        for s in surfs.shuffled() {
            guard let id = s.windowID, s.y - y > 220, let b = wins.first(where: { $0.id == id })?.bounds else { continue }
            let r = CGRect(x: b.minX, y: H - b.maxY, width: b.width, height: b.height)
            guard r.minY <= y + 30 else { continue }   // wall must reach the floor
            let plan = Surface.climbPlan(from: x, floorY: y, window: r, left: abs(x - r.minX) < abs(x - r.maxX))
            guard plan[3].x >= s.minX, plan[3].x <= s.maxX, plan[1].x >= g.minX + 10, plan[1].x <= g.maxX - 10 else { continue }
            afterWalk = { [weak self] in self?.climb(plan, id, b) }
            walk(to: plan[1].x)
            return true
        }
        return false
    }

    private func climb(_ plan: [CGPoint], _ id: CGWindowID, _ b: CGRect) {
        refresh(Surface.read())
        guard wins.first(where: { $0.id == id })?.bounds == b else { idle(for: 2); return }
        climbWin = id; climbRect = b; climbPts = plan
        x = plan[1].x; facingRight = plan[1].x < plan[3].x   // face the wall
        let c = Frames.shared.clip("climb")
        mode = .climb(top: plan[2].y); phase = 0; breathe(false); fadeCap = 0.8 / c.fps; startTick()
    }

    private func hang() {
        let h = Frames.shared.clip("hang"), p = Frames.shared.clip("pullup")
        play(h.frames, fps: h.fps) { [weak self] in
            self?.play(p.frames, fps: p.fps) { [weak self] in self?.finishClimb() }
        }
    }

    private func finishClimb() {
        guard let id = climbWin, let land = climbPts.last else { return }
        climbWin = nil
        refresh(Surface.read()); x = land.x; y = land.y
        if let s = surfs.first(where: { $0.windowID == id && abs($0.y - y) < 3 && x >= $0.minX - 2 && x <= $0.maxX + 2 }) {
            stand(on: s); place(); idle(for: 3)
        } else { startFall() }
    }

    // MARK: cursor chase

    /// Pounce when the cursor has rested near the pet (same surface height) and the cooldown is over.
    static func shouldPounce(petX: CGFloat, petY: CGFloat, mouse: CGPoint, restingFor: Double, lastPounce: Double, now: Double) -> Bool {
        restingFor >= 1.2 && abs(mouse.x - petX) <= 160 && abs(mouse.x - petX) >= 20 && abs(mouse.y - petY) <= 60 && now - lastPounce >= 20
    }

    private func mouseTick() {
        let m = NSEvent.mouseLocation, now = ProcessInfo.processInfo.systemUptime
        if hypot(m.x - lastMouse.x, m.y - lastMouse.y) >= 4 { lastMouse = m; restSince = now }
        guard case .idle = mode, !reduceMotion, UserDefaults.standard.bool(forKey: "cursorChase"), under() != nil,
              Pet.shouldPounce(petX: x, petY: y, mouse: m, restingFor: now - restSince, lastPounce: lastPounce, now: now) else { return }
        lastPounce = now; facingRight = m.x > x
        play(["pounce_crouch"], fps: 1 / 0.35) { [weak self] in self?.pounce(at: m.x) }
    }

    private func pounce(at mx: CGFloat) {
        guard let s = under() else { idle(for: 2); return }
        let tx = min(max(mx, s.minX + 20), s.maxX - 20)
        facingRight = tx > x; pouncing = true; stand(on: nil)
        mode = .jump(from: CGPoint(x: x, y: y), to: CGPoint(x: tx, y: s.y), onto: s)
        phase = 0; lastIndex = -1; events = [:]; fadeCap = 0.1; startTick()
    }

    private func idle(for seconds: Double) {
        mode = .idle; stopTick(); afterWalk = nil
        set(monitor.mood.pose); breathe(true)
        schedule(seconds) { [weak self] in self?.decide() }
    }

    private var urgentShownAt = Date.distantPast

    private func decide() {
        guard panel.isVisible else { return }
        pickScreen(); refresh(Surface.read())
        if reduceMotion { if standID != nil { startFall(); return } }
        else if under() == nil { startFall(); return }
        if CommandLine.arguments.contains("--walk") {   // debug: walk forever, for CPU budget runs
            let g = ground; walk(to: x > g.midX ? g.minX + 80 : g.maxX - 80); return
        }
        // Urgent moods (disk full, low battery...) can last days: show them, then keep living, remind every 2 min.
        if monitor.mood.urgent, Date().timeIntervalSince(urgentShownAt) > 120 {
            urgentShownAt = Date(); idle(for: 10); return
        }
        awakeCycles += 1
        if awakeCycles > 6 && Double.random(in: 0...1) < 0.3 { fallAsleep(); return }
        let r = Double.random(in: 0...1)
        if !reduceMotion {
            if r < 0.05, peek() { return }
            if r < 0.15, standID == nil, climbTrip() { return }
            if r < 0.30, let cur = under(), let s = Surface.reachable(from: cur, in: surfs).randomElement() { jump(to: s); return }
        }
        switch Double.random(in: 0...1) {
        case ..<0.55:
            walk(to: walkTarget())
        case ..<0.7: play(clip: "stretch") { [weak self] in self?.idle(for: 3) }
        case ..<0.8: hop()
        default: idle(for: .random(in: 4...9))
        }
    }

    /// Turn frames for a direction change; drawn unmirrored (turn_34 faces right, turn_34_left faces left).
    static func turnFrames(toRight: Bool) -> [String] {
        toRight ? ["turn_34_left", "turn_front", "turn_34"] : ["turn_34", "turn_front", "turn_34_left"]
    }

    private func walk(to target: CGFloat) {
        let right = target > x
        if right != facingRight && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            facingRight = true   // turn art carries its own facing
            let c = Frames.shared.clip("turn")
            play(Pet.turnFrames(toRight: right), fps: c.fps) { [weak self] in
                guard let self else { return }
                facingRight = right; walk(to: target)
            }
            return
        }
        spring(Pet.springs["start"]!)
        facingRight = right
        mode = .walk(to: target); phase = 0; breathe(false); fadeCap = 0.45 / Frames.shared.clip("walk").fps   // short: walk frames differ most
        startTick()
    }

    private func hop() {
        play(clip: "hop") { [weak self] in self?.idle(for: 2) }
    }

    private func fallAsleep() {
        awakeCycles = 0
        play(clip: "fallAsleep") { [weak self] in
            guard let self else { return }
            mode = .sleep; set("sleep_in"); breathe(true, slow: true)
            schedule(.random(in: 30...90)) { [weak self] in
                self?.play(clip: "wake") { [weak self] in self?.idle(for: 2) }
            }
        }
    }

    private func play(clip name: String, then: @escaping () -> Void) {
        let c = Frames.shared.clip(name); play(c.frames, fps: c.fps, then: then)
        events = c.events; fire(0)
    }

    private func play(_ frames: [String], fps: Double, then: @escaping () -> Void) {
        idleTask?.cancel(); breathe(false)
        mode = .sequence(frames, fps: fps, then: then); phase = 0; fadeCap = 0.8 / fps; events = [:]; lastIndex = 0
        set(frames[0]); startTick()
    }

    private func schedule(_ s: Double, _ f: @escaping () -> Void) {
        idleTask?.cancel()
        let w = DispatchWorkItem(block: f); idleTask = w
        DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: w)
    }

    // MARK: frame loop (display-synced, paused while still)

    private func startTick() {
        if link == nil {
            let l = view.displayLink(target: self, selector: #selector(frame(_:)))
            l.add(to: .main, forMode: .common); link = l
        }
        // Plain walking moves 2.5 pt per frame at 30 Hz: smooth enough, half the CPU. Jumps, falls, climbs get 60.
        let r: Float = { if case .walk = mode { return 30 }; return 60 }()
        link!.preferredFrameRateRange = CAFrameRateRange(minimum: r / 2, maximum: r, preferred: r)
        guard link!.isPaused || lastTime == 0 else { return }
        lastTime = 0; link!.isPaused = false
    }

    private func stopTick() { link?.isPaused = true; lastTime = 0 }

    @objc private func frame(_ l: CADisplayLink) {
        defer { lastTime = l.timestamp }
        #if DEBUG
        if Pet.probe { probeTick(l) }
        #endif
        guard lastTime > 0 else { return }
        step(min(l.timestamp - lastTime, 0.1))   // clamp: a stalled frame never teleports the pet
    }

    #if DEBUG
    private func probeTick(_ l: CADisplayLink) {
        if lastTime == 0 { probeLast = 0 }   // resumed after a pause: not a drop
        if probeStart == 0 { probeStart = l.timestamp }
        if probeLast > 0 {
            probeFrames += 1
            if l.timestamp - probeLast > 1.5 * (l.targetTimestamp - l.timestamp) { probeDropped += 1 }
        }
        probeLast = l.timestamp
        if !probeDone, l.timestamp - probeStart >= 60 {
            probeDone = true
            FileHandle.standardError.write("frame-probe: \(probeFrames) frames, \(probeDropped) dropped\n".data(using: .utf8)!)
        }
    }
    #endif

    private func step(_ dt: Double) {
        phase += dt
        switch mode {
        case .walk(let target):
            let c = Frames.shared.clip("walk"), speed = CGFloat(c.speed) * scale
            let dx = target - x
            if abs(dx) < speed * dt {
                x = target; spring(Pet.springs["stop"]!)
                if let a = afterWalk { afterWalk = nil; a() } else { idle(for: .random(in: 3...7)) }
                return
            }
            x += dx > 0 ? speed * dt : -speed * dt
            let i = Int(phase * c.fps) % c.frames.count
            offset = i < c.offsets.count ? CGPoint(x: c.offsets[i][0], y: c.offsets[i][1]) : .zero
            set(c.frames[i])
        case .sequence(let frames, let fps, let then):
            let i = Int(phase * fps)
            if i >= frames.count { then(); return }
            if i != lastIndex { lastIndex = i; fire(i) }
            set(frames[i])
        case .fall(var vy):
            vy -= 2400 * dt
            y += vy * dt
            let t = Surface.fallTarget(surfs, x: x, y: y - vy * dt), floor = t?.y ?? ground.minY
            if y <= floor {
                y = floor; stand(on: t)
                play(clip: "land") { [weak self] in self?.idle(for: 2) }
                return
            }
            mode = .fall(vy: vy)
            let c = Frames.shared.clip("fall"); set(c.frames[Int(phase * c.fps) % c.frames.count])
        case .jump(let a, let b, let s):
            let t = min(1, phase / (pouncing ? 0.4 : 0.7)), c = Frames.shared.clip("jump")
            x = a.x + (b.x - a.x) * t
            y = a.y + (b.y - a.y) * t + ((pouncing ? 25 : 40) + max(0, b.y - a.y) * 0.3) * 4 * t * (1 - t)
            let i = min(c.frames.count - 1, Int(t * Double(c.frames.count)))
            if i != lastIndex { lastIndex = i; fire(i) }
            set(pouncing ? "pounce_leap" : c.frames[i])
            if t >= 1 { x = b.x; y = b.y; pouncing = false; stand(on: s); idle(for: .random(in: 2...4)) }
            return
        case .climb(let top):
            let c = Frames.shared.clip("climb")
            y += CGFloat(c.speed) * scale * dt
            set(c.frames[Int(phase * c.fps) % c.frames.count])
            if y >= top { y = top; place(); hang(); return }
        case .idle, .sleep, .drag: stopTick()
        }
        place()
    }

    // MARK: drawing

    private func set(_ name: String) {
        guard name != frameName, let img = Frames.shared.image(name) else { place(); return }
        frameName = name
        CATransaction.begin(); CATransaction.setDisableActions(true)
        ghost.contents = sprite.contents; ghost.bounds = sprite.bounds; ghostOffset = lastOffset
        sprite.contents = img
        CATransaction.commit()
        place()
        // Crossfade 70 ms: hides small drawing differences between frames. Runs on the GPU.
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = 1; a.toValue = 0; a.duration = min(Pet.crossfade, fadeCap)
        ghost.add(a, forKey: "fade")
    }

    /// Fixed-size panel (2x the largest frame). The sprite moves inside it; the panel
    /// only jumps when the sprite would leave it, so walking costs no window-server resize.
    static let crossfade = 0.07

    static func panelSize(_ sizes: [String: CGSize], scale: CGFloat) -> CGSize {
        let w = sizes.values.map(\.width).max() ?? 120, h = sizes.values.map(\.height).max() ?? 110
        return CGSize(width: (w * scale * 2).rounded(), height: (h * scale * 2).rounded())
    }

    /// New panel origin, or nil when the sprite rect still fits inside the current one.
    static func recenter(origin o: CGPoint, panel p: CGSize, sprite s: CGSize, at x: CGFloat, _ y: CGFloat, pad: CGFloat) -> CGPoint? {
        let l = x - s.width / 2 - o.x, b = y - o.y
        if l >= pad, l + s.width <= p.width - pad, b >= pad, b + s.height <= p.height - pad { return nil }
        return CGPoint(x: (x - p.width / 2).rounded(), y: (y - pad).rounded())
    }

    private func place() {
        let s = (Frames.shared.sizes[frameName] ?? CGSize(width: 120, height: 110)).applying(.init(scaleX: scale, y: scale))
        let p = Pet.panelSize(Frames.shared.sizes, scale: scale), pad: CGFloat = 6
        if panel.frame.size != p {
            panel.setFrame(NSRect(origin: CGPoint(x: (x - p.width / 2).rounded(), y: (y - pad).rounded()), size: p), display: false)
        } else if let o = Pet.recenter(origin: panel.frame.origin, panel: p, sprite: s, at: x, y, pad: pad) {
            panel.setFrameOrigin(o)
        }
        let o = panel.frame.origin
        CATransaction.begin(); CATransaction.setDisableActions(true)
        sprite.bounds = CGRect(origin: .zero, size: s)
        let m: CGFloat = facingRight ? 1 : -1
        if case .walk = mode {} else { offset = .zero }
        sprite.position = CGPoint(x: x - o.x + offset.x * scale * m, y: y - o.y + offset.y * scale)
        lastOffset = offset
        sprite.transform = CATransform3DMakeScale(facingRight ? 1 : -1, 1, 1)
        // ghost lives in sprite space (already mirrored): undo the new frame's shift, keep the old one
        ghost.position = CGPoint(x: s.width / 2 + (ghostOffset.x - offset.x) * scale, y: (ghostOffset.y - offset.y) * scale)
        CATransaction.commit()
        view.spriteFrame = sprite.frame
    }

    /// Vertical squash (-) / stretch (+) amounts, added to scale.y and sprung back to 0.
    static let springs: [String: Double] = ["land": -0.16, "takeoff": 0.1, "start": 0.03, "stop": -0.05]

    private func fire(_ i: Int) {
        if let e = events[String(i)], let k = Pet.springs[e] { spring(k) }
    }

    /// Critically damped-ish spring on the GPU; anchor is the feet, so squash stays on the ground.
    private func spring(_ amount: Double) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let a = CASpringAnimation(keyPath: "transform.scale.y")
        a.fromValue = amount; a.toValue = 0; a.isAdditive = true
        a.mass = 1; a.stiffness = 400; a.damping = 28   // ζ = 28 / (2·√400) = 0.7: one soft overshoot
        a.duration = a.settlingDuration
        sprite.add(a, forKey: "spring")
    }

    private func breathe(_ on: Bool, slow: Bool = false) {
        sprite.removeAnimation(forKey: "breathe")
        guard on, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let a = CABasicAnimation(keyPath: "transform.scale.y")
        a.fromValue = 1; a.toValue = slow ? 1.035 : 1.02
        a.duration = slow ? 2.6 : 1.8; a.autoreverses = true; a.repeatCount = .infinity
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        a.isAdditive = false
        sprite.add(a, forKey: "breathe")
    }

    // MARK: mouse (from PetView)

    private var grab = CGPoint.zero, downAt = CGPoint.zero, moved = false

    fileprivate func mouseDown(_ p: CGPoint) {
        idleTask?.cancel(); stopTick(); breathe(false); afterWalk = nil; climbWin = nil; pouncing = false
        downAt = p; grab = CGPoint(x: p.x - x, y: p.y - y); moved = false
        mode = .drag
    }

    fileprivate func mouseDragged(_ p: CGPoint) {
        if hypot(p.x - downAt.x, p.y - downAt.y) > 4 { moved = true }
        guard moved else { return }
        let dx = p.x - grab.x - x
        screenRef = NSScreen.screens.first { $0.frame.contains(p) } ?? screenRef
        x = p.x - grab.x; y = max(ground.minY, p.y - grab.y)
        set(abs(dx) > 3 ? "drag_wiggle" : "drag_limp")
    }

    fileprivate func mouseUp() {
        if !moved {
            play(clip: "petted") { [weak self] in self?.hop() }
        } else {
            refresh(Surface.read())
            let t = Surface.fallTarget(surfs, x: x, y: y)
            if y > (t?.y ?? ground.minY) + 2 { startFall() } else { stand(on: t); idle(for: 2) }
        }
    }
}

private final class PetView: NSView {
    weak var pet: Pet?
    var spriteFrame = CGRect.zero
    override var isFlipped: Bool { false }
    // Clicks outside the sprite's box are not ours.
    override func hitTest(_ p: NSPoint) -> NSView? { spriteFrame.contains(convert(p, from: superview)) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with e: NSEvent) { MainActor.assumeIsolated { pet?.mouseDown(NSEvent.mouseLocation) } }
    override func mouseDragged(with e: NSEvent) { MainActor.assumeIsolated { pet?.mouseDragged(NSEvent.mouseLocation) } }
    override func mouseUp(with e: NSEvent) { MainActor.assumeIsolated { pet?.mouseUp() } }
}
