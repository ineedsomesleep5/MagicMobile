import SwiftUI
import UIKit

// The head of Settings and every page that opens over another, a table to join, the top of a deck's page and a card in a list
// (LookWorlds.swift), on the same paper and the same midnight cloth as the other pages.

// MARK: Settings, Friends, News, Downloads, How to play

/// The title over a thread of foil. The way out is the sun in the corner.
struct ArcanaPanelHead: View {
    let model: LookPanelHeadModel

    var body: some View {
        HStack(spacing: 4) {
            LookPanelHeadButton(role: .back, model: model) { ArcanaIcon(symbol: "chevron.left").foregroundStyle(ArenaMenuStyle.text) }
            ArcanaTitle(text: model.title, size: 32).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 34)
            LookPanelHeadButton(role: .close, model: model) { ArcanaIcon(symbol: "xmark", size: 21).foregroundStyle(ArenaMenuStyle.text) }
                .background { ArcanaCornerSun() }
        }
        .padding(.leading, model.back == nil ? 20 : 8).padding(.trailing, 14).frame(height: 62)
        .overlay(alignment: .bottom) {
            HStack(spacing: 5) {
                ArcanaStar().fill(Color(hex: ArcanaStyle.foil)).frame(width: 11, height: 11)
                ArcanaRule()
            }
            .padding(.leading, 20).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

private struct ArcanaCornerSun: View {
    var body: some View {
        Image("arcana-sun").resizable().interpolation(.high).frame(width: 94, height: 94)
            // An icon stands on paper, not on a ray.
            .overlay { Circle().fill(ArenaGlass.ground).frame(width: 47, height: 47) }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: A table to join

/// A spread on the midnight cloth, one card for every chair: the host's with their commander under the arch, a guest's with their
/// letter, and an open chair as the empty place where the next card goes.
struct ArcanaTableTile: View {
    let model: LookTableTileModel

    private static let side: CGFloat = 14, card = CGSize(width: 66, height: 96)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    ArcanaStyle.words(model.title, .word, 21).foregroundStyle(Color(hex: ArcanaStyle.cloth)).lineLimit(1).minimumScaleFactor(0.7).accessibilityLabel(model.title)
                    Text(facts).font(ArcanaStyle.font(.text, 14)).foregroundStyle(Color(hex: ArcanaStyle.softMoon)).lineLimit(2).lineSpacing(-1).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                model.join
            }
            .padding(.top, 15)
            chairs.frame(maxWidth: .infinity).padding(.top, 8).padding(.bottom, 17)
        }
        .padding(.horizontal, Self.side)
        .background {
            GeometryReader { ArcanaCloth(width: $0.size.width, runner: true) }
                .overlay { HStack { Rectangle().frame(width: 1.5); Spacer(minLength: 0); Rectangle().frame(width: 1.5) }.foregroundStyle(Color(hex: ArcanaStyle.foil)).padding(.top, 2).padding(.bottom, 12) }
                .clipped()
        }
        .background(alignment: .bottom) { Ellipse().fill(Color(hex: ArcanaStyle.ink, opacity: 0.35)).frame(height: 16).padding(.horizontal, 8).blur(radius: 7).offset(y: 1) }
    }

    private var facts: String { ([model.waited].compactMap(\.self) + model.mood + model.leftOut).joined(separator: " · ") }

    private var chairs: some View {
        let count = CGFloat(max(1, model.seats.count))
        return GeometryReader { proxy in
            let width = min(Self.card.width, ((proxy.size.width - 6 * (count - 1)) / count).rounded(.down)), gap = min(18, (proxy.size.width - width * count) / max(1, count - 1))
            HStack(spacing: gap) {
                ForEach(Array(model.seats.enumerated()), id: \.offset) { seat, name in
                    ArcanaChair(name: name, commander: seat == 0 ? model.commander : nil, size: CGSize(width: width, height: Self.card.height))
                        .rotationEffect(.degrees(name == nil ? 0 : [-1.6, 1.2, -0.8, 1.8][seat % 4]))
                }
            }
            .frame(width: proxy.size.width)
        }
        .frame(height: Self.card.height)
    }
}

private struct ArcanaChair: View {
    /// Nil: nobody sits here yet.
    let name: String?
    let commander: String?
    let size: CGSize
    @Environment(\.displayScale) private var scale

