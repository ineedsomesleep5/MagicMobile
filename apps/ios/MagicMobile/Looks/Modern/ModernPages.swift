import SwiftUI

// This look's own pages (LookPages.swift). A part that still calls LookPlain is waiting to be drawn.

/// The Decks page as a magazine: the open deck is its cover, from edge to edge and up behind the clock; the other decks are its table
/// of contents, large names under one another. Touching a name turns the cover to that deck.
struct ModernDecksPage: View {
    let model: LookDecksModel
    let size: CGSize
    @Environment(\.magicReduceMotion) private var reduceMotion
    /// The cover that is being turned away.
    @State private var leaving: LookDeck?
    @State private var turned = 0.0

    private var library: Bool { model.place == .library }
    private var cover: CGFloat { library ? min(480, max(306, size.height * 0.625 - max(0, 600 - size.height) * 0.6)) : min(420, max(300, size.height * 0.5)) }

    var body: some View {
        GeometryReader { page in
            // How far the page lies under the top of the screen: the cover's art fills that too, behind the clock and the page's head.
            scroll(max(20, page.frame(in: .global).minY))
        }
    }

    private func scroll(_ above: CGFloat) -> some View {
        let open = model.open
        return ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    top(open, above).id("cover").zIndex(1)
                    if library { controls }
                    model.notice.padding(.horizontal, 20)
                    if library { contents }
                    ForEach(Array(model.groups.enumerated()), id: \.element.id) { index, group in
                        let decks = group.decks.filter { !$0.tile.chosen }
                        if let title = group.title, !decks.isEmpty, index > 0 || !library { LookHead(title: title, count: group.decks.count).padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 2) }
                        ForEach(decks) { deck in
                            LookDeckButton(deck: deck, model: model) { ModernContentsRow(deck: deck.tile, width: size.width - 40) }
                                .padding(.horizontal, 20)
                                .overlay(alignment: .bottom) { if deck.id != decks.last?.id { LookRule().padding(.horizontal, 20) } }
                        }
                    }
                }
                .padding(.bottom, 44)
                .overlay(alignment: .top) {
                    // Once the cover has moved on, the names pass under the page's head, not through it.
                    LinearGradient(stops: [.init(color: ModernStyle.ground, location: 0.8), .init(color: ModernStyle.ground.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                        .frame(height: above + 14)
                        .visualEffect { strip, place in
                            let gone = -place.frame(in: .scrollView).minY
                            return strip.offset(y: max(0, gone) - above).opacity(min(1, max(0, (gone - 90) / 120)))
                        }
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
            // Open above, for the cover's art; closed at the foot, where the names fade out before the bar.
            .scrollClipDisabled().clipShape(ModernPageClip(above: above))
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [ModernStyle.ground.opacity(0), ModernStyle.ground], startPoint: .top, endPoint: .bottom).frame(height: 40).allowsHitTesting(false).accessibilityHidden(true)
            }
            .onChange(of: open?.id) { old, new in
                guard new != nil else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.4)) { reader.scrollTo("cover", anchor: .top) }
                guard !reduceMotion, let old, let page = model.groups.lazy.flatMap(\.decks).first(where: { $0.id == old }) else { return }
                leaving = page
                turned = 0
                withAnimation(.easeInOut(duration: 0.6)) { turned = 1 } completion: { leaving = nil }
            }
        }
    }

    // MARK: The cover

    private func top(_ open: LookDeck?, _ above: CGFloat) -> some View {
        ZStack(alignment: .top) {
            if let open { LookDeckButton(deck: open, model: model) { face(open, above) } }
            if let leaving {
                face(leaving, above)
                    .overlay { Color.black.opacity(0.55 * turned) }
                    .rotation3DEffect(.degrees(-92 * turned), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.45)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: open == nil ? (library ? 12 : 64) : cover)
        .overlay(alignment: .top) {
            if !library {
                HStack(spacing: 10) {
                    ModernTitle(text: model.title, size: 27).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    model.newDeck
                    model.close
                }
                .padding(.leading, 20).padding(.trailing, 10).frame(height: 56)
            }
        }
        .overlay(alignment: .bottom) {
            if library, open != nil {
                VStack(spacing: 10) {
                    model.tools.frame(maxWidth: .infinity, alignment: .trailing)
                    HStack(spacing: 12) {
                        model.edit.frame(width: 112)
                        model.play
                    }
                    .frame(height: 50)
                }
                .padding(.horizontal, 20).padding(.bottom, 8)
            }
        }
    }

    private func face(_ deck: LookDeck, _ above: CGFloat) -> some View {
        ModernCover(deck: deck.tile, width: size.width, height: cover, above: above, head: library ? 0 : 56, foot: library ? 66 : 8)
            .overlay(alignment: .bottomLeading) {
                ModernCoverLines(deck: deck.tile).frame(maxWidth: library ? size.width - 200 : size.width - 40, alignment: .leading)
                    .padding(.leading, 20).padding(.bottom, library ? 70 : 12)
            }
    }

    // MARK: Between the cover and the contents

    private var controls: some View {
        VStack(spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) {
                    ForEach(Array(model.filters.enumerated()), id: \.element.id) { index, option in
                        if index > 0 { Spacer(minLength: 8) }
                        filter(option)
                    }
                }
                .padding(.leading, 12).padding(.trailing, 17)
                ScrollView(.horizontal) { HStack(spacing: 20) { ForEach(model.filters) { filter($0) } }.padding(.horizontal, 20) }.scrollIndicators(.hidden)
            }
            .frame(height: 46)
            HStack(spacing: 8) {
                model.search
                model.narrow
            }
            .padding(.horizontal, 20)
        }
        .padding(.top, 6)
    }

    private func filter(_ option: LookOption) -> some View {
        LookOptionButton(option: option) { LookWord(title: option.title, on: option.on, size: 18).fixedSize() }
    }

    /// The first heading, with the ways to another deck beside it.
    private var contents: some View {
        HStack(spacing: 8) {
            if let first = model.groups.first, let title = first.title ?? model.filters.first(where: \.on)?.title {
                LookHead(title: title, count: first.decks.count)
            } else {
                Spacer(minLength: 0)
            }
            model.importDeck
            model.newDeck
        }
        .padding(.horizontal, 20).padding(.top, 10)
    }
}

