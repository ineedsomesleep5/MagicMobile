import SwiftUI

// Tavern's other pages (LookPages.swift): your box on the counter before a game, inn signs for the ways to play, candles for how
// strong the opponent is, the oak wreath round your rank and your commander's portrait in a carved frame.

// MARK: Before a game

struct InnStage: View {
    let model: LookStageModel
    let size: CGSize
    let top: CGFloat

    private var k: CGFloat { size.width / 390 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            InnGround(page: .play).frame(width: size.width, height: size.width * 844 / 390).frame(width: size.width, height: size.height, alignment: .top).clipped()
            if let deck = model.deck { counter(deck) } else { sign }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .overlay(alignment: .bottom) { Color.black.opacity(0.7).frame(height: 2) }
        .clipped()
    }

    /// Your deck's box on the counter, its lid up: a tap takes you to the shelves.
    private func counter(_ deck: LookDeckTileModel) -> some View {
        // The back button keeps the corner over the box.
        let wide = min(134 * k, (size.height - 34 * k - top - 48) / InnCase.Kind.open.tall)
        let box = InnCaseView(kind: .open, commander: deck.commander, colors: deck.colors, art: deck.art, width: wide)
        let words = 27 * k + wide + 18 * k
        return ZStack(alignment: .topLeading) {
            Image("inn-niche").resizable().frame(width: size.width, height: 298 * k).frame(width: size.width, height: size.height, alignment: .bottom).accessibilityHidden(true)
            lantern
            Group {
                if model.change != nil {
                    LookStageButton(role: .change, model: model) { box.overlay(alignment: .bottomTrailing) { InnSwap().offset(x: 12, y: -14 * k) } }
                } else { box }
            }
            .id(deck.commander).transition(.opacity)
            .offset(x: 27 * k, y: size.height - 34 * k - wide * InnCase.Kind.open.tall)
            VStack(alignment: .leading, spacing: 4) {
                name(25, lines: 3)
                if !deck.colors.isEmpty { ArenaPips(colors: deck.colors, size: 18) }
                if let bracket = deck.bracket {
                    LookStageButton(role: .bracket, model: model) { Text(bracket.title).font(InnStyle.label(15, .heavy)).foregroundStyle(InnStyle.picked).lineLimit(1).minimumScaleFactor(0.87) }
                }
            }
            .innOnWood()
            .frame(width: size.width - words - 20 * k, height: size.height - 30 * k, alignment: .bottomLeading).offset(x: words)
        }
        .animation(.easeOut(duration: 0.25), value: model.art.key)
    }

    /// A page without a deck of yours: its picture hangs as the inn's sign.
    private var sign: some View {
        let tall = size.height - top - 58, wide = min(size.width - 90, tall * innBoardRatio)
        return VStack(spacing: 6) {
            InnBoard(width: wide) { model.art }
            name(28, lines: 1)
        }
        .frame(width: size.width).padding(.top, top + 4).innOnWood()
    }

    /// The lantern on its hook under the niche's beam, the boards behind it in its light.
    private var lantern: some View {
        // On the smallest phones the beam is above the screen: the lantern still hangs whole.
        let head = max(size.height - 298 * k, top - 62)
        return ZStack(alignment: .topLeading) {
            Inn3DGlow(.lantern, picture: Inn3DLight.lantern).frame(width: 186.67 * k, height: 186.67 * k).offset(x: 203.33 * k, y: head + 3.33 * k).blendMode(.plusLighter)
            Inn3D(.lantern, zoom: k).offset(x: 280.6 * k, y: head + 11 * k)
        }
    }

    private func name(_ size: CGFloat, lines: Int) -> some View {
        Text(model.name).font(InnStyle.font(.title, size)).foregroundStyle(Color(hex: 0xFFEFD2)).lineLimit(lines).minimumScaleFactor(0.6).lineSpacing(-2)
            .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("play.deck.name")
    }
}

/// Another one instead of this: a brass stud with two arrows cut into it.
struct InnSwap: View {
    var body: some View {
        Circle().fill(InnStyle.brass)
            .overlay { Circle().strokeBorder(Color(hex: 0x4A260C), lineWidth: 1) }
            .overlay { Circle().inset(by: 2).stroke(Color(hex: 0xFFF3CF, opacity: 0.55), lineWidth: 0.75) }
            .overlay { Image("inn-swap").resizable().foregroundStyle(Color(hex: 0x3A160A)).padding(6) }
            .frame(width: 30, height: 30).shadow(color: .black.opacity(0.65), radius: 2.5, y: 2)
    }
}

private let innBoardRatio: CGFloat = 330.0 / 469

