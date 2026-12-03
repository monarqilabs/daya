import AppKit
import ImageIO

/// Frame catalog: name -> image + display size in points (frames.json, made by tools/pack_frames.py).
@MainActor
final class Frames {
    static let shared = Frames()

    let dir: URL
    let sizes: [String: CGSize]
    let clips: [String: Clip]
    private var cache: [String: CGImage] = [:]

    private init() {
        // App bundle first; the dev binary (self-test, render) runs from the project root.
        let bundled = Bundle.main.resourceURL?.appendingPathComponent("frames")
        let local = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Assets/frames")
        dir = [bundled, local].compactMap { $0 }
            .first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("frames.json").path) } ?? local
        let raw = (try? Data(contentsOf: dir.appendingPathComponent("frames.json")))
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: [Double]] } ?? [:]
        sizes = raw.mapValues { CGSize(width: $0[0], height: $0[1]) }
        let clipsURL = dir.deletingLastPathComponent().appendingPathComponent("clips.json")
        clips = (try? JSONDecoder().decode([String: Clip].self, from: Data(contentsOf: clipsURL))) ?? [:]
    }

    func image(_ name: String) -> CGImage? {
        if let c = cache[name] { return c }
        guard let src = CGImageSourceCreateWithURL(dir.appendingPathComponent(name + ".webp") as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        cache[name] = img
        return img
    }

    func clip(_ name: String) -> Clip { clips[name] ?? Clip(frames: [name], fps: 1) }
}

/// One animation from Assets/clips.json. `stride`: pt the body travels per cycle; `events`: frame index -> name.
struct Clip: Decodable {
    var frames: [String]
    var fps: Double
    var loop = false
    var stride: Double = 0
    var events: [String: String] = [:]
    var next: String?
    var offsets: [[Double]] = []   // per-frame [dx, dy] pt from tools/align.py
    /// Ground speed in pt/s at scale 1, so feet don't slide.
    var speed: Double { stride * fps / Double(frames.count) }
    enum CodingKeys: CodingKey { case frames, fps, loop, stride, events, next, offsets }
    init(frames: [String], fps: Double) { self.frames = frames; self.fps = fps }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        frames = try c.decode([String].self, forKey: .frames); fps = try c.decode(Double.self, forKey: .fps)
        loop = try c.decodeIfPresent(Bool.self, forKey: .loop) ?? false
        stride = try c.decodeIfPresent(Double.self, forKey: .stride) ?? 0
        events = try c.decodeIfPresent([String: String].self, forKey: .events) ?? [:]
        next = try c.decodeIfPresent(String.self, forKey: .next)
        offsets = try c.decodeIfPresent([[Double]].self, forKey: .offsets) ?? []
    }
}

/// Named frame sequences. Side-view frames face right; the pet mirrors them for left.
enum Anim {
    static let walk = (1...8).map { "walk_\($0)" }
    static let run = (1...8).map { "run_\($0)" }
    static let hop = (1...4).map { "hop_\($0)" }
    static let jump = (1...6).map { "jump_\($0)" }
    static let drag = ["drag_limp", "drag_wiggle", "drag_annoyed", "drag_curious"]
    static let fall = ["fall_parachute", "fall_flail"]
    static let land = ["land_squash", "land_dizzy"]
    static let stretch = ["stretch_stand", "stretch_bow", "stretch_back", "shake"]
    static let fallAsleep = ["sleepy", "yawn", "lie_down", "curl"]
    static let sleep = ["sleep_in", "sleep_out"]
    static let wake = ["ear_twitch", "wake"]
    static let standSide = "turn_side"

    static var all: [String] { walk + run + hop + jump + drag + fall + land + stretch + fallAsleep + sleep + wake
        + [standSide, "petted", "wave"] + Mood.allCases.map(\.pose) }
}