/// A page's own frame, and what lies above it.
private struct ModernPageClip: Shape {
    let above: CGFloat
    func path(in rect: CGRect) -> Path { Path(CGRect(x: rect.minX, y: rect.minY - above, width: rect.width, height: rect.height + above)) }
}

/// A deck in the table of contents: its name as large as its line allows, its colours and its record beside it.
struct ModernContentsRow: View {
    let deck: LookDeckTileModel
    let width: CGFloat

    var body: some View {
        let side = min(136, width * 0.37), room = width - side - 14, size = min(34, max(23, ModernInk.fitting(deck.name, face: .serif(.bold), size: 34, room: room + 8)))
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(deck.name).font(ModernStyle.font(.serif(.bold), size: size)).tracking(-0.03 * size).foregroundStyle(ModernStyle.ink)
                    .lineLimit(size > 23 ? 1 : 2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                if let tag = deck.tag { Text(tag).font(.system(size: 14, weight: .semibold)).foregroundStyle(ArenaMenuStyle.gold).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 5) {
                ArenaPips(colors: deck.colors, size: 17)
                if let detail = deck.detail {
                    Text(detail).font(.system(size: 14, weight: .medium)).foregroundStyle(Color(hex: 0xC9C3B8)).lineLimit(2).minimumScaleFactor(13 / 14).multilineTextAlignment(.trailing)
                }
            }
            .frame(width: side, alignment: .trailing)
        }
        .padding(.vertical, 11)
        .frame(minHeight: 68)
    }
}

/// The deck you bring, as a cover; a page without a deck has its own name and picture there.
struct ModernStage: View {
    let model: LookStageModel
    let size: CGSize
    let top: CGFloat

    private var cover: LookDeckTileModel {
        LookDeckTileModel(name: model.name, commander: model.deck?.commander ?? model.art.commander, colors: model.deck?.colors ?? model.art.colors, art: model.deck?.art ?? .active)
    }

