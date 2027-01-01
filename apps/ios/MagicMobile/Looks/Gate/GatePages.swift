import SwiftUI
import UIKit

// The Gate's own pages (LookPages.swift): the head of a page that starts a game, the ways to play, Ranked and your profile. Your decks
// are in GateArcade.swift.

// MARK: Starting a game

/// The deck you bring stands in the great gate, its name on the steps.
struct GateStage: View {
    let model: LookStageModel
    let size: CGSize
    let top: CGFloat

    private static let words: CGFloat = 76

    var body: some View {
        // The gate is as high as its frame, and never wider than the screen: a tall frame shows more of the steps.
        let wide = max(size.width, min(size.width * 2.1, (size.height - Self.words) / GatePainting.floor)), floor = min(size.height - Self.words, wide * GatePainting.floor)
        let radius = wide * GatePainting.radius, below = wide * (GatePainting.floor - GatePainting.middle.y)
        ZStack(alignment: .top) {
            GatePainting(width: size.width, wide: wide, floor: floor)
            opening(radius, below).frame(width: 2 * radius, height: radius + below).padding(.top, floor - radius - below)
                .allowsHitTesting(false).accessibilityHidden(true)
            VStack(spacing: 0) {
                name
                line
            }
            .foregroundStyle(GateStyle.ink).padding(.horizontal, 20).frame(height: Self.words - 4, alignment: .top).padding(.top, floor)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipped()
        .overlay(alignment: .bottom) { GateLintel().offset(y: 6) }
    }

    @ViewBuilder private func opening(_ radius: CGFloat, _ below: CGFloat) -> some View {
        if let shipped = model.art.shipped {
            GateOpening(picture: UIImage(named: shipped.asset).map { GatePicture(name: shipped.asset, art: $0, hero: nil) }, radius: radius, floor: below)
        } else if let commander = model.art.commander {
            GateArt(name: commander, art: model.deck?.art ?? .active) { picture in GateOpening(picture: picture, radius: radius, floor: below) }
        } else {
            GateLight(radius: radius, floor: below)
        }
    }

    @ViewBuilder private var name: some View {
        let words = Text(model.name).font(GateStyle.font(.title, size: 31)).lineLimit(1).minimumScaleFactor(0.5).accessibilityIdentifier("play.deck.name")
        if model.change == nil { words.frame(height: 44).accessibilityAddTraits(.isHeader) } else {
            LookStageButton(role: .change, model: model) {
                HStack(spacing: 9) {
                    words
                    GateIcon(symbol: "swap", size: 17).foregroundStyle(GateStyle.navy).frame(width: 29, height: 29)
                        .background(Circle().fill(.white).overlay(Circle().strokeBorder(GateStyle.stoneSide, lineWidth: 1)))
                }
            }
        }
    }

    @ViewBuilder private var line: some View {
        if let deck = model.deck {
            HStack(spacing: 9) {
                ArenaPips(colors: deck.colors, size: 17)
                if let bracket = deck.bracket {
                    let words = Text(bracket.title).font(GateStyle.font(.label, size: 15)).lineLimit(1)
                    if model.explain == nil { words } else { LookStageButton(role: .bracket, model: model) { words } }
                }
            }
            .frame(height: 24)
        }
    }
}

// MARK: One of several

/// Doors in one wall. The way you choose stands open and wide, its world in the light; the others are shut. A stronger opponent's gate
/// stands further open.
struct GateChoice: View {
    let kind: LookChoice.Kind
    let options: [LookOption]

    var body: some View {
        switch kind {
        case .mode: ways
        case .level: levels
        }
    }

    private static let arch: CGFloat = 94, name: CGFloat = 30

    private var ways: some View {
        GeometryReader { proxy in
            let slim = proxy.size.width / (CGFloat(max(1, options.count)) + 0.55)
            HStack(alignment: .top, spacing: 0) {
                ForEach(options) { option in
                    LookOptionButton(option: option) { way(option, width: option.on ? slim * 1.55 : slim) }
                }
            }
        }
        .frame(height: Self.arch + Self.name)
    }

