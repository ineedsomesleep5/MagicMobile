import SwiftUI

// The parts of LookPages.swift as a look has them until it draws its own: the app's layout with the look's own colours, letters,
// deck picture and buttons.

struct LookPlainDecksPage: View {
    let model: LookDecksModel
    let size: CGSize

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text(model.title).font(ArenaMenuStyle.title(32)).foregroundStyle(ArenaMenuStyle.text).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                model.importDeck
                model.newDeck
                model.close
            }
            .padding(.horizontal, 16)
            if model.search != nil { HStack(spacing: 8) { model.search; model.narrow }.padding(.horizontal, 16) }
            if !model.filters.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 14) { ForEach(model.filters) { option in LookOptionButton(option: option) { LookWord(title: option.title, on: option.on, size: 16) } } }.padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
            }
            model.notice.padding(.horizontal, 16)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(model.groups) { group in
                        if let title = group.title { LookHead(title: title, count: group.decks.count).padding(.top, 8) }
                        if model.place == .chooser {
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                                ForEach(group.decks) { deck in LookDeckButton(deck: deck, model: model) { LookDeckTile(model: deck.tile).frame(height: 126) } }
                            }
                        } else {
                            ForEach(group.decks) { deck in
                                LookDeckButton(deck: deck, model: model) { LookDeckTile(model: deck.tile).frame(height: deck.tile.chosen ? 190 : 126) }
                                if deck.tile.chosen { HStack(spacing: 6) { model.tools; model.edit; model.play }.frame(height: 46) }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
        }
        .padding(.top, 8)
    }
}

struct LookPlainStage: View {
    let model: LookStageModel
    let size: CGSize
    let top: CGFloat

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            model.art.id(model.art.key).transition(.opacity).frame(width: size.width, height: size.height).clipped()
                .overlay {
                    LinearGradient(stops: [.init(color: ArenaGlass.ground.opacity(0.5), location: 0), .init(color: .clear, location: 0.26), .init(color: .clear, location: 0.42),
                                           .init(color: ArenaGlass.ground.opacity(0.82), location: 0.8), .init(color: ArenaGlass.ground, location: 1)], startPoint: .top, endPoint: .bottom)
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 10) {
                    Text(model.name).font(ArenaMenuStyle.title(29)).lineLimit(2).minimumScaleFactor(0.7).shadow(color: ArenaMenuStyle.shade.opacity(0.9), radius: 5, y: 1)
                        .accessibilityIdentifier("play.deck.name")
                    if let deck = model.deck { ArenaPips(colors: deck.colors, size: 17) }
                }
                HStack(spacing: 10) {
                    if let bracket = model.deck?.bracket { LookStageButton(role: .bracket, model: model) { Text(bracket.title).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(SwellStyle.bracket(bracket.rawValue)) } }
                    Spacer(minLength: 0)
                    LookStageButton(role: .change, model: model) { Text(String(localized: "Change deck")).font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.gold) }
                }
            }
            .foregroundStyle(ArenaMenuStyle.text).padding(.horizontal, 20).padding(.bottom, 10)
        }
        .animation(.easeOut(duration: 0.25), value: model.art.key)
    }
}

struct LookPlainChoice: View {
    let kind: LookChoice.Kind
    let options: [LookOption]

    var body: some View {
        switch kind {
        case .mode:
            GeometryReader { proxy in
                let gap: CGFloat = 8, slim = (proxy.size.width - 40 - gap * CGFloat(max(0, options.count - 1))) / (CGFloat(options.count) + 1)
                HStack(spacing: gap) {
                    ForEach(options) { option in
                        LookOptionButton(option: option) {
                            ZStack(alignment: .bottom) {
                                if let art = option.art { ArenaFocusedArt(art: art).saturation(option.on ? 1 : 0.55) }
                                LinearGradient(colors: [.clear, ArenaGlass.ground.opacity(0.95)], startPoint: .center, endPoint: .bottom)
                                Text(option.title).font(ArenaMenuStyle.title(option.on ? 19 : 13.5)).foregroundStyle(ArenaMenuStyle.bright).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 3).padding(.bottom, 10)
                            }
                            .frame(width: option.on ? slim * 2 : slim, height: 118).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(option.on ? ArenaMenuStyle.ember : .clear, lineWidth: 2))
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
            .frame(height: 118)
        case .level:
            HStack(spacing: 0) {
                ForEach(options) { option in LookOptionButton(option: option) { LookWord(title: option.title, on: option.on, size: 20).frame(maxWidth: .infinity, minHeight: 60) } }
            }
        }
    }
}

struct LookPlainRankStage: View {
    let model: LookRankModel

    var body: some View {
        VStack(spacing: 0) {
            Text(model.season).font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.dim).padding(.bottom, 6)
            RankDial(share: model.share, tint: model.position.tier.tint).frame(width: 252, height: 252).padding(.bottom, -35)
                .overlay { RankBadge(position: model.position, size: 139, showsPips: false, unplaced: model.placing).offset(y: -18) }
            Text(model.title).font(ArenaMenuStyle.title(38)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Text(model.next).font(ArenaMenuStyle.font(16, .medium)).foregroundStyle(ArenaMenuStyle.dim).padding(.top, 2)
            model.play.frame(height: 60).padding(.top, 18)
            Text(model.record).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim).padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
    }
}

struct LookPlainProfileStage: View {
    let model: LookProfileModel

    var body: some View {
        ZStack(alignment: .bottom) {
            LookProfileButton(role: .portrait, model: model) { ArenaArt(name: model.commander ?? "", colors: [], variant: .inspection, focus: 0.16) }
            LinearGradient(stops: [.init(color: ArenaGlass.ground.opacity(0.6), location: 0), .init(color: .clear, location: 0.25), .init(color: .clear, location: 0.45),
                                   .init(color: ArenaGlass.ground.opacity(0.85), location: 0.82), .init(color: ArenaGlass.ground, location: 1)], startPoint: .top, endPoint: .bottom).allowsHitTesting(false)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.name).font(ArenaMenuStyle.title(42)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader).accessibilityIdentifier("profile.name")
                    if let title = model.title { Text(title).font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.gold) }
                }
                Spacer(minLength: 6)
                LookProfileButton(role: .title, model: model) { Text(String(localized: "Title")).font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.gold) }
            }
            .padding(.horizontal, 16).padding(.bottom, 4)
        }
        .clipped()
    }
}

struct LookPlainHead: View {
    let title: String
    let count: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Text(title).font(ArenaMenuStyle.title(21)).foregroundStyle(ArenaMenuStyle.text)
            if let count { Text("\(count)").font(ArenaMenuStyle.font(14)).monospacedDigit().foregroundStyle(ArenaMenuStyle.dim) }
            Spacer(minLength: 0)
        }
    }
}

struct LookPlainRule: View {
    var body: some View { Rectangle().fill(ArenaMenuStyle.veil(0.08)).frame(height: 1) }
}
