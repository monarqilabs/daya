import AppKit
import Combine

struct Track: Equatable {
    var title: String
    var artist: String
    var album: String
    var duration: Double      // seconds, already normalized
    var artworkURL: URL?
    var source: NowPlayingSource
}

enum NowPlayingSource: String { case spotify = "com.spotify.client", music = "com.apple.Music" }

/// Pure math, unit-tested.
enum NowPlayingMath {
    /// Spotify reports ms, Music reports seconds.
    static func durationSeconds(raw: Double, source: NowPlayingSource) -> Double {
        source == .spotify ? raw / 1000 : raw
    }
    static func position(base: Double, sampledAt: Date, now: Date, playing: Bool, duration: Double) -> Double {
        let p = base + (playing ? max(0, now.timeIntervalSince(sampledAt)) : 0)
        return max(0, duration > 0 ? min(p, duration) : p)
    }
}

/// Reads Spotify / Music through AppleScript, only while they already run (never launches them).
/// Needs NSAppleEventsUsageDescription in Info.plist (main session).
@MainActor
final class NowPlaying: ObservableObject {
    @Published private(set) var track: Track?
    @Published private(set) var playing = false
    private var basePos = 0.0
    private var sampledAt = Date()
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []

    func position(at now: Date = Date()) -> Double {
        NowPlayingMath.position(base: basePos, sampledAt: sampledAt, now: now, playing: playing, duration: track?.duration ?? 0)
    }

    func start() {
        guard observers.isEmpty else { return }
        let dnc = DistributedNotificationCenter.default()
        for n in ["com.spotify.client.PlaybackStateChanged", "com.apple.Music.playerInfo"] {
            observers.append(dnc.addObserver(forName: .init(n), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            })
        }
        refresh()
    }

    func stop() {
        observers.forEach { DistributedNotificationCenter.default().removeObserver($0) }
        observers = []; timer?.invalidate(); timer = nil
    }

    func playPause() { send("playpause") }
    func next() { send("next track") }
    func previous() { send("previous track") }

    /// AppleScript runs on one background queue (a hung player or a permission prompt never freezes Daya).
    nonisolated private static let queue = DispatchQueue(label: "daya.nowplaying", qos: .utility)
    private var inFlight = false
    var slowPoll = true   // island collapsed: poll every 5 s and extrapolate; expanded: every second

    private func send(_ cmd: String) {
        guard let s = Self.runningSource(preferring: track?.source) else { return }
        let app = s == .spotify ? "Spotify" : "Music", id = s.rawValue
        Self.queue.async {
            _ = Self.run("if application id \"\(id)\" is running then tell application \"\(app)\" to \(cmd)")
            DispatchQueue.main.async { [weak self] in self?.refresh() }
        }
    }

    func refresh() {
        guard !inFlight else { return }
        inFlight = true
        let sources = [NowPlayingSource.spotify, .music].filter(Self.isRunning)
        Self.queue.async {
            var found: (Track, Bool, Double)?
            for s in sources {
                guard let r = Self.query(s) else { continue }
                if r.1 { found = r; break }
                if found == nil { found = r }
            }
            DispatchQueue.main.async { [weak self] in self?.apply(found) }
        }
    }

    private func apply(_ found: (Track, Bool, Double)?) {
        inFlight = false
        if let (t, p, pos) = found {
            if track != t { track = t }
            playing = p; basePos = pos; sampledAt = Date()
        } else { track = nil; playing = false; basePos = 0 }
        let every: Double = slowPoll ? 5 : 1   // position is extrapolated between polls
        if playing, timer?.timeInterval != every {
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: every, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
        } else if !playing { timer?.invalidate(); timer = nil }
    }

    static func isRunning(_ s: NowPlayingSource) -> Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: s.rawValue).contains { !$0.isTerminated }   // quitting ≠ running
    }
    static func runningSource(preferring p: NowPlayingSource?) -> NowPlayingSource? {
        if let p, isRunning(p) { return p }
        return [NowPlayingSource.spotify, .music].first(where: isRunning)
    }

    nonisolated private static func query(_ s: NowPlayingSource) -> (Track, Bool, Double)? {
        let app = s == .spotify ? "Spotify" : "Music"
        let art = s == .spotify ? " & sep & (artwork url of current track)" : ""
        let src = """
        if application id "\(s.rawValue)" is not running then return ""
        with timeout of 2 seconds
        tell application "\(app)"
          set sep to "\u{1F}"
          return (player state as text) & sep & (name of current track) & sep & (artist of current track) & sep & (album of current track) & sep & (duration of current track) & sep & (player position)\(art)
        end tell
        end timeout
        """
        guard let out = run(src) else { return nil }
        let f = out.components(separatedBy: "\u{1F}")
        guard f.count >= 6 else { return nil }
        let num = { (x: String) in Double(x.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        let t = Track(title: f[1], artist: f[2], album: f[3],
                      duration: NowPlayingMath.durationSeconds(raw: num(f[4]), source: s),
                      artworkURL: f.count > 6 ? URL(string: f[6]) : nil, source: s)
        return (t, f[0] == "playing", num(f[5]))
    }

    nonisolated private static func run(_ src: String) -> String? {
        var err: NSDictionary?
        let r = NSAppleScript(source: src)?.executeAndReturnError(&err)
        return err == nil ? r?.stringValue ?? "" : nil
    }
}
