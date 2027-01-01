import CoreGraphics
import CoreImage
import CoreText
import Foundation
import SwiftUI

/// The booster pouch's shape and painting, ported from the web's draft/Pack3D.ts (Caleb, 2026-12-03: "nice 3d ... and nice
/// ripping animation"; no card art on the packs). Everything is painted with Core Graphics, so no image ships: each face
/// three times, as colour (the theme's foil with marbled light, pressed lettering, the emblem ring, the mark, the dotted tear
/// line and the heat seals cut in a zigzag), surface (R thin film, G roughness, B metalness) and height (turned into a normal
/// map). Nothing here uses UIKit, so a Mac script can render the packs offscreen for review.

/// One pack: its title and count in pressed lettering, its look's foil and emblem.
struct PackSpec: Hashable, Sendable {
    let look: String
    let title: String
    let count: String?

    var colors: (String, String) { PackFoil.colors[look] ?? PackFoil.colors["everything"]! }
    /// The look's emblem (PackEmblems), filled in a 512-unit box.
    var emblem: String { PackEmblems.path(look) }
    /// The roll pack runs through the rainbow.
    var prism: Bool { look == "roll" }
    /// The commander pack's seals are gold.
    var gold: Bool { look == "commander" }
}

/// Each look's foil (deep colour, the light that marbles through it), as the web's BoosterPack.tsx FOIL.
enum PackFoil {
    static let colors: [String: (String, String)] = [
        "creatures": ("#3d7a45", "#bfe08e"), "interaction": ("#2d5c9c", "#a4cdff"), "ramp": ("#2c7a5a", "#a6e8c4"),
        "cardDraw": ("#4a46a6", "#bcb8ff"), "voltron": ("#4f5663", "#c9d0da"), "graveyard": ("#5a3378", "#cfaaee"),
        "spells": ("#a8432b", "#ffb98a"), "artifacts": ("#4a463f", "#a89b85"), "lands": ("#7a5a32", "#ecc995"),
        "everything": ("#7d4290", "#ffd88a"), "commander": ("#9a6a22", "#ffe3a3"), "roll": ("#5c6684", "#dff6ff"),
    ]
}

/// The pouch in pack units: `seal` is each heat seal's share of the height, `tear` the line the top tears along (v, 0 bottom).
enum PackPouch {
    static let width: Float = 1
    static let height: Float = 1.62
    static let seal: Float = 0.056
    static let tear: Float = 0.905
    static let columns = 96
    static let bodyRows = 96
    static let stripRows = 12

    static func clamp(_ x: Float, _ a: Float, _ b: Float) -> Float { min(b, max(a, x)) }
    static func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = clamp((x - a) / (b - a), 0, 1)
        return t * t * (3 - 2 * t)
    }
    static func ease(_ t: Double) -> Double { 1 - pow(1 - min(1, max(0, t)), 3) }

    /// The jagged line the pack tears along, as v for each u across.
    static func tearV(_ u: Float) -> Float { tear + 0.004 * sin(u * 83) + 0.0025 * sin(u * 29 + 1.3) }
    /// 1 in the puffed body, 0 on the flat seals.
    static func filled(_ v: Float) -> Float { smooth(seal, seal + 0.1, v) * smooth(seal, seal + 0.1, 1 - v) }
    /// How far the pouch puffs out at (u, v): flat at the seals and the side edges, full in the middle, softly crinkled.
    static func bulge(_ u: Float, _ v: Float) -> Float {
        let across = pow(max(0, 1 - pow(abs(2 * u - 1), 2.6)), 0.45)
        let body = filled(v)
        let wrinkle = 0.0016 * sin(u * 31 + v * 9) * sin(v * 21 + u * 4) * body
        let sealed: Float = v < seal || v > 1 - seal ? 0.0016 * sin(u * 11 + (v > 0.5 ? 1.7 : 0)) : 0
        return 0.072 * across * body + wrinkle + sealed
    }
    /// The puffed body draws its sides in a little; the flat seals keep their full width.
    static func pinch(_ v: Float) -> Float { 1 - 0.034 * filled(v) }
}

/// A face's three paintings: colour (its alpha cuts the seals' zigzag and the notches), surface and normals.
struct PackFaceMaps: @unchecked Sendable {
    let color: CGImage
    let surface: CGImage
    let normal: CGImage
}

/// A pack's painted front and back.
final class PackArt: @unchecked Sendable {
    let face: PackFaceMaps
    let back: PackFaceMaps

    init(face: PackFaceMaps, back: PackFaceMaps) {
        self.face = face
        self.back = back
    }
}

/// Painted packs, kept: the pack you choose is the one you then tear, and themes come round again.
final class PackArtCache: @unchecked Sendable {
    static let shared = PackArtCache()
    private let cache = NSCache<NSString, PackArt>()

    private init() { cache.countLimit = 8 }

    /// Paints what is missing, several packs at once. Call off the main thread.
    func arts(for specs: [PackSpec]) -> [PackArt] {
        var out = [PackArt?](repeating: nil, count: specs.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: specs.count) { index in
            let spec = specs[index]
            let key = "\(PackPaint.lettering ?? "")|\(spec.look)|\(spec.title)|\(spec.count ?? "")" as NSString
            let art = cache.object(forKey: key) ?? {
                let made = PackPaint.art(spec)
                cache.setObject(made, forKey: key)
                return made
            }()
            lock.lock()
            out[index] = art
            lock.unlock()
        }
        return out.map { $0! }
    }
}

enum PackPaint {
    enum Layer { case color, surface, height }

    /// Canvas size of the front; the back is painted at half size, the surface maps at half resolution.
    static let textureWidth: CGFloat = 640
    static let textureHeight: CGFloat = (640 * 1.62).rounded()

