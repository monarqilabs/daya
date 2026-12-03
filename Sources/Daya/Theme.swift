import SwiftUI
import AppKit

/// Design tokens: dark glass cards with one soft light bloom whose hue carries meaning.
enum Theme {
    static let base = Color(hex: 0x0E0F13)
    static let water = Color(hex: 0x6F86C8)
    static let focus = Color(hex: 0x8B7CF6)
    static let ok = Color(hex: 0x7FB89A)
    static let warn = Color(hex: 0xE3A15C)
    static let danger = Color(hex: 0xE07A6A)
    static let all: [Color] = [base, water, focus, ok, warn, danger]
    static let radius: CGFloat = Radius.card
    static let spring = Animation.spring(response: 0.35, dampingFraction: 0.85)
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

struct BigNumber: View {
    let text: String
    var body: some View {
        Text(text).font(Typo.display).tracking(-0.8)
            .minimumScaleFactor(0.6).lineLimit(1)
    }
}

struct CardLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(Typo.label).tracking(0.8).foregroundStyle(.white.opacity(0.55))
    }
}

/// Light palette for one card: a hot core, a saturated body, a deeper falloff hue.
struct Light {
    let id: String
    let core: Color, mid: Color, accent: Color, edge: Color   // hot core, body, side hue, falloff hue
    // Four-hue palettes after the references: light shifts hue as it falls off, never one flat tone.
    static let water  = Light(id: "water", core: Color(hex: 0xE8EEFF), mid: Color(hex: 0x4F6BFF), accent: Color(hex: 0xB46CFF), edge: Color(hex: 0x1E2A9E))
    static let focus  = Light(id: "focus", core: Color(hex: 0xFFE3FA), mid: Color(hex: 0x9B4DFF), accent: Color(hex: 0xFF5FA8), edge: Color(hex: 0x2B1A8F))
    static let ok     = Light(id: "ok",    core: Color(hex: 0xF0FFE0), mid: Color(hex: 0x37D67A), accent: Color(hex: 0xD8F24A), edge: Color(hex: 0x0B4A3A))
    static let warn   = Light(id: "warn",  core: Color(hex: 0xFFF1D6), mid: Color(hex: 0xFF8A1F), accent: Color(hex: 0xFFD23F), edge: Color(hex: 0x8C1D3C))
    static let danger = Light(id: "danger", core: Color(hex: 0xFFE4E1), mid: Color(hex: 0xFF3D5A), accent: Color(hex: 0xFF8A3D), edge: Color(hex: 0x5E0B3B))
    static let rakun  = Light(id: "rakun", core: Color(hex: 0xF4F6FF), mid: Color(hex: 0x8C9BFF), accent: Color(hex: 0xE3B8FF), edge: Color(hex: 0x2A2F7A))

    static func from(_ c: Color) -> Light {
        switch c { case Theme.water: .water; case Theme.focus: .focus; case Theme.ok: .ok; case Theme.warn: .warn; case Theme.danger: .danger; default: .rakun }
    }
}

/// Dark glass card lit from just outside one edge, like the references:
/// near-black base, additive light (plusLighter) core > body > falloff, rim light only near the source,
/// vignette on the far side, fine grain against banding. All GPU compositing, no per-frame work.
struct LightCard<Content: View>: View {
    let light: Light
    var source: UnitPoint = .bottomTrailing   // where the light sits (on or past the edge)
    var intensity: Double = 1
    var radius: CGFloat = Radius.card
    var fill = false
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)  // squircle
        content
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: fill ? .infinity : nil, alignment: .topLeading)
            .background {
                GeometryReader { g in
                    let seed = light.id.utf8.reduce(UInt32(7)) { $0 &* 31 &+ UInt32($1) } % 97   // stable across launches
                    if let img = LightField.image(g.size, light, source, seed: seed) {
                        Image(decorative: img, scale: 1).resizable().interpolation(.high)
                            .opacity(intensity)
                            .background(Color(hex: 0x07080B))
                    }
                }
            }
            .clipShape(shape)
            .overlay {   // rim light: bright near the source, gone on the far side, with a soft bloom
                let rim = LinearGradient(stops: [.init(color: light.core.opacity(0.9), location: 0),
                                                 .init(color: light.mid.opacity(0.35), location: 0.35),
                                                 .init(color: .white.opacity(0.06), location: 0.7)],
                                         startPoint: source, endPoint: UnitPoint(x: 1 - source.x, y: 1 - source.y))
                ZStack {
                    shape.strokeBorder(rim, lineWidth: 1)
                    shape.strokeBorder(rim, lineWidth: 2).blur(radius: 3).blendMode(.plusLighter).opacity(0.6 * intensity)
                }
            }
            .compositingGroup()
    }
}