    var body: some View {
        // The back button stands beside the clock's foot; the name begins under it.
        ModernCover(deck: cover, shipped: model.art.shipped?.asset, width: size.width, height: size.height - top, above: top, head: 42, foot: 4).padding(.top, top)
            .overlay(alignment: .topLeading) { Text(model.name).font(.system(size: 13)).opacity(0.01).accessibilityAddTraits(.isHeader).accessibilityIdentifier("play.deck.name").padding(.top, top + 48).padding(.leading, 20) }
            .overlay(alignment: .bottom) {
                HStack(alignment: .center, spacing: 10) {
                    if let deck = model.deck {
                        ArenaPips(colors: deck.colors, size: 19)
                        if let bracket = deck.bracket { LookStageButton(role: .bracket, model: model) { word(bracket.title) } }
                    }
                    Spacer(minLength: 0)
                    LookStageButton(role: .change, model: model) { word(String(localized: "Change deck")).foregroundStyle(ArenaMenuStyle.gold) }
                }
                .foregroundStyle(ModernStyle.ink).padding(.horizontal, 20).padding(.bottom, 2)
            }
            .frame(width: size.width, height: size.height, alignment: .top)
    }

    private func word(_ text: String) -> some View {
        Text(text).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(13 / 15).shadow(color: .black.opacity(0.9), radius: 3, y: 1)
    }
}

/// One of several, in letters: the chosen way to play is a headline with the others on the line under it; a level is a numeral, the
/// chosen one full size.
struct ModernChoice: View {
    let kind: LookChoice.Kind
    let options: [LookOption]

    var body: some View {
        switch kind {
        case .mode: modes
        case .level: levels
        }
    }

