import SwiftUI

/// Commander Draft (DeckStudio/Core/CommanderDraft.swift) in Arena's builder frame, as the web's DraftScreen: the pack on
/// the left, two cards chosen a pick, your picks on the right; after the third pack the same frame builds the deck
/// (commander, drafted cards, basics) and picks which AI drafter to play. The draft is kept as its seed and your picks.
struct CommanderDraftScreen: View {
    let compact: Bool
    let close: () -> Void
    /// Your deck and the AI drafter's; the game sends both to the engine in its "draft" format.
    let play: (_ mine: AIDeck, _ opponent: AIDeck) -> Void

    @State private var catalogue: NativeDeckMetadataCatalogue?
    @State private var pool: CommanderDraft.Pool?
    @State private var failed = false
    @State private var saved = CommanderDraft.loadSaved(MagicMobilePreferences.current)
    @State private var state: CommanderDraft.State?

    var body: some View {
        Group {
            if failed {
                message("The cards didn't load.")
            } else if let catalogue, let pool {
                if let state {
                    if state.isOver {
                        CommanderDraftBuild(state: state, pool: pool, catalogue: catalogue, compact: compact, close: close,
                                            restart: { save(nil) }, play: play)
                            .id(state.seed)
                    } else {
                        CommanderDraftPicks(state: state, catalogue: catalogue, compact: compact, close: close, take: take)
                    }
                } else {
                    start
                }
            } else {
                message("Loading cards…")
            }
        }
        .task { await load() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("draft.screen")
    }

    private func message(_ text: String) -> some View {
        Text(text).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.dim)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var start: some View {
        VStack(spacing: 16) {
            ArenaCaps(text: String(localized: "Commander Draft"), size: 13)
            HStack(spacing: 10) {
                Button(String(localized: "Back"), action: close)
                    .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
                Button(String(localized: "Start Draft")) {
                    GameAudio.shared.play(.shuffle)
                    save(CommanderDraft.Saved(seed: CommanderDraft.newSeed(), turns: []))
                }
                .buttonStyle(ArenaButtonStyle(compact: true))
                .accessibilityIdentifier("draft.start")
            }
        }
        .padding(24)
        .binderPlate()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The catalogue and the pool off the main thread, then the saved draft replayed.
    private func load() async {
        guard catalogue == nil else { return }
        let loaded = await Task.detached(priority: .userInitiated) { () -> (NativeDeckMetadataCatalogue, CommanderDraft.Pool)? in
            guard let catalogue = try? NativeDeckMetadataCatalogue.bundled() else { return nil }
            return (catalogue, CommanderDraft.pool(catalogue, curated: AIDeckPool.all.map(\.deckList)))
        }.value
        guard let loaded else { failed = true; return }
        let (catalogue, pool) = loaded
        self.catalogue = catalogue
        self.pool = pool
        state = saved.flatMap { CommanderDraft.replay($0, pool: pool, catalogue: catalogue) }
    }

    private func save(_ next: CommanderDraft.Saved?) {
        CommanderDraft.save(next, MagicMobilePreferences.current)
        saved = next
        if let pool, let catalogue { state = next.flatMap { CommanderDraft.replay($0, pool: pool, catalogue: catalogue) } }
    }

    private func take(_ cards: [String]) {
        guard let state, let pool, let catalogue, var next = saved,
              let after = try? CommanderDraft.pick(state, mine: cards, pool: pool, catalogue: catalogue) else { return }
        GameAudio.shared.play(.uiTap)
        next.turns.append(cards)
        CommanderDraft.save(next, MagicMobilePreferences.current)
        saved = next
        self.state = after
    }

    /// A drafted deck as an AI deck, so a draft game records like any other.
    static func aiDeck(_ deck: CommanderDraft.Deck, name: String, id: String, catalogue: NativeDeckMetadataCatalogue) -> AIDeck {
        AIDeck(id: id, name: name, subtitle: String(localized: "Commander Draft"),
               colors: (catalogue.card(named: deck.commander)?.colorIdentity ?? []).joined(), commander: deck.commander,
               bracket: .battlecruiser, deckList: CommanderDraft.deckList(deck, name: name))
    }
}

/// The builder's two pages: the cards on the left, the list on the right (below, upright).
private struct DraftFrame<Left: View, Right: View>: View {
    let compact: Bool
    @ViewBuilder var left: Left
    @ViewBuilder var right: Right

    var body: some View {
        Group {
            if compact {
                VStack(spacing: 6) {
                    BinderPage { left }
                    BinderPage { right }.frame(maxHeight: 340)
                }
            } else {
                HStack(alignment: .top, spacing: 6) {
                    BinderPage { left }
                    BinderPage { right }.frame(width: 330)
                }
            }
        }
        .padding(.top, 4).padding(.bottom, 2).padding(.horizontal, 6)
    }
}

/// A page's head: its caps title and a pill at the right.
private struct DraftHead<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            ArenaCaps(text: title, size: 12)
            Spacer(minLength: 6)
            trailing
        }
        .padding(.horizontal, 12).padding(.top, 6)
    }
}