/// An inn sign on its chains with a picture painted on it.
struct InnBoard<Picture: View>: View {
    let width: CGFloat
    @ViewBuilder let picture: () -> Picture

    var body: some View {
        let tall = width / innBoardRatio
        ZStack {
            Color(hex: 0x2A130A).overlay { picture() }
                .frame(width: width * 0.88, height: tall * 0.88).clipped()
                // The painted wood ends inside the rim, which is curved at the top and the foot.
                .mask { UnevenRoundedRectangle(topLeadingRadius: width * 0.3, bottomLeadingRadius: width * 0.3, bottomTrailingRadius: width * 0.3, topTrailingRadius: width * 0.3, style: .continuous)
                    .overlay { Rectangle().padding(.vertical, tall * 0.075) } }
                .offset(y: tall * 0.0265)
            Image("inn-board").resizable().accessibilityHidden(true)
        }
        .frame(width: width, height: tall)
    }
}

// MARK: One of several

struct InnChoice: View {
    let kind: LookChoice.Kind
    let options: [LookOption]

    var body: some View {
        switch kind {
        case .mode: signs
        case .level: candles
        }
    }

    /// The ways to play hang from the smith's rail, the chosen sign larger and lit.
    private var signs: some View {
        GeometryReader { proxy in
            let gap: CGFloat = 5, count = CGFloat(max(1, options.count)), room = proxy.size.width - 20 - gap * (count - 1)
            let large = min(84, room - (count - 1) * 58), slim = min(76, (room - large) / max(1, count - 1))
            HStack(alignment: .top, spacing: gap) {
                ForEach(options) { option in
                    let wide = option.on ? large : slim
                    LookOptionButton(option: option) {
                        InnBoard(width: wide) {
                            ZStack(alignment: .bottom) {
                                if let art = option.art { ArenaFocusedArt(art: art).saturation(option.on ? 1 : 0.6) }
                                LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: InnStyle.night.opacity(0.9), location: 0.74)], startPoint: .top, endPoint: .bottom)
                                if !option.on { InnStyle.night.opacity(0.3) }
                            }
                        }
                        .overlay(alignment: .bottom) {
                            InnFittingWord(text: option.title, size: option.on ? 17 : 13, color: option.on ? InnStyle.picked : Color(hex: 0xF3E2C2))
                                .innOnWood().padding(.horizontal, wide * 0.075).padding(.bottom, wide * (option.on ? 0.17 : 0.14))
                        }
                    }
                    .background { if option.on { RadialGradient(colors: [Color(hex: 0xFF9A3C, opacity: 0.5), .clear], center: .center, startRadius: 10, endRadius: large * 0.95).padding(-large * 0.45).allowsHitTesting(false) } }
                }
            }
            .frame(width: proxy.size.width)
            .overlay(alignment: .top) { Image("inn-rail").resizable().frame(height: 6).shadow(color: .black.opacity(0.7), radius: 2, y: 2).offset(y: -2).allowsHitTesting(false).accessibilityHidden(true) }
        }
        .frame(height: 120).padding(.top, 2)
    }

    /// One, two or three candles on a shelf.
    private var candles: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(options) { option in
                LookOptionButton(option: option) {
                    VStack(spacing: 4) {
                        Inn3D([.candle1, .candle2, .candle3][min(3, max(1, option.level)) - 1], bright: option.on)
                            .frame(height: 88, alignment: .bottom)
                        LookWord(title: option.title, on: option.on, size: 18).padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                }
                .background(alignment: .top) {
                    if option.on { Inn3DGlow([.candle1, .candle2, .candle3][min(3, max(1, option.level)) - 1], picture: Inn3DLight.halo).frame(width: 190, height: 190).offset(y: -70).blendMode(.plusLighter) }
                }
            }
        }
        .background(alignment: .top) { InnPlank(dark: 0.1).frame(height: 15).padding(.horizontal, -20).offset(y: 81).shadow(color: .black.opacity(0.7), radius: 5, y: 5) }
    }
}

/// A word that is never cut: over two lines where it has two words, smaller only as far as it still reads.
struct InnFittingWord: View {
    let text: String
    let size: CGFloat
    let color: Color

    var body: some View {
        Text(text.replacingOccurrences(of: " ", with: "\n")).font(InnStyle.label(size, .heavy)).foregroundStyle(color)
            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).lineSpacing(-3).frame(maxWidth: .infinity)
    }
}

// MARK: Ranked

struct InnRankStage: View {
    let model: LookRankModel

