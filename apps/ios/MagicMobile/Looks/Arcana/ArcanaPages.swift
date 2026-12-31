import SwiftUI
import UIKit

// The heads of Arcana's pages (LookPages.swift): the card you play with on its cloth, the ways to play as a hand of small cards, the
// moon for strength, the stair to the moon for your rank, and you as a card of the deck. Your decks: ArcanaDecks.swift.

// MARK: The head of a page that starts a game

/// Your deck's card lies face up on a runner of the midnight cloth, the rest of the pack behind it.
struct ArcanaStage: View {
    let model: LookStageModel
    let size: CGSize
    let top: CGFloat
    @Environment(\.displayScale) private var scale
    @Environment(\.magicReduceMotion) private var reduceMotion

    private static let foot: CGFloat = 46

    var body: some View {
        let tall = size.height - top - Self.foot - 30, width = min(size.width * 0.72, tall / ArcanaTarot.ratio).rounded(.down), height = ArcanaTarot.height(width)
        ZStack(alignment: .top) {
            ArcanaCloth(width: size.width, runner: true).padding(.top, top)
            Image("arcana-sun").resizable().interpolation(.high).frame(width: height * 1.7, height: height * 1.7)
                .mask { LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 0.8)], startPoint: .top, endPoint: .bottom) }
                .offset(y: top + 12 - height * 0.37).frame(width: size.width, height: size.height - 14, alignment: .top)
                .mask(alignment: .bottom) { Rectangle().frame(height: size.height - 14 - top - 9) }
                .allowsHitTesting(false).accessibilityHidden(true)
            ForEach([-2, 2, -1, 1], id: \.self) { place in
                let far = CGFloat(abs(place)), side = CGFloat(place.signum()), card = CGSize(width: (width * 0.84).rounded(), height: (height * 0.84).rounded())
                Image(uiImage: ArcanaArt.cardBack(card, scale: scale)).padding(-ArcanaArt.buttonEdge)
                    .rotationEffect(.degrees(Double(side) * (far == 1 ? 9 : 17)))
                    .offset(x: side * width * (far == 1 ? 0.3 : 0.56), y: top + 12 + height * (far == 1 ? 0.07 : 0.14))
            }
            .allowsHitTesting(false).accessibilityHidden(true)
            ArcanaTarot(name: model.art.shipped == nil ? model.art.commander : nil, title: model.name, width: width, shipped: model.art.shipped, foot: model.deck == nil ? 0 : 34 + covered(width), swap: model.change != nil)
                .overlay(alignment: .top) {
                    if let deck = model.deck { ArcanaPips(colors: deck.colors, size: 18).frame(height: ArcanaTarot.window(width).maxY - covered(width) - 7, alignment: .bottom) }
                }
                .contentShape(Rectangle())
                .onTapGesture { if let change = model.change { GameAudio.shared.play(.uiOpen); change() } }
                .accessibilityElement(children: .ignore).accessibilityLabel(model.name).accessibilityAddTraits(.isHeader).accessibilityIdentifier("play.deck.name")
                .id(model.art.key + model.name).transition(.opacity)
                .offset(y: top + 12)
            // The page's back button is ink: it stands on a piece of the paper.
            Image(uiImage: ArcanaArt.paperDisc(38, scale: scale)).padding(-ArcanaArt.edge).frame(width: 48, height: 48).padding(.leading, 10).frame(maxWidth: .infinity, alignment: .leading).offset(y: top + 2).accessibilityHidden(true)
            words.frame(height: Self.foot).padding(.horizontal, 20).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 14)
        }
        .frame(width: size.width, height: size.height)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: model.art.key + model.name)
    }

    private func covered(_ width: CGFloat) -> CGFloat { ArcanaTarot.covered(model.name, width: width, swap: model.change != nil) }

    private var words: some View {
        HStack(spacing: 10) {
            if let bracket = model.deck?.bracket {
                LookStageButton(role: .bracket, model: model) { Text(bracket.title).font(ArcanaStyle.font(.text, 16)).foregroundStyle(Color(hex: ArcanaStyle.cloth)) }
            }
            if model.change != nil {
                if model.deck?.bracket != nil { ArcanaStar().fill(Color(hex: ArcanaStyle.foilLight)).frame(width: 10, height: 10) }
                LookStageButton(role: .change, model: model) { ArcanaStyle.words(String(localized: "Change deck"), .word, 17).foregroundStyle(Color(hex: ArcanaStyle.foilLight)) }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.8).shadow(color: Color(hex: ArcanaStyle.night), radius: 2)
    }
}

