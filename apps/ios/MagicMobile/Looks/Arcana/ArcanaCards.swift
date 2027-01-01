import SwiftUI
import UIKit

// An ability where a card would stand, the back of a card, a picture that opens a page, a person, a deck's big name, in this world
// (LookCards.swift).

// MARK: An ability

/// What the stars say: a leaf of the night sky. Where it comes from looks out of a moon in its rays; what it does is written large below.
struct ArcanaAbilityCard: View {
    let model: LookAbilityModel
    @Environment(\.displayScale) private var scale

    var body: some View {
        let w = model.size.width, h = model.size.height, moon = (w * 0.37).rounded(), inset = w * 0.075
        let words = CGSize(width: w - 2 * inset, height: h - inset * 1.5 - moon - max(16, w * 0.13) - w * 0.1)
        let shape = ArcanaCut(bite: max(7, w * 0.065))
        ZStack(alignment: .top) {
            shape.fill(ArcanaStyle.velvet)
            ArcanaHalo().stroke(Color(hex: ArcanaStyle.foilLine, opacity: 0.6), lineWidth: max(0.6, w * 0.005)).frame(width: moon * 2.35, height: moon * 2.35)
                // The rays end before the words begin.
                .mask { LinearGradient(stops: [.init(color: .black, location: 0.62), .init(color: .clear, location: 0.74)], startPoint: .top, endPoint: .bottom) }
                .offset(y: inset + moon / 2 - moon * 1.175).clipShape(shape)
            VStack(spacing: 0) {
                medallion(moon).padding(.top, inset)
                name(words.width).frame(height: max(16, w * 0.13)).padding(.top, w * 0.035).opacity(model.name == model.loyalty ? 0 : 1)
                GameRulesText(source: PromptDisplayText.clean(model.text), symbolSize: size(words) * 0.95).font(ArcanaStyle.font(.text, size(words))).foregroundStyle(Color(hex: ArcanaStyle.ivory))
                    .multilineTextAlignment(.center).minimumScaleFactor(0.5).frame(width: words.width, height: words.height).padding(.top, w * 0.01)
            }
            shape.inset(by: 1).stroke(ArcanaStyle.foilEdge, lineWidth: max(1.5, w * 0.012))
            shape.inset(by: max(3.5, w * 0.027)).stroke(Color(hex: ArcanaStyle.foilLine, opacity: 0.5), lineWidth: 0.75)
        }
        .frame(width: w, height: h)
        .background { shape.fill(Color(hex: 0x02040F, opacity: 0.7)).offset(y: 3).blur(radius: 5) }
    }

    /// As large as the words leave room for: a short ability is read from across the table.
    private func size(_ room: CGSize) -> CGFloat {
        let letters = CGFloat(max(12, PromptDisplayText.clean(model.text).count))
        return min(model.size.width * (model.size.width < 150 ? 0.165 : 0.145), max(11, (room.width * room.height / (letters * 0.74)).squareRoot())).rounded(.down)
    }

    private func name(_ room: CGFloat) -> some View {
        let size = max(13, model.size.width * 0.088)
        return ViewThatFits(in: .horizontal) {
            Text(ArcanaStyle.curly(model.name)).font(ArcanaStyle.font(.word, size))
            Text(ArcanaStyle.curly(model.name)).font(ArcanaStyle.font(.name, size))
            Text(ArcanaStyle.curly(model.name)).font(ArcanaStyle.font(.name, 13)).truncationMode(.tail)
        }
        .foregroundStyle(Color(hex: ArcanaStyle.foilLight)).lineLimit(1).frame(width: room)
    }

    @ViewBuilder private func medallion(_ size: CGFloat) -> some View {
        ZStack {
            if let source = model.source {
                Circle().fill(Color(hex: ArcanaStyle.night))
                TavernArtCrop(card: source, zoneName: "Stack", tagReserve: 0).frame(width: size * 1.3, height: size).frame(width: size, height: size).clipShape(Circle())
            } else if let loyalty = model.loyalty {
                Image(uiImage: ArcanaArt.disc(size, scale: scale))
                Text(loyalty).font(ArcanaStyle.font(.number, size * 0.48)).foregroundStyle(ArcanaStyle.inkColor)
            } else if let icon = model.icon {
                Image(uiImage: ArcanaArt.disc(size, scale: scale))
                Image(uiImage: icon).renderingMode(.template).resizable().scaledToFit().frame(width: size * 0.56, height: size * 0.56).foregroundStyle(ArcanaStyle.inkColor)
            } else {
                Image(uiImage: ArcanaArt.disc(size, scale: scale))
                ArcanaStar().fill(ArcanaStyle.inkColor).frame(width: size * 0.62, height: size * 0.62)
            }
        }
        .frame(width: size, height: size)
        .overlay { Circle().stroke(model.tint, lineWidth: max(2, size * 0.055)) }
        .overlay { Circle().inset(by: -max(1.5, size * 0.04)).stroke(ArcanaStyle.foilEdge, lineWidth: max(1.25, size * 0.03)) }
        .overlay(alignment: .bottom) {
            if model.source != nil {
                if let loyalty = model.loyalty {
                    Text(loyalty).font(ArcanaStyle.font(.number, max(14, size * 0.28))).foregroundStyle(ArcanaStyle.inkColor).padding(.horizontal, size * 0.14).background { ArcanaChip(on: true) }.offset(y: size * 0.1)
                } else if let icon = model.icon {
                    Image(uiImage: icon).renderingMode(.template).resizable().scaledToFit().frame(width: size * 0.24, height: size * 0.24).foregroundStyle(ArcanaStyle.inkColor)
                        .padding(size * 0.06).background { Circle().fill(Color(hex: ArcanaStyle.foilLight)) }.offset(y: size * 0.1)
                }
            }
        }
    }
}

