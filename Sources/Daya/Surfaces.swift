import AppKit

/// A horizontal ledge the pet can stand on (AppKit coords: y up). windowID nil = the floor (top of the Dock).
struct Surface: Equatable {
    var y: CGFloat
    var minX: CGFloat
    var maxX: CGFloat
    var windowID: CGWindowID?

    typealias Win = (id: CGWindowID, bounds: CGRect, layer: Int, pid: pid_t)

    /// Top edges of ordinary windows (layer 0, >= 160x80, not ours), clipped to the screen and minus the parts
    /// hidden by windows in front (list is front-to-back, CG coords: top-left origin), plus the floor.
    static func surfaces(windows: [Win], screen: CGRect, visible: CGRect, ownPID: pid_t,
                         mainHeight: CGFloat? = nil) -> [Surface] {
        let H = mainHeight ?? NSScreen.screens.first?.frame.height ?? screen.maxY
        let wins = windows.filter { $0.layer == 0 && $0.pid != ownPID }
        var out: [Surface] = []
        for (i, w) in wins.enumerated() where w.bounds.width >= 160 && w.bounds.height >= 80 {
            let y = H - w.bounds.minY
            guard y > visible.minY + 1, y <= visible.maxY + 1 else { continue }
            var segs = [(max(w.bounds.minX, screen.minX), min(w.bounds.maxX, screen.maxX))]
            for f in wins[..<i] where f.bounds.minY <= w.bounds.minY && f.bounds.maxY > w.bounds.minY {
                segs = segs.flatMap { s -> [(CGFloat, CGFloat)] in
                    let a = max(s.0, f.bounds.minX), b = min(s.1, f.bounds.maxX)
                    return a >= b ? [s] : [(s.0, a), (b, s.1)]
                }
            }
            out += segs.filter { $0.1 - $0.0 >= 40 }.map { Surface(y: y, minX: $0.0, maxX: $0.1, windowID: w.id) }
        }
        return out + [Surface(y: visible.minY, minX: visible.minX, maxX: visible.maxX, windowID: nil)]
    }

    /// Surfaces a hop from `cur` can reach: |dy| <= 220 and horizontally overlapping or within 120 pt.
    static func reachable(from cur: Surface, in all: [Surface]) -> [Surface] {
        all.filter { s in
            guard s != cur, abs(s.y - cur.y) <= 220 else { return false }
            return max(s.minX - cur.maxX, cur.minX - s.maxX) <= 120
        }
    }

    /// Climb waypoints (AppKit coords) for a window rect: [start, wall base, hang point (hands on the edge), landing on top].
    /// `left`: the pet is on the window's left side (faces right). Hang point is 40 pt below the top.
    static func climbPlan(from x: CGFloat, floorY: CGFloat, window r: CGRect, left: Bool) -> [CGPoint] {
        let wall = left ? r.minX - 24 : r.maxX + 24, land = left ? r.minX + 30 : r.maxX - 30
        return [CGPoint(x: x, y: floorY), CGPoint(x: wall, y: floorY), CGPoint(x: wall, y: r.maxY - 40), CGPoint(x: land, y: r.maxY)]
    }

    /// Highest surface at or below y that spans x (the floor spans everything); nil if none.
    static func fallTarget(_ all: [Surface], x: CGFloat, y: CGFloat) -> Surface? {
        all.filter { $0.y <= y + 1 && ($0.windowID == nil || (x >= $0.minX && x <= $0.maxX)) }.max { $0.y < $1.y }
    }

    /// Pet shift (AppKit) when its window moved without resizing; nil when it did not move or was resized.
    static func rideDelta(old: CGRect, new: CGRect) -> CGPoint? {
        guard abs(old.width - new.width) < 1, abs(old.height - new.height) < 1, old.origin != new.origin else { return nil }
        return CGPoint(x: new.minX - old.minX, y: -(new.minY - old.minY))
    }

    /// On-screen windows, front to back. Bounds, layer and owner only; never titles (no permission needed).
    static func read() -> [Win] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap { d in
            guard let id = d[kCGWindowNumber as String] as? UInt32, let b = d[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: b), let l = d[kCGWindowLayer as String] as? Int,
                  let p = d[kCGWindowOwnerPID as String] as? Int32 else { return nil }
            return (id, r, l, p)
        }
    }
}
