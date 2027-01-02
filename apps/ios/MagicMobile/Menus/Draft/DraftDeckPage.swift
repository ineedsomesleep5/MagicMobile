import SwiftUI

/// The deck you drafted, on one page (Caleb, 2026-12-31: "there's too much on the bottom"): your commander's art runs to the top
/// edge with its name on it, then how the deck stands (cards, curve, who you play), its lands, the cards in it, and the ones
/// left out. One button at the foot, which says what comes next: fill the deck with lands, or play. A 13-pack draft, an online
/// one (Ready instead of Play) and a Classic draft (a commander and an opponent to choose) all end here.
struct DraftDeckPage: View {
    struct Owned: Identifiable, Equatable {
        let name: String
        let count: Int
        var id: String { name }
    }

    let catalogue: NativeDeckMetadataCatalogue
    let compact: Bool
    let still: Bool
    let deck: CommanderDraft.Deck
    /// Every card you kept, without your commander.
    let owned: [Owned]
    /// Who can lead the deck, yours first; one means there is nothing to change.
    var commanders: [String] = []
    var tier: (String) -> PackDraft.Tier = { _ in .plain }
    var info: (String) -> NativeDeckMetadataCatalogue.Card? = { _ in nil }
    /// Cards a booster just brought, above the deck until they are in it.
    var fresh: [String] = []
    var record: String?
    /// The other players; `rival` is the one you'll play when only one of them sits down.
    let seats: [DraftSeat]
    var rival: Int? = nil
    var online: PackDraftBuild.Online? = nil
    let change: (CommanderDraft.Deck) -> Void
    var lead: (String) -> Void = { _ in }
    var chooseRival: (Int) -> Void = { _ in }
    let auto: () -> Void
    let close: () -> Void
    let play: () -> Void

    private enum Choosing { case commander, rival }
    @State private var choosing: Choosing?
    @State private var reading: PackDraftScreen.Reading?

