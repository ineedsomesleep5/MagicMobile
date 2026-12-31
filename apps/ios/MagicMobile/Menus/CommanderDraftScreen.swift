import SwiftUI

/// The Classic draft (DeckStudio/Core/CommanderDraft.swift): three packs passed round eight drafters, two cards a pick. It looks
/// and ends like the 13-pack draft: the same bar, cards and deck page. The draft is kept as its seed and your picks.
struct CommanderDraftScreen: View {
    let compact: Bool
    /// Deals a new draft at once: you chose Start, not Continue.
    var fresh = false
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
                DraftMessage(text: String(localized: "The cards didn't load."), close: close)
            } else if let catalogue, let pool {
                if let state {
                    if state.isOver {
                        CommanderDraftBuild(state: state, pool: pool, catalogue: catalogue, compact: compact, close: close, play: play)
                            .id(state.seed)
                    } else {
                        CommanderDraftPicks(state: state, catalogue: catalogue, compact: compact, close: close, take: take)
                    }
                } else {
                    DraftMessage(text: String(localized: "This draft no longer matches the cards."), close: close, again: { save(Self.deal()) })
                }
            } else {
                DraftMessage(text: String(localized: "Loading cards…"), close: close)
            }
        }
        .task { await load() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("draft.screen")
    }

    private static func deal() -> CommanderDraft.Saved { CommanderDraft.Saved(seed: CommanderDraft.newSeed(), turns: []) }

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
        if fresh || saved == nil { save(Self.deal()) } else { state = saved.flatMap { CommanderDraft.replay($0, pool: pool, catalogue: catalogue) } }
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

// MARK: - Picks

/// A pack of the Classic draft: two cards out of it, then it goes round the table.
struct CommanderDraftPicks: View {
    let state: CommanderDraft.State
    let catalogue: NativeDeckMetadataCatalogue
    let compact: Bool
    let close: () -> Void
    let take: ([String]) -> Void
    @State private var chosen: [String] = []
    @State private var deckOpen = false
    @State private var reading: PackDraftScreen.Reading?
    @Environment(\.magicReduceMotion) private var still

