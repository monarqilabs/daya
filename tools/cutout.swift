// Remove white background with on-device Vision; writes RGBA PNG next to input as <name>.cut.png
// Usage: swift cutout.swift <image>...
import Vision
import CoreImage
import Foundation

let ctx = CIContext()
for path in CommandLine.arguments.dropFirst() {
    let url = URL(fileURLWithPath: path)
    guard let img = CIImage(contentsOf: url) else { print("skip \(path)"); continue }
    let req = VNGenerateForegroundInstanceMaskRequest()
    let h = VNImageRequestHandler(ciImage: img)
    do {
        try h.perform([req])
        guard let r = req.results?.first else { print("no subject \(path)"); continue }
        let buf = try r.generateMaskedImage(ofInstances: r.allInstances, from: h, croppedToInstancesExtent: false)
        let out = url.deletingPathExtension().appendingPathExtension("cut.png")
        try ctx.writePNGRepresentation(of: CIImage(cvPixelBuffer: buf), to: out, format: .RGBA8,
                                       colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
        print("ok \(out.lastPathComponent)")
    } catch { print("fail \(path): \(error)") }
}