    static func art(_ spec: PackSpec) -> PackArt {
        let w = textureWidth, h = textureHeight
        func maps(width: CGFloat, height: CGFloat, strength: CGFloat, draw: (PackCanvas, Layer) -> Void) -> PackFaceMaps {
            let color = PackCanvas(width: width, height: height, scale: 1)
            draw(color, .color)
            let surface = PackCanvas(width: width, height: height, scale: 0.5)
            draw(surface, .surface)
            let bump = PackCanvas(width: width, height: height, scale: 1)
            draw(bump, .height)
            return PackFaceMaps(color: color.image(), surface: surface.image(), normal: bump.normalMap(strength: strength))
        }
        let face = maps(width: w, height: h, strength: 3.2) { canvas, layer in drawFace(canvas, spec, layer) }
        let back = maps(width: w / 2, height: h / 2, strength: 1.6) { canvas, layer in drawBack(canvas, spec, layer) }
        return PackArt(face: face, back: back)
    }

    // MARK: Colours

    static func rgb(_ hex: String) -> (Int, Int, Int) {
        let digits = Array(hex.dropFirst())
        func pair(_ i: Int) -> Int { Int(String(digits[i..<i + 2]), radix: 16) ?? 0 }
        return (pair(0), pair(2), pair(4))
    }

    static func mix(_ a: String, _ b: String, _ t: Double) -> String {
        let x = rgb(a), y = rgb(b)
        func part(_ c: Int, _ d: Int) -> String {
            let value = Int((Double(c) + Double(d - c) * t).rounded(.toNearestOrAwayFromZero))
            return String(format: "%02x", min(255, max(0, value)))
        }
        return "#" + part(x.0, y.0) + part(x.1, y.1) + part(x.2, y.2)
    }

    static func color(_ hex: String, _ alpha: CGFloat = 1) -> CGColor {
        let c = rgb(hex)
        return CGColor(srgbRed: CGFloat(c.0) / 255, green: CGFloat(c.1) / 255, blue: CGFloat(c.2) / 255, alpha: alpha)
    }

