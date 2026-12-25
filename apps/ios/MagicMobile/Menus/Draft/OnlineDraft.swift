import SwiftUI
import UIKit

/// What an online draft's finished decks do: the root's relay game tables, every deck in the engine's "draft" format.
struct OnlineDraftPlay {
    /// Host: opens the game table for the people (you included, the others named) plus the AI drafters; answers its code.
    let host: (_ mine: AIDeck, _ ai: [AIDeck], _ others: [String]) async -> String?
    /// Guest: joins the host's game table with your drafted deck.
    let join: (_ code: String, _ mine: AIDeck, _ others: [String]) -> Void
    /// Only AI drafters are left with you: play them here.
    let solo: (_ mine: AIDeck, _ ai: [AIDeck]) -> Void
}

/// An online Commander Draft (Caleb, 2026-12-03: "online draft with friends"; the web's draft/OnlineDraft.tsx): the room
/// (its code, who sits where, open seats dashed), then the same draft screens as solo, each player drafting their own seat
/// from the shared seed; the seats along the top fill as everyone moves through the packs. When your deck is built you
/// press Ready; once every person is ready the host opens the game table and everyone joins it with their drafted deck
/// (DraftRoom has the protocol).
struct OnlineDraft: View {
    @ObservedObject var room: DraftRoom
    let catalogue: NativeDeckMetadataCatalogue
    let base: CommanderDraft.Pool
    let youName: String
    let still: Bool
    let compact: Bool
    let play: OnlineDraftPlay
    let leave: () -> Void
    /// A public room: listed in the table browser while it fills.
    var list: ((TableListing?) -> Void)?

    @State private var state: PackDraft.State?
    @State private var deck: CommanderDraft.Deck?
    @State private var ready = false
    @State private var prepared: Prepared?
    @State private var joined = false
    /// The latest deck and AI decks, for the host's "everyone is ready" (it fires outside a render).
    @State private var latest = Latest()

    private struct Prepared {
        let key: String
        let pool: PackDraft.Pool
        /// The AI drafters' whole drafts by seat, from the seed.
        let rivals: [Int: PackDraft.State]
    }

    private final class Latest {
        var deck: CommanderDraft.Deck?
        var ai: () -> [AIDeck] = { [] }
        var others: () -> [String] = { [] }
    }

    private var aiSeats: [Int] { room.seats.filter(\.ai).map(\.seat) }

    private var prepareKey: String {
        guard let settings = room.settings, room.stage == .drafting else { return "" }
        return "\(settings.seed)|\(settings.rules.map(\.rawValue).joined(separator: ","))|\(aiSeats.map(String.init).joined(separator: ","))"
    }

    private var done: Bool { state?.isOver ?? false }

    private var listing: TableListing? {
        guard list != nil, room.hosting, room.stage == .lobby, let code = room.code, let settings = room.settings else { return nil }
        let open = settings.players - room.seats.filter { !$0.ai }.count
        guard open > 0 else { return nil }
        // The others seated (the host is seat 0), shown on the listing's card.
        let seated = room.seats.filter { !$0.ai && $0.seat != 0 }.map(\.name).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return TableListing(code: code, kind: .draft, seats: settings.players, openSeats: open, bracket: nil, rules: settings.rules,
                            players: seated)
    }

    var body: some View {
        content
            .task(id: prepareKey) { await prepare() }
            .onChange(of: listing, initial: true) { _, next in list?(next) }
            .onDisappear { list?(nil) }
            .onChange(of: state?.pack) { report() }
            .onChange(of: ready) { report() }
            .onChange(of: room.tableCode) { joinTable() }
            .onChange(of: deck) { latest.deck = deck; joinTable() }
            .onAppear(perform: listenForReady)
    }

    @ViewBuilder private var content: some View {
        if room.stage == .failed {
            failed
        } else if room.stage == .drafting, let state, let prepared, let seat = room.mySeat, let settings = room.settings {
            drafting(state: state, prepared: prepared, seat: seat, settings: settings)
        } else {
            DraftRoomLobby(room: room, compact: compact, leave: leave)
        }
    }

