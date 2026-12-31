import SwiftUI

// Ink's own heads of pages, choices and lists (LookPages.swift). The Decks page is in InkDecks.swift.

// MARK: The head of a page that starts a game

/// The deck you bring, as the same splash that opened on the Decks page, up under the clock.
struct InkStage: View {
    let model: LookStageModel
    let size: CGSize
    let top: CGFloat
    @Environment(\.inkTint) private var tint

    var body: some View {
        let accent = Color(hex: InkStyle.accent(tint))
        InkPoster(title: model.name, commander: model.art.commander, colors: model.deck?.colors ?? model.art.colors, printing: model.deck?.art ?? .active,
                  shipped: model.art.shipped, size: size, top: top + 46, above: top) {
            if let deck = model.deck {
                ArenaPips(colors: deck.colors, size: 19).fixedSize()
                if let bracket = deck.bracket {
                    LookStageButton(role: .bracket, model: model) { Text(bracket.title).foregroundStyle(Color(hex: InkStyle.bone)) }
                }
            }
            Spacer(minLength: 0)
            LookStageButton(role: .change, model: model) {
                HStack(spacing: 7) {
                    Text(String(localized: "Change deck"))
                    Image(systemName: "arrow.left.arrow.right").font(.system(size: 15, weight: .heavy))
                }
                .foregroundStyle(accent)
            }
            .layoutPriority(1)
        }
        .accessibilityElement(children: .contain)
        .overlay(alignment: .bottomLeading) {
            // The name is drawn letter by letter; this is what is read aloud.
            Color.clear.frame(width: size.width * 0.8, height: 60).padding(.bottom, 50).allowsHitTesting(false)
                .accessibilityElement().accessibilityLabel(model.name).accessibilityAddTraits(.isHeader).accessibilityIdentifier("play.deck.name")
        }
        .animation(.easeOut(duration: 0.25), value: model.art.key)
    }
}

// MARK: One of several

struct InkChoice: View {
    let kind: LookChoice.Kind
    let options: [LookOption]

    var body: some View {
        switch kind {
        case .mode: InkWays(options: options)
        case .level: InkLevels(options: options)
        }
    }
}

/// The ways to play as a strip of panels: the chosen one wide, in colour and standing out of the strip, the rest narrow and grey.
private struct InkWays: View {
    let options: [LookOption]
    @Environment(\.inkTint) private var tint