    static func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat) -> CGColor {
        CGColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
    }

    /// Surface: R thin film, G roughness, B metalness.
    static func surface(_ film: CGFloat, _ rough: CGFloat, _ metal: CGFloat) -> CGColor {
        CGColor(srgbRed: (film * 255).rounded() / 255, green: (rough * 255).rounded() / 255, blue: (metal * 255).rounded() / 255, alpha: 1)
    }

    static func grey(_ h: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: h / 255, green: h / 255, blue: h / 255, alpha: a) }

    static func ink(_ spec: PackSpec) -> CGColor { color(spec.gold ? "#fff3d2" : "#f4e8d0") }

    /// A small seeded random (the web's), so a pack's marbling and crinkles come out the same every time.
    static func seeded(_ text: String) -> () -> CGFloat {
        var s: UInt32 = 2_166_136_261
        for scalar in text.unicodeScalars {
            let unit = String(scalar).utf16.first ?? 0
            s = (s ^ UInt32(unit)) &* 16_777_619
        }
        return {
            s = (s ^ (s >> 15)) &* 2_246_822_507
            s = (s ^ (s >> 13)) &* 3_266_489_909
            s ^= s >> 16
            return CGFloat(Double(s) / 4_294_967_296)
        }
    }

    // MARK: Type

    /// The face a pack's name is pressed in: a look's own title face, or nil for the old serif. Set with the look (LookSkin.use).
    nonisolated(unsafe) static var lettering: String?

    static func serif(_ size: CGFloat) -> CTFont {
        if let lettering {
            let font = CTFontCreateWithName(lettering as CFString, size, nil)
            if CTFontCopyPostScriptName(font) as String == lettering { return font }
        }
        let font = CTFontCreateWithName("IowanOldStyle-Bold" as CFString, size, nil)
        return CTFontCopyPostScriptName(font) as String == "IowanOldStyle-Bold" ? font : CTFontCreateWithName("Georgia-Bold" as CFString, size, nil)
    }

    static func sans(_ size: CGFloat) -> CTFont {
        let base = CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
        let traits = [kCTFontWeightTrait as String: 0.3] as CFDictionary
        let descriptor = CTFontDescriptorCreateCopyWithAttributes(CTFontCopyFontDescriptor(base), [kCTFontTraitsAttribute as String: traits] as CFDictionary)
        return CTFontCreateWithFontDescriptor(descriptor, size, nil)
    }

    // MARK: The foil

    /// The pack's colour with broad marbled light wandering down it (a prism pack runs through the rainbow).
    static func foil(_ c: PackCanvas, _ spec: PackSpec, _ layer: Layer, _ w: CGFloat, _ h: CGFloat, _ rand: () -> CGFloat) {
        let (a, b) = spec.colors
        let ctx = c.ctx
        switch layer {
        case .surface:
            ctx.setFillColor(spec.prism ? surface(1, 0.2, 0.9) : surface(0.55, 0.3, 0.86))
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            // Rougher and smoother patches, so the highlights break up like real foil.
            c.layer(blur: (w * 0.04).rounded()) { l in
                for _ in 0..<14 {
                    l.ctx.setFillColor(spec.prism ? surface(1, 0.14 + rand() * 0.16, 0.9) : surface(0.55, 0.2 + rand() * 0.2, 0.86))
                    let x = rand() * w, y = rand() * h, rx = w * (0.08 + rand() * 0.18), ry = w * (0.05 + rand() * 0.12), turn = rand() * 3
                    l.ellipse(x, y, rx, ry, turn)
                    l.ctx.fillPath()
                }
            }
        case .height:
            ctx.setFillColor(grey(128))
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            // Soft crinkles all over, and the creases a puffed pouch makes where it is pinched into its seals.
            c.layer(blur: (w * 0.022).rounded()) { l in
                l.ctx.setLineCap(.round)
                for _ in 0..<26 {
                    l.ctx.setStrokeColor(grey(rand() < 0.5 ? 255 : 0, 0.07 + rand() * 0.05))
                    l.ctx.setLineWidth(w * (0.03 + rand() * 0.06))
                    let x = rand() * w, y = rand() * h, length = w * (0.15 + rand() * 0.35), angle = rand() * .pi
                    l.line(x, y, x + cos(angle) * length, y + sin(angle) * length)
                }
            }
            c.layer(blur: max(1, (w * 0.004).rounded())) { l in
                l.ctx.setLineCap(.round)
                let sy = CGFloat(PackPouch.seal) * h
                for (cx, cy, dir, down) in [(0, sy, 1, 1), (w, sy, -1, 1), (0, h - sy, 1, -1), (w, h - sy, -1, -1)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
                    for i in 0..<4 {
                        let angle = (0.25 + CGFloat(i) * 0.22 + rand() * 0.1) * down, length = w * (0.08 + rand() * 0.14)
                        let x1 = cx + dir * cos(angle) * length, y1 = cy + sin(angle) * length
                        l.ctx.setLineWidth(w * 0.008)
                        l.ctx.setStrokeColor(grey(255, 0.32))
                        l.line(cx, cy, x1, y1)
                        l.ctx.setLineWidth(w * 0.006)
                        l.ctx.setStrokeColor(grey(0, 0.28))
                        l.line(cx, cy + 3 * down, x1, y1 + 3 * down)
                    }
                }
                // Short wrinkles running in from the side edges.
                var y = sy + h * 0.05
                while y < h - sy - h * 0.03 {
                    for (cx, dir) in [(0, 1), (w, -1)] as [(CGFloat, CGFloat)] {
                        let length = w * (0.03 + rand() * 0.06)
                        l.ctx.setLineWidth(w * 0.006)
                        l.ctx.setStrokeColor(grey(rand() < 0.5 ? 255 : 0, 0.22))
                        l.line(cx, y, cx + dir * length, y + (rand() - 0.5) * h * 0.02)
                    }
                    y += h * (0.05 + rand() * 0.05)
                }
            }
        case .color:
            ctx.saveGState()
            ctx.addRect(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.clip()
            let gradient = CGGradient(colorsSpace: PackCanvas.space,
                                      colors: [color(mix(a, b, 0.5)), color(a), color(mix(a, "#000000", 0.3))] as CFArray,
                                      locations: [0, 0.55, 1])!
            ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: w * 0.45, y: h), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            ctx.restoreGState()
            // Broad ribbons of light that swing across the pack as they fall, blurred into a soft marble.
            c.layer(blur: (w * 0.07).rounded()) { l in
                l.ctx.setLineCap(.round)
                let bands = spec.prism ? ["#7ad8ff", "#ff9ad5", "#ffe58a", "#9affc8", "#b69cff", "#7ad8ff"]
                    : [b, mix(a, "#000000", 0.4), mix(a, b, 0.55), mix(a, "#000000", 0.3), mix(b, "#ffffff", 0.25)]
                for i in 0..<(spec.prism ? 8 : 5) {
                    let alpha = spec.prism ? 0.75 : 0.35 + rand() * 0.25
                    l.ctx.setStrokeColor(color(bands[i % bands.count], alpha))
                    l.ctx.setLineWidth(w * (0.16 + rand() * 0.18))
                    let x0 = (CGFloat(i) / 5 + rand() * 0.2) * w
                    let reach = w * (0.35 + rand() * 0.3)
                    let swing = reach * (rand() < 0.5 ? -1 : 1)
                    l.ctx.move(to: CGPoint(x: x0, y: -h * 0.08))
                    l.ctx.addCurve(to: CGPoint(x: x0 + swing * 0.4, y: h * 1.08), control1: CGPoint(x: x0 + swing, y: h * 0.3),
                                   control2: CGPoint(x: x0 - swing, y: h * 0.7))
                    l.ctx.strokePath()
                }
            }
        }
    }

    /// A heat seal across the pouch: ribbed metal with a flat band where it meets the body, cut in a zigzag.
    static func seal(_ c: PackCanvas, _ spec: PackSpec, _ layer: Layer, _ w: CGFloat, _ y0: CGFloat, _ y1: CGFloat, outerTop: Bool) {
        let ctx = c.ctx
        let h = y1 - y0, band = max(3, h * 0.16), inner = outerTop ? y1 - band : y0
        let step = max(4, w / 100)
        switch layer {
        case .surface:
            ctx.setFillColor(surface(0, 0.4, 1))
            ctx.fill(CGRect(x: 0, y: y0, width: w, height: h))
        case .height:
            ctx.setFillColor(grey(128))
            ctx.fill(CGRect(x: 0, y: y0, width: w, height: h))
            c.layer(blur: 0.8) { l in
                var x: CGFloat = 0
                while x < w {
                    l.ctx.setFillColor(grey(176))
                    l.ctx.fill(CGRect(x: x, y: y0, width: step * 0.45, height: h))
                    l.ctx.setFillColor(grey(84))
                    l.ctx.fill(CGRect(x: x + step * 0.5, y: y0, width: step * 0.45, height: h))
                    x += step
                }
            }
            ctx.setFillColor(grey(150))
            ctx.fill(CGRect(x: 0, y: inner, width: w, height: band))
        case .color:
            let metal = spec.gold ? "#d9b062" : mix("#c9ccd3", spec.colors.0, 0.14)
            let gradient = CGGradient(colorsSpace: PackCanvas.space,
                                      colors: [color(mix(metal, "#ffffff", 0.35)), color(metal), color(mix(metal, "#000000", 0.25)),
                                               color(mix(metal, "#ffffff", 0.2))] as CFArray,
                                      locations: [0, 0.4, 0.7, 1])!
            ctx.saveGState()
            ctx.clip(to: CGRect(x: 0, y: y0, width: w, height: h))
            ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1), options: [])
            ctx.restoreGState()
            var x: CGFloat = 0
            while x < w {
                ctx.setFillColor(rgba(255, 255, 255, 0.12))
                ctx.fill(CGRect(x: x, y: y0, width: step * 0.4, height: h))
                ctx.setFillColor(rgba(0, 0, 0, 0.1))
                ctx.fill(CGRect(x: x + step * 0.5, y: y0, width: step * 0.4, height: h))
                x += step
            }
            ctx.setFillColor(rgba(0, 0, 0, 0.22))
            ctx.fill(CGRect(x: 0, y: inner, width: w, height: band))
            ctx.setFillColor(rgba(255, 255, 255, 0.35))
            ctx.fill(CGRect(x: 0, y: outerTop ? inner : inner + band - 1.5, width: w, height: 1.5))
            // The zigzag cut along the outer edge.
            ctx.saveGState()
            ctx.setBlendMode(.destinationOut)
            ctx.setFillColor(grey(0))
            let tooth = max(4, w / 90), depth = max(3, h * 0.12), edge = outerTop ? y0 : y1, sign: CGFloat = outerTop ? 1 : -1
            ctx.move(to: CGPoint(x: 0, y: edge))
            var tx: CGFloat = 0
            while tx <= w + tooth {
                ctx.addLine(to: CGPoint(x: tx + tooth / 2, y: edge + sign * depth))
                ctx.addLine(to: CGPoint(x: tx + tooth, y: edge))
                tx += tooth
            }
            ctx.addLine(to: CGPoint(x: w + tooth, y: edge - sign * 4))
            ctx.addLine(to: CGPoint(x: 0, y: edge - sign * 4))
            ctx.fillPath()
            ctx.restoreGState()
        }
    }

    /// Raised work: ink colour (with a soft shadow), a satin finish, or height. Height is drawn into a blurred layer.
    static func pressed(_ c: PackCanvas, _ spec: PackSpec, _ layer: Layer, _ draw: (PackCanvas, (CGFloat) -> Void) -> Void) {
        func style(_ canvas: PackCanvas, alpha: CGFloat) {
            let ctx = canvas.ctx
            switch layer {
            case .color:
                ctx.setFillColor(ink(spec))
                ctx.setStrokeColor(ink(spec))
                ctx.setAlpha(alpha)
                ctx.setShadow(offset: CGSize(width: 0, height: -1.5), blur: 3, color: rgba(0, 0, 0, 0.35))
            case .surface:
                ctx.setFillColor(surface(0.25, 0.32, 0.55))
                ctx.setStrokeColor(surface(0.25, 0.32, 0.55))
                ctx.setAlpha(1)
            case .height:
                ctx.setFillColor(grey(240))
                ctx.setStrokeColor(grey(240))
                ctx.setAlpha(1)
            }
        }
        if layer == .height {
            c.layer(blur: 1.2) { l in draw(l) { _ in style(l, alpha: 1) } }
        } else {
            c.ctx.saveGState()
            draw(c) { alpha in style(c, alpha: alpha) }
            c.ctx.restoreGState()
        }
    }

    static func sparkle(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        ctx.move(to: CGPoint(x: x, y: y - r))
        ctx.addQuadCurve(to: CGPoint(x: x + r, y: y), control: CGPoint(x: x, y: y))
        ctx.addQuadCurve(to: CGPoint(x: x, y: y + r), control: CGPoint(x: x, y: y))
        ctx.addQuadCurve(to: CGPoint(x: x - r, y: y), control: CGPoint(x: x, y: y))
        ctx.addQuadCurve(to: CGPoint(x: x, y: y - r), control: CGPoint(x: x, y: y))
        ctx.fillPath()
    }

    static func brandMark(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat) {
        let rect = CGRect(x: x, y: y, width: size, height: size)
        for path in [BrandMarkPaths.cardFrame(in: rect), BrandMarkPaths.sparkle(in: rect), BrandMarkPaths.monogram(in: rect)] {
            ctx.addPath(path.cgPath)
            ctx.fillPath()
        }
    }

    /// Letter-spaced text centred on (x, y) with its em box's middle on y, squeezed into `maxWidth` like canvas fillText.
    static func spaced(_ ctx: CGContext, _ text: String, _ x: CGFloat, _ y: CGFloat, font: CTFont, spacing: CGFloat, maxWidth: CGFloat? = nil) {
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTKernAttributeName as String): spacing,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        let advance = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        let squeeze = maxWidth.map { advance > $0 ? $0 / advance : 1 } ?? 1
        let baseline = y + (CTFontGetAscent(font) - CTFontGetDescent(font)) / 2
        ctx.saveGState()
        ctx.translateBy(x: x + spacing / 2 * squeeze, y: baseline)
        ctx.scaleBy(x: squeeze, y: 1)
        ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        ctx.textPosition = CGPoint(x: -advance / 2, y: 0)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    // MARK: Faces

    static func drawFace(_ c: PackCanvas, _ spec: PackSpec, _ layer: Layer) {
        let w = c.width, h = c.height, rand = seeded("\(spec.title)|front")
        let tear = CGFloat(PackPouch.tear), share = CGFloat(PackPouch.seal)
        let sealTop = share * h, sealBottom = h - share * h
        foil(c, spec, layer, w, h, rand)
        let x0 = w * 0.065, x1 = w - x0, y0 = (1 - tear) * h + h * 0.035, y1 = sealBottom - h * 0.03
        // The theme's emblem stands on a coin sunk into the foil inside the pressed ring (web Pack3D drawFace): darker in
        // the height map, a shade on the colour, nothing on the surface map.
        let mx = w / 2, my = h * 0.47, mr = w * 0.19, coin = mr - w * 0.028
        let coinRect = CGRect(x: mx - coin, y: my - coin, width: coin * 2, height: coin * 2)
        switch layer {
        case .height: c.layer(blur: 2) { l in l.ctx.setFillColor(grey(70)); l.ctx.fillEllipse(in: coinRect) }
        case .color:
            c.ctx.saveGState()
            c.ctx.setFillColor(rgba(0, 0, 0, 0.2))
            c.ctx.fillEllipse(in: coinRect)
            c.ctx.restoreGState()
        case .surface: break
        }
        pressed(c, spec, layer) { canvas, style in
            let ctx = canvas.ctx
            // The frame, pressed in, with a small sparkle at each corner.
            style(0.75)
            ctx.setLineWidth(w * 0.0045)
            ctx.addPath(CGPath(roundedRect: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0), cornerWidth: w * 0.014, cornerHeight: w * 0.014, transform: nil))
            ctx.strokePath()
            ctx.setLineWidth(w * 0.0018)
            ctx.addPath(CGPath(roundedRect: CGRect(x: x0 + w * 0.016, y: y0 + w * 0.016, width: x1 - x0 - w * 0.032, height: y1 - y0 - w * 0.032),
                               cornerWidth: w * 0.008, cornerHeight: w * 0.008, transform: nil))
            ctx.strokePath()
            for (x, y) in [(x0, y0), (x1, y0), (x0, y1), (x1, y1)] { sparkle(ctx, x, y, w * 0.022) }
            // The name of the game at the top.
            style(1)
            spaced(ctx, "MAGICMOBILE", w / 2, y0 + h * 0.05, font: serif((w * 0.064).rounded()), spacing: w * 0.016)
            style(layer == .color ? 0.72 : 1)
            spaced(ctx, "COMMANDER DRAFT", w / 2, y0 + h * 0.085, font: sans((w * 0.024).rounded()), spacing: w * 0.011)
            // The pressed ring, and the theme's emblem raised in it at half again the old sigil's size.
            style(0.85)
            ctx.setLineWidth(w * 0.005)
            ctx.addEllipse(in: CGRect(x: mx - mr, y: my - mr, width: mr * 2, height: mr * 2))
            ctx.strokePath()
            let ir = mr - w * 0.018
            ctx.setLineWidth(w * 0.002)
            ctx.addEllipse(in: CGRect(x: mx - ir, y: my - ir, width: ir * 2, height: ir * 2))
            ctx.strokePath()
            for angle in [0, CGFloat.pi / 2, .pi, .pi * 1.5] { sparkle(ctx, mx + cos(angle) * mr, my + sin(angle) * mr, w * 0.014) }
            let size = coin * 1.5
            ctx.saveGState()
            ctx.translateBy(x: mx - size / 2, y: my - size / 2)
            ctx.scaleBy(x: size / PackEmblems.box, y: size / PackEmblems.box)
            ctx.addPath(SVGPath.parse(spec.emblem))
            ctx.fillPath()
            ctx.restoreGState()
            // The pack's name and what is inside.
            style(1)
            spaced(ctx, spec.title.uppercased(), w / 2, h * 0.715, font: serif((w * 0.084).rounded()), spacing: w * 0.008, maxWidth: w * 0.76)
            if let count = spec.count {
                style(layer == .color ? 0.7 : 1)
                spaced(ctx, count.uppercased(), w / 2, h * 0.762, font: sans((w * 0.027).rounded()), spacing: w * 0.009)
            }
            style(0.8)
            let ms = w * 0.1
            brandMark(ctx, w / 2 - ms / 2, y1 - h * 0.02 - ms * 0.86, ms)
        }
        // Where to tear: a dotted line under the top seal.
        let ctx = c.ctx
        ctx.saveGState()
        ctx.setLineDash(phase: 0, lengths: [w * 0.014, w * 0.011])
        ctx.setLineWidth(w * 0.0035)
        ctx.setStrokeColor(layer == .color ? rgba(255, 248, 232, 0.5) : layer == .surface ? surface(0.1, 0.5, 0.5) : grey(70))
        for i in 0...64 {
            let u = CGFloat(i) / 64, y = (1 - CGFloat(PackPouch.tearV(Float(u)))) * h
            if i == 0 { ctx.move(to: CGPoint(x: u * w, y: y)) } else { ctx.addLine(to: CGPoint(x: u * w, y: y)) }
        }
        ctx.strokePath()
        ctx.restoreGState()
        seal(c, spec, layer, w, 0, sealTop, outerTop: true)
        seal(c, spec, layer, w, sealBottom, h, outerTop: false)
        // A notch cut into each side at the tear line.
        if layer == .color {
            ctx.saveGState()
            ctx.setBlendMode(.destinationOut)
            ctx.setFillColor(grey(0))
            let ny = (1 - tear) * h, n = w * 0.022
            ctx.move(to: CGPoint(x: 0, y: ny - n)); ctx.addLine(to: CGPoint(x: n * 1.1, y: ny)); ctx.addLine(to: CGPoint(x: 0, y: ny + n))
            ctx.fillPath()
            ctx.move(to: CGPoint(x: w, y: ny - n)); ctx.addLine(to: CGPoint(x: w - n * 1.1, y: ny)); ctx.addLine(to: CGPoint(x: w, y: ny + n))
            ctx.fillPath()
            ctx.restoreGState()
        }
    }

    /// The back: the same foil, the fin seal down the middle, and the mark.
    static func drawBack(_ c: PackCanvas, _ spec: PackSpec, _ layer: Layer) {
        let w = c.width, h = c.height, rand = seeded("\(spec.title)|back")
        let share = CGFloat(PackPouch.seal)
        foil(c, spec, layer, w, h, rand)
        let ctx = c.ctx
        let fx = w * 0.47, fw = w * 0.075
        switch layer {
        case .color:
            let gradient = CGGradient(colorsSpace: PackCanvas.space,
                                      colors: [rgba(0, 0, 0, 0.3), rgba(255, 255, 255, 0.18), rgba(255, 255, 255, 0.05), rgba(0, 0, 0, 0.35)] as CFArray,
                                      locations: [0, 0.2, 0.8, 1])!
            ctx.saveGState()
            ctx.clip(to: CGRect(x: fx, y: 0, width: fw, height: h))
            ctx.drawLinearGradient(gradient, start: CGPoint(x: fx, y: 0), end: CGPoint(x: fx + fw, y: 0), options: [])
            ctx.restoreGState()
        case .height:
            ctx.setFillColor(grey(175))
            ctx.fill(CGRect(x: fx, y: 0, width: fw, height: h))
            ctx.setFillColor(grey(60))
            ctx.fill(CGRect(x: fx + fw, y: 0, width: 2, height: h))
        case .surface:
            break
        }
        pressed(c, spec, layer) { canvas, style in
            style(0.8)
            let ms = w * 0.3
            brandMark(canvas.ctx, w / 2 - ms / 2, h * 0.36, ms)
            spaced(canvas.ctx, "MAGICMOBILE", w / 2, h * 0.36 + ms * 1.02, font: serif((w * 0.05).rounded()), spacing: w * 0.014)
        }
        seal(c, spec, layer, w, 0, share * h, outerTop: true)
        seal(c, spec, layer, w, h - share * h, h, outerTop: false)
    }

    // MARK: Light

    /// A dark studio with a few soft warm panels off to the sides, as an equirectangular image: the foil catches them as
    /// it turns. SceneKit puts -z (away from the camera) three quarters across, +x at the edge.
    static func studio() -> CGImage {
        let c = PackCanvas(width: 512, height: 256, scale: 1)
        c.ctx.setFillColor(color("#0b0807"))
        c.ctx.fill(CGRect(x: 0, y: 0, width: 512, height: 256))
        func panel(_ hex: String, _ intensity: CGFloat, _ w: Float, _ h: Float, _ x: Float, _ y: Float, _ z: Float) {
            let distance = (x * x + y * y + z * z).squareRoot()
            // Longitude from -z round through +x, latitude up.
            let longitude = atan2(x, -z), latitude = asin(y / distance)
            let cx = CGFloat((0.75 + longitude / (2 * .pi)).truncatingRemainder(dividingBy: 1)) * 512, cy = CGFloat(0.5 - latitude / .pi) * 256
            let pw = CGFloat(atan(w / 2 / distance) * 2 / (2 * .pi)) * 512, ph = CGFloat(atan(h / 2 / distance) * 2 / .pi) * 256
            let base = rgb(hex)
            let lit = CGColor(srgbRed: min(1, CGFloat(base.0) / 255 * intensity), green: min(1, CGFloat(base.1) / 255 * intensity),
                              blue: min(1, CGFloat(base.2) / 255 * intensity), alpha: 1)
            c.layer(blur: 6) { l in
                l.ctx.setFillColor(lit)
                for shift in [-512, 0, 512] as [CGFloat] {
                    l.ctx.fill(CGRect(x: cx - pw / 2 + shift, y: cy - ph / 2, width: pw, height: ph))
                }
            }
        }
        panel("#ffe2b0", 2.2, 3, 6, -6, 2, 3)
        panel("#ffb070", 1.6, 2, 5, 6, -1, 2)
        panel("#fff4e0", 0.45, 8, 1.2, 0, 6, 1)
        panel("#8fb4ff", 0.5, 6, 2, 0, -5, -2)
        return c.image()
    }

    /// Light pouring up out of the opening (web spillTexture): brightest at the lip, a column that widens a little and fades
    /// as it rises, with faint shafts through it and feathered sides.
    static func spill() -> CGImage {
        let c = PackCanvas(width: 256, height: 512, scale: 1)
        let up = CGGradient(colorsSpace: PackCanvas.space,
                            colors: [rgba(255, 247, 226, 1), rgba(255, 224, 168, 0.6), rgba(255, 196, 120, 0.18), rgba(255, 176, 96, 0)] as CFArray,
                            locations: [0, 0.16, 0.5, 1])!
        func fillUp(_ ctx: CGContext) {
            ctx.clip()
            ctx.drawLinearGradient(up, start: CGPoint(x: 0, y: 512), end: CGPoint(x: 0, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        c.layer(blur: 12) { l in
            l.ctx.move(to: CGPoint(x: 44, y: 530))
            l.ctx.addLine(to: CGPoint(x: 212, y: 530))
            l.ctx.addLine(to: CGPoint(x: 246, y: -10))
            l.ctx.addLine(to: CGPoint(x: 10, y: -10))
            l.ctx.closePath()
            fillUp(l.ctx)
        }
        // Faint shafts through it, so it reads as light and not a smear.
        c.layer(blur: 5) { l in
            l.ctx.setAlpha(0.4)
            for i in 0..<7 {
                l.ctx.addRect(CGRect(x: CGFloat(52 + i * 25 + (i % 2) * 7), y: 0, width: CGFloat(5 + (i % 3) * 3), height: 512))
            }
            fillUp(l.ctx)
        }
        // Feathered sides, so the column has no edge.
        across(c, [0, 0.3, 0.7, 1], [0, 1, 1, 0])
        return c.image()
    }

    /// A thin line of light along the torn seam (web slitTexture): a white core in a warm halo, soft at both ends. The line
    /// sits a quarter up the image.
    static func slit() -> CGImage {
        let c = PackCanvas(width: 512, height: 64, scale: 1)
        c.layer(blur: 7) { l in
            l.ctx.setFillColor(rgba(255, 206, 130, 0.75))
            l.ctx.fill(CGRect(x: 14, y: 36, width: 484, height: 14))
        }
        c.layer(blur: 1.5) { l in
            l.ctx.setFillColor(color("#fffaf0"))
            l.ctx.fill(CGRect(x: 10, y: 46, width: 492, height: 3))
        }
        across(c, [0, 0.05, 0.95, 1], [0, 1, 1, 0])
        return c.image()
    }

    /// Keeps the canvas only as much as a left-to-right ramp of `alphas` says (a canvas's destination-in).
    private static func across(_ c: PackCanvas, _ locations: [CGFloat], _ alphas: [CGFloat]) {
        let ramp = CGGradient(colorsSpace: PackCanvas.space, colors: alphas.map { rgba(0, 0, 0, $0) } as CFArray, locations: locations)!
        c.ctx.saveGState()
        c.ctx.setBlendMode(.destinationIn)
        c.ctx.drawLinearGradient(ramp, start: .zero, end: CGPoint(x: c.width, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.ctx.restoreGState()
    }

    /// A soft round light (the glows, and each spark).
    static func glow(_ middle: CGColor = rgba(255, 236, 190, 0.8), _ edge: CGColor = rgba(255, 200, 120, 0)) -> CGImage {
        let c = PackCanvas(width: 128, height: 128, scale: 1)
        let gradient = CGGradient(colorsSpace: PackCanvas.space, colors: [rgba(255, 255, 255, 1), middle, edge] as CFArray, locations: [0, 0.25, 1])!
        c.ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: 64, y: 64), startRadius: 0, endCenter: CGPoint(x: 64, y: 64), endRadius: 64, options: [])
        return c.image()
    }
}

/// A canvas in the web's coordinates (origin top left, y down) over an sRGB bitmap, `scale` pixels per unit.
final class PackCanvas {
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    /// Blurs are done on raw values, as canvas filters are (surface and height are data, not colour).
    private static let blurContext = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull(), .cacheIntermediates: false])

    let ctx: CGContext
    let width: CGFloat
    let height: CGFloat
    let scale: CGFloat
    let pixelWidth: Int
    let pixelHeight: Int

    init(width: CGFloat, height: CGFloat, scale: CGFloat) {
        self.width = width
        self.height = height
        self.scale = scale
        pixelWidth = max(1, Int((width * scale).rounded(.down)))
        pixelHeight = max(1, Int((height * scale).rounded(.down)))
        ctx = CGContext(data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8, bytesPerRow: 0, space: Self.space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 0, y: CGFloat(pixelHeight))
        ctx.scaleBy(x: scale, y: -scale)
        ctx.interpolationQuality = .high
    }

    func image() -> CGImage { ctx.makeImage()! }

    /// Draws into a layer of the same size, blurs it (`blur` in canvas units, a CSS blur's standard deviation) and lays
    /// it over this canvas.
    func layer(blur: CGFloat, _ draw: (PackCanvas) -> Void) {
        let layer = PackCanvas(width: width, height: height, scale: scale)
        draw(layer)
        let sharp = layer.image()
        var result = sharp
        if blur > 0 {
            let extent = CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight)
            let blurred = CIImage(cgImage: sharp).clampedToExtent().applyingGaussianBlur(sigma: Double(blur * scale)).cropped(to: extent)
            if let made = Self.blurContext.createCGImage(blurred, from: extent, format: .RGBA8, colorSpace: Self.space) { result = made }
        }
        ctx.saveGState()
        ctx.setAlpha(1)
        ctx.setShadow(offset: .zero, blur: 0, color: nil)
        ctx.setBlendMode(.normal)
        ctx.translateBy(x: 0, y: height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(result, in: CGRect(x: 0, y: 0, width: width, height: height))
        ctx.restoreGState()
    }

    func line(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) {
        ctx.move(to: CGPoint(x: x0, y: y0))
        ctx.addLine(to: CGPoint(x: x1, y: y1))
        ctx.strokePath()
    }

    func ellipse(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ rotation: CGFloat) {
        var transform = CGAffineTransform(translationX: x, y: y).rotated(by: rotation)
        ctx.addPath(CGPath(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2), transform: &transform))
    }

    /// This canvas read as height (grey, lighter raised) and turned into a tangent-space normal map: X along the image's
    /// width, Y up the image, `strength` the slope per unit of height per pixel.
    func normalMap(strength: CGFloat) -> CGImage {
        let w = pixelWidth, h = pixelHeight
        guard let data = ctx.data else { return image() }
        let row = ctx.bytesPerRow
        let source = data.bindMemory(to: UInt8.self, capacity: row * h)
        let out = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: Self.space,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        guard let outData = out.data else { return image() }
        let outRow = out.bytesPerRow
        let target = outData.bindMemory(to: UInt8.self, capacity: outRow * h)
        let k = Float(strength) / 255
        for y in 0..<h {
            let up = max(0, y - 1), down = min(h - 1, y + 1)
            for x in 0..<w {
                let left = max(0, x - 1), right = min(w - 1, x + 1)
                let gx = (Float(source[y * row + right * 4]) - Float(source[y * row + left * 4])) / 2
                let gy = (Float(source[down * row + x * 4]) - Float(source[up * row + x * 4])) / 2
                // Height rises toward +x by gx; toward image-up by -gy.
                var nx = -gx * k, ny = gy * k, nz: Float = 1
                let length = (nx * nx + ny * ny + nz * nz).squareRoot()
                nx /= length; ny /= length; nz /= length
                let o = y * outRow + x * 4
                target[o] = UInt8(max(0, min(255, (nx * 0.5 + 0.5) * 255)))
                target[o + 1] = UInt8(max(0, min(255, (ny * 0.5 + 0.5) * 255)))
                target[o + 2] = UInt8(max(0, min(255, (nz * 0.5 + 0.5) * 255)))
                target[o + 3] = 255
            }
        }
        return out.makeImage()!
    }
}