    var body: some View {
        VStack(spacing: 0) {
            Text(model.season).font(InnStyle.label(15, .semibold)).opacity(0.85).padding(.bottom, 10)
            Image("inn-wreath").resizable().scaledToFit().frame(width: 262)
                .overlay { RankBadge(position: model.position, size: 146, showsPips: false, unplaced: model.placing).offset(y: -8) }
                .background { RadialGradient(colors: [Color(hex: 0xFFA443, opacity: 0.42), .clear], center: .center, startRadius: 20, endRadius: 190).frame(width: 380, height: 380).allowsHitTesting(false) }
                .accessibilityElement(children: .combine)
            Text(model.title).font(InnStyle.font(.title, 38)).foregroundStyle(Color(hex: 0xFFDC92)).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 2).accessibilityAddTraits(.isHeader)
            InnBar(share: model.share, tint: Color(hex: 0xFFC14F)).frame(width: 210).padding(.top, 8)
            Text(model.next).font(InnStyle.label(16, .semibold)).multilineTextAlignment(.center).padding(.top, 9)
            model.play.frame(height: 60).padding(.horizontal, 34).padding(.top, 18)
            Text(model.record).font(InnStyle.label(15, .semibold)).opacity(0.85).padding(.top, 12)
        }
        .innOnWood().foregroundStyle(InnStyle.ink).frame(maxWidth: .infinity)
    }
}

// MARK: Your profile

struct InnProfileStage: View {
    let model: LookProfileModel

    var body: some View {
        GeometryReader { proxy in
            // The painting's frame, 780 by 977, its opening at 109, 256 to 674, 855.
            let hang: CGFloat = 30, tall = proxy.size.height - 96 - hang, wide = tall * 780 / 977
            VStack(spacing: 0) {
                LookProfileButton(role: .portrait, model: model) {
                    ZStack(alignment: .topLeading) {
                        ArenaArt(name: model.commander ?? "", colors: [], variant: .inspection, focus: 0.16)
                            .overlay {
                                // The frame's own shadow on the picture.
                                Rectangle().strokeBorder(Color.black.opacity(0.75), lineWidth: 7).blur(radius: 5)
                            }
                            .frame(width: wide * 0.73, height: tall * 0.618).clipped()
                            .offset(x: wide * 0.137, y: tall * 0.26)
                        Image("inn-frame").resizable()
                        // The chains go on up, behind the header.
                        ForEach(1..<4, id: \.self) { link in
                            Image("inn-frame").resizable().frame(width: wide, height: tall).frame(height: tall * 0.055, alignment: .top).clipped().offset(y: -tall * 0.055 * CGFloat(link) + CGFloat(link))
                        }
                    }
                    .frame(width: wide, height: tall, alignment: .topLeading)
                }
                .background { RadialGradient(colors: [Color(hex: 0xFF9A3C, opacity: 0.4), .clear], center: .center, startRadius: 60, endRadius: wide * 0.95).padding(-wide * 0.4).allowsHitTesting(false) }
                .shadow(color: .black.opacity(0.6), radius: 10, x: 5, y: 9).padding(.top, hang)
                Text(model.name).font(InnStyle.font(.title, 36)).foregroundStyle(Color(hex: 0xFFEFD2)).lineLimit(1).minimumScaleFactor(0.5).innOnWood()
                    .frame(height: 48).padding(.horizontal, 16).accessibilityAddTraits(.isHeader).accessibilityIdentifier("profile.name")
                LookProfileButton(role: .title, model: model) {
                    HStack(spacing: 8) {
                        Text(model.title ?? String(localized: "Title")).font(InnStyle.label(17, .heavy)).foregroundStyle(InnStyle.picked).innOnWood()
                        InnSwap().scaleEffect(0.8)
                    }
                }
            }
            .frame(width: proxy.size.width)
        }
    }
}

// MARK: Lists

/// A heading cut into the wood, its groove running on to the edge.
struct InnHead: View {
    let title: String
    let count: Int?

    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(InnStyle.font(.title, 21)).foregroundStyle(Color(hex: 0xFFDC92)).innOnWood().layoutPriority(1)
            if let count { Text("\(count)").font(InnStyle.label(16, .heavy)).monospacedDigit().foregroundStyle(InnStyle.ink).innOnWood() }
            InnRule().mask { LinearGradient(colors: [.black, .black.opacity(0.1)], startPoint: .leading, endPoint: .trailing) }
        }
    }
}

/// The seam between two boards: a dark cut, its lower edge catching the fire.
struct InnRule: View {
    var body: some View {
        VStack(spacing: 0) {
            Color.black.opacity(0.62).frame(height: 1.5)
            Color(hex: 0xE09A4E, opacity: 0.34).frame(height: 1)
        }
    }
}