    var body: some View {
        if let name {
            let wordy = size.width >= 52, room = size.width - 9
            let long = ArcanaArt.width(name, .name, 14) > room, foot: CGFloat = wordy ? long ? 33 : 21 : 8
            let window = CGRect(x: 5, y: 5, width: size.width - 10, height: size.height - 5 - foot)
            ZStack(alignment: .top) {
                if let commander { ArenaArt(name: commander, focus: 0.14).frame(width: window.width, height: window.height).offset(y: window.minY) } else {
                    ZStack {
                        Image("arcana-sun").resizable().frame(width: window.width * 1.18, height: window.width * 1.18)
                        Text(name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "").font(ArcanaStyle.font(.title, window.width * 0.36)).foregroundStyle(Color(hex: ArcanaStyle.cloth))
                    }
                    .frame(width: window.width, height: window.height).background(Color(hex: 0x1B2A63)).clipped().offset(y: window.minY)
                }
                Image(uiImage: ArcanaArt.chair(size, window: window, scale: scale)).padding(-ArcanaArt.buttonEdge)
                if wordy {
                    Text(name).font(ArcanaStyle.font(.name, long ? 13 : 14)).foregroundStyle(ArcanaStyle.inkColor).lineLimit(2).multilineTextAlignment(.center).lineSpacing(-2).minimumScaleFactor(0.95)
                        .frame(width: room, height: foot - 2).offset(y: window.maxY + 0.5)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .top)
        } else {
            let shape = RoundedRectangle(cornerRadius: 6)
            shape.fill(Color(hex: ArcanaStyle.night, opacity: 0.45))
                .overlay { shape.strokeBorder(Color(hex: ArcanaStyle.foilLight, opacity: 0.9), style: StrokeStyle(lineWidth: 1.25, dash: [5, 4])) }
                .overlay { ArcanaStar().stroke(Color(hex: ArcanaStyle.foilLight, opacity: 0.9), lineWidth: 1).frame(width: 20, height: 20) }
                .frame(width: size.width, height: size.height)
        }
    }
}

// MARK: The deck's own page

/// Your commander under the gold arch of the deck's own card, the sun and the lilies around it. The clock and the page's name stand on
/// the paper above and below.
struct ArcanaDeckHero: View {
    let model: LookDeckHeroModel
    let size: CGSize
    @Environment(\.displayScale) private var scale

    var body: some View {
        let box = CGRect(x: 0, y: 0, width: min(272, size.width * 0.68).rounded(), height: (size.height * 0.455).rounded()), top: CGFloat = 54
        ZStack(alignment: .top) {
            ArcanaGarden(width: size.width).opacity(0.75).offset(y: 30)
                .frame(width: size.width, height: size.height, alignment: .top).clipped()
                .mask { LinearGradient(stops: [.init(color: .clear, location: 0.08), .init(color: .black, location: 0.24), .init(color: .black, location: 0.44), .init(color: .clear, location: 0.6)], startPoint: .top, endPoint: .bottom) }
            Image("arcana-sun").resizable().interpolation(.high).frame(width: size.width * 1.06, height: size.width * 1.06)
                .offset(y: top + box.height * 0.56 - size.width * 0.53)
                .frame(width: size.width, height: size.height, alignment: .top)
                .mask { LinearGradient(stops: [.init(color: .clear, location: 0.1), .init(color: .black, location: 0.2), .init(color: .black, location: 0.46), .init(color: .clear, location: 0.585)], startPoint: .top, endPoint: .bottom) }
            ArenaArt(name: model.commander, colors: model.colors, variant: .inspection, focus: 0.1, art: model.art)
                .frame(width: box.width - 8, height: box.height - 8)
                .clipShape(ArcanaArch(foot: 4)).padding(4)
                .overlay { Image(uiImage: ArcanaArt.archFrame(box.size, scale: scale)).padding(-ArcanaArt.buttonEdge) }
                .offset(y: top)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .allowsHitTesting(false)
    }
}

struct ArcanaArch: Shape {
    var foot: CGFloat = 3
    func path(in rect: CGRect) -> Path { Path(ArcanaArt.arch(rect, foot: foot).cgPath) }
}

// MARK: A card as a line of a list

struct ArcanaCardRow: View {
    let model: LookCardRowModel