/// SVG path data (the emblems) as a CGPath: M L H V C S Q T A Z, absolute and relative.
enum SVGPath {
    static func parse(_ d: String) -> CGPath {
        let path = CGMutablePath()
        let chars = Array(d.utf8)
        var i = 0
        var command: UInt8 = 0
        var current = CGPoint.zero, start = CGPoint.zero, lastControl: CGPoint?
        func skip() { while i < chars.count, chars[i] == 32 || chars[i] == 44 || chars[i] == 10 || chars[i] == 9 { i += 1 } }
        func number() -> CGFloat? {
            skip()
            let begin = i
            if i < chars.count, chars[i] == 45 || chars[i] == 43 { i += 1 }
            var dot = false
            while i < chars.count {
                let c = chars[i]
                if c >= 48 && c <= 57 { i += 1 } else if c == 46 && !dot { dot = true; i += 1 } else { break }
            }
            if i < chars.count, chars[i] == 101 || chars[i] == 69 {
                i += 1
                if i < chars.count, chars[i] == 45 || chars[i] == 43 { i += 1 }
                while i < chars.count, chars[i] >= 48 && chars[i] <= 57 { i += 1 }
            }
            guard i > begin, let value = Double(String(decoding: chars[begin..<i], as: UTF8.self)) else { i = begin; return nil }
            return CGFloat(value)
        }
        func flag() -> Bool? {
            skip()
            guard i < chars.count, chars[i] == 48 || chars[i] == 49 else { return nil }
            defer { i += 1 }
            return chars[i] == 49
        }
        while true {
            skip()
            guard i < chars.count else { break }
            let c = chars[i]
            if (c >= 65 && c <= 90) || (c >= 97 && c <= 122) {
                command = c
                i += 1
            } else if command == 0 {
                break
            }
            let relative = command >= 97
            let upper = relative ? command - 32 : command
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y) }
            switch upper {
            case 90: // Z
                path.closeSubpath()
                current = start
                lastControl = nil
                command = 0
                continue
            case 77: // M
                guard let x = number(), let y = number() else { return path }
                current = point(x, y)
                start = current
                path.move(to: current)
                command = relative ? 108 : 76
                lastControl = nil
            case 76: // L
                guard let x = number(), let y = number() else { return path }
                current = point(x, y)
                path.addLine(to: current)
                lastControl = nil
            case 72: // H
                guard let x = number() else { return path }
                current = CGPoint(x: relative ? current.x + x : x, y: current.y)
                path.addLine(to: current)
                lastControl = nil
            case 86: // V
                guard let y = number() else { return path }
                current = CGPoint(x: current.x, y: relative ? current.y + y : y)
                path.addLine(to: current)
                lastControl = nil
            case 67: // C
                guard let x1 = number(), let y1 = number(), let x2 = number(), let y2 = number(), let x = number(), let y = number() else { return path }
                let c1 = point(x1, y1), c2 = point(x2, y2), end = point(x, y)
                path.addCurve(to: end, control1: c1, control2: c2)
                current = end
                lastControl = c2
            case 83: // S
                guard let x2 = number(), let y2 = number(), let x = number(), let y = number() else { return path }
                let c1 = lastControl.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
                let c2 = point(x2, y2), end = point(x, y)
                path.addCurve(to: end, control1: c1, control2: c2)
                current = end
                lastControl = c2
            case 81: // Q
                guard let x1 = number(), let y1 = number(), let x = number(), let y = number() else { return path }
                let control = point(x1, y1), end = point(x, y)
                path.addQuadCurve(to: end, control: control)
                current = end
                lastControl = control
            case 84: // T
                guard let x = number(), let y = number() else { return path }
                let control = lastControl.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
                let end = point(x, y)
                path.addQuadCurve(to: end, control: control)
                current = end
                lastControl = control
            case 65: // A
                guard let rx = number(), let ry = number(), let rotation = number(), let large = flag(), let sweep = flag(),
                      let x = number(), let y = number() else { return path }
                let end = point(x, y)
                arc(path, from: current, to: end, rx: abs(rx), ry: abs(ry), rotation: rotation * .pi / 180, large: large, sweep: sweep)
                current = end
                lastControl = nil
            default:
                return path
            }
        }
        return path
    }

    /// An SVG arc (endpoint form) as a CGPath arc around its centre.
    private static func arc(_ path: CGMutablePath, from p0: CGPoint, to p1: CGPoint, rx: CGFloat, ry: CGFloat, rotation: CGFloat, large: Bool, sweep: Bool) {
        guard rx > 0, ry > 0, p0 != p1 else { path.addLine(to: p1); return }
        let cosR = cos(rotation), sinR = sin(rotation)
        let dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2
        let x1 = cosR * dx + sinR * dy, y1 = -sinR * dx + cosR * dy
        var rx = rx, ry = ry
        let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lambda > 1 { rx *= lambda.squareRoot(); ry *= lambda.squareRoot() }
        let numerator = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let denominator = rx * rx * y1 * y1 + ry * ry * x1 * x1
        var factor = (max(0, numerator / denominator)).squareRoot()
        if large == sweep { factor = -factor }
        let cx1 = factor * rx * y1 / ry, cy1 = -factor * ry * x1 / rx
        let cx = cosR * cx1 - sinR * cy1 + (p0.x + p1.x) / 2, cy = sinR * cx1 + cosR * cy1 + (p0.y + p1.y) / 2
        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat { atan2(ux * vy - uy * vx, ux * vx + uy * vy) }
        let theta = angle(1, 0, (x1 - cx1) / rx, (y1 - cy1) / ry)
        var delta = angle((x1 - cx1) / rx, (y1 - cy1) / ry, (-x1 - cx1) / rx, (-y1 - cy1) / ry)
        if !sweep && delta > 0 { delta -= 2 * .pi } else if sweep && delta < 0 { delta += 2 * .pi }
        let transform = CGAffineTransform(translationX: cx, y: cy).rotated(by: rotation).scaledBy(x: rx, y: ry)
        path.addArc(center: .zero, radius: 1, startAngle: theta, endAngle: theta + delta, clockwise: delta < 0, transform: transform)
    }
}
