#if DEBUG
import Foundation
extension SelfTest {
    @MainActor static func laneF(_ check: (Bool, String) -> Void) {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800), vis = CGRect(x: 0, y: 70, width: 1000, height: 705)
        typealias W = Surface.Win
        // CG y down: window A top at 300 -> AppKit 500. B in front covers A's x 400..600 at that height.
        let a: W = (1, CGRect(x: 100, y: 300, width: 700, height: 400), 0, 10)
        let b: W = (2, CGRect(x: 400, y: 250, width: 200, height: 300), 0, 11)
        let tiny: W = (3, CGRect(x: 0, y: 100, width: 100, height: 50), 0, 12)
        let mine: W = (4, CGRect(x: 0, y: 200, width: 300, height: 300), 0, 99)
        let menu: W = (5, CGRect(x: 0, y: 0, width: 1000, height: 25), 25, 13)
        let s = Surface.surfaces(windows: [b, a, tiny, mine, menu], screen: screen, visible: vis, ownPID: 99, mainHeight: 800)
        check(s.contains(Surface(y: 70, minX: 0, maxX: 1000, windowID: nil)), "surfaces: floor = Dock top")
        check(s.contains(Surface(y: 550, minX: 400, maxX: 600, windowID: 2)), "surfaces: y flipped to AppKit (800-250)")
        check(s.contains(Surface(y: 500, minX: 100, maxX: 400, windowID: 1)) && s.contains(Surface(y: 500, minX: 600, maxX: 800, windowID: 1)),
              "surfaces: front window occludes the middle of the one behind")
        check(!s.contains { $0.windowID == 3 || $0.windowID == 4 || $0.windowID == 5 } && s.count == 4, "surfaces: tiny, own pid and non-zero layer excluded")
        let off = Surface.surfaces(windows: [(6, CGRect(x: 900, y: 300, width: 400, height: 300), 0, 10)], screen: screen, visible: vis, ownPID: 99, mainHeight: 800)
        check(off.first?.maxX == 1000, "surfaces: clipped to screen")
        let floor = s.last!, ledge = Surface(y: 200, minX: 100, maxX: 300, windowID: 7)
        check(Surface.reachable(from: floor, in: [ledge, s[0], Surface(y: 400, minX: 100, maxX: 300, windowID: 8)]) == [ledge],
              "reachable: dy <= 220 only (ledge yes, 480 up no)")
        check(Surface.reachable(from: ledge, in: [Surface(y: 250, minX: 400, maxX: 500, windowID: 9)]).count == 1
              && Surface.reachable(from: ledge, in: [Surface(y: 250, minX: 421, maxX: 500, windowID: 9)]).isEmpty, "reachable: 120 pt horizontal gap limit")
        check(Surface.fallTarget(s, x: 500, y: 700)?.windowID == 2 && Surface.fallTarget(s, x: 150, y: 700)?.windowID == 1
              && Surface.fallTarget(s, x: 900, y: 700)?.windowID == nil && Surface.fallTarget(s, x: 150, y: 520)?.windowID == 1,
              "fall target: highest surface below, else floor")
        let r0 = CGRect(x: 100, y: 300, width: 700, height: 400)
        check(Surface.rideDelta(old: r0, new: r0.offsetBy(dx: 30, dy: -50)) == CGPoint(x: 30, y: 50)
              && Surface.rideDelta(old: r0, new: r0) == nil && Surface.rideDelta(old: r0, new: CGRect(x: 100, y: 300, width: 600, height: 400)) == nil,
              "ride: window moved right/up carries pet (dy flipped); no move or resize: none")
        let cp = Surface.climbPlan(from: 500, floorY: 70, window: CGRect(x: 100, y: 40, width: 400, height: 600), left: true)
        check(cp == [CGPoint(x: 500, y: 70), CGPoint(x: 76, y: 70), CGPoint(x: 76, y: 600), CGPoint(x: 130, y: 640)],
              "climbPlan: left side -> base, hang 40 below top, land inside the edge")
        let cr = Surface.climbPlan(from: 0, floorY: 70, window: CGRect(x: 100, y: 40, width: 400, height: 600), left: false)
        check(cr[1].x == 524 && cr[3].x == 470 && cr[3].y == 640, "climbPlan: right side mirrors")
        let mp = CGPoint(x: 600, y: 100)
        func sp(_ m: CGPoint = mp, rest: Double = 1.5, last: Double = 0, now: Double = 100) -> Bool {
            Pet.shouldPounce(petX: 500, petY: 90, mouse: m, restingFor: rest, lastPounce: last, now: now)
        }
        check(sp() && !sp(rest: 1.0) && !sp(CGPoint(x: 661, y: 100)) && !sp(CGPoint(x: 600, y: 151)) && sp(CGPoint(x: 340, y: 31))
              && !sp(CGPoint(x: 505, y: 90)) && !sp(last: 90) && sp(last: 80),
              "pounce: rest 1.2 s, within 160 x / 60 y, cooldown 20 s")
    }
}
#endif