/// A card in a pack or the pool: lit gold when chosen, dimmed when it can't go in the deck.
private struct DraftCardTile: View {
    let name: String
    let on: Bool
    var dimmed = false
    var badge: String? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        DeckStudioArtwork(name: name)
            .aspectRatio(63.0 / 88.0, contentMode: .fit)
            .clipShape(shape)
            .overlay(shape.strokeBorder(on ? AnyShapeStyle(ArenaMenuStyle.goldFill) : AnyShapeStyle(ArenaGlass.hairline), lineWidth: on ? 3 : 0.8))
            .overlay(alignment: .bottomTrailing) {
                if let badge {
                    Text(badge).font(ArenaMenuStyle.font(11, .heavy)).monospacedDigit().foregroundStyle(Color(red: 0.11, green: 0.06, blue: 0.03))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(ArenaMenuStyle.goldFill)).padding(5)
                }
            }
            .shadow(color: on ? ArenaMenuStyle.ember.opacity(0.55) : .black.opacity(0.4), radius: on ? 8 : 4, y: 2)
            .opacity(dimmed ? 0.35 : 1)
    }
}

private let draftGrid = [GridItem(.adaptive(minimum: 96, maximum: 124), spacing: 10, alignment: .top)]

/// One line of a list: how many, then the name, on Arena's fading pane.
private struct DraftLine<Trailing: View>: View {
    let count: Int
    let name: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 6) {
            Text("\(count)").font(ArenaMenuStyle.font(12, .bold)).monospacedDigit()
                .foregroundStyle(ArenaMenuStyle.gold).frame(width: 18, alignment: .trailing)
            Text(name).font(ArenaMenuStyle.font(12.5, .semibold)).lineLimit(1).foregroundStyle(ArenaMenuStyle.text)
            Spacer(minLength: 4)
            trailing
        }
        .padding(.leading, 8).frame(height: 32)
        .background(LinearGradient(colors: [Color.white.opacity(0.09), Color.white.opacity(0.02)], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 5))
        .accessibilityElement(children: .combine)
    }
}

private struct DraftGroupHead: View {
    let title: String
    let count: Int

    var body: some View {
        HStack {
            ArenaCaps(text: title, size: 9.5)
            Spacer()
            Text("\(count)").font(ArenaMenuStyle.font(11, .bold)).monospacedDigit().foregroundStyle(ArenaMenuStyle.dim)
        }
        .padding(.top, 10).padding(.bottom, 3)
    }
}

// MARK: - Picks

private struct CommanderDraftPicks: View {
    let state: CommanderDraft.State
    let catalogue: NativeDeckMetadataCatalogue
    let compact: Bool
    let close: () -> Void
    let take: ([String]) -> Void
    @State private var chosen: [String] = []