// MARK: One of several

struct ArcanaChoice: View {
    let kind: LookChoice.Kind
    let options: [LookOption]

    var body: some View {
        switch kind {
        case .mode: ArcanaHand(options: options)
        case .level: ArcanaMoons(options: options)
        }
    }
}

/// The ways to play as a hand of small cards; the chosen one is drawn up out of it.
private struct ArcanaHand: View {
    let options: [LookOption]
    @Environment(\.displayScale) private var scale

    private static let signs = ["quick": "quick", "ranked": "ranked", "custom": "tables", "draft": "draft", "friends": "friends"]

    var body: some View {
        GeometryReader { proxy in
            let count = CGFloat(max(1, options.count)), step = min(82, (proxy.size.width - 26) / count), card = CGSize(width: step.rounded(.down), height: 101)
            ZStack(alignment: .top) {
                ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                    let place = CGFloat(index) - (count - 1) / 2
                    LookOptionButton(option: option) { face(option, card) }
                        .rotationEffect(.degrees(option.on ? 0 : Double(place) * 3.2))
                        .offset(x: place * step, y: option.on ? 1 : 12 + place * place * 2.2)
                        .zIndex(option.on ? 9 : Double(index))
                }
            }
            .frame(width: proxy.size.width)
        }
        .frame(height: 118)
    }

    private func face(_ option: LookOption, _ card: CGSize) -> some View {
        VStack(spacing: 1) {
            Text(option.title).font(ArcanaStyle.wordFont(option.title, .word, 16, room: card.width - 14)).foregroundStyle(option.on ? Color(hex: ArcanaStyle.deepCoral) : ArcanaStyle.inkColor)
                .lineLimit(1).minimumScaleFactor(0.8).frame(width: card.width - 11, height: 24)
            Group {
                if let sign = Self.signs[option.id] { Image("arcana-way-\(sign)").resizable().interpolation(.high).scaledToFit() } else {
                    ArcanaStar().fill(Color(hex: ArcanaStyle.foil)).frame(width: 30, height: 30)
                }
            }
            .frame(width: card.width - 15, height: card.height - 42)
        }
        .padding(.top, 8)
        .frame(width: card.width, height: card.height, alignment: .top)
        .background { Image(uiImage: ArcanaArt.paperCard(card, scale: scale)).padding(-ArcanaArt.buttonEdge) }
        .overlay { if option.on { RoundedRectangle(cornerRadius: 10).inset(by: -0.5).stroke(Color(hex: ArcanaStyle.coral), lineWidth: 2.5) } }
    }
}

/// How strong: the moon as a crescent, half and full.
private struct ArcanaMoons: View {
    let options: [LookOption]
    @Environment(\.displayScale) private var scale

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options) { option in
                LookOptionButton(option: option) {
                    VStack(spacing: 7) {
                        Image(uiImage: ArcanaArt.moon(46, share: option.level >= 3 ? 1 : option.level == 2 ? 0.5 : 0.2, scale: scale)).padding(-ArcanaArt.edge).frame(width: 46, height: 46)
                            .padding(6).overlay { Circle().strokeBorder(Color(hex: ArcanaStyle.coral), lineWidth: 2.5).opacity(option.on ? 1 : 0) }
                        ArcanaStyle.words(option.title, .word, 18).foregroundStyle(option.on ? Color(hex: LookSkin.night ? ArcanaStyle.foilLight : ArcanaStyle.deepCoral) : ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 2)
                }
            }
        }
    }
}

// MARK: Ranked

/// Your emblem in the sun, and beside it the stair you climb to the moon.
struct ArcanaRankStage: View {
    let model: LookRankModel
    @Environment(\.displayScale) private var scale

