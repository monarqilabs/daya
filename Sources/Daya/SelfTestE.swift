#if DEBUG
import SwiftUI
import SwiftUI
import AppKit

extension SelfTest {
    @MainActor static func laneE(_ check: (Bool, String) -> Void) {
        check(StayAwake.parse(" SleepDisabled\t\t1\n sleep 1"), "pmset parse: SleepDisabled 1 = on")
        check(!StayAwake.parse(" SleepDisabled\t\t0\n sleep 1"), "pmset parse: SleepDisabled 0 = off")
        check(!StayAwake.parse(" sleep 1\n displaysleep 10"), "pmset parse: missing key = off")
        let n = ProcessInfo.ThermalState.nominal, s = ProcessInfo.ThermalState.serious
        check(StayAwake.shouldAutoOff(battery: 0.1, charging: false, thermal: n), "autoOff: low battery unplugged")
        check(!StayAwake.shouldAutoOff(battery: 0.1, charging: true, thermal: n), "autoOff: low battery charging stays")
        check(!StayAwake.shouldAutoOff(battery: 0.5, charging: false, thermal: n), "autoOff: healthy stays")
        check(!StayAwake.shouldAutoOff(battery: nil, charging: false, thermal: n), "autoOff: no battery stays")
        check(StayAwake.shouldAutoOff(battery: nil, charging: true, thermal: s), "autoOff: thermal serious")
        check(StayAwake.shouldAutoOff(battery: 0.9, charging: true, thermal: .critical), "autoOff: thermal critical")
        check(Mood.allCases.allSatisfy { !PanelText.sentence($0, freeBytes: 3_100_000_000).isEmpty }, "mood sentences non-empty")
        check(PanelText.sentence(.chubby, freeBytes: 3_100_000_000) == "Disk almost full, 3.1 GB left", "chubby sentence shows GB")
        check(PanelText.gb(3_100_000_000) == "3.1 GB" && PanelText.mmss(125) == "2:05", "GB and mm:ss formatting")
        let bad = Theme.all.filter { c in
            var h: CGFloat = 0, sat: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            NSColor(c).usingColorSpace(.sRGB)?.getHue(&h, saturation: &sat, brightness: &b, alpha: &a)
            return (170...200).contains(h * 360) && sat > 0.5
        }
        check(bad.isEmpty, "theme has no saturated cyan")
    }

    /// `Daya --render-cards out.png`: the LightCard palette rendered headlessly at 2x for visual review.
    @MainActor static func renderCards(to path: String) -> Int32 {
        func card(_ l: Light, _ t: String, _ v: String, _ src: UnitPoint) -> some View {
            LightCard(light: l, source: src) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(t).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                    Spacer(minLength: 0)
                    Text(v).font(.system(size: 34, weight: .semibold)).monospacedDigit().foregroundStyle(.white)
                }
            }.frame(width: 180, height: 150)
        }
        let v = VStack(spacing: 14) {
            HStack(spacing: 14) { card(.water, "Water", "5/8", .bottomTrailing); card(.focus, "Focus", "24:12", .topTrailing); card(.ok, "Mac health", "Calm", .topTrailing) }
            HStack(spacing: 14) { card(.warn, "Disk", "3.1 GB", .bottomLeading); card(.danger, "Battery", "12%", .trailing); card(.rakun, "Streak", "6 days", .top) }
        }.padding(24).background(Color(hex: 0x050507))
        let r = ImageRenderer(content: v); r.scale = 2
        guard let img = r.cgImage, let dst = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil) else { return 1 }
        CGImageDestinationAddImage(dst, img, nil); return CGImageDestinationFinalize(dst) ? 0 : 1
    }
}
#endif