    var body: some View {
        let need = state.need
        let number = state.pickNumber
        DraftFrame(compact: compact) {
            VStack(spacing: 0) {
                DraftHead(title: String(localized: "Pack \(number.pack) · Pick \(number.pick)")) {
                    Button(chosen.count == need ? (need == 1 ? String(localized: "Take it") : String(localized: "Take both"))
                           : String(localized: "Choose \(need - chosen.count)")) { take(chosen) }
                        .buttonStyle(ArenaPillButtonStyle(lit: chosen.count == need))
                        .disabled(chosen.count != need)
                        .accessibilityIdentifier("draft.pick")
                }
                ScrollView {
                    LazyVGrid(columns: draftGrid, alignment: .leading, spacing: 12) {
                        ForEach(state.packs[0], id: \.self) { name in
                            Button { toggle(name, need: need) } label: { DraftCardTile(name: name, on: chosen.contains(name)) }
                                .buttonStyle(BrandPressStyle())
                                .accessibilityLabel(name)
                                .accessibilityAddTraits(chosen.contains(name) ? [.isSelected] : [])
                        }
                    }
                    .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 22)
                }
                .mask(ArenaScrollFade())
                .accessibilityIdentifier("draft.pack")
            }
        } right: {
            CommanderDraftPicksColumn(picks: state.picks[0], catalogue: catalogue, close: close)
        }
        .onChange(of: state) { chosen = [] }
    }

    private func toggle(_ name: String, need: Int) {
        GameAudio.shared.play(.uiTap)
        if chosen.contains(name) { chosen.removeAll { $0 == name } }
        else if chosen.count < need { chosen.append(name) }
        else { chosen = Array(([chosen.count > 1 ? chosen[1] : chosen[0], name]).suffix(need)) }
    }
}

/// Your picks so far: commanders first, then by colour, with copies.
private struct CommanderDraftPicksColumn: View {
    let picks: [String]
    let catalogue: NativeDeckMetadataCatalogue
    let close: () -> Void

    private static let order = ["Commanders", "White", "Blue", "Black", "Red", "Green", "Multicolor", "Colorless", "Lands"]

    private var groups: [(key: String, rows: [(name: String, count: Int)])] {
        var counts: [(name: String, count: Int)] = []
        for name in picks {
            if let index = counts.firstIndex(where: { $0.name == name }) { counts[index].count += 1 } else { counts.append((name, 1)) }
        }
        func label(_ name: String) -> String {
            let card = catalogue.card(named: name)
            if CommanderDraft.isCommander(name, catalogue) { return "Commanders" }
            if card?.types?.contains("LAND") == true { return "Lands" }
            let identity = card?.colorIdentity ?? []
            if identity.isEmpty { return "Colorless" }
            if identity.count > 1 { return "Multicolor" }
            return ["W": "White", "U": "Blue", "B": "Black", "R": "Red", "G": "Green"][identity[0]] ?? "Colorless"
        }
        let grouped = Dictionary(grouping: counts, by: { label($0.name) })
        return Self.order.compactMap { key in grouped[key].map { (key, $0) } }
    }