    private var identity: [String] { catalogue.card(named: deck.commander)?.colorIdentity ?? [] }
    private func fits(_ name: String) -> Bool { (catalogue.card(named: name)?.colorIdentity ?? ["?"]).allSatisfy(identity.contains) }
    private func inDeck(_ name: String) -> Int { deck.cards.filter { $0 == name }.count }
    private func value(_ name: String) -> Double { catalogue.draftOrder(name) }
    private var ready: Bool { online?.ready == true }
    /// Lands alone can bring the deck to sixty.
    private var landsFix: Bool { deck.size < 60 }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                PageGround(page: .play)
                if compact {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            // The art keeps its own shape, so nothing is blown up.
                            hero.frame(height: proxy.size.width * 0.74 + proxy.safeAreaInsets.top)
                            VStack(alignment: .leading, spacing: 0) { standing; lands; cards(columns: 3) }.padding(.horizontal, 20)
                        }
                        .padding(.bottom, 20)
                    }
                    .scrollIndicators(.hidden)
                    .safeAreaInset(edge: .bottom, spacing: 0) { foot }
                    // Last, or the art starts under the clock with a strip of ground above it.
                    .ignoresSafeArea(edges: .top)
                } else {
                    HStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 0) {
                            hero
                            VStack(alignment: .leading, spacing: 0) { standing; lands }.padding(.horizontal, 20).padding(.bottom, 14)
                        }
                        .frame(width: proxy.size.width * 0.42)
                        .ignoresSafeArea(edges: [.vertical, .leading])
                        ScrollView {
                            cards(columns: 4).padding(.horizontal, 18).padding(.bottom, 16)
                        }
                        .scrollIndicators(.hidden)
                        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
                    }
                }
                PlayBackButton(identifier: "draft.leave", action: close).padding(.leading, 10).padding(.top, compact ? 2 : 10)
                if let choosing { chooser(choosing).transition(.opacity).zIndex(2) }
            }
        }
        .foregroundStyle(ArenaMenuStyle.text)
        .animation(still ? nil : .easeOut(duration: 0.2), value: choosing)
        .overlay {
            if let reading {
                DraftCardReader(name: reading.name, info: catalogue.card(named: reading.name), held: reading.held, compact: compact,
                                close: { self.reading = nil })
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: reading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("draft.build")
    }

    // MARK: Your commander

    private var hero: some View {
        ArenaArt(name: deck.commander, colors: identity, variant: .inspection, focus: 0.16)
            .overlay {
                if LookSkin.look == .today {
                    LinearGradient(stops: [.init(color: ArenaGlass.ground.opacity(0.45), location: 0), .init(color: .clear, location: 0.28),
                                           .init(color: .clear, location: 0.48), .init(color: ArenaGlass.ground.opacity(0.85), location: 0.86),
                                           .init(color: ArenaGlass.ground, location: 1)], startPoint: .top, endPoint: .bottom)
                }
            }
            // On a look's own ground the art fades into what is painted there, as on the other pages (PlayScaffold).
            .mask {
                let painted = LookSkin.look != .today, early = LookSkin.current.light && compact == false
                LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: painted ? (early ? 0.4 : 0.6) : 1), .init(color: painted ? .clear : .black, location: early ? 0.76 : 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        ArenaPips(colors: identity, size: 18)
                        Text(ShowcaseText.short(deck.commander)).font(ArenaMenuStyle.title(31)).lineLimit(2).minimumScaleFactor(0.7)
                            .shadow(color: ArenaMenuStyle.shade.opacity(0.9), radius: 5, y: 1)
                            .accessibilityAddTraits(.isHeader).accessibilityIdentifier("draft.build.commander")
                        if let record { Text(record).font(ArenaMenuStyle.font(16, .semibold)).foregroundStyle(ArenaMenuStyle.gold).shadow(color: ArenaMenuStyle.shade, radius: 4).accessibilityIdentifier("draft.record") }
                    }
                    Spacer(minLength: 0)
                    if commanders.count > 1, !ready {
                        Button(String(localized: "Change")) { GameAudio.shared.play(.uiOpen); choosing = .commander }
                            .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true)).accessibilityIdentifier("draft.commander.change")
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 6)
            }
            .contentShape(Rectangle())
            .onTapGesture { reading = .init(name: deck.commander, held: false) }
            .id(deck.commander).transition(.opacity)
    }

    // MARK: How it stands

    private var standing: some View {
        HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(deck.size)").font(ArenaMenuStyle.title(34)).monospacedDigit()
                    .foregroundStyle(deck.size >= 60 ? ArenaMenuStyle.text : ArenaMenuStyle.emberWord).contentTransition(.numericText())
                Text(String(localized: "of 60")).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            }
            .accessibilityElement(children: .combine)
            DraftCurve(names: deck.cards, catalogue: catalogue).frame(height: 54)
            opponents
        }
        .padding(.top, 10)
    }

    @ViewBuilder private var opponents: some View {
        let shown = rival.flatMap { seats.indices.contains($0) ? [seats[$0]] : nil } ?? seats
        if !shown.isEmpty {
            let faces = VStack(spacing: 5) {
                HStack(spacing: shown.count > 1 ? -10 : 0) { ForEach(shown) { DraftSeatPortrait(seat: $0, size: 44) } }
                HStack(spacing: 3) {
                    Text(shown.count == 1 ? shown[0].name : String(localized: "\(shown.count) players")).lineLimit(1).minimumScaleFactor(0.8)
                    if rival != nil, seats.count > 1 { Image(sign: "chevron.down").font(.system(size: 9, weight: .bold)) }
                }
                .font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(rival == nil ? ArenaMenuStyle.dim : ArenaMenuStyle.gold)
            }
            if rival != nil, seats.count > 1 {
                Button { GameAudio.shared.play(.uiOpen); choosing = .rival } label: { faces.contentShape(Rectangle()) }
                    .buttonStyle(BrandPressStyle())
                    .accessibilityLabel(String(localized: "Opponent")).accessibilityValue(shown[0].name).accessibilityIdentifier("draft.opponent")
            } else {
                faces.accessibilityElement(children: .contain).accessibilityIdentifier("draft.seats")
            }
        }
    }

    // MARK: Lands

    private var lands: some View {
        let fitting = CommanderDraft.basics.filter { identity.contains($0.color) }
        let basics = fitting.isEmpty ? [(color: "C", land: "Wastes")] : fitting
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: min(2, basics.count)), spacing: 4) {
            ForEach(basics, id: \.land) { basic in
                HStack(spacing: 8) {
                    ManaSymbolView(symbol: basic.color, size: 24)
                    Text("\(deck.count(of: basic.land))").font(ArenaMenuStyle.title(22)).monospacedDigit().contentTransition(.numericText())
                        .frame(minWidth: 28, alignment: .leading)
                    Spacer(minLength: 0)
                    step("minus", label: String(localized: "Remove one \(basic.land)")) { setBasic(basic.land, -1) }
                    step("plus", label: String(localized: "Add one \(basic.land)")) { setBasic(basic.land, 1) }
                }
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .accessibilityElement(children: .contain).accessibilityLabel(basic.land)
            }
        }
        .frame(maxWidth: basics.count == 1 ? 200 : .infinity).frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 14)
        .disabled(ready)
    }

    private func step(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button { GameAudio.shared.play(.uiTap); action() } label: {
            Image(sign: symbol).font(.system(size: 14, weight: .bold)).foregroundStyle(ArenaMenuStyle.gold)
                .frame(width: 34, height: 34).background(Circle().fill(ArenaMenuStyle.veil(0.08)))
                .frame(width: 40, height: 48).contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle()).accessibilityLabel(label)
    }

    // MARK: Cards

    private func cards(columns: Int) -> some View {
        let held = owned.filter { inDeck($0.name) > 0 }.sorted { (value($0.name), $0.name) < (value($1.name), $1.name) }
        let brought = owned.filter { fresh.contains($0.name) && inDeck($0.name) == 0 }
        let out = owned.filter { inDeck($0.name) == 0 && !fresh.contains($0.name) }.sorted { a, b in
            fits(a.name) != fits(b.name) ? fits(a.name) : (value(a.name), a.name) < (value(b.name), b.name)
        }
        return VStack(alignment: .leading, spacing: 0) {
            if !brought.isEmpty {
                PlayHead(text: String(localized: "New from your booster"))
                grid(brought, columns: columns, bright: true)
            }
            HStack {
                PlayHead(text: String(localized: "In your deck"))
                Spacer()
                if !ready {
                    Button(String(localized: "Auto-build")) { GameAudio.shared.play(.uiTap); withAnimation(still ? nil : .easeOut(duration: 0.25)) { auto() } }
                        .font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.gold).buttonStyle(BrandPressStyle())
                        .frame(minHeight: 44).padding(.top, 10).accessibilityIdentifier("draft.auto")
                }
            }
            grid(held, columns: columns)
            if !out.isEmpty {
                PlayHead(text: String(localized: "Left out")).padding(.top, 8)
                grid(out, columns: columns)
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("draft.pool")
    }

    private func grid(_ cards: [Owned], columns: Int, bright: Bool = false) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: columns), spacing: 14) {
            ForEach(cards) { card in
                let count = inDeck(card.name), can = fits(card.name)
                PremiumCard(name: card.name, info: info(card.name) ?? catalogue.card(named: card.name), tier: count > 0 || bright ? tier(card.name) : .plain,
                            dim: count == 0 && !bright, still: still, identifier: "draft.build.\(card.name)",
                            tap: { if can, !ready { toggle(card) } },
                            read: { reading = .init(name: card.name, held: $0) },
                            release: { if reading?.held == true { reading = nil } })
                    .overlay(alignment: .bottomTrailing) {
                        if card.count > 1 {
                            Text(verbatim: "\(count)/\(card.count)").font(ArenaMenuStyle.small(12, .heavy)).monospacedDigit()
                                .foregroundStyle(LookSkin.look == .today ? Color(red: 0.11, green: 0.06, blue: 0.03) : LookChip.words(on: true)).padding(.horizontal, 7).padding(.vertical, 3)
                                .lookChip(on: true) { Capsule().fill(ArenaMenuStyle.goldFill) }.padding(6).allowsHitTesting(false)
                        }
                    }
                    .accessibilityValue(!can ? String(localized: "Not your commander's colors") : count > 0 ? String(localized: "In the deck") : String(localized: "Out of the deck"))
            }
        }
    }

    private func toggle(_ card: Owned) {
        var next = deck
        if inDeck(card.name) < card.count {
            GameAudio.shared.play(.cardPickup)
            next.cards.append(card.name)
        } else {
            GameAudio.shared.play(.uiToggle)
            next.cards.removeAll { $0 == card.name }
        }
        withAnimation(still ? nil : .spring(response: 0.34, dampingFraction: 0.86)) { change(next) }
    }

    private func setBasic(_ basic: String, _ delta: Int) {
        var next = deck
        next.setBasic(basic, max(0, next.count(of: basic) + delta))
        withAnimation(still ? nil : .easeOut(duration: 0.15)) { change(next) }
    }

    // MARK: The foot

    private var foot: some View {
        let problems = CommanderDraft.problems(deck, catalogue: catalogue)
        let line: String? = online?.waiting ?? (landsFix ? nil : problems.first)
        return VStack(spacing: 8) {
            if let line {
                Text(line).font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(online?.waiting == nil ? ArenaMenuStyle.emberWord : ArenaMenuStyle.dim)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("draft.waiting")
            }
            if landsFix, !ready {
                Button(deck.size == 59 ? String(localized: "Add a land") : String(localized: "Add \(60 - deck.size) lands")) {
                    GameAudio.shared.play(.uiConfirm)
                    var next = deck
                    next.basics = CommanderDraft.splitBasics(CommanderDraft.deckMain - deck.cards.count, identity: identity, cards: deck.cards, catalogue: catalogue)
                    withAnimation(still ? nil : .easeOut(duration: 0.25)) { change(next) }
                }
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 21)).frame(height: compact ? 58 : 48).accessibilityIdentifier("draft.basics")
            } else {
                Button(online == nil ? String(localized: "Play") : ready ? String(localized: "Waiting") : String(localized: "Ready"), action: play)
                    .buttonStyle(ArenaPlayButtonStyle(fontSize: 23)).frame(height: compact ? 58 : 48)
                    .disabled(!problems.isEmpty || ready || (online == nil && seats.isEmpty)).accessibilityIdentifier("draft.play")
            }
        }
        .frame(maxWidth: 560).frame(maxWidth: .infinity)
        .padding(.horizontal, 20).padding(.top, 26).padding(.bottom, compact ? 8 : 12)
        .background {
            LinearGradient(stops: [.init(color: ArenaGlass.ground.opacity(0), location: 0), .init(color: ArenaGlass.ground, location: 0.42)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom).allowsHitTesting(false)
        }
    }

    // MARK: Choosing over the page

    private func chooser(_ choosing: Choosing) -> some View {
        let names = choosing == .commander ? commanders : seats.map { $0.commander ?? $0.name }
        return DraftCardChooser(title: choosing == .commander ? String(localized: "Your commander") : String(localized: "Who you play"),
                                names: names, chosen: choosing == .commander ? 0 : rival ?? 0, catalogue: catalogue, compact: compact, still: still,
                                read: { reading = .init(name: $0, held: $1) }, release: { if reading?.held == true { reading = nil } },
                                choose: { index in
                                    GameAudio.shared.play(.uiConfirm)
                                    self.choosing = nil
                                    if choosing == .commander { lead(names[index]) } else { chooseRival(index) }
                                },
                                close: { self.choosing = nil })
    }
}