    private static let height: CGFloat = 118, out: CGFloat = 9, lean: CGFloat = 16, gutter: CGFloat = 5, slope: CGFloat = 0.03

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width, slim = width / (CGFloat(options.count) + 1.1), at = options.firstIndex(where: \.on)
            ZStack(alignment: .topLeading) {
                InkQuad(corners: corners(-10, width + 10, width: width, inset: Self.out - 4, lean: 0)).fill(Color(hex: InkStyle.bone))
                ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                    let left = CGFloat(index) * slim + (at.map { index > $0 } ?? false ? slim * 1.1 : 0), right = left + (option.on ? slim * 2.1 : slim)
                    let quad = InkQuad(corners: corners(index == 0 ? -20 : left + Self.gutter / 2, index == options.count - 1 ? width + 20 : right - Self.gutter / 2,
                                                        width: width, inset: option.on ? 1.5 : Self.out, lean: Self.lean))
                    way(option, index: index, quad: quad, screen: width).zIndex(option.on ? 1 : 0)
                }
            }
        }
        .frame(height: Self.height)
    }

    /// The strip climbs like every line that crosses a page.
    private func corners(_ left: CGFloat, _ right: CGFloat, width: CGFloat, inset: CGFloat, lean: CGFloat) -> [CGPoint] {
        func y(_ x: CGFloat) -> CGFloat { -Self.slope * (x - width / 2) }
        let top = inset + Self.slope * width / 2, foot = Self.height - inset - Self.slope * width / 2, half = lean / 2
        return [CGPoint(x: left + half, y: top + y(left)), CGPoint(x: right + half, y: top + y(right)), CGPoint(x: right - half, y: foot + y(right)), CGPoint(x: left - half, y: foot + y(left))]
    }

    private func way(_ option: LookOption, index: Int, quad: InkQuad, screen: CGFloat) -> some View {
        let frame = quad.bounds, own = InkQuad(corners: quad.corners.map { CGPoint(x: $0.x - frame.minX, y: $0.y - frame.minY) })
        // What of the panel is on the screen, at its foot.
        let left = max(quad.corners[3].x, 0), right = min(quad.corners[2].x, screen - 1), accent = Color(hex: InkStyle.accent(tint))
        let word = InkShout.fit(option.title, width: right - left - (option.on ? 14 : 5), height: 48, tall: option.on ? 27 : 15, edge: option.on ? 3.5 : 2.5, most: 2)
        return LookOptionButton(option: option) {
            ZStack(alignment: .topLeading) {
                Color(hex: InkStyle.ink)
                if let art = option.art { ArenaFocusedArt(art: art).saturation(option.on ? 1 : 0).brightness(option.on ? 0 : -0.12) }
                LinearGradient(colors: [Color(hex: InkStyle.ink, opacity: 0), Color(hex: InkStyle.ink, opacity: 0.85)], startPoint: UnitPoint(x: 0.5, y: 0.4), endPoint: .bottom)
            }
            .frame(width: frame.width, height: frame.height)
            .clipShape(own)
            .overlay { own.stroke(option.on ? accent : Color(hex: InkStyle.ink), lineWidth: option.on ? 4 : 2) }
            .overlay(alignment: .bottomLeading) {
                InkShout(fit: word, color: option.on ? InkStyle.accent(tint) : InkStyle.bone, edge: option.on ? 3.5 : 2.5, drop: option.on ? 2 : 0, alignment: .center).fixedSize()
                    .modifier(InkClimb(slope: Self.slope))
                    .frame(width: right - left).padding(.leading, left - frame.minX + (index == 0 ? 0 : 3)).padding(.bottom, option.on ? 13 : 9)
            }
        }
        .frame(width: frame.width, height: frame.height)
        .offset(x: frame.minX, y: frame.minY)
    }
}

