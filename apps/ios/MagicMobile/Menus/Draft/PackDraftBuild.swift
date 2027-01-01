import SwiftUI

/// The deck after a pack draft, on the shared page (DraftDeckPage). The deck starts auto-built (CommanderDraft.buildDeck) and
/// your changes are kept with the draft.
struct PackDraftBuild: View {
    let catalogue: NativeDeckMetadataCatalogue
    let base: CommanderDraft.Pool
    let pool: PackDraft.Pool
    let state: PackDraft.State
    let rivals: [PackDraft.Rival]
    let compact: Bool
    let still: Bool
    /// The cards from the last booster a game earned, and the deck's record.
    let fresh: [String]
    let record: String?
    let setDeck: (CommanderDraft.Deck) -> Void
    let close: () -> Void
    /// Your deck and the AI drafters' (their persona names as the deck names); online, your deck alone (Ready).
    let play: (CommanderDraft.Deck, [AIDeck]) -> Void
    /// An online draft (OnlineDraft): the room's seats, Ready (then Waiting) instead of Play.
    struct Online: Equatable {
        var seats: [DraftSeat]
        var ready: Bool
        var waiting: String?
    }
    let online: Online?

    @State private var deck: CommanderDraft.Deck?

    init(catalogue: NativeDeckMetadataCatalogue, base: CommanderDraft.Pool, pool: PackDraft.Pool, state: PackDraft.State,
         deck: CommanderDraft.Deck?, rivals: [PackDraft.Rival], compact: Bool, still: Bool, fresh: [String] = [], record: String? = nil,
         setDeck: @escaping (CommanderDraft.Deck) -> Void, close: @escaping () -> Void,
         online: Online? = nil, play: @escaping (CommanderDraft.Deck, [AIDeck]) -> Void) {
        self.catalogue = catalogue; self.base = base; self.pool = pool; self.state = state; self.rivals = rivals
        self.compact = compact; self.still = still; self.setDeck = setDeck; self.close = close; self.play = play
        self.fresh = fresh; self.record = record
        self.online = online
        _deck = State(initialValue: deck ?? Self.auto(state, base: base, catalogue: catalogue))
    }

    private static func auto(_ state: PackDraft.State, base: CommanderDraft.Pool, catalogue: NativeDeckMetadataCatalogue) -> CommanderDraft.Deck? {
        CommanderDraft.buildDeck(state.drafted, pool: base, catalogue: catalogue, commander: state.commander)
    }

    var body: some View {
        if let deck {
            DraftDeckPage(catalogue: catalogue, compact: compact, still: still, deck: deck,
                          owned: state.picks.map { DraftDeckPage.Owned(name: $0, count: 1) },
                          tier: { pool.tier($0) }, info: { pool.entries[$0] },
                          fresh: fresh, record: record, seats: seats, online: online, change: change,
                          auto: { if let next = Self.auto(state, base: base, catalogue: catalogue) { change(next) } },
                          close: close, play: { start(deck) })
        } else {
            DraftMessage(text: String(localized: "No commander"), close: close)
        }
    }

    private var seats: [DraftSeat] {
        if let online { return online.seats }
        return rivals.map { DraftSeat(id: $0.persona.id, name: $0.persona.name, commander: $0.state.commander, progress: 1, kind: .ai,
                               color: Color(draftHex: $0.persona.color)) }
    }

    private func change(_ next: CommanderDraft.Deck) {
        deck = next
        setDeck(next)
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