/// Static film grain (generated once, tiled). Kills gradient banding on 8-bit displays.
struct Grain: View {
    static let tile: Image = {
        let n = 96; var px = [UInt8](repeating: 0, count: n * n)
        var r: UInt64 = 0x9E3779B97F4A7C15
        for i in 0..<px.count { r ^= r << 13; r ^= r >> 7; r ^= r << 17; px[i] = UInt8(truncatingIfNeeded: 96 + Int(r % 64)) }
        let ctx = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        return Image(decorative: ctx.makeImage()!, scale: 2)
    }()
    var body: some View { Rectangle().fill(.image(Grain.tile)) }
}

/// Old name kept for existing call sites: a LightCard with the bloom color's palette.
struct GlowCard<Content: View>: View {
    let bloom: Color
    var fill = false
    @ViewBuilder var content: Content
    var body: some View { LightCard(light: .from(bloom), fill: fill) { content } }
}

struct Ring: View {
    let value: Double   // 0...1
    var tint: Color = Theme.ok
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.08), lineWidth: 6)
            Circle().trim(from: 0, to: min(max(value, 0), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduce ? nil : Theme.spring, value: value)
        }
    }
}

struct Segments: View {
    let filled: Int
    let total: Int
    var tint: Color = Theme.water
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<max(total, 1), id: \.self) { i in
                Capsule().fill(i < filled ? tint : .white.opacity(0.08)).frame(height: 6)
            }
        }
        .accessibilityElement().accessibilityLabel("\(filled) of \(total)")
    }
}

/// Concentric corner system: inner radius = outer radius - padding, so nested curves never pinch.
/// All rounded rects use `.continuous` (squircle) curvature.
enum Radius {
    static let pad: CGFloat = 14
    static let island: CGFloat = 32               // open island bottom corners
    static let card: CGFloat = island - pad       // 18: cards inside the island and panel
    static let control: CGFloat = card - 6        // 12: art, chips inside cards
}

/// Press feel: quick spring scale-down on touch, soft release, a light haptic on trackpads.
struct Press: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View { PressBody(c: c) }
}

/// Hover brightens (affordance), press squeezes with a quick spring, release gives a trackpad tick.
private struct PressBody: View {
    let c: ButtonStyleConfiguration
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        c.label
            .brightness(hover && !c.isPressed ? 0.08 : 0)
            .scaleEffect(c.isPressed && !reduce ? 0.94 : hover && !reduce ? 1.02 : 1)
            .opacity(c.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.65), value: c.isPressed)
            .animation(.spring(response: 0.3, dampingFraction: 0.9), value: hover)
            .onHover { hover = $0 }
            .onChange(of: c.isPressed) { _, down in
                if !down { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
            }
            .contentShape(Rectangle())
    }
}

extension View {
    /// Digits roll to the new value instead of snapping (Apple's numeric text transition).
    func rolls<V: Equatable>(_ v: V) -> some View {
        contentTransition(.numericText()).animation(.spring(response: 0.35, dampingFraction: 0.9), value: v)
    }
}

