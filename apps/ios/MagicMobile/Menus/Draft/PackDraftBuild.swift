import SwiftUI

/// The deck after a pack draft (the web's draft/PackDraftBuild.tsx): your commander, every card you kept as premium cards
/// (lit in the deck, dimmed out of it; tap to swap, hold to read), basics to 60, the problems the engine would refuse, and
/// who you'll play. The deck starts auto-built (CommanderDraft.buildDeck) and your changes are kept with the draft.
struct PackDraftBuild: View {
    let catalogue: NativeDeckMetadataCatalogue
    let base: CommanderDraft.Pool
    let pool: PackDraft.Pool
    let state: PackDraft.State
    let rivals: [PackDraft.Rival]
    let compact: Bool
    let still: Bool
    let setDeck: (CommanderDraft.Deck) -> Void
    let restart: () -> Void
    let close: () -> Void
    /// Your deck and the AI drafters' (their persona names as the deck names); online, your deck alone (Ready).
    let play: (CommanderDraft.Deck, [AIDeck]) -> Void
    /// An online draft (OnlineDraft): the room's seats, Ready (then Waiting) instead of Play, and no New Draft.
    struct Online: Equatable {
        var seats: [DraftSeat]
        var ready: Bool
        var waiting: String?
    }
    let online: Online?

    @State private var deck: CommanderDraft.Deck?
    @State private var reading: PackDraftScreen.Reading?
    private let groups: [(key: String, names: [String])]

    init(catalogue: NativeDeckMetadataCatalogue, base: CommanderDraft.Pool, pool: PackDraft.Pool, state: PackDraft.State,
         deck: CommanderDraft.Deck?, rivals: [PackDraft.Rival], compact: Bool, still: Bool,
         setDeck: @escaping (CommanderDraft.Deck) -> Void, restart: @escaping () -> Void, close: @escaping () -> Void,
         online: Online? = nil, play: @escaping (CommanderDraft.Deck, [AIDeck]) -> Void) {
        self.catalogue = catalogue; self.base = base; self.pool = pool; self.state = state; self.rivals = rivals
        self.compact = compact; self.still = still; self.setDeck = setDeck; self.restart = restart; self.close = close; self.play = play
        self.online = online
        groups = DraftGroups.of(state.picks, catalogue: catalogue)
        _deck = State(initialValue: deck ?? Self.auto(state, base: base, catalogue: catalogue))
    }

    private static func auto(_ state: PackDraft.State, base: CommanderDraft.Pool, catalogue: NativeDeckMetadataCatalogue) -> CommanderDraft.Deck? {
        CommanderDraft.buildDeck(state.drafted, pool: base, catalogue: catalogue, commander: state.commander)
    }