    var body: some View {
        VStack(spacing: 0) {
            DraftHead(title: String(localized: "Your picks · \(picks.count)")) {
                Button(String(localized: "Leave"), action: close)
                    .buttonStyle(ArenaPillButtonStyle())
                    .accessibilityIdentifier("draft.leave")
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(groups, id: \.key) { group in
                        DraftGroupHead(title: String(localized: String.LocalizationValue(group.key)), count: group.rows.reduce(0) { $0 + $1.count })
                        ForEach(group.rows, id: \.name) { row in
                            DraftLine(count: row.count, name: row.name) {
                                if let cost = catalogue.card(named: row.name)?.manaCost, !cost.isEmpty {
                                    NativeDeckManaCost(cost: cost).scaleEffect(0.8, anchor: .trailing).padding(.trailing, 6)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 10).padding(.bottom, 20)
            }
            .mask(ArenaScrollFade())
            .accessibilityIdentifier("draft.picks")
        }
    }
}

// MARK: - Build

private struct CommanderDraftBuild: View {
    let state: CommanderDraft.State
    let pool: CommanderDraft.Pool
    let catalogue: NativeDeckMetadataCatalogue
    let compact: Bool
    let close: () -> Void
    let restart: () -> Void
    let play: (AIDeck, AIDeck) -> Void

    /// Your picks, with a commander nobody drafted when you took none.
    private let picks: [String]
    private let rivals: [AIDeck]
    @State private var deck: CommanderDraft.Deck?
    @State private var rival = 0

    init(state: CommanderDraft.State, pool: CommanderDraft.Pool, catalogue: NativeDeckMetadataCatalogue, compact: Bool,
         close: @escaping () -> Void, restart: @escaping () -> Void, play: @escaping (AIDeck, AIDeck) -> Void) {
        self.state = state; self.pool = pool; self.catalogue = catalogue; self.compact = compact
        self.close = close; self.restart = restart; self.play = play
        let mine = state.picks[0]
        let spare = CommanderDraft.commanderOptions(mine, catalogue: catalogue).isEmpty ? CommanderDraft.spareCommander(state, pool: pool) : nil
        let picks = mine + (spare.map { [$0] } ?? [])
        self.picks = picks
        rivals = state.picks.dropFirst().enumerated().compactMap { index, list in
            let built = CommanderDraft.buildDeck(list, pool: pool, catalogue: catalogue)
                ?? CommanderDraft.buildDeck(list + [CommanderDraft.spareCommander(state, pool: pool) ?? ""], pool: pool, catalogue: catalogue)
            return built.map { CommanderDraftScreen.aiDeck($0, name: String(localized: "Drafter \(index + 2)"), id: "draft-ai-\(index + 2)", catalogue: catalogue) }
        }
        _deck = State(initialValue: CommanderDraft.buildDeck(picks, pool: pool, catalogue: catalogue))
    }

    var body: some View {
        if let deck {
            built(deck)
        } else {
            Text(String(localized: "No commander")).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.dim)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func built(_ deck: CommanderDraft.Deck) -> some View {
        let identity = catalogue.card(named: deck.commander)?.colorIdentity ?? []
        func fits(_ name: String) -> Bool { (catalogue.card(named: name)?.colorIdentity ?? ["?"]).allSatisfy(identity.contains) }
        func inDeck(_ name: String) -> Int { deck.cards.filter { $0 == name }.count }
        func owned(_ name: String) -> Int { picks.filter { $0 == name }.count }
        var seen = Set<String>()
        let shown = picks.filter { $0 != deck.commander && seen.insert($0).inserted }.sorted { a, b in
            fits(a) != fits(b) ? fits(a) : CommanderDraft.localeAscending(a, b)
        }
        let problems = CommanderDraft.problems(deck, catalogue: catalogue)
        let size = deck.size
        let lands = CommanderDraft.basics.filter { identity.contains($0.color) }.map(\.land)
        var leads = Set<String>()
        let commanders = ([deck.commander] + CommanderDraft.commanderOptions(picks, catalogue: catalogue)).filter { leads.insert($0).inserted }.prefix(6)
        let chips = [GridItem(.adaptive(minimum: 128), spacing: 6, alignment: .leading)]

        return DraftFrame(compact: compact) {
            VStack(spacing: 0) {
                DraftHead(title: String(localized: "Your pool")) {
                    Button(String(localized: "Auto-build")) { self.deck = CommanderDraft.buildDeck(picks, pool: pool, catalogue: catalogue, commander: deck.commander) ?? deck }
                        .buttonStyle(ArenaPillButtonStyle())
                        .accessibilityIdentifier("draft.autobuild")
                }
                ScrollView {
                    LazyVGrid(columns: draftGrid, alignment: .leading, spacing: 12) {
                        ForEach(shown, id: \.self) { name in
                            let (count, have) = (inDeck(name), owned(name))
                            Button {
                                guard fits(name) else { return }
                                GameAudio.shared.play(.uiTap)
                                var next = deck
                                if count < have { next.cards.append(name) } else { next.cards.removeAll { $0 == name } }
                                self.deck = next
                            } label: {
                                DraftCardTile(name: name, on: count > 0, dimmed: !fits(name), badge: have > 1 ? "\(count)/\(have)" : nil)
                            }
                            .buttonStyle(BrandPressStyle())
                            .accessibilityLabel(String(localized: "\(name), \(count) of \(have) in deck"))
                        }
                    }
                    .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 22)
                }
                .mask(ArenaScrollFade())
                .accessibilityIdentifier("draft.pool")
            }
        } right: {
            VStack(spacing: 0) {
                DraftHead(title: String(localized: "Deck · \(size)/60")) {
                    Button(String(localized: "New draft"), action: restart)
                        .buttonStyle(ArenaPillButtonStyle())
                        .accessibilityIdentifier("draft.new")
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ArenaCaps(text: String(localized: "Commander"), size: 9.5).padding(.top, 10).padding(.bottom, 3)
                        LazyVGrid(columns: chips, alignment: .leading, spacing: 6) {
                            ForEach(Array(commanders), id: \.self) { name in
                                Button {
                                    GameAudio.shared.play(.uiTap)
                                    self.deck = CommanderDraft.buildDeck(picks, pool: pool, catalogue: catalogue, commander: name) ?? deck
                                } label: { BinderChip(title: name, chosen: name == deck.commander) }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(name == deck.commander ? [.isSelected] : [])
                            }
                        }
                        DraftGroupHead(title: String(localized: "Basic lands"), count: deck.basicCount)
                        ForEach(lands.isEmpty ? ["Wastes"] : lands, id: \.self) { basic in
                            DraftLine(count: deck.count(of: basic), name: basic) {
                                step("minus", label: String(localized: "Remove one \(basic)")) { setBasic(basic, -1) }
                                step("plus", label: String(localized: "Add one \(basic)")) { setBasic(basic, 1) }
                            }
                        }
                        if size != 60 {
                            Button(String(localized: "Basics to 60")) {
                                var next = deck
                                next.basics = CommanderDraft.splitBasics(60 - 1 - deck.cards.count, identity: identity, cards: deck.cards, catalogue: catalogue)
                                self.deck = next
                            }
                            .buttonStyle(ArenaPillButtonStyle())
                            .accessibilityIdentifier("draft.basics")
                        }
                        ForEach(problems, id: \.self) { problem in
                            Text(problem).font(ArenaMenuStyle.font(12, .semibold)).foregroundStyle(ArenaMenuStyle.ember)
                                .padding(.top, 4)
                        }
                        ArenaCaps(text: String(localized: "Opponent"), size: 9.5).padding(.top, 12).padding(.bottom, 3)
                        LazyVGrid(columns: chips, alignment: .leading, spacing: 6) {
                            ForEach(Array(rivals.enumerated()), id: \.element.id) { index, foe in
                                Button {
                                    GameAudio.shared.play(.uiTap)
                                    rival = index
                                } label: { BinderChip(title: foe.commander, chosen: index == rival) }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(index == rival ? [.isSelected] : [])
                            }
                        }
                    }
                    .padding(.horizontal, 10).padding(.bottom, 20)
                }
                .mask(ArenaScrollFade())
                .accessibilityIdentifier("draft.deck")
                HStack(spacing: 10) {
                    Button(String(localized: "Done"), action: close)
                        .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
                    Button(String(localized: "Play")) {
                        guard rivals.indices.contains(rival) else { return }
                        play(CommanderDraftScreen.aiDeck(deck, name: String(localized: "Draft · \(deck.commander)"), id: "draft-you", catalogue: catalogue),
                             rivals[rival])
                    }
                    .buttonStyle(ArenaPlayButtonStyle(fontSize: 17))
                    .frame(height: 44)
                    .disabled(!problems.isEmpty || !rivals.indices.contains(rival))
                    .accessibilityIdentifier("draft.play")
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .overlay(alignment: .top) { Rectangle().fill(ArenaGlass.hairline).frame(height: 1).opacity(0.35) }
            }
        }
    }

    private func setBasic(_ basic: String, _ delta: Int) {
        guard var next = deck else { return }
        next.setBasic(basic, max(0, next.count(of: basic) + delta))
        deck = next
    }

    private func step(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 10, weight: .heavy)).foregroundStyle(ArenaMenuStyle.gold)
                .frame(width: 28, height: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