    /// One bay of the arcade: its opening is 0.117 to 0.896 of its width and 0.148 to 0.944 of its height.
    private func way(_ option: LookOption, width: CGFloat) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                Group {
                    if option.on, let art = option.art {
                        ArenaFocusedArt(art: art)
                            .overlay { LinearGradient(colors: [Color(hex: 0xFFF3C4, opacity: 0), Color(hex: 0xFFF6DC, opacity: 0.9)], startPoint: UnitPoint(x: 0.5, y: 0.62), endPoint: .bottom) }
                    } else {
                        GateLeaves(gap: 0).overlay { GateStyle.navy.opacity(0.05) }
                    }
                }
                .frame(width: width * 0.8, height: Self.arch * 0.82).clipped()
                .offset(x: width * 0.107, y: Self.arch * 0.138)
                Image("gate-bay").resizable().interpolation(.high).frame(width: width, height: Self.arch)
            }
            Text(option.title).font(GateStyle.font(option.on ? .number : .text, size: option.on ? 16 : 14)).foregroundStyle(option.on ? ArenaMenuStyle.text : ArenaMenuStyle.dim)
                .lineLimit(1).minimumScaleFactor(11 / 14).padding(.horizontal, 2).frame(width: width, height: Self.name)
        }
        .frame(width: width)
    }

    private var levels: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(options) { option in
                LookOptionButton(option: option) {
                    VStack(spacing: 7) {
                        GateDoors(share: [0.14, 0.48, 1][min(2, max(0, option.level - 1))], width: option.on ? 112 : 92)
                            .saturation(option.on ? 1 : 0.55).opacity(option.on ? 1 : 0.8)
                        GateWord(title: option.title, on: option.on, size: 17)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .background(alignment: .bottom) { GateLintel().padding(.bottom, 37) }
        .frame(height: 140, alignment: .bottom)
    }
}

/// Two stone leaves with a carved sun, `gap` of their width apart.
struct GateLeaves: View {
    let gap: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            HStack(spacing: size.width * gap) {
                ForEach([false, true], id: \.self) { right in
                    Image("gate-doors").resizable().interpolation(.high).frame(width: size.width, height: size.height).frame(width: size.width / 2, alignment: right ? .trailing : .leading).clipped()
                }
            }
            .frame(width: size.width)
        }
    }
}

// MARK: Ranked and your profile

/// Your emblem in the light of the great gate. Its doors open as you climb.
struct GateRankStage: View {
    let model: LookRankModel

    private static let floor: CGFloat = 232, height: CGFloat = 396

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { proxy in
                let width = proxy.size.width, wide = max(width, 492), radius = wide * GatePainting.radius, below = wide * (GatePainting.floor - GatePainting.middle.y)
                ZStack(alignment: .top) {
                    GatePainting(width: width, wide: wide, floor: Self.floor)
                    ZStack {
                        GateLight(radius: radius, floor: radius)
                        GateLeaves(gap: 0.3 + 0.6 * min(1, max(0, model.share)))
                    }
                    .frame(width: 2 * radius, height: 2 * radius).clipShape(Circle())
                    .frame(height: radius + below, alignment: .top).clipped()
                    .padding(.top, Self.floor - radius - below).accessibilityHidden(true)
                    RankBadge(position: model.position, size: radius * 1.36, showsPips: false, unplaced: model.placing)
                        .padding(.top, Self.floor - below - radius * 0.74)
                    VStack(spacing: 1) {
                        Text(model.title).font(GateStyle.font(.title, size: 39)).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                        Text(model.next).font(GateStyle.font(.label, size: 16)).lineLimit(1).minimumScaleFactor(13 / 16)
                    }
                    .foregroundStyle(GateStyle.ink).padding(.horizontal, 16).padding(.top, Self.floor + 4)
                    model.play.frame(width: min(width - 32, 420), height: 60).padding(.top, Self.height - 76)
                }
                .frame(width: width, height: Self.height, alignment: .top)
                .clipped()
                .overlay(alignment: .bottom) { GateLintel().offset(y: 6) }
            }
            .frame(height: Self.height).padding(.horizontal, -16)
            ViewThatFits(in: .horizontal) {
                HStack { Text(model.record); Spacer(minLength: 12); Text(model.season) }
                VStack(spacing: 2) { Text(model.record); Text(model.season) }
            }
            .font(GateStyle.font(.text, size: 15)).monospacedDigit().lineLimit(1).foregroundStyle(ArenaMenuStyle.text)
        }
        .padding(.top, -6)
    }
}

/// Your commander stands in a niche, your name cut into the stone below.
struct GateProfileStage: View {
    let model: LookProfileModel