    private var modes: some View {
        GeometryReader { proxy in
            let room = proxy.size.width - 40
            VStack(alignment: .leading, spacing: 0) {
                ForEach(options.filter(\.on)) { option in
                    let size = ModernInk.fitting(option.title, size: 58, room: room)
                    LookOptionButton(option: option) {
                        Text(option.title).font(ModernStyle.font(.serif(.heavy), size: size)).tracking(-0.03 * size).foregroundStyle(ModernStyle.accentFill(0xF2DCAE)).lineLimit(1).fixedSize()
                            .frame(height: 68, alignment: .leading)
                    }
                    .padding(.horizontal, 20).transition(.opacity)
                }
                let rest = options.filter { !$0.on }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) {
                        ForEach(Array(rest.enumerated()), id: \.element.id) { index, option in
                            if index > 0 { Spacer(minLength: 14) }
                            other(option)
                        }
                    }
                    .padding(.horizontal, 20)
                    ScrollView(.horizontal) { HStack(spacing: 24) { ForEach(rest) { other($0) } }.padding(.horizontal, 20) }.scrollIndicators(.hidden)
                }
                .frame(height: 48)
            }
        }
        .frame(height: 118)
    }

    private func other(_ option: LookOption) -> some View {
        LookOptionButton(option: option) { Text(option.title).font(ModernStyle.font(.serif(.semibold), size: 20)).foregroundStyle(Color(hex: 0xC9C3B8)).lineLimit(1).fixedSize() }
    }

    private var levels: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(options) { option in
                LookOptionButton(option: option) {
                    VStack(spacing: 6) {
                        Text("\(option.level)").font(ModernStyle.font(.serif(option.on ? .heavy : .medium), size: option.on ? 92 : 48))
                            .foregroundStyle(option.on ? ModernStyle.accentFill(0xF2DCAE) : LinearGradient(colors: [Color(hex: 0x98948C)], startPoint: .top, endPoint: .bottom))
                            // Each numeral stands on the same line, whatever its size.
                            .alignmentGuide(.bottom) { $0[.firstTextBaseline] }.frame(height: 68, alignment: .bottom)
                        LookWord(title: option.title, on: option.on, size: 18)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

/// Your rank as a headline: its name across the page, the emblem standing in front of it, the division beside that.
struct ModernRankStage: View {
    let model: LookRankModel

    private var fill: LinearGradient { ModernStyle.accentFill(0xF4C968) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GeometryReader { proxy in headline(proxy.size.width) }.frame(height: 292)
            LookBar(share: model.share, tint: ArenaMenuStyle.win).padding(.top, 14)
            model.play.frame(height: 60).padding(.top, 20)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(model.record).foregroundStyle(ModernStyle.ink)
                Spacer(minLength: 0)
                Text(model.season).foregroundStyle(Color(hex: 0xC9C3B8))
            }
            .font(.system(size: 15, weight: .medium)).lineLimit(1).minimumScaleFactor(13 / 15).padding(.top, 14)
        }
        .frame(maxWidth: .infinity)
    }

    private func headline(_ width: CGFloat) -> some View {
        let numeral = model.placing ? "" : model.position.divisionNumeral
        let words = ModernMasthead(model.placing ? model.title : model.position.tier.name, room: width, tallest: 112, most: 160), foot = words.height + 14
        return ZStack(alignment: .topLeading) {
            ForEach(Array(words.lines.enumerated()), id: \.offset) { _, line in line.view(from: -2, fill: fill).offset(y: 14) }
            RankBadge(position: model.position, size: 178, showsPips: false, unplaced: model.placing)
                .shadow(color: .black.opacity(0.7), radius: 10, y: 6)
                .offset(x: -8, y: foot - 16)
            VStack(alignment: .leading, spacing: 4) {
                if !numeral.isEmpty { Text(numeral).font(ModernStyle.font(.serif(.heavy), size: 92)).tracking(-2).foregroundStyle(ModernStyle.ink).lineLimit(1).frame(height: 78) }
                Text(model.next).font(ModernStyle.font(.serif(.semibold), size: 20)).foregroundStyle(Color(hex: 0xE9E3D7)).lineLimit(3).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: width - 188, alignment: .leading).offset(x: 188, y: foot + 20)
        }
        .frame(width: width, height: 292, alignment: .topLeading)
        .accessibilityElement(children: .ignore).accessibilityLabel(model.title).accessibilityValue(model.next).accessibilityAddTraits(.isHeader)
    }
}

/// Your profile is the cover story: your name as the masthead, your commander in front of it, the title you wear at its foot.
struct ModernProfileStage: View {
    let model: LookProfileModel

    var body: some View {
        GeometryReader { proxy in
            LookProfileButton(role: .portrait, model: model) {
                ModernCover(deck: LookDeckTileModel(name: model.name, commander: model.commander, colors: []), width: proxy.size.width, height: proxy.size.height, above: 0, head: 46, foot: 8)
            }
            .overlay(alignment: .topLeading) { Text(model.name).font(.system(size: 13)).opacity(0.01).accessibilityAddTraits(.isHeader).accessibilityIdentifier("profile.name").padding(.top, 60).padding(.leading, 20).allowsHitTesting(false) }
            .overlay(alignment: .bottom) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    if let title = model.title { Text(title).font(ModernStyle.font(.serif(.semibold), size: 22)).foregroundStyle(ModernStyle.ink).lineLimit(2).minimumScaleFactor(0.8) }
                    Spacer(minLength: 0)
                    LookProfileButton(role: .title, model: model) { Text(String(localized: "Title")).font(.system(size: 15, weight: .semibold)).foregroundStyle(ArenaMenuStyle.gold) }
                }
                .shadow(color: .black.opacity(0.9), radius: 3, y: 1).padding(.horizontal, 20).padding(.bottom, 4)
            }
        }
    }
}

/// A heading: plain words in the accent, quieter than the large names it stands over.
struct ModernHead: View {
    let title: String
    let count: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).foregroundStyle(ArenaMenuStyle.gold)
            if let count { Text("\(count)").monospacedDigit().foregroundStyle(Color(hex: 0xA9A59E)) }
            Spacer(minLength: 0)
        }
        .font(.system(size: 17, weight: .semibold)).lineLimit(1)
    }
}

struct ModernRule: View {
    var body: some View { Rectangle().fill(ModernStyle.ink.opacity(0.2)).frame(height: 0.5) }
}