    var body: some View {
        Group {
            if let deck {
                built(deck)
            } else {
                Text(String(localized: "No commander")).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.dim)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(DraftHaze())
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

    private var seats: [DraftSeat] {
        if let online { return online.seats }
        return rivals.map { DraftSeat(id: $0.persona.id, name: $0.persona.name, commander: $0.state.commander, progress: 1, kind: .ai,
                               color: Color(draftHex: $0.persona.color)) }
    }

    private func built(_ deck: CommanderDraft.Deck) -> some View {
        let problems = CommanderDraft.problems(deck, catalogue: catalogue)
        return VStack(spacing: 0) {
            header(deck)
            Rectangle().fill(ArenaGlass.hairline).frame(height: 1).opacity(0.25)
            ScrollView {
                if compact {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .top, spacing: 14) {
                            commanderCard(deck).frame(width: 128)
                            basics(deck, problems: problems)
                        }
                        cardGroups(deck)
                    }
                    .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 24)
                } else {
                    HStack(alignment: .top, spacing: 18) {
                        VStack(alignment: .leading, spacing: 12) {
                            commanderCard(deck)
                            basics(deck, problems: problems)
                        }
                        .frame(width: 176)
                        cardGroups(deck)
                    }
                    .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 24)
                }
            }
            .mask(ArenaScrollFade(depth: 24))
            Rectangle().fill(ArenaGlass.hairline).frame(height: 1).opacity(0.25)
            HStack(spacing: 12) {
                Button(String(localized: "Leave"), action: close)
                    .buttonStyle(ArenaPillButtonStyle())
                    .accessibilityIdentifier("draft.leave")
                Spacer(minLength: 6)
                if let waiting = online?.waiting {
                    Text(waiting).font(ArenaMenuStyle.font(12.5, .semibold)).foregroundStyle(ArenaMenuStyle.dim)
                        .lineLimit(2).multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("draft.waiting")
                }
                Button(online == nil ? String(localized: "Play") : online?.ready == true ? String(localized: "Waiting") : String(localized: "Ready")) {
                    start(deck)
                }
                    .buttonStyle(ArenaPlayButtonStyle(fontSize: 17))
                    .frame(width: 168, height: 40)
                    .disabled(!problems.isEmpty || online?.ready == true)
                    .accessibilityIdentifier("draft.play")
            }
            .padding(.horizontal, 14).padding(.vertical, 6)
        }
    }

    @ViewBuilder private func header(_ deck: CommanderDraft.Deck) -> some View {
        let title = DraftTitle(title: String(localized: "Your Deck"), detail: String(localized: "\(deck.size) of 60"))
        let pills = HStack(spacing: 8) {
            if online == nil {
                Button(String(localized: "New Draft")) { restart() }
                    .buttonStyle(ArenaPillButtonStyle())
                    .accessibilityIdentifier("draft.new")
            }
            Button(String(localized: "Auto-build")) {
                GameAudio.shared.play(.uiTap)
                if let next = Self.auto(state, base: base, catalogue: catalogue) { change(next) }
            }
            .buttonStyle(ArenaPillButtonStyle())
            .accessibilityIdentifier("draft.auto")
        }
        if compact {
            VStack(alignment: .leading, spacing: 6) {
                title
                HStack(spacing: 10) {
                    DraftSeatRow(seats: seats, size: 34)
                    Spacer(minLength: 6)
                    pills
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
        } else {
            HStack(spacing: 14) {
                title
                Spacer(minLength: 8)
                DraftSeatRow(seats: seats)
                Spacer(minLength: 8)
                pills
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
        }
    }

    private func commanderCard(_ deck: CommanderDraft.Deck) -> some View {
        PremiumCard(name: deck.commander, info: catalogue.card(named: deck.commander), tier: .gold, still: still,
                    identifier: "draft.build.commander",
                    read: { reading = .init(name: deck.commander, held: $0) },
                    release: { if reading?.held == true { reading = nil } })
            .padding(.top, 4)
    }

    private func basics(_ deck: CommanderDraft.Deck, problems: [String]) -> some View {
        let identity = catalogue.card(named: deck.commander)?.colorIdentity ?? []
        let lands = CommanderDraft.basics.filter { identity.contains($0.color) }.map(\.land)
        return VStack(alignment: .leading, spacing: 4) {
            ArenaCaps(text: String(localized: "Basic lands · \(deck.basicCount)"), size: 9.5).padding(.bottom, 2)
            ForEach(lands.isEmpty ? ["Wastes"] : lands, id: \.self) { basic in
                HStack(spacing: 8) {
                    Text("\(deck.count(of: basic))").font(ArenaMenuStyle.font(13, .bold)).monospacedDigit()
                        .foregroundStyle(ArenaMenuStyle.gold).frame(minWidth: 18, alignment: .trailing)
                    Text(basic).font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1)
                    Spacer(minLength: 2)
                    stepper("minus", label: String(localized: "Remove one \(basic)")) { setBasic(basic, -1) }
                    stepper("plus", label: String(localized: "Add one \(basic)")) { setBasic(basic, 1) }
                }
                .padding(.leading, 8).frame(height: 34)
                .background(LinearGradient(colors: [Color.white.opacity(0.09), Color.white.opacity(0.02)], startPoint: .leading, endPoint: .trailing),
                            in: RoundedRectangle(cornerRadius: 5))
            }
            if deck.size != 60 {
                Button(String(localized: "Basics to 60")) {
                    GameAudio.shared.play(.uiTap)
                    var next = deck
                    next.basics = CommanderDraft.splitBasics(60 - 1 - deck.cards.count, identity: identity, cards: deck.cards, catalogue: catalogue)
                    change(next)
                }
                .buttonStyle(ArenaPillButtonStyle())
                .accessibilityIdentifier("draft.basics")
            }
            ForEach(problems, id: \.self) { problem in
                Text(problem).font(ArenaMenuStyle.font(12, .semibold)).foregroundStyle(ArenaMenuStyle.ember)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func cardGroups(_ deck: CommanderDraft.Deck) -> some View {
        let columns = [GridItem(.adaptive(minimum: compact ? 96 : 112, maximum: 150), spacing: 12, alignment: .top)]
        return VStack(alignment: .leading, spacing: 14) {
            ForEach(groups, id: \.key) { group in
                VStack(alignment: .leading, spacing: 6) {
                    ArenaCaps(text: String(localized: "\(DraftGroups.title(group.key)) · \(group.names.filter { deck.cards.contains($0) }.count) of \(group.names.count)"),
                              size: 10)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                        ForEach(group.names, id: \.self) { name in
                            let inDeck = deck.cards.contains(name)
                            PremiumCard(name: name, info: pool.entries[name] ?? catalogue.card(named: name), tier: pool.tier(name),
                                        dim: !inDeck, still: still, identifier: "draft.build.\(name)",
                                        tap: { toggle(name) },
                                        read: { reading = .init(name: name, held: $0) },
                                        release: { if reading?.held == true { reading = nil } })
                                .accessibilityValue(inDeck ? String(localized: "In the deck") : String(localized: "Out of the deck"))
                        }
                    }
                    .padding(.top, 4)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func toggle(_ name: String) {
        guard var next = deck else { return }
        if next.cards.contains(name) {
            GameAudio.shared.play(.uiToggle)
            next.cards.removeAll { $0 == name }
        } else {
            GameAudio.shared.play(.cardPickup)
            next.cards.append(name)
        }
        change(next)
    }

    private func setBasic(_ basic: String, _ delta: Int) {
        guard var next = deck else { return }
        next.setBasic(basic, max(0, next.count(of: basic) + delta))
        change(next)
    }

    private func change(_ next: CommanderDraft.Deck) {
        deck = next
        setDeck(next)
    }

    private func stepper(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 10, weight: .heavy)).foregroundStyle(ArenaMenuStyle.gold)
                .frame(width: 30, height: 34).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// Your deck against every AI drafter's, each named for its drafter.
    private func start(_ deck: CommanderDraft.Deck) {
        if online != nil {
            GameAudio.shared.play(.uiConfirm)
            play(deck, [])
            return
        }
        let opponents: [AIDeck] = rivals.enumerated().compactMap { index, rival in
            CommanderDraft.buildDeck(rival.state.drafted, pool: base, catalogue: catalogue, commander: rival.state.commander)
                .map { CommanderDraftScreen.aiDeck($0, name: rival.persona.name, id: "draft-ai-\(index + 1)", catalogue: catalogue) }
        }
        guard !opponents.isEmpty else { return }
        play(deck, opponents)
    }
}