    /// The painting is square: its niche reaches from 0.285 to 0.718 of its width, down to a ledge at 0.72.
    private static let ledge: CGFloat = 0.722, niche: CGFloat = 0.433

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, side = max(size.width, size.height), floor = min(side * Self.ledge, size.height - 112), up = floor - side * Self.ledge
            ZStack(alignment: .top) {
                LookProfileButton(role: .portrait, model: model) {
                    Image("gate-niche").resizable().interpolation(.high).frame(width: side, height: side).offset(y: up)
                        .frame(width: size.width, height: floor, alignment: .top)
                        .overlay(alignment: .top) { portrait(side: side, floor: floor, head: side * 0.074 + up) }
                        .clipped()
                }
                Image("gate-niche").resizable().interpolation(.high).frame(width: side, height: side).offset(y: up - floor)
                    .frame(width: size.width, height: size.height - floor, alignment: .top).clipped().padding(.top, floor).allowsHitTesting(false).accessibilityHidden(true)
                VStack(spacing: 0) {
                    Text(model.name).font(GateStyle.font(.title, size: 38)).lineLimit(1).minimumScaleFactor(0.5)
                        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("profile.name")
                    LookProfileButton(role: .title, model: model) {
                        HStack(spacing: 7) {
                            Text(model.title ?? String(localized: "Title")).font(GateStyle.font(.label, size: 16)).lineLimit(1).minimumScaleFactor(13 / 16)
                            GateIcon(symbol: "swap", size: 16)
                        }
                    }
                }
                .foregroundStyle(GateStyle.ink).shadow(color: .white.opacity(0.9), radius: 0, y: 1)
                .padding(.horizontal, 20).padding(.top, floor + side * 0.04)
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            .clipped()
        }
    }

    /// The figure alone, free to reach out over the columns; art whose figure can't be cut out fills the niche. The page's header hangs
    /// over the niche's arch: both begin below its lintel, or the face is behind it.
    @ViewBuilder private func portrait(side: CGFloat, floor: CGFloat, head: CGFloat) -> some View {
        let open = max(head, ArenaMenuStyle.barHeight + 9)
        if let commander = model.commander {
            GateArt(name: commander) { picture in
                if let picture, let hero = picture.hero, let figure = hero.figure, !cut(hero.mask, head: ArtFocus.head(picture.art)) {
                    let tall = min(floor * 0.93, (floor - open - 6) / max(0.5, 1 - hero.crown)), wide = tall * picture.ratio, focus = hero.stance
                    Image(uiImage: figure).resizable().interpolation(.high).frame(width: wide, height: tall)
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0.86), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: Color(hex: 0x4A2E10, opacity: 0.5), radius: 9, x: 5, y: 5)
                        .offset(x: wide * (0.5 - focus))
                        .frame(width: side * Self.niche, height: floor + 4, alignment: .bottom)
                } else if let picture {
                    let shape = UnevenRoundedRectangle(topLeadingRadius: side * Self.niche / 2, topTrailingRadius: side * Self.niche / 2)
                    FocusedArt(head: picture.head) { Image(uiImage: picture.art).resizable().aspectRatio(contentMode: .fill) }.frame(width: side * Self.niche - 2, height: floor - open)
                        .frame(height: floor - head, alignment: .bottom).clipShape(shape)
                        .overlay(shape.strokeBorder(GateStyle.shadow.opacity(0.35), lineWidth: 1)).padding(.top, head)
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        } else {
            // Nobody chosen yet: their initial, a round shield of stone on a step.
            VStack(spacing: -side * 0.012) {
                GateSeat(initial: model.name.prefix(1).uppercased(), seat: 0, size: side * 0.36).shadow(color: Color(hex: 0x4A2E10, opacity: 0.5), radius: 9, x: 5, y: 5).zIndex(1)
                Rectangle().fill(LinearGradient(colors: [Color(hex: 0xFFF6E6), Color(hex: 0xC9B596)], startPoint: .top, endPoint: .bottom)).frame(width: side * 0.27, height: side * 0.05)
                    .overlay(Rectangle().strokeBorder(GateStyle.stoneLine.opacity(0.7), lineWidth: 1))
            }
            .frame(height: floor + 2, alignment: .bottom)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    /// The figure runs out of its picture at a side or the top (a crowd, a dragon): alone it would end in a straight line. Or its head was
    /// left behind (one of fire, of mist).
    private func cut(_ mask: FigureFit.Mask?, head: CGPoint?) -> Bool {
        guard let mask, mask.width > 0, mask.height > 0 else { return false }
        if let head {
            let x = Int(head.x * CGFloat(mask.width)), y = Int(head.y * CGFloat(mask.height)), reach = max(1, mask.width / 40)
            let held = (y - reach...y + reach).reduce(0) { sum, row in sum + (x - reach...x + reach).reduce(0) { $0 + (mask[$1, row] ? 1 : 0) } }
            if held * 4 < (2 * reach + 1) * (2 * reach + 1) { return true }
        }
        return [0, mask.width - 1].contains { x in (0..<mask.height).reduce(0) { $0 + (mask[x, $1] ? 1 : 0) } * 5 > mask.height }
            || (0..<mask.width).reduce(0) { $0 + (mask[$1, 0] ? 1 : 0) } * 6 > mask.width
    }
}

// MARK: Lists

/// Cut into a course of stone.
struct GateHead: View {
    let title: String
    let count: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Text(title).font(GateStyle.font(.title, size: 23)).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            if let count { Text("\(count)").font(GateStyle.font(.number, size: 16)).monospacedDigit().opacity(0.8) }
            Spacer(minLength: 0)
        }
        .foregroundStyle(ArenaMenuStyle.text)
        .shadow(color: .white.opacity(LookSkin.night ? 0 : 0.9), radius: 0, y: 1)
    }
}

/// The joint between two courses: a dark groove with light on its lower edge.
struct GateRule: View {
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(LookSkin.night ? ArenaMenuStyle.text.opacity(0.22) : GateStyle.stoneSide.opacity(0.6))
            Rectangle().fill(.white.opacity(LookSkin.night ? 0 : 0.75))
        }
        .frame(height: 2)
    }
}