    var body: some View {
        VStack(spacing: 0) {
            Text(model.season).font(ArcanaStyle.font(.text, 16)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1).minimumScaleFactor(0.8).padding(.bottom, 8)
            HStack(alignment: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    ZStack {
                        Image("arcana-sun").resizable().interpolation(.high).frame(width: 236, height: 236)
                        RankBadge(position: model.position, size: 122, showsPips: false, unplaced: model.placing)
                    }
                    .frame(width: 208, height: 214)
                    ArcanaStyle.words(model.title, .word, 36).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.55).frame(maxWidth: 206).accessibilityLabel(model.title).accessibilityAddTraits(.isHeader)
                    steps.frame(height: 30).padding(.top, 2)
                }
                .frame(maxWidth: .infinity)
                Image("arcana-stair").resizable().interpolation(.high).scaledToFit().frame(width: 138, height: 240).padding(.bottom, 14).accessibilityHidden(true)
            }
            .padding(.top, 4)
            ArcanaRule().padding(.vertical, 11)
            Text(model.next).font(ArcanaStyle.font(.text, 17)).foregroundStyle(ArenaMenuStyle.text).lineLimit(2).multilineTextAlignment(.center)
            model.play.frame(height: 60).padding(.top, 14)
            Text(model.record).font(ArcanaStyle.font(.text, 15)).foregroundStyle(ArenaMenuStyle.dim).padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
    }

    /// A moon for every step of a division, full once taken; while your place is being found, how far that is.
    @ViewBuilder private var steps: some View {
        if model.placing {
            ArcanaBar(share: model.share, tint: ArenaMenuStyle.gold).frame(width: 150)
        } else if model.position.tier != .mythic {
            HStack(spacing: 9) {
                ForEach(0..<RankPosition.pipsPerDivision, id: \.self) { step in
                    Image(uiImage: ArcanaArt.moon(24, share: step < model.position.pips ? 1 : 0, scale: scale)).padding(-ArcanaArt.edge).frame(width: 24, height: 24)
                }
            }
            .accessibilityHidden(true)
        }
    }
}

// MARK: Your profile

/// You are a card of the deck: your commander under the arch, your name on the panel, the title you wear below.
struct ArcanaProfileStage: View {
    let model: LookProfileModel

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, height = size.height - 66, width = (height / ArcanaTarot.ratio).rounded(.down)
            ZStack(alignment: .top) {
                ArcanaGarden(width: size.width).opacity(0.9).frame(height: size.height, alignment: .top).clipped()
                    .mask { LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                    .allowsHitTesting(false).accessibilityHidden(true)
                Image("arcana-sun").resizable().interpolation(.high).frame(width: height * 1.42, height: height * 1.42)
                    .mask { LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 0.84)], startPoint: .top, endPoint: .bottom) }
                    .offset(y: 10 - height * 0.24).frame(width: size.width, height: size.height, alignment: .top).clipped()
                    // The rays end softly under the page's title.
                    .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12)], startPoint: .top, endPoint: .bottom) }
                    .allowsHitTesting(false).accessibilityHidden(true)
                LookProfileButton(role: .portrait, model: model) { ArcanaTarot(name: model.commander, title: model.name, width: width) }
                    .overlay { Color.clear.allowsHitTesting(false).accessibilityElement().accessibilityLabel(model.name).accessibilityAddTraits(.isHeader).accessibilityIdentifier("profile.name") }
                    .offset(y: 10)
                LookProfileButton(role: .title, model: model) {
                    HStack(spacing: 8) {
                        ArcanaStyle.words(model.title ?? String(localized: "Title"), .word, 20).foregroundStyle(ArenaMenuStyle.gold).lineLimit(1).minimumScaleFactor(0.65)
                        ArcanaIcon(symbol: "swap", size: 18).foregroundStyle(ArenaMenuStyle.text)
                    }
                    .padding(.horizontal, 24)
                }
                .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 4)
            }
            .frame(width: size.width, height: size.height)
        }
    }
}

// MARK: Lists

/// A heading, its count, and a thread of foil with a star at the edge.
struct ArcanaHead: View {
    let title: String
    let count: Int?
    /// It lies on the midnight cloth, also by day.
    var cloth = false
    /// What ends the thread, in place of the edge.
    var end: AnyView?