/// Real cards to choose one from, over the page: who leads your deck, or whose deck you'll face.
struct DraftCardChooser: View {
    let title: String
    let names: [String]
    let chosen: Int
    let catalogue: NativeDeckMetadataCatalogue
    let compact: Bool
    let still: Bool
    let read: (String, Bool) -> Void
    let release: () -> Void
    let choose: (Int) -> Void
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            DraftBar(title: title, compact: compact, leave: close, identifier: "draft.chooser.close") { EmptyView() }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: compact ? 2 : 4), spacing: 22) {
                    ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                        PremiumCard(name: name, info: catalogue.card(named: name), tier: index == chosen ? .gold : .plain, selected: index == chosen, still: still,
                                    identifier: "draft.choose.\(index)", tap: { choose(index) }, read: { read(name, $0) }, release: release)
                    }
                }
                .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 30)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background { ArenaGlass.ground.opacity(0.97).ignoresSafeArea() }
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal).accessibilityAction(.escape, close)
        .accessibilityIdentifier("draft.chooser")
    }
}

/// Spells by mana value, 0 to 7 and up.
struct DraftCurve: View {
    let names: [String]
    let catalogue: NativeDeckMetadataCatalogue

    var body: some View {
        var counts = Array(repeating: 0, count: 8)
        for name in names {
            let card = catalogue.card(named: name)
            if card?.types?.contains("LAND") == true { continue }
            counts[min(7, Int((card?.manaValue ?? 0).rounded()))] += 1
        }
        let top = max(1, counts.max() ?? 1)
        return GeometryReader { proxy in
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<8, id: \.self) { index in
                    VStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 2.5).fill(ArenaMenuStyle.goldFill)
                            .frame(height: max(3, (proxy.size.height - 15) * CGFloat(counts[index]) / CGFloat(top)))
                            .opacity(counts[index] == 0 ? 0.22 : 1)
                        Text(verbatim: index == 7 ? "7+" : "\(index)").font(ArenaMenuStyle.small(10, .bold)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1).fixedSize().frame(height: 12)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .animation(.easeOut(duration: 0.2), value: counts)
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Mana curve"))
        .accessibilityValue(counts.enumerated().map { "\($0.offset == 7 ? "7+" : "\($0.offset)"): \($0.element)" }.joined(separator: ", "))
    }
}