/// How strong the opponent is, in cuts of the blade: one, two, three.
private struct InkLevels: View {
    let options: [LookOption]
    @Environment(\.inkTint) private var tint

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(options) { option in
                LookOptionButton(option: option) {
                    VStack(spacing: 5) {
                        ZStack {
                            ForEach(0..<max(1, option.level), id: \.self) { cut in
                                // Cuts of one hand: side by side, the middle one of three the longest.
                                let long: CGFloat = (option.on ? 70 : 52) * (option.level == 3 && cut != 1 ? 0.84 : 1)
                                Image("ink-slash").resizable().foregroundStyle(Color(hex: option.on ? InkStyle.accent(tint) : 0x827D88))
                                    .frame(width: long, height: option.on ? 13 : 9).rotationEffect(.degrees(-58))
                                    .offset(x: (CGFloat(cut) - CGFloat(option.level - 1) / 2) * (option.on ? 21 : 16))
                            }
                        }
                        .frame(height: 60)
                        InkWord(title: option.title, on: option.on, size: 20)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

// MARK: Ranked

/// A poster of your rank: the medal thrown on the bright field with ink bursting behind it, the rank across its foot.
struct InkRankStage: View {
    let model: LookRankModel
    @Environment(\.inkTint) private var tint

    private static let poster: CGFloat = 286, medal: CGFloat = 212

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in poster(proxy.size.width + 32).offset(x: -16) }.frame(height: Self.poster)
            track.padding(.top, 12)
            // Long languages take a line for each.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) { next; Spacer(minLength: 0); season }
                VStack(alignment: .leading, spacing: 2) { next; season }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(InkStyle.font(.label, 18)).lineLimit(1).padding(.top, 7)
            model.play.frame(height: 64).padding(.top, 16)
            Text(model.record).font(InkStyle.font(.label, 18)).foregroundStyle(Color(hex: 0xB3AC9F)).lineLimit(1).minimumScaleFactor(0.72).padding(.top, 9)
        }
        // The page keeps 6 points over its first part; the field joins the header's.
        .padding(.top, -6)
    }

    private var next: some View { Text(model.next).foregroundStyle(Color(hex: InkStyle.bone)) }
    private var season: some View { Text(model.season).foregroundStyle(Color(hex: 0xB3AC9F)) }

    private func poster(_ w: CGFloat) -> some View {
        let accent = Color(hex: InkStyle.accent(tint)), ink = Color(hex: InkStyle.ink), h = Self.poster
        let word = InkShout.fit(model.title, width: w - 24, height: 104, tall: min(76, w * 0.19), edge: 5, most: 1)
        return ZStack(alignment: .topLeading) {
            accent.frame(width: w, height: h)
            Image("ink-halftone").resizable().foregroundStyle(ink.opacity(0.3)).frame(width: w, height: w / 3).offset(y: h - w / 3 - 20)
            Image("ink-burst").resizable().foregroundStyle(ink).frame(width: w * 1.25, height: w * 1.5).offset(x: -w * 0.13, y: -w * 0.36)
            // Its division is in the words across it.
            RankEmblem(tier: model.position.tier, size: Self.medal).saturation(model.placing ? 0 : 1)
                .background { Circle().fill(ink).padding(6).offset(x: 9, y: 11) }
                .rotationEffect(.degrees(-7)).position(x: w * 0.5, y: 8 + Self.medal / 2)
            ZStack(alignment: .bottom) {
                VStack(spacing: -1) { Image("ink-sheet-edge").resizable().frame(width: w + 8, height: 50); Rectangle().frame(width: w + 8, height: 50) }.foregroundStyle(ink).offset(y: 36)
                InkShout(fit: word, edge: 5, drop: 4).fixedSize().padding(.bottom, 8).accessibilityHidden(true)
            }
            .frame(width: w, height: h, alignment: .bottom).modifier(InkClimb(slope: 0.08))
        }
        .frame(width: w, height: h, alignment: .topLeading).clipped()
        .background(alignment: .top) { accent.frame(height: 400).offset(y: -399) }
        .accessibilityElement().accessibilityLabel(model.title).accessibilityAddTraits(.isHeader)
    }

    /// The brush runs as far as you have come; three cuts part the tier's four steps.
    private var track: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, share = CGFloat(min(max(model.share, 0), 1))
            ZStack(alignment: .leading) {
                Rectangle().fill(Color(hex: 0x4B4853)).frame(width: w, height: 3)
                Image("ink-button-main").resizable().foregroundStyle(Color(hex: InkStyle.accent(tint)))
                    .frame(width: w * 1.22, height: 40).offset(y: -3)
                    .mask(alignment: .leading) { InkSlab(cut: 14, rise: 0).frame(width: share > 0 ? max(20, w * share + 7) + 20 : 0).offset(x: -20) }
                if !model.placing {
                    ForEach(1..<4) { step in
                        InkSlab(cut: 7, rise: 0).fill(Color(hex: CGFloat(step) * 0.25 < share ? InkStyle.ink : InkStyle.bone)).frame(width: 11, height: 26).offset(x: w * CGFloat(step) / 4 - 5)
                    }
                }
            }
            .frame(width: w, height: 30, alignment: .leading)
        }
        .frame(height: 30).accessibilityHidden(true)
    }
}

// MARK: Your profile