    var body: some View {
        let need = state.need, number = state.pickNumber
        VStack(spacing: 0) {
            DraftBar(title: String(localized: "Pack \(number.pack) of \(CommanderDraft.packs)"), detail: String(localized: "Pick \(number.pick)"),
                     dots: (CommanderDraft.packs, number.pack), compact: compact, leave: close) { EmptyView() }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: compact ? 3 : 6), spacing: 18) {
                    ForEach(state.packs[0], id: \.self) { name in
                        PremiumCard(name: name, info: catalogue.card(named: name), selected: chosen.contains(name), dim: chosen.count == need && !chosen.contains(name),
                                    still: still, identifier: "draft.card.\(name)", tap: { toggle(name, need: need) },
                                    read: { reading = .init(name: name, held: $0) }, release: { if reading?.held == true { reading = nil } })
                    }
                }
                .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 24)
            }
            .mask(ArenaScrollFade(depth: 24, top: 10))
            .accessibilityIdentifier("draft.pack")
            HStack(spacing: 12) {
                Button(String(localized: "Deck \(state.picks[0].count)")) { deckOpen = true }
                    .buttonStyle(ArenaPillButtonStyle()).accessibilityIdentifier("draft.deck")
                DraftKeepDots(need: need, chosen: chosen.count)
                Spacer(minLength: 6)
                Button(chosen.count == need ? String(localized: "Take") : String(localized: "Pick \(need - chosen.count)")) { take(chosen) }
                    .buttonStyle(ArenaPlayButtonStyle(fontSize: 18)).frame(width: compact ? 142 : 190, height: 50)
                    .disabled(chosen.count != need).accessibilityIdentifier("draft.pick")
            }
            .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 8)
        }
        .background(DraftHaze(look: .theme(.everything)))
        .overlay {
            if deckOpen {
                DraftDeckView(commander: nil, picks: state.picks[0], catalogue: catalogue, compact: compact, still: still, close: { deckOpen = false },
                              read: { reading = .init(name: $0, held: false) })
                    .transition(still ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .overlay {
            if let reading {
                DraftCardReader(name: reading.name, info: catalogue.card(named: reading.name), held: reading.held, compact: compact, close: { self.reading = nil })
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: reading)
        .animation(.easeOut(duration: still ? 0.12 : 0.24), value: deckOpen)
        .onChange(of: state) { chosen = [] }
    }

    private func toggle(_ name: String, need: Int) {
        GameAudio.shared.play(chosen.contains(name) ? .uiToggle : .cardPickup)
        if chosen.contains(name) { chosen.removeAll { $0 == name } }
        else if chosen.count < need { chosen.append(name) }
        else { chosen = Array(([chosen.count > 1 ? chosen[1] : chosen[0], name]).suffix(need)) }
    }
}

// MARK: - Build

/// The deck after a Classic draft, on the shared page: here the commander and the drafter you play are yours to choose.
struct CommanderDraftBuild: View {
    let pool: CommanderDraft.Pool
    let catalogue: NativeDeckMetadataCatalogue
    let compact: Bool
    let close: () -> Void
    let play: (AIDeck, AIDeck) -> Void

    /// Your picks, with a commander nobody drafted when you took none.
    private let picks: [String]
    private let rivals: [AIDeck]
    private let seats: [DraftSeat]
    @State private var deck: CommanderDraft.Deck?
    @State private var rival = 0
    @Environment(\.magicReduceMotion) private var still

    init(state: CommanderDraft.State, pool: CommanderDraft.Pool, catalogue: NativeDeckMetadataCatalogue, compact: Bool,
         close: @escaping () -> Void, play: @escaping (AIDeck, AIDeck) -> Void) {
        self.pool = pool; self.catalogue = catalogue; self.compact = compact; self.close = close; self.play = play
        let mine = state.picks[0]
        let spare = CommanderDraft.commanderOptions(mine, catalogue: catalogue).isEmpty ? CommanderDraft.spareCommander(state, pool: pool) : nil
        let picks = mine + (spare.map { [$0] } ?? [])
        self.picks = picks
        // Every drafter is one of the tavern's own, the same ones each time you open this draft.
        let people = AIPersonas.personasFor(seed: state.seed, count: CommanderDraft.drafters - 1)
        let built: [(AIDeck, DraftSeat)] = state.picks.dropFirst().enumerated().compactMap { index, list in
            let deck = CommanderDraft.buildDeck(list, pool: pool, catalogue: catalogue)
                ?? CommanderDraft.buildDeck(list + [CommanderDraft.spareCommander(state, pool: pool) ?? ""], pool: pool, catalogue: catalogue)
            guard let deck, people.indices.contains(index) else { return nil }
            let person = people[index]
            return (CommanderDraftScreen.aiDeck(deck, name: person.name, id: "draft-ai-\(index + 2)", catalogue: catalogue),
                    DraftSeat(id: person.id, name: person.name, commander: deck.commander, progress: 1, kind: .ai, color: Color(draftHex: person.color)))
        }
        rivals = built.map(\.0)
        seats = built.map(\.1)
        _deck = State(initialValue: CommanderDraft.buildDeck(picks, pool: pool, catalogue: catalogue))
    }

    var body: some View {
        if let deck {
            var seen = Set<String>(), leads = Set<String>()
            let names = picks.filter { $0 != deck.commander && seen.insert($0).inserted }
            let commanders = ([deck.commander] + CommanderDraft.commanderOptions(picks, catalogue: catalogue)).filter { leads.insert($0).inserted }
            DraftDeckPage(catalogue: catalogue, compact: compact, still: still, deck: deck,
                          owned: names.map { name in DraftDeckPage.Owned(name: name, count: picks.filter { $0 == name }.count) },
                          commanders: commanders, seats: seats, rival: rivals.isEmpty ? nil : rival,
                          change: { self.deck = $0 }, lead: rebuild, chooseRival: { rival = $0 }, auto: { rebuild(deck.commander) }, close: close,
                          play: {
                              guard rivals.indices.contains(rival) else { return }
                              play(CommanderDraftScreen.aiDeck(deck, name: String(localized: "Draft · \(deck.commander)"), id: "draft-you", catalogue: catalogue),
                                   rivals[rival])
                          })
        } else {
            DraftMessage(text: String(localized: "No commander"), close: close)
        }
    }

    private func rebuild(_ commander: String) {
        deck = CommanderDraft.buildDeck(picks, pool: pool, catalogue: catalogue, commander: commander) ?? deck
    }
}