    private var failed: some View {
        VStack(spacing: 14) {
            Text(room.error ?? String(localized: "The draft closed.")).font(ArenaMenuStyle.font(14, .semibold))
                .foregroundStyle(ArenaMenuStyle.text).multilineTextAlignment(.center)
                .accessibilityIdentifier("draft.room.error")
            Button(String(localized: "Back"), action: leave)
                .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
        }
        .padding(22)
        .modifier(ArenaGlassPanel(cornerRadius: 14, opacity: 0.92))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DraftHaze())
    }

    @ViewBuilder
    private func drafting(state: PackDraft.State, prepared: Prepared, seat: Int, settings: DraftRoomSettings) -> some View {
        let others = room.seats.filter { $0.seat != seat }.map { other in
            DraftSeat(id: "seat-\(other.seat)", name: other.name,
                      commander: other.ai && state.commander != nil ? prepared.rivals[other.seat]?.commander : nil,
                      progress: Double(other.pack) / Double(PackDraft.packs), kind: other.ai ? .ai : .friend, color: Self.color(other))
        }
        if !state.isOver {
            PackDraftScreen(catalogue: catalogue, pool: prepared.pool, state: state, timer: settings.timer, others: others,
                            youName: youName, still: still, compact: compact,
                            advance: { self.state = $0 },
                            leave: leave)
        } else {
            let waitingFor = room.seats.filter { !$0.ai && $0.seat != seat && !$0.ready }.map(\.name)
            let waiting: String? = !ready ? nil
                : !waitingFor.isEmpty ? String(localized: "Waiting for \(waitingFor.formatted(.list(type: .and)))")
                : room.hosting ? String(localized: "Opening the table…") : String(localized: "Waiting for the host…")
            PackDraftBuild(catalogue: catalogue, base: base, pool: prepared.pool, state: state, deck: deck, rivals: [],
                           compact: compact, still: still,
                           setDeck: { if !ready { deck = $0 } },
                           restart: {}, close: leave,
                           online: .init(seats: others.map { var seat = $0; seat.progress = 1; return seat }, ready: ready, waiting: waiting),
                           play: { built, _ in
                               guard !ready else { return }
                               deck = built
                               latest.deck = built
                               ready = true
                           })
                .id(settings.seed)
        }
    }

    // MARK: The room

    private func report() {
        guard let state else { return }
        room.report(pack: state.isOver ? PackDraft.packs : state.pack - 1, ready: ready)
    }

    private func myDeck(_ built: CommanderDraft.Deck) -> AIDeck {
        CommanderDraftScreen.aiDeck(built, name: String(localized: "Draft · \(built.commander)"), id: "draft-you", catalogue: catalogue)
    }

    /// The AI drafters' decks, each named for its drafter.
    private func aiDecks() -> [AIDeck] {
        guard let prepared else { return [] }
        return room.seats.filter(\.ai).enumerated().compactMap { index, seat in
            guard let theirs = prepared.rivals[seat.seat] else { return nil }
            return CommanderDraft.buildDeck(theirs.drafted, pool: base, catalogue: catalogue, commander: theirs.commander)
                .map { CommanderDraftScreen.aiDeck($0, name: seat.name, id: "draft-ai-\(index + 1)", catalogue: catalogue) }
        }
    }

    private func otherPeople() -> [String] {
        room.seats.filter { !$0.ai && $0.seat != room.mySeat }.map(\.name)
    }

    /// The host opens the game once every person is ready (the latest deck, through `latest`).
    private func listenForReady() {
        latest.ai = aiDecks
        latest.others = otherPeople
        let room = room, play = play, latest = latest, catalogue = catalogue
        room.onAllReady = {
            guard let built = latest.deck else { room.readyFailed(); return }
            let mine = CommanderDraftScreen.aiDeck(built, name: String(localized: "Draft · \(built.commander)"), id: "draft-you", catalogue: catalogue)
            let ai = latest.ai(), others = latest.others()
            if room.people.count < 2 { play.solo(mine, ai); return }
            Task { @MainActor in
                if let code = await play.host(mine, ai, others) { room.announceTable(code) } else { room.readyFailed() }
            }
        }
    }

    /// A guest joins the table once the host sends its code.
    private func joinTable() {
        guard !room.hosting, let code = room.tableCode, let deck, !joined else { return }
        joined = true
        play.join(code, myDeck(deck), otherPeople())
    }

    /// The pool (the house rules applied) and the AI drafters' drafts off the main thread, and your draft from its start.
    private func prepare() async {
        let key = prepareKey
        guard !key.isEmpty, prepared?.key != key, let settings = room.settings, let seat = room.mySeat else { return }
        let seats = aiSeats
        let base = base, catalogue = catalogue
        let result = await Task.detached(priority: .userInitiated) { () -> (PackDraft.Pool, [Int: PackDraft.State], PackDraft.State?) in
            let pool = PackDraft.pool(base, catalogue: catalogue, rules: settings.rules)
            var rivals: [Int: PackDraft.State] = [:]
            for other in seats { rivals[other] = try? PackDraft.aiDraft(pool, catalogue: catalogue, seed: settings.seed, seat: other) }
            return (pool, rivals, PackDraft.replay(pool, catalogue: catalogue, seed: settings.seed, seat: seat, steps: []))
        }.value
        guard !Task.isCancelled, key == prepareKey else { return }
        prepared = Prepared(key: key, pool: result.0, rivals: result.1)
        if state == nil { state = result.2 }
        latest.ai = aiDecks
        latest.others = otherPeople
    }

    static func color(_ seat: DraftRoomSeat) -> Color {
        if seat.ai, let persona = AIPersonas.all.first(where: { $0.name == seat.name }) { return Color(draftHex: persona.color) }
        return Color(draftHex: ["#e8be70", "#7fb0e8", "#9fd28a", "#e88a7f"][seat.seat % 4])
    }
}

