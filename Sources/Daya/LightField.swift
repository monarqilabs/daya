import SwiftUI
import simd

/// Procedural light for cards: domain-warped fBm noise bends several colored lights and an aurora band,
/// summed in linear light and filmic tone-mapped so hot cores bloom toward white but keep their hue.
/// Rendered once per (size, palette, source) on the CPU at point resolution, cached; no per-frame cost.
enum LightField {
    private static var cache: [String: CGImage] = [:]

    @MainActor static func image(_ size: CGSize, _ l: Light, _ src: UnitPoint, seed: UInt32) -> CGImage? {
        // SwiftUI can measure with infinite/NaN proposals during window sizing: never trap on Int(inf).
        guard size.width.isFinite, size.height.isFinite, size.width < 4000, size.height < 4000 else { return nil }
        let w = max(Int(size.width.rounded()), 8), h = max(Int(size.height.rounded()), 8)
        let key = "\(w)x\(h)-\(l.id)-\(src.x),\(src.y)-\(seed)"
        if let c = cache[key] { return c }
        let img = render(w, h, l, SIMD2(Float(src.x), Float(src.y)), seed)
        if cache.count > 64 { cache.removeAll() }
        cache[key] = img
        return img
    }

    // MARK: noise

    private static func hash(_ p: SIMD2<Float>, _ s: Float) -> Float {
        let d = simd_dot(p, SIMD2(127.1, 311.7)) + s * 74.7
        let x = sin(d) * 43758.5453
        return x - floor(x)
    }
    private static func noise(_ p: SIMD2<Float>, _ s: Float) -> Float {
        let i = floor(p), f = p - i, u = f * f * (3 - 2 * f)
        let a = hash(i, s), b = hash(i + SIMD2(1, 0), s), c = hash(i + SIMD2(0, 1), s), d = hash(i + SIMD2(1, 1), s)
        return simd_mix(simd_mix(a, b, u.x), simd_mix(c, d, u.x), u.y)
    }
    private static func fbm(_ p0: SIMD2<Float>, _ s: Float) -> Float {
        var p = p0, a: Float = 0.5, v: Float = 0
        for _ in 0..<4 { v += a * noise(p, s); p = SIMD2(1.6 * p.x - 1.2 * p.y, 1.2 * p.x + 1.6 * p.y); a *= 0.5 }
        return v
    }

    // MARK: render

    private static func lin(_ c: Color) -> SIMD3<Float> {
        let n = NSColor(c).usingColorSpace(.sRGB) ?? .white
        func f(_ v: CGFloat) -> Float { let x = Float(v); return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        return SIMD3(f(n.redComponent), f(n.greenComponent), f(n.blueComponent))
    }

    private static func render(_ w: Int, _ h: Int, _ l: Light, _ src: SIMD2<Float>, _ seed: UInt32) -> CGImage? {
        let core = lin(l.core), mid = lin(l.mid), edge = lin(l.edge), acc = lin(l.accent)
        let s = Float(seed % 97) * 1.37
        let aspect = Float(w) / Float(h)
        // Lights: hot core at the source, body around it, accent pushed sideways, falloff hue drifting inward.
        let toC = SIMD2<Float>(0.5, 0.5) - src
        let side = SIMD2<Float>(-toC.y, toC.x)
        let lights: [(SIMD2<Float>, SIMD3<Float>, Float, Float)] = [   // pos, color, radius, power
            (src, core, 0.12, 1.5),
            (src + toC * 0.10, mid, 0.34, 0.95),
            (src + toC * 0.28 + side * 0.5, acc, 0.38, 0.6),
            (src + toC * 0.5 - side * 0.3, edge, 0.58, 0.55),
        ]
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let base = SIMD3<Float>(0.0030, 0.0033, 0.0045)
        for y in 0..<h {
            for x in 0..<w {
                let uv = SIMD2(Float(x) / Float(w - 1), Float(y) / Float(h - 1))
                // two-step domain warp: light reads as fluid, never a plain radial blob
                let p = SIMD2(uv.x * aspect, uv.y) * 1.25
                let q = SIMD2(fbm(p, s), fbm(p + SIMD2(5.2, 1.3), s))
                let r = SIMD2(fbm(p + 3.5 * q + SIMD2(1.7, 9.2), s), fbm(p + 3.5 * q + SIMD2(8.3, 2.8), s))
                let wuv = uv + (r - 0.5) * 0.14   // low frequency, small amplitude: silk, not smoke
                var c = base
                for (pos, col, rad, pw) in lights {
                    var d = wuv - pos; d.x *= aspect
                    let k = simd_length_squared(d) / (rad * rad)
                    c += col * (pw * exp(-k * 1.6))
                }
                // aurora band: a warped arc through the light, hue sliding mid > accent > edge along it
                let along = simd_dot(wuv - src, simd_normalize(side + 1e-4))
                let across = simd_dot(wuv - src, simd_normalize(toC + 1e-4)) - 0.18 - 0.12 * sin(along * 5 + r.x * 6)
                let band = exp(-across * across / 0.004) * exp(-along * along * 2.5)
                let t = simd_clamp(along * 1.4 + 0.5, 0, 1)
                c += simd_mix(simd_mix(mid, acc, SIMD3(repeating: t)), edge, SIMD3(repeating: t * t)) * (band * 0.55)
                // far-side falloff to black
                let far = simd_length(uv - src) / 1.2
                c *= max(0.04, 1 - far * far * 1.3)   // keep a dark field for text
                // filmic tone map (ACES fit) + sRGB encode + tiny dither
                let tm = (c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14)
                let dither = (hash(SIMD2(Float(x), Float(y)), s + 3) - 0.5) / 255
                let i = (y * w + x) * 4
                for ch in 0..<3 {
                    let v = simd_clamp(tm[ch], 0, 1)
                    let e = v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055
                    px[i + ch] = UInt8(simd_clamp(e + dither, 0, 1) * 255)
                }
                px[i + 3] = 255
            }
        }
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        return ctx.makeImage()
    }
}