    var body: some View {
        let frame = ArcanaCut(bite: 6), night = LookSkin.night
        HStack(spacing: 10) {
            ArenaArt(name: model.name, colors: model.colors, focus: 0.32, art: model.art).frame(width: 70, height: 48).clipShape(frame)
                .overlay { frame.inset(by: 0.75).stroke(Color(hex: night ? ArcanaStyle.foilLine : ArcanaStyle.ink), lineWidth: 1.5) }
                .overlay { frame.inset(by: 2.25).stroke(Color(hex: ArcanaStyle.foilLine), lineWidth: 0.75) }
                .overlay(alignment: .bottomTrailing) { if model.quantity > 1 { count.offset(x: 8, y: 5) } }
            VStack(alignment: .leading, spacing: 1) {
                // A long name takes the narrow face before it loses a letter.
                ViewThatFits(in: .horizontal) {
                    name(.word, 17)
                    name(.word, 15)
                    name(.name, 16)
                    Text(ArcanaStyle.curly(model.name)).font(ArcanaStyle.font(.name, 14)).foregroundStyle(ArenaMenuStyle.text).lineLimit(model.note == nil ? 2 : 1)
                }
                if let note = model.note { Text(note).font(ArcanaStyle.font(.name, 15)).foregroundStyle(ArenaMenuStyle.loss).lineLimit(1).minimumScaleFactor(13 / 14) }
            }
            Spacer(minLength: 4)
            ShowcaseCost(cost: model.cost, size: 16)
            model.trailing
        }
        .frame(minHeight: 60)
        .overlay(alignment: .bottom) { ArcanaRule().opacity(0.55).padding(.leading, 81) }
        .contentShape(Rectangle())
    }

    private func name(_ face: ArcanaStyle.Face, _ size: CGFloat) -> some View {
        Text(ArcanaStyle.curly(model.name)).font(ArcanaStyle.font(face, size)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1)
    }

    /// How many: a coin on the picture's corner.
    private var count: some View {
        Text("\(model.quantity)").font(ArcanaStyle.font(.number, 15)).monospacedDigit().foregroundStyle(ArcanaStyle.inkColor).lineLimit(1).fixedSize()
            .padding(.horizontal, 6).frame(minWidth: 24, minHeight: 24).background { ArcanaChip(on: true) }
    }
}

extension ArcanaArt {
    /// The ivory card of somebody at the table, an arch cut out of it.
    static func chair(_ size: CGSize, window: CGRect, scale: CGFloat) -> UIImage {
        made("chair|\(window.height)", size, edge: buttonEdge, scale: scale) { cg in
            let outer = rounded(CGRect(origin: .zero, size: size), 6)
            cg.saveGState()
            shadow(cg, y: 2.5, blur: 5, .arcana(ArcanaStyle.shade, 0.65), scale: scale)
            UIColor.arcana(0xFFFDF7).setFill()
            outer.fill()
            cg.restoreGState()
            fill(outer, [.arcana(0xFFFDF7), .arcana(0xF3E8D3)], [0, 1], from: .zero, to: CGPoint(x: size.width * 0.4, y: size.height), in: cg)
            let hole = arch(window, foot: 2)
            foil(arch(window.insetBy(dx: -1.5, dy: -1.5), foot: 3), in: cg)
            cg.setBlendMode(.clear)
            hole.fill()
            cg.setBlendMode(.normal)
            UIColor.arcana(ArcanaStyle.ink, 0.85).setStroke()
            hole.lineWidth = 0.75
            hole.stroke()
        }
    }

    /// The arch over a deck's page: ink, foil, a thread of night between them.
    static func archFrame(_ size: CGSize, scale: CGFloat) -> UIImage {
        made("archFrame", size, edge: buttonEdge, scale: scale) { cg in
            let box = CGRect(origin: .zero, size: size), outer = arch(box, foot: 8), hole = arch(box.insetBy(dx: 8, dy: 8), foot: 3)
            cg.saveGState()
            shadow(cg, y: 2.5, blur: 4.5, .arcana(ArcanaStyle.ink, 0.5), scale: scale)
            UIColor.arcana(ArcanaStyle.foot).setFill()
            outer.fill()
            cg.restoreGState()
            foil(outer, in: cg)
            UIColor.arcana(ArcanaStyle.foot).setFill()
            arch(box.insetBy(dx: 1.75, dy: 1.75), foot: 7).fill()
            foil(arch(box.insetBy(dx: 6, dy: 6), foot: 4), in: cg)
            cg.setBlendMode(.clear)
            hole.fill()
            cg.setBlendMode(.normal)
        }
    }
}