// MARK: The back of a card

/// The midnight back of every card in the pack: the sun with MagicMobile's M, a moon over it and one under it.
struct ArcanaCardBack: View {
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { proxy in
            // A few sizes for all: a card that grows as it is dealt isn't painted again on the way.
            let width = [32, 64, 110, 200].first { $0 >= proxy.size.width } ?? 200
            Image(uiImage: ArcanaArt.back(CGSize(width: width, height: width * 88 / 63), shadow: false, scale: scale)).resizable().interpolation(.high)
                .padding(-ArcanaArt.edge * proxy.size.width / width).frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}

// MARK: A picture that opens a page

/// A window in the ink mount of this pack, its name on the ivory panel below.
struct ArcanaDoor: View {
    let title: String
    let wide: Bool
    let art: AnyView
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { proxy in
            let size = CGSize(width: proxy.size.width.rounded(), height: proxy.size.height.rounded()), border = ArcanaArt.deckBorder, type: CGFloat = wide ? 25 : 20
            let panel = min(wide ? 46 : 38, (size.height * 0.34).rounded())
            if size.width > 40, size.height > 40 {
                ZStack(alignment: .top) {
                    art.frame(width: size.width - 2 * border, height: size.height - 2 * border - panel + 1).clipped().padding(.top, border)
                    Image(uiImage: ArcanaArt.deckMount(.init(panel: panel), size: size, scale: scale)).padding(-ArcanaArt.edge)
                    HStack(spacing: 9) {
                        if wide { star }
                        Text(ArcanaStyle.curly(title)).font(ArcanaStyle.wordFont(title, .word, type, room: size.width - (wide ? 84 : 24))).foregroundStyle(ArcanaStyle.inkColor).lineLimit(2).lineSpacing(-3).multilineTextAlignment(.center).minimumScaleFactor(0.65)
                        if wide { star }
                    }
                    .padding(.horizontal, 12).frame(height: panel).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, border)
                }
                .frame(width: size.width, height: size.height)
            }
        }
    }

    private var star: some View { ArcanaStar().fill(Color(hex: 0xB98525)).frame(width: 14, height: 14).accessibilityHidden(true) }
}

// MARK: A person

/// A coin with their letter: the sun's coral, the night, sage or gold, by where they sit. An empty chair is the place where it will lie.
struct ArcanaSeat: View {
    let initial: String?
    let seat: Int
    let size: CGFloat
    @Environment(\.displayScale) private var scale

    var body: some View {
        if let initial {
            Image(uiImage: ArcanaArt.coin(size.rounded(), seat: seat % 4, scale: scale)).padding(-ArcanaArt.edge).frame(width: size, height: size)
                .overlay { Text(initial).font(ArcanaStyle.font(.title, size * 0.48)).foregroundStyle(seat % 4 == 3 ? ArcanaStyle.inkColor : Color(hex: ArcanaStyle.ivory)).lineLimit(1).fixedSize() }
        } else {
            let line = LookSkin.night ? Color(hex: ArcanaStyle.foilLight, opacity: 0.9) : ArcanaStyle.inkColor.opacity(0.6)
            Circle().strokeBorder(line, style: StrokeStyle(lineWidth: 1.25, dash: [4, 3])).overlay { ArcanaStar().stroke(line, lineWidth: 1).frame(width: size * 0.42, height: size * 0.42) }.frame(width: size, height: size)
        }
    }
}

// MARK: The deck's name

/// As large as it goes on one line; a long name takes two.
struct ArcanaDeckName: View {
    let text: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            one(48)
            one(42)
            one(37)
            ArcanaStyle.words(text, .title, 36).lineLimit(2).lineSpacing(-4).minimumScaleFactor(0.55).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(ArenaMenuStyle.text).accessibilityLabel(text)
    }

    private func one(_ size: CGFloat) -> some View { ArcanaStyle.words(text, .title, size).lineLimit(1).fixedSize() }
}

