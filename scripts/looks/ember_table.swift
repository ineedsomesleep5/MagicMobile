// Paints Ember's table, its seam and its candle from our own painting of the room (docs/LOOK_SOURCES.md):
//   swiftc -O scripts/looks/ember_table.swift -o /tmp/ember && /tmp/ember <folder with night-clean.png and candlecut.png> <out folder>
// The light plan is the design's (engine.js, "the night Tavern"): a fire far away, moonlight on their half, a candle on yours, dark corners.
import AppKit
import CoreGraphics

let from = CommandLine.arguments[1], out = CommandLine.arguments[2]
func load(_ name: String) -> CGImage { NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: "\(from)/\(name)")))!.cgImage! }
func bytes(_ image: CGImage, _ w: Int, _ h: Int, in rect: CGRect) -> [UInt8] {
    var data = [UInt8](repeating: 0, count: w * h * 4)
    data.withUnsafeMutableBytes { let c = CGContext(data: $0.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.interpolationQuality = .high; c.draw(image, in: rect) }
    return data
}
func save(_ data: [UInt8], _ w: Int, _ h: Int, _ name: String, jpeg: Double? = nil) {
    var data = data
    let image = data.withUnsafeMutableBytes { CGContext(data: $0.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()! }
    let rep = NSBitmapImageRep(cgImage: image)
    try! (jpeg.map { rep.representation(using: .jpeg, properties: [.compressionFactor: $0]) } ?? rep.representation(using: .png, properties: [:]))!!.write(to: URL(fileURLWithPath: "\(out)/\(name)"))
}
func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
func mix(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }

// MARK: The table, 390 by 844 points
do {
    let w = 854, h = 1848, k = Double(w) / 390, art = load("night-clean.png")
    let wide = 417.0 * k, tall = wide * Double(art.height) / Double(art.width)
    var data = bytes(art, w, h, in: CGRect(x: (Double(w) - wide) / 2, y: 0, width: wide, height: tall))
    let glows: [(x: Double, y: Double, r: Double, color: [Double], a: Double, p: Double)] = [
        (206, 66, 84, [1, 0.42, 0.12], 0.3, 1.6), (26, 640, 230, [1, 0.36, 0.08], 0.2, 1.5), (340, 170, 190, [0.14, 0.6, 0.9], 0.13, 1.5)]
    for y in 0..<h { for x in 0..<w {
        let px = (Double(x) + 0.5) / k, py = (Double(y) + 0.5) / k, at = (y * w + x) * 4
        let dx = (px - 195) / 422 * 1.5, dy = (py - 422) / 422 * 0.95, dark = 1 - 0.6 * smooth(0.25, 1.35, dx * dx + dy * dy)
        for c in 0..<3 {
            var v = Double(data[at + c]) / 255
            for g in glows { v += g.color[c] * g.a * pow(max(0, 1 - hypot(px - g.x, py - g.y) / g.r), g.p) }
            data[at + c] = UInt8(min(255, max(0, v * dark * 255)))
        }
        data[at + 3] = 255
    } }
    save(data, w, h, "ember-table.jpg", jpeg: 0.84)
    print("table brightness", Double((0..<w * h).reduce(0) { $0 + Int(data[$1 * 4]) * 3 + Int(data[$1 * 4 + 1]) * 6 + Int(data[$1 * 4 + 2]) }) / Double(w * h * 10))
}

// MARK: The seam, 430 by 110 points, three moments of it
func hash(_ x: Double, _ y: Double) -> Double { let s = sin(x * 127.1 + y * 311.7) * 43758.5453; return s - floor(s) }
func noise(_ x: Double, _ y: Double) -> Double {
    let i = floor(x), j = floor(y); var f = x - i, g = y - j
    f = f * f * (3 - 2 * f); g = g * g * (3 - 2 * g)
    return mix(mix(hash(i, j), hash(i + 1, j), f), mix(hash(i, j + 1), hash(i + 1, j + 1), f), g)
}
func fbm(_ x: Double, _ y: Double) -> Double { var (x, y, a, s) = (x, y, 0.5, 0.0); for _ in 0..<4 { s += a * noise(x, y); x = x * 2.03 + 17; y = y * 2.03 + 17; a *= 0.5 }; return s }
for (index, t) in [0.0, 1.3, 2.6].enumerated() {
    let scale = 2.0, w = Int(430 * scale), h = Int(110 * scale)
    var light = [Double](repeating: 0, count: w * h * 3)
    for y in 0..<h { for x in 0..<w {
        let px = (Double(x) + 0.5) / Double(w) * 2 - 1, py = ((Double(y) + 0.5) / scale - 55) / 31
        guard abs(py) < 1 else { continue }
        let q = px * 3, line = py + (fbm(q * 2.2, 1) - 0.5) * 0.75 + (noise(q * 9, t * 1.7) - 0.5) * 0.16, d = abs(line), g = px * 0.5 + 0.5
        let a1 = smooth(0.16, 0.56, g), a2 = smooth(0.52, 0.86, g)
        let warm = [1, 0.42, 0.1], rose = [1, 0.2, 0.62], ice = [0.16, 0.84, 1.0], white = [1, 0.95, 0.88]
        let f = 0.75 + 0.5 * fbm(q * 3 - t * 0.8, t * 1.3), core = smooth(0.085, 0.01, d), glow = exp(-d * 6.5) * 0.75 * f
        let a = (core * 0.95 + glow * 1.1) * smooth(1, 0.55, abs(py))
        for c in 0..<3 { light[(y * w + x) * 3 + c] = mix(mix(mix(warm[c], rose[c], a1), ice[c], a2), white[c], pow(core, 3) * 0.6) * a }
    } }
    // Its light spills over, as the design's whole picture does.
    func blurred(_ source: [Double], _ radius: Int) -> [Double] {
        var now = source
        for _ in 0..<2 { for down in [false, true] {
            var next = now
            let lines = down ? w : h, length = down ? h : w
            for line in 0..<lines { for c in 0..<3 {
                func at(_ i: Int) -> Int { (down ? i * w + line : line * w + i) * 3 + c }
                var sum = 0.0
                for i in -radius..<length { if i + radius < length { sum += now[at(i + radius)] }; if i - radius - 1 >= 0 { sum -= now[at(i - radius - 1)] }; if i >= 0 { next[at(i)] = sum / Double(2 * radius + 1) } }
            } }
            now = next
        } }
        return now
    }
    let near = blurred(light, 7), far = blurred(light, 22)
    var data = [UInt8](repeating: 0, count: w * h * 4)
    for i in 0..<w * h {
        let edge = smooth(0, 0.12, min(Double(i / w), Double(h - 1 - i / w)) / Double(h))
        let v = (0..<3).map { min(1, light[i * 3 + $0] + near[i * 3 + $0] * 0.42 + far[i * 3 + $0] * 0.5 * edge) }, a = v.max()!
        for c in 0..<3 { data[i * 4 + c] = UInt8(v[c] * 255) }
        data[i * 4 + 3] = UInt8(a * 255)
    }
    save(data, w, h, "ember-seam-\(index + 1).png")
}
do { let w = 138, h = 312, candle = load("candlecut.png"); save(bytes(candle, w, h, in: CGRect(x: 0, y: 0, width: w, height: h)), w, h, "ember-candle.png") }
