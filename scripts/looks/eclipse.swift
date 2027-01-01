// The Observatory's eclipse without its planets and their orbits, for the page a rank, an award or a reward gets: on the result's
// painting the orbits run where that page has its words. Each stretch they cross is filled with a clean stretch of the same corona,
// mirrored at the seam, so the flares go on through it.
//   swift scripts/looks/eclipse.swift <observatory-corona@3x.jpg> <observatory-eclipse@3x.jpg>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil)!, picture = CGImageSourceCreateImageAtIndex(source, 0, nil)!
let w = picture.width, h = picture.height, space = CGColorSpace(name: CGColorSpace.sRGB)!
var pixels = [UInt8](repeating: 0, count: w * h * 4)
CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    .draw(picture, in: CGRect(x: 0, y: 0, width: w, height: h))

// The disc on the painting, and how much of the corona is kept round it.
let middle = (x: 577.0, y: 651.0), radius = 311.0, side = 940
func at(_ degrees: Double, _ r: Double) -> SIMD3<Double> {
    let x = min(max(middle.x + r * cos(degrees * .pi / 180), 0), Double(w) - 1.001), y = min(max(middle.y + r * sin(degrees * .pi / 180), 0), Double(h) - 1.001)
    let i = Int(x), j = Int(y), u = x - Double(i), v = y - Double(j)
    func p(_ a: Int, _ b: Int) -> SIMD3<Double> { let k = (b * w + a) * 4; return SIMD3(Double(pixels[k]), Double(pixels[k + 1]), Double(pixels[k + 2])) }
    return (p(i, j) * (1 - u) + p(i + 1, j) * u) * (1 - v) + (p(i, j + 1) * (1 - u) + p(i + 1, j + 1) * u) * v
}
func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = min(max((x - a) / (b - a), 0), 1); return t * t * (3 - 2 * t) }
/// A stretch from `from` to `to` (clockwise from the right, in degrees), and the clean angle that stands in for one of its own.
struct Patch { let from, to: Double, clean: (Double) -> Double; var beyond = 0.0 }
let patches = [
    Patch(from: 307, to: 364, clean: { 614 - $0 }), Patch(from: 363, to: 373, clean: { 746 - $0 }),
    Patch(from: 24, to: 41, clean: { 48 - $0 }), Patch(from: 40, to: 82, clean: { $0 + 83 }), Patch(from: 81, to: 123, clean: { 245 - $0 }),
    Patch(from: 166, to: 197, clean: { 332 - $0 }), Patch(from: 225, to: 251, clean: { 502 - $0 }, beyond: 1.18),
]
var out = [UInt8](repeating: 255, count: side * side * 4)
for row in 0..<side {
    for column in 0..<side {
        let x = Double(column) - Double(side) / 2 + 0.5, y = Double(row) - Double(side) / 2 + 0.5, r = (x * x + y * y).squareRoot()
        var angle = atan2(y, x) * 180 / .pi; if angle < 0 { angle += 360 }
        var colour = at(angle, r)
        if r > radius * 0.93 {
            for patch in patches {
                for turn in [angle, angle + 360] where turn > patch.from - 4 && turn < patch.to + 4 {
                    let share = smooth(patch.from - 4, patch.from + 3, turn) * (1 - smooth(patch.to - 3, patch.to + 4, turn)) * smooth(radius * max(0.93, patch.beyond), radius * max(0.96, patch.beyond + 0.2), r)
                    colour = colour * (1 - share) + at(patch.clean(turn), r) * share
                }
            }
        }
        let k = (row * side + column) * 4
        for c in 0..<3 { out[k + c] = UInt8(min(max(colour[c].rounded(), 0), 255)) }
    }
}
let made = CGContext(data: &out, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.makeImage()!
let file = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[2]) as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(file, made, [kCGImageDestinationLossyCompressionQuality: 0.84] as CFDictionary)
print(CGImageDestinationFinalize(file) ? "written" : "failed")
