#if DEBUG
import AppKit

/// `Daya --selftest`: mood rules, frame catalog, system readings. `Daya --render out.png`:
/// draws key poses at their display sizes on one ground line, to check scale calibration headlessly.
@MainActor
enum SelfTest {
    static func run() -> Int32 {
        var fails = 0
        func check(_ ok: Bool, _ what: String) { print(ok ? "ok   " : "FAIL ", what); if !ok { fails += 1 } }

        var v = Vitals()
        check(Mood.mood(for: v) == .proud, "idle Mac is proud")
        v.cpu = 0.9; check(Mood.mood(for: v) == .busy, "high CPU is busy")
        v.memoryPressure = .warning; check(Mood.mood(for: v) == .stressed, "memory pressure beats CPU")
        v.thermal = .serious; check(Mood.mood(for: v) == .overheated, "heat beats everything")
        v = Vitals(battery: 0.1, charging: false); check(Mood.mood(for: v) == .lowBattery, "low battery")
        v.charging = true; check(Mood.mood(for: v) == .charging, "charging")
        v = Vitals(diskFree: 0.05); check(Mood.mood(for: v) == .chubby, "disk nearly full")
        v = Vitals(cpu: 0.4); check(Mood.mood(for: v) == .calm, "moderate load is calm")

        let f = Frames.shared
        let missing = Anim.all.filter { f.sizes[$0] == nil || f.image($0) == nil }
        check(missing.isEmpty, "all \(Anim.all.count) animation frames load" + (missing.isEmpty ? "" : " (missing: \(missing))"))
        let sizes = Anim.all.compactMap { f.sizes[$0] }
        check(sizes.allSatisfy { (40...220).contains($0.width) && (40...220).contains($0.height) }, "frame sizes in 40...220 pt")

        let mem = SystemMonitor.memoryUsed()
        check(mem.map { (0.01...1).contains($0) } ?? false, "memory used reads \(mem.map { String(format: "%.2f", $0) } ?? "nil")")
        let disk = SystemMonitor.diskFree()
        check(disk.map { (0...1).contains($0) } ?? false, "disk free reads \(disk.map { String(format: "%.3f", $0) } ?? "nil")")
        let (bat, chg) = SystemMonitor.battery()
        check(bat.map { (0...1).contains($0) } ?? true, "battery reads \(bat.map { String(format: "%.2f", $0) } ?? "none") charging=\(chg)")

        let clipFrames = f.clips.values.flatMap(\.frames).filter { f.sizes[$0] == nil }
        check(f.clips.count >= 10 && clipFrames.isEmpty, "\(f.clips.count) clips load, all frames exist" + (clipFrames.isEmpty ? "" : " (missing: \(clipFrames))"))
        check(abs(f.clip("walk").speed - 75) < 0.01, "walk speed = stride*fps/frames = 75 pt/s")
        check(f.clips.values.allSatisfy { $0.next == nil || ["idle", "sleep"].contains($0.next!) || f.clips[$0.next!] != nil }, "clip next targets exist")
        check(Pet.crossfade >= 0.06 && Pet.crossfade <= 0.08, "crossfade 60-80 ms (capped at 80% of a frame for fast clips)")
        check(["eat", "drink", "eyeBreak"].allSatisfy { f.clips[$0] != nil }, "eat/drink/eyeBreak clips")
        check(f.clips.values.allSatisfy { $0.events.values.allSatisfy { ["footstep"].contains($0) || Pet.springs[$0] != nil } }, "every clip event has a handler")
        check(f.clip("hop").events["1"] == "takeoff" && f.clip("land").events["0"] == "land", "hop take-off and land squash wired")
        check(Pet.turnFrames(toRight: false).first == "turn_34" && Pet.turnFrames(toRight: true).last == "turn_34"
              && Pet.turnFrames(toRight: true).allSatisfy { f.sizes[$0] != nil }, "turn clip: side 3/4 > front > other 3/4, frames exist")
        let fc = MacCare.folderCard([(URL(fileURLWithPath: "/Users/x/Downloads"), 12_300_000_000), (URL(fileURLWithPath: "/Users/x/Movies"), 4_000_000_000)])
        check(fc?.id == "open:/Users/x/Downloads" && fc?.subtitle == "Downloads 12.3 GB · Movies 4.0 GB" && fc?.actions == [.start, .skip], "mac care card opens the biggest folder, never deletes")
        do {   // snooze brings the reminder back at the snooze time, not a full interval later
            let e = ReminderEngine(url: URL(fileURLWithPath: NSTemporaryDirectory() + "daya-snooze.json"), now: Date(timeIntervalSince1970: 0))
            let t0 = Date(timeIntervalSince1970: 3600 * 2)
            e.s.rem.lastFired["water"] = t0; e.snooze(.water, minutes: 10, at: t0)
            check(!e.due(at: t0.addingTimeInterval(540)).contains(.water) && e.due(at: t0.addingTimeInterval(601)).contains(.water), "snooze: back after 10 min, not 60")
        }
        check(!Vitals.differs(Vitals(cpu: 0.30), Vitals(cpu: 0.31)) && Vitals.differs(Vitals(cpu: 0.30), Vitals(cpu: 0.33)), "vitals publish only real changes")
        laneB(check); laneC(check); laneD(check); laneE(check); laneF(check)
        let ps = Pet.panelSize(["a": CGSize(width: 100, height: 80)], scale: 1)
        check(ps == CGSize(width: 200, height: 160), "panel is 2x largest frame")
        let sz = CGSize(width: 100, height: 80)
        check(Pet.recenter(origin: .zero, panel: ps, sprite: sz, at: 100, 6, pad: 6) == nil, "sprite inside panel: no move")
        check(Pet.recenter(origin: .zero, panel: ps, sprite: sz, at: 180, 6, pad: 6) == CGPoint(x: 80, y: 0), "sprite at edge: panel recenters")
        print(fails == 0 ? "PASS" : "\(fails) FAILED")
        return fails == 0 ? 0 : 1
    }

    static func render(to path: String) -> Int32 {
        let rows: [[String]] = [Anim.walk, Anim.run, Anim.jump + Anim.hop, Anim.stretch + Anim.fallAsleep + Anim.sleep + Anim.wake,
                                Mood.allCases.map(\.pose) + ["petted", "wave", Anim.standSide], Anim.drag + Anim.fall + Anim.land,
                                ["sit", "eat_1", "eat_4", "drink_2", "drink_4", "eyes_cover", "eyes_far", "walk_1", "walk_1b"]]
        let cell: CGFloat = 170, W = cell * CGFloat(rows.map(\.count).max()!), H = cell * CGFloat(rows.count)
        guard let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 1 }
        ctx.setFillColor(CGColor(red: 0.13, green: 0.13, blue: 0.16, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
        for (r, names) in rows.enumerated() {
            let groundY = H - CGFloat(r + 1) * cell + 12
            ctx.setFillColor(CGColor(gray: 0.4, alpha: 1)); ctx.fill(CGRect(x: 0, y: groundY - 1, width: W, height: 1))
            for (c, n) in names.enumerated() {
                guard let img = Frames.shared.image(n), let s = Frames.shared.sizes[n] else { continue }
                ctx.draw(img, in: CGRect(x: CGFloat(c) * cell + (cell - s.width) / 2, y: groundY, width: s.width, height: s.height))
            }
        }
        guard let out = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil)
        else { return 1 }
        CGImageDestinationAddImage(dest, out, nil)
        return CGImageDestinationFinalize(dest) ? 0 : 1
    }
}
#endif