/// One type scale for all of Daya (SF Pro, Apple's optical sizes). Hierarchy by size AND weight AND opacity:
/// display numbers > title > headline > body > caption > label. Never set a font size outside this list.
enum Typo {
    static let display  = Font.system(size: 34, weight: .semibold).monospacedDigit()   // the one number a card is about
    static let title    = Font.system(size: 17, weight: .semibold)                     // panel/island names, track title
    static let headline = Font.system(size: 13, weight: .semibold)                     // buttons, card titles
    static let body     = Font.system(size: 13)                                        // sentences
    static let caption  = Font.system(size: 11, weight: .medium)                       // secondary facts under a number
    static let label    = Font.system(size: 10, weight: .semibold)                     // UPPERCASE card labels, tracking 0.8
    static let mono     = Font.system(size: 11, weight: .medium).monospacedDigit()     // times, scrubber
}

/// Motion system (Apple "Designing Fluid Interfaces"): springs everywhere, critically damped by default,
/// bounce only when the user's gesture carried momentum. Values are response (s) / damping ratio.
enum Motion {
    static let open    = Animation.spring(response: 0.42, dampingFraction: 0.86)   // island grows: a breath of overshoot
    static let close   = Animation.spring(response: 0.36, dampingFraction: 1.0)    // settles, never bounces shut
    static let lean    = Animation.spring(response: 0.32, dampingFraction: 0.9)    // hover swell
    static let content = Animation.spring(response: 0.34, dampingFraction: 1.0)    // content materializes with the shape
    static let page    = Animation.spring(response: 0.36, dampingFraction: 1.0)    // tab/page change by tap
    static let fling   = Animation.spring(response: 0.36, dampingFraction: 0.8)    // page change by swipe: momentum earns bounce
    static let hop     = Animation.spring(response: 0.28, dampingFraction: 0.55)   // Rakun's little jumps
    static let settle  = Animation.spring(response: 0.4, dampingFraction: 0.7)

    /// Rubber band past a boundary (Apple's formula): the further you pull, the less it follows.
    static func rubber(_ x: CGFloat, _ dim: CGFloat, _ c: CGFloat = 0.55) -> CGFloat {
        (x * dim * c) / (dim + c * abs(x))
    }
}

extension View {
    /// Large numbers: tighter tracking as type grows (Apple UI typography).
    func displayTracking() -> some View { tracking(-0.8) }
}

/// Glass "materialize": blur + scale + opacity together, anchored to the top (where the notch is).
struct Materialize: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        content.blur(radius: on ? 0 : 8).scaleEffect(on ? 1 : 0.94, anchor: .top).opacity(on ? 1 : 0)
    }
}
extension AnyTransition {
    static var materialize: AnyTransition {
        .asymmetric(insertion: .modifier(active: Materialize(on: false), identity: Materialize(on: true)),
                    removal: .opacity.animation(.easeOut(duration: 0.12)))   // old content leaves fast, never overlaps
    }
}

/// Skins are recolors of the glass, done in code: hue turn + saturation + a tint multiply.
/// Locked until the level in ProgressState.skins; Digdaya (max level) is warm gold glass.
enum Skin: String, CaseIterable, Identifiable {
    case classic = "Classic", nebula = "Nebula", bara = "Bara", giok = "Giok", mawar = "Mawar", salju = "Salju", digdaya = "Digdaya"
    var id: String { rawValue }
    var hue: Double { [0, 38, 150, -95, 95, 0, 165][index] }
    var saturation: Double { [1, 1.25, 1.35, 1.2, 1.2, 0.15, 0.55][index] }
    var tint: Color { [Color.white, .white, Color(hex: 0xFFE2D2), Color(hex: 0xE4FFF0), Color(hex: 0xFFE6EF), Color(hex: 0xF7FAFF), Color(hex: 0xF6D2A2)][index] }
    var level: Int { self == .classic ? 1 : self == .digdaya ? ProgressState.maxLevel : ProgressState.skins.first { $0.name == rawValue }?.level ?? 99 }
    private var index: Int { Self.allCases.firstIndex(of: self)! }
}

extension View {
    func skin(_ k: Skin) -> some View {
        hueRotation(.degrees(k.hue)).saturation(k.saturation).colorMultiply(k.tint)
    }
}
