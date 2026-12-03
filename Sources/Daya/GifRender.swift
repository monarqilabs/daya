#if DEBUG
import AppKit
import ImageIO

/// `--render-gif <clip> <out.gif>`: headless clip render, composited like Pet (bottom-center anchor, 70 ms crossfade, offsets).
/// GIF delays are whole centiseconds, so 60 fps is impossible: output is 50 fps (2 cs).
@MainActor
enum GifRender {
    static func render(clip name: String, to path: String) -> Int32 {
        let F = Frames.shared, c = F.clip(name)
        let frames = name == "turn" ? Pet.turnFrames(toRight: true) : c.frames
        guard !frames.isEmpty, F.image(frames[0]) != nil else { fputs("no such clip: \(name)\n", stderr); return 1 }
        let n = frames.count, fade = min(Pet.crossfade, (name == "walk" ? 0.45 : 0.8) / c.fps)
        let off: (Int) -> CGPoint = { $0 < c.offsets.count ? CGPoint(x: c.offsets[$0][0], y: c.offsets[$0][1]) : .zero }
        let w = frames.compactMap { F.sizes[$0]?.width }.max() ?? 120, h = frames.compactMap { F.sizes[$0]?.height }.max() ?? 110
        let pad: CGFloat = 10, W = w + 2 * pad, H = h + 2 * pad
        let dt = 0.02, total = 2 * Double(n) / c.fps, steps = Int((total / dt).rounded())
        try? FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent.isEmpty ? "." : (path as NSString).deletingLastPathComponent,
                                                 withIntermediateDirectories: true)
        for k in [1, 240 / H] {   // second pass (240 px high) only if the first is >= 2 MB
            let pw = Int((W * k).rounded()), ph = Int((H * k).rounded())
            guard let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "com.compuserve.gif" as CFString, steps, nil) else { return 1 }
            CGImageDestinationSetProperties(dest, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
            for s in 0..<steps {
                let t = Double(s) * dt, i = Int(t * c.fps) % n, since = t - Double(Int(t * c.fps)) / c.fps
                guard let ctx = CGContext(data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 1 }
                ctx.scaleBy(x: k, y: k); ctx.interpolationQuality = .high
                ctx.setFillColor(CGColor(red: 11 / 255, green: 12 / 255, blue: 16 / 255, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
                ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 3, color: CGColor(gray: 0, alpha: 0.25))
                func draw(_ j: Int, _ alpha: CGFloat) {
                    guard let img = F.image(frames[j]), let sz = F.sizes[frames[j]] else { return }
                    let o = off(j)
                    ctx.setAlpha(alpha)
                    ctx.draw(img, in: CGRect(x: W / 2 - sz.width / 2 + o.x, y: pad + o.y, width: sz.width, height: sz.height))
                }
                draw(i, 1)
                if s > 0, since < fade { draw((i + n - 1) % n, CGFloat(1 - since / fade)) }
                CGImageDestinationAddImage(dest, ctx.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: dt]] as CFDictionary)
            }
            guard CGImageDestinationFinalize(dest) else { return 1 }
            if ((try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0) < 2_000_000 { break }
        }
        let sz = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
        print("\(path): \(sz) bytes, \(steps) frames")
        return sz < 2_000_000 ? 0 : 2
    }
}
#endif