/// What you have so far, over the draft: the curve, then your commander and every card you kept, cheapest first. Tap one to
/// read it.
struct DraftDeckView: View {
    let commander: String?
    let picks: [String]
    let catalogue: NativeDeckMetadataCatalogue
    let compact: Bool
    let still: Bool
    let close: () -> Void
    let read: (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            DraftBar(title: String(localized: "Your deck"), detail: "\(picks.count + (commander == nil ? 0 : 1))", compact: compact, leave: close, symbol: "xmark",
                     identifier: "draft.deckDrawer.close") { EmptyView() }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if picks.isEmpty && commander == nil {
                        Text(String(localized: "Nothing kept yet")).font(ArenaMenuStyle.font(16, .medium)).foregroundStyle(ArenaMenuStyle.dim).padding(.top, 20)
                    } else {
                        DraftCurve(names: picks, catalogue: catalogue).frame(height: 64).padding(.top, 14)
                        DraftKeptGrid(commander: commander, picks: picks, catalogue: catalogue, columns: compact ? 4 : 8, still: still, read: read)
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 30)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background { ArenaGlass.ground.opacity(0.97).ignoresSafeArea() }
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal).accessibilityAction(.escape, close)
        .accessibilityIdentifier("draft.deckDrawer")
    }
}

extension NativeDeckMetadataCatalogue {
    /// Where a drafted card stands: by its cost, and the lands after everything you cast.
    func draftOrder(_ name: String) -> Double {
        guard let card = card(named: name) else { return 0 }
        return (card.types?.contains("LAND") == true ? 100 : 0) + (card.manaValue ?? 0)
    }
}

/// Your commander, then what you kept, cheapest first, the lands last.
struct DraftKeptGrid: View {
    let commander: String?
    let picks: [String]
    let catalogue: NativeDeckMetadataCatalogue
    let columns: Int
    var still = false
    var read: ((String) -> Void)?

    var body: some View {
        let kept = picks.sorted { (catalogue.draftOrder($0), $0) < (catalogue.draftOrder($1), $1) }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10) {
            ForEach(Array(((commander.map { [$0] } ?? []) + kept).enumerated()), id: \.offset) { index, name in
                PremiumCard(name: name, info: catalogue.card(named: name), tier: index == 0 && commander != nil ? .gold : .plain, still: still,
                            identifier: "draft.held.\(name)", tap: read.map { read in { read(name) } })
            }
        }
    }
}