extension ArcanaArt {
    /// The back of a card of this pack.
    static func back(_ size: CGSize, shadow lifted: Bool, scale: CGFloat) -> UIImage {
        made("back|\(lifted)", size, edge: lifted ? buttonEdge : edge, scale: scale) { cg in
            let w = size.width, box = CGRect(origin: .zero, size: size), middle = CGPoint(x: box.midX, y: box.midY), outer = rounded(box, w * 0.065), large = w > 40
            cg.saveGState()
            if lifted { shadow(cg, y: 4, blur: 8, .arcana(ArcanaStyle.shade, 0.6), scale: scale) }
            UIColor.arcana(0xF8EFDF).setFill()
            outer.fill()
            cg.restoreGState()
            // The ink sheet on its ivory card.
            let sheet = box.insetBy(dx: w * 0.045, dy: w * 0.045)
            fill(rounded(sheet, w * 0.035), [.arcana(0x22347F), .arcana(0x0E1A48)], [0, 1], from: CGPoint(x: middle.x, y: 0), to: CGPoint(x: middle.x, y: size.height), in: cg)
            if large {
                let line = UIBezierPath(cgPath: ArcanaCut(bite: w * 0.1).path(in: sheet.insetBy(dx: w * 0.045, dy: w * 0.045)).cgPath)
                line.lineWidth = max(1, w * 0.014)
                UIColor.arcana(ArcanaStyle.foilLine).setStroke()
                line.stroke()
                UIColor.arcana(ArcanaStyle.foilLight).setFill()
                for x in [sheet.minX + w * 0.09, sheet.maxX - w * 0.09] { for y in [sheet.minY + w * 0.09, sheet.maxY - w * 0.09] {
                    let side = w * 0.1
                    UIBezierPath(cgPath: ArcanaStar().path(in: CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side)).cgPath).fill()
                } }
                // A crescent above and below, as on a card that is the same either way up.
                for turn in [CGFloat.pi, 0] {
                    cg.saveGState()
                    cg.translateBy(x: middle.x, y: middle.y)
                    cg.rotate(by: turn)
                    let moon = CGRect(x: -w * 0.115, y: -size.height * 0.43, width: w * 0.2, height: w * 0.2), path = UIBezierPath()
                    path.addArc(withCenter: CGPoint(x: moon.midX, y: moon.midY), radius: moon.width / 2, startAngle: -.pi * 0.12, endAngle: .pi * 1.12, clockwise: true)
                    path.addQuadCurve(to: CGPoint(x: moon.midX + cos(.pi * 0.12) * moon.width / 2, y: moon.midY - sin(.pi * 0.12) * moon.width / 2), controlPoint: CGPoint(x: moon.midX, y: moon.midY + moon.width * 0.72))
                    path.close()
                    foil(path, in: cg)
                    cg.restoreGState()
                }
            }
            let sun = w * (large ? 0.8 : 1.04)
            cg.saveGState()
            rounded(sheet, w * 0.035).addClip()
            UIImage(named: "arcana-sun")?.draw(in: CGRect(x: middle.x - sun / 2, y: middle.y - sun / 2, width: sun, height: sun))
            cg.restoreGState()
            let letter = NSAttributedString(string: "M", attributes: [.font: ArcanaStyle.uiFont(.title, sun * 0.27), .foregroundColor: UIColor.arcana(ArcanaStyle.ivory)]), font = ArcanaStyle.uiFont(.title, sun * 0.27)
            letter.draw(at: CGPoint(x: middle.x - letter.size().width / 2, y: middle.y + font.capHeight / 2 - font.ascender))
        }
    }

    /// A coin for a person: an enamel disc in a foil rim with short rays.
    static func coin(_ size: CGFloat, seat: Int, scale: CGFloat) -> UIImage {
        made("coin|\(seat)", CGSize(width: size, height: size), edge: edge, scale: scale) { cg in
            let middle = CGPoint(x: size / 2, y: size / 2), box = CGRect(x: 0, y: 0, width: size, height: size)
            let enamel: [UIColor] = [[.arcana(0xE25238), .arcana(0xB22D17)], [.arcana(0x35489A), .arcana(0x14204F)], [.arcana(0x64835E), .arcana(0x3B5638)], [.arcana(0xFFE9B0), .arcana(0xE0B04E)]][seat]
            let rim = UIBezierPath(), teeth = size > 40 ? 32 : 20
            for step in 0..<(teeth * 2) {
                let angle = CGFloat(step) / CGFloat(teeth) * .pi, radius = size * (step % 2 == 0 ? 0.5 : 0.455), point = CGPoint(x: middle.x + cos(angle) * radius, y: middle.y + sin(angle) * radius)
                if step == 0 { rim.move(to: point) } else { rim.addLine(to: point) }
            }
            rim.close()
            cg.saveGState()
            shadow(cg, y: 1, blur: 2, .arcana(ArcanaStyle.shade, 0.5), scale: scale)
            UIColor.arcana(ArcanaStyle.foil).setFill()
            rim.fill()
            cg.restoreGState()
            foil(rim, in: cg)
            let line = size * 0.075, disc = UIBezierPath(ovalIn: box.insetBy(dx: line, dy: line))
            fill(disc, enamel, [0, 1], from: .zero, to: CGPoint(x: 0, y: size), in: cg)
            UIColor.arcana(0x6E4A10, 0.8).setStroke()
            disc.lineWidth = max(0.6, size * 0.012)
            disc.stroke()
        }
    }
}