/// You on a poster: a narrow print, the blade's cut, and your commander stepping out of the wide one, your name across both.
struct InkProfileStage: View {
    let model: LookProfileModel
    @Environment(\.inkTint) private var tint

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, w = size.width, accent = InkStyle.accent(tint), ink = Color(hex: InkStyle.ink)
            let name = InkShout.fit(model.name, width: w - 24, height: size.height * 0.32, tall: min(84, w * 0.2), edge: 5, most: 2)
            ZStack(alignment: .topLeading) {
                LookProfileButton(role: .portrait, model: model) {
                    ZStack(alignment: .topLeading) {
                        Color(hex: accent)
                        Image("ink-burst").resizable().foregroundStyle(ink).frame(width: w * 1.1, height: w * 1.5).offset(x: w * 0.02, y: -w * 0.2)
                        InkHero(name: model.commander ?? "", accent: accent, panel: InkQuad(corners: [CGPoint(x: w * 0.33, y: 62), CGPoint(x: w + 4, y: 30), CGPoint(x: w + 4, y: size.height), CGPoint(x: w * 0.2, y: size.height)]),
                                second: InkQuad(corners: [CGPoint(x: -4, y: 96), CGPoint(x: w * 0.295, y: 82), CGPoint(x: w * 0.17, y: size.height), CGPoint(x: -4, y: size.height)]),
                                width: w, reach: 30, bleeds: true, line: 4)
                        blade(w, size.height)
                    }
                    .frame(width: w, height: size.height, alignment: .topLeading).clipped()
                }
                ZStack(alignment: .bottom) {
                    VStack(spacing: -1) { Image("ink-sheet-edge").resizable().frame(width: w + 8, height: 60); Rectangle().frame(width: w + 8, height: 60) }
                        .foregroundStyle(ink).offset(y: 34).allowsHitTesting(false)
                    VStack(alignment: .leading, spacing: 0) {
                        InkShout(fit: name, edge: 5, drop: 4).fixedSize().padding(.leading, 9).allowsHitTesting(false)
                        LookProfileButton(role: .title, model: model) {
                            HStack(spacing: 8) {
                                Text(model.title ?? String(localized: "Title")).font(InkStyle.font(.label, 23)).lineLimit(1).minimumScaleFactor(0.65)
                                Image(systemName: "pencil").font(.system(size: 15, weight: .black))
                            }
                            .foregroundStyle(Color(hex: accent)).padding(.horizontal, 15)
                        }
                        .frame(height: 40)
                    }
                    .frame(width: w, alignment: .leading).padding(.bottom, w * 0.04)
                }
                .frame(width: w, height: size.height, alignment: .bottom).modifier(InkClimb(slope: 0.1))
            }
            .frame(width: w, height: size.height, alignment: .topLeading).clipped()
            .background(alignment: .top) { Color(hex: accent).frame(height: 400).offset(y: -399) }
            .overlay(alignment: .bottomLeading) {
                Color.clear.frame(width: w * 0.8, height: 60).padding(.bottom, 60).allowsHitTesting(false)
                    .accessibilityElement().accessibilityLabel(model.name).accessibilityAddTraits(.isHeader).accessibilityIdentifier("profile.name")
            }
        }
    }

    /// The line of bone between the two cuts.
    private func blade(_ w: CGFloat, _ h: CGFloat) -> some View {
        let head = CGPoint(x: w * 0.325, y: 40), foot = CGPoint(x: w * 0.18, y: h), long = hypot(head.x - foot.x, head.y - foot.y)
        return Image("ink-slash").resizable().foregroundStyle(Color(hex: InkStyle.bone)).frame(width: long * 1.06, height: 17)
            .rotationEffect(.radians(atan2(foot.y - head.y, foot.x - head.x))).position(x: (head.x + foot.x) / 2, y: (head.y + foot.y) / 2)
    }
}

// MARK: Lists

/// A caption in a comic: a strip of paper torn off at its end, coming in from the page's edge.
struct InkHead: View {
    let title: String
    let count: Int?

    var body: some View {
        InkStrip(title: title, count: count, paper: InkStyle.bone, word: InkStyle.ink, size: 21, lead: 26).padding(.leading, -26)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A cut drawn from left to right, running out thin.
struct InkRule: View {
    var body: some View {
        GeometryReader { proxy in
            Path { path in
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: proxy.size.width, y: 1.2))
                path.addLine(to: CGPoint(x: 0, y: 2.5))
                path.closeSubpath()
            }
            .fill(Color(hex: InkStyle.bone, opacity: 0.3))
        }
        .frame(height: 2.5)
    }
}