/// The room before the draft: its code to share, the seats (open ones dashed), the house rules, and the host's Start.
private struct DraftRoomLobby: View {
    @ObservedObject var room: DraftRoom
    let compact: Bool
    let leave: () -> Void
    @State private var copied = false

    private var players: Int { room.settings?.players ?? 2 }
    private var people: [DraftRoomSeat] { room.seats.filter { !$0.ai } }
    private var canStart: Bool { room.hosting && (people.count >= 2 || room.settings?.aiFill == true) }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    seats
                    if let rules = room.settings?.rules, !rules.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            ArenaCaps(text: String(localized: "Left out of every pack"), size: 10.5)
                            InspectorChipFlow(spacing: 6) {
                                ForEach(rules) { ArenaRuleChip(rule: $0, on: true, identifier: "draft.room.rule.\($0.rawValue)") }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 20)
            }
            .scrollBounceBehavior(.basedOnSize)
            footer
        }
        .frame(maxWidth: 520)
        .modifier(ArenaGlassPanel(cornerRadius: 16, opacity: 0.92))
        .padding(.horizontal, compact ? 10 : 16).padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DraftHaze())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("draft.room")
    }

    private var header: some View {
        HStack(spacing: 4) {
            Button {
                GameAudio.shared.play(.uiBack)
                leave()
            } label: {
                Image(systemName: "chevron.left").font(.system(size: 16, weight: .heavy)).foregroundStyle(ArenaMenuStyle.text)
                    .frame(width: 40, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Back"))
            .accessibilityIdentifier("draft.room.back")
            DraftTitle(title: String(localized: "Draft Lobby"), detail: String(localized: "\(people.count) of \(players)"))
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 1) {
                ArenaCaps(text: String(localized: "Code"), size: 9)
                Text(verbatim: room.code ?? "······").font(ArenaMenuStyle.title(20, .bold)).monospaced().foregroundStyle(ArenaMenuStyle.gold)
                    .accessibilityIdentifier("draft.room.code")
            }
            if let code = room.code {
                Button(copied ? String(localized: "Copied") : String(localized: "Copy")) {
                    UIPasteboard.general.string = code
                    GameAudio.shared.play(.uiTap)
                    copied = true
                    Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
                }
                .buttonStyle(ArenaPillButtonStyle())
                .accessibilityIdentifier("draft.room.copy")
            }
        }
        .padding(.leading, 6).padding(.trailing, 14).padding(.top, 6)
    }

    private var seats: some View {
        let size: CGFloat = compact ? 64 : 84
        return HStack(alignment: .top, spacing: compact ? 10 : 18) {
            ForEach(0..<players, id: \.self) { index in
                let taken = room.seats.first { $0.seat == index }
                let seat = taken.map { taken in
                    DraftSeat(id: "seat-\(index)", name: taken.name, progress: 1, kind: taken.seat == room.mySeat ? .you : .friend,
                              color: OnlineDraft.color(taken))
                } ?? DraftSeat(id: "open-\(index)", name: String(localized: "Open seat"), progress: 0, kind: .open, color: ArenaMenuStyle.dim)
                VStack(spacing: 6) {
                    DraftSeatPortrait(seat: seat, size: size)
                    Text(seat.kind == .you ? String(localized: "\(seat.name) (you)") : seat.name)
                        .font(ArenaMenuStyle.font(13, .bold)).foregroundStyle(seat.kind == .open ? ArenaMenuStyle.dim : ArenaMenuStyle.text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    if index == 0, taken != nil { ArenaCaps(text: String(localized: "Host"), size: 9) }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(taken == nil ? "draft.room.seat.open.\(index)" : "draft.room.seat.\(index)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("draft.room.seats")
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if !room.hosting {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(ArenaMenuStyle.gold)
                    Text(room.stage == .opening ? String(localized: "Joining…") : String(localized: "Waiting for the host"))
                        .font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.dim)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("draft.room.waiting")
            }
            Spacer(minLength: 0)
            if room.hosting {
                Button(String(localized: "Start Draft")) {
                    GameAudio.shared.play(.shuffle)
                    room.start()
                }
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 19))
                .frame(width: 200, height: 48)
                .disabled(!canStart)
                .accessibilityIdentifier("draft.room.start")
            }
        }
        .padding(.horizontal, 18).padding(.bottom, 14).padding(.top, 4)
    }
}