    var body: some View {
        HStack(spacing: 9) {
            HStack(spacing: 9) {
                if !title.isEmpty {
                    ArcanaStyle.words(title, .word, 21).foregroundStyle(cloth ? Color(hex: ArcanaStyle.cloth) : ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
                    if let count { Text("\(count)").font(ArcanaStyle.font(.number, 17)).foregroundStyle(cloth ? Color(hex: ArcanaStyle.foilLight) : ArenaMenuStyle.gold) }
                }
                HStack(spacing: 0) {
                    Rectangle().fill(Color(hex: ArcanaStyle.foil, opacity: 0.8)).frame(height: 1.25)
                    ArcanaStar().fill(Color(hex: cloth || LookSkin.night ? ArcanaStyle.foilLight : ArcanaStyle.foil)).frame(width: 13, height: 13)
                }
                .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine).accessibilityHidden(title.isEmpty)
            end?.fixedSize()
        }
        .frame(height: end == nil ? 28 : 44)
    }
}

/// A thread of foil that thins out to the right.
struct ArcanaRule: View {
    var body: some View {
        LinearGradient(colors: [Color(hex: ArcanaStyle.foil, opacity: 0.85), Color(hex: ArcanaStyle.foil, opacity: 0.3)], startPoint: .leading, endPoint: .trailing).frame(height: 1)
    }
}

extension ArcanaArt {
    /// The back of a card of this pack: night, foil lines and a star in a ring.
    static func cardBack(_ size: CGSize, scale: CGFloat) -> UIImage {
        made("back", size, edge: buttonEdge, scale: scale) { cg in
            let box = CGRect(origin: .zero, size: size), middle = CGPoint(x: box.midX, y: box.midY), outer = rounded(box, 8)
            cg.saveGState()
            shadow(cg, y: 4, blur: 8, .arcana(ArcanaStyle.shade, 0.6), scale: scale)
            UIColor.arcana(0xF8EFDF).setFill()
            outer.fill()
            cg.restoreGState()
            UIColor.arcana(ArcanaStyle.foot).setFill()
            rounded(box.insetBy(dx: 4, dy: 4), 5).fill()
            func line(_ path: UIBezierPath, _ width: CGFloat) {
                UIColor.arcana(ArcanaStyle.foilLine).setStroke()
                path.lineWidth = width
                path.stroke()
            }
            line(rounded(box.insetBy(dx: 9, dy: 9), 3), 1.25)
            line(arch(box.insetBy(dx: 15, dy: 15), foot: 3), 0.75)
            let ring = size.width * 0.2
            line(UIBezierPath(arcCenter: middle, radius: ring, startAngle: 0, endAngle: .pi * 2, clockwise: true), 1)
            for step in 0..<16 {
                let angle = CGFloat(step) / 16 * .pi * 2, ray = UIBezierPath(), long = step % 2 == 0 ? 1.45 : 1.25
                ray.move(to: CGPoint(x: middle.x + cos(angle) * ring * 1.1, y: middle.y + sin(angle) * ring * 1.1))
                ray.addLine(to: CGPoint(x: middle.x + cos(angle) * ring * long, y: middle.y + sin(angle) * ring * long))
                line(ray, 1)
            }
            foil(UIBezierPath(cgPath: ArcanaStar().path(in: CGRect(x: middle.x - ring * 0.8, y: middle.y - ring * 0.8, width: ring * 1.6, height: ring * 1.6)).cgPath), in: cg)
        }
    }

    /// A round piece of the page's paper, for an ink icon that stands on the cloth.
    static func paperDisc(_ diameter: CGFloat, scale: CGFloat) -> UIImage {
        let night = LookSkin.night
        return made("paper|\(night)", CGSize(width: diameter, height: diameter), edge: edge, scale: scale) { cg in
            shadow(cg, y: 1.5, blur: 3, .arcana(ArcanaStyle.shade, 0.5), scale: scale)
            UIColor.arcana(night ? ArcanaStyle.foot : ArcanaStyle.paper).setFill()
            cg.fillEllipse(in: CGRect(x: 0, y: 0, width: diameter, height: diameter))
        }
    }
}
