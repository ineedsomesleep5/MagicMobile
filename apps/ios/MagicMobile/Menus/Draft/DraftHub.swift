import SwiftUI

/// Commander Draft, on the whole screen: the lobby (DraftLobby), then the draft, the deck and the game. A draft you left waits in
/// the lobby under Continue; it never opens by itself, or an old one would stand in the way of every new one (Caleb's Classic
/// draft from December 3 did, for four weeks). A solo pack draft is kept as its settings and steps (PackDraft.Saved), Classic as
/// its own (CommanderDraftScreen). Online drafts run through DraftRoom (OnlineDraft) and come back here for the screens. Every
/// draft stays on the shelf (DraftShelf): its games earn it boosters, opened on the same screen as the first thirteen.
struct DraftHub: View {
    let compact: Bool
    let youName: String
    let close: () -> Void
    /// Your deck against the AI drafters' decks, all in the engine's "draft" format.
    let play: (_ mine: AIDeck, _ opponents: [AIDeck]) -> Void
    /// The table relay is there for drafts with other people (this engine plays the cross-play tables); until then Private
    /// and Public stay off.
    var canHost = false
    /// Online drafts: how the finished decks reach a game table; nil keeps the draft solo.
    var online: OnlineDraftPlay?
    /// The draft to open at once: its game just earned a booster.
    var opening: String?
    /// A public room picked in the table browser: joined at once.
    var joinCode: String?
    /// Lists a public room in the table browser while it fills (nil takes it off).
    var list: ((TableListing?) -> Void)?

    @State private var catalogue: NativeDeckMetadataCatalogue?
    @State private var base: CommanderDraft.Pool?
    @State private var failed = false
    @State private var shelf = PackDraft.loadShelf(MagicMobilePreferences.current)
    /// The shelf's draft in front: the lobby shows it, and `resumed` opens it.
    @State private var chosenID: String?
    /// The Classic draft is open; `freshClassic` deals a new one.
    @State private var classic = false
    @State private var freshClassic = false
    /// The saved pack draft is open rather than waiting in the lobby.
    @State private var resumed = false
    @State private var options = PackDraft.loadOptions(MagicMobilePreferences.current)
    /// The saved draft's pool and AI drafters, worked out off the main thread, and the draft replayed in it.
    @State private var table: Table?
    @State private var state: PackDraft.State?
    @State private var room: DraftRoom?
    @State private var publicRoom = false
    @State private var joinedFromBrowser = false
    @Environment(\.magicReduceMotion) private var reduceMotion
    @AppStorage(BoardFXLevel.key) private var effects = BoardFXLevel.defaultValue

    private var saved: PackDraft.Saved? { shelf.first { $0.id == chosenID } ?? shelf.first }

    private struct Table {
        let key: String
        let pool: PackDraft.Pool
        let rivals: [PackDraft.Rival]
    }

    /// Reduce Motion, or board effects Off: the draft steps instead of moving.
    private var still: Bool { reduceMotion || BoardFXLevel(rawValue: effects) == .off }

    private var tableKey: String {
        guard let saved, catalogue != nil, base != nil else { return "" }
        return "\(saved.id)|\(saved.players)|\(saved.games)|\(saved.boosters.count)|\(saved.rules.map(\.rawValue).joined(separator: ","))"
    }

    var body: some View {
        Group {
            if classic {
                CommanderDraftScreen(compact: compact, fresh: freshClassic, close: { classic = false; freshClassic = false }, play: { play($0, [$1]) })
            } else if failed {
                DraftMessage(text: String(localized: "The cards didn't load."), close: close)
            } else if let catalogue, let base {
                if let room, let online {
                    OnlineDraft(room: room, catalogue: catalogue, base: base, youName: youName, still: still, compact: compact,
                                play: online, leave: leaveRoom, list: publicRoom ? list : nil)
                } else if resumed, let saved {
                    if let table, table.key == tableKey {
                        if let state {
                            drafting(saved: saved, state: state, table: table, catalogue: catalogue, base: base)
                        } else {
                            stale
                        }
                    } else {
                        DraftMessage(text: String(localized: "Loading cards…"), close: { resumed = false })
                    }
                } else {
                    DraftLobby(options: $options, waiting: waiting, others: others, catalogue: catalogue, canHost: canHost && online != nil, compact: compact, back: close, start: start,
                               resume: resume, choose: { chosenID = $0 }, letGo: letGo, join: online == nil ? nil : { joinRoom($0, listed: false) })
                }
            } else {
                DraftMessage(text: String(localized: "Loading cards…"), close: close)
            }
        }
        .task { await load() }
        .onAppear {
            if let opening, shelf.contains(where: { $0.id == opening }) { chosenID = opening; resumed = true }
            // A room picked in the table browser is joined once, on opening.
            if let joinCode, online != nil, !joinedFromBrowser {
                joinedFromBrowser = true
                joinRoom(joinCode, listed: true)
            }
        }
        .onDisappear { room?.close() }
        .task(id: tableKey) { await prepare() }
        .onChange(of: options) { PackDraft.saveOptions(options, MagicMobilePreferences.current) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("draft.hub")
    }

    @ViewBuilder
    private func drafting(saved: PackDraft.Saved, state: PackDraft.State, table: Table, catalogue: NativeDeckMetadataCatalogue,
                          base: CommanderDraft.Pool) -> some View {
        if state.isOver {
            PackDraftBuild(catalogue: catalogue, base: base, pool: table.pool, state: state, deck: saved.deck?.deck, rivals: table.rivals,
                           compact: compact, still: still, fresh: saved.newest, record: saved.record,
                           setDeck: { deck in update { $0.deck = PackDraft.SavedDeck(deck) } },
                           close: { resumed = false },
                           play: { deck, opponents in
                               play(CommanderDraftScreen.aiDeck(deck, name: String(localized: "Draft · \(deck.commander)"), id: saved.id,
                                                                catalogue: catalogue), opponents)
                           })
                .id("\(saved.id)|\(saved.packsDone)")
        } else {
            let mine = Double(state.pack - 1)
            // The AI drafters draft alongside you: their commanders show once you have chosen yours.
            let others = table.rivals.map { rival in
                DraftSeat(id: rival.persona.id, name: rival.persona.name, commander: state.commander == nil ? nil : rival.state.commander,
                          progress: min(Double(PackDraft.packs), mine + 0.5) / Double(PackDraft.packs), kind: .ai,
                          color: Color(draftHex: rival.persona.color))
            }
            PackDraftScreen(catalogue: catalogue, pool: table.pool, state: state, timer: saved.timer, others: others,
                            youName: youName, still: still, compact: compact,
                            advance: { next in
                                update { $0.steps = next.steps }
                                self.state = next
                            },
                            leave: { resumed = false })
        }
    }

    private var stale: some View {
        DraftMessage(text: String(localized: "This draft no longer matches the cards."), close: close, again: restart)
    }

    /// The draft that waits for you, as the lobby shows it; the pack drafts before the Classic one.
    private var waiting: DraftLobby.Waiting? {
        if let saved {
            return .init(id: saved.id, commander: saved.deck?.commander ?? saved.commander, picks: saved.picks, pack: min(PackDraft.packs, saved.packsDone + 1),
                         packs: PackDraft.packs, built: saved.isBuilt, record: saved.record, boosters: saved.unopened)
        }
        guard let old = CommanderDraft.loadSaved(MagicMobilePreferences.current) else { return nil }
        // Every pack goes round until it is empty: twenty cards, two a pick.
        let turns = CommanderDraft.packSize / CommanderDraft.picksPerTurn
        return .init(commander: nil, picks: old.turns.flatMap { $0 }, pack: min(CommanderDraft.packs, old.turns.count / turns + 1), packs: CommanderDraft.packs, built: old.turns.count >= turns * CommanderDraft.packs)
    }

    /// The rest of the shelf, latest first.
    private var others: [DraftLobby.Waiting] {
        shelf.filter { $0.id != saved?.id }.map {
            .init(id: $0.id, commander: $0.deck?.commander ?? $0.commander, pack: min(PackDraft.packs, $0.packsDone + 1), packs: PackDraft.packs, built: $0.isBuilt,
                  record: $0.record, boosters: $0.unopened)
        }
    }

    private func letGo(_ id: String) {
        if shelf.contains(where: { $0.id == id }) { shelf = PackDraft.unshelve(id, MagicMobilePreferences.current) }
        else { CommanderDraft.save(nil, MagicMobilePreferences.current) }
        chosenID = nil; state = nil; table = nil
    }

    private func resume() {
        if saved != nil { resumed = true } else { freshClassic = false; classic = true }
    }

    // MARK: Keeping the draft

    private func update(_ change: (inout PackDraft.Saved) -> Void) {
        guard var next = saved else { return }
        change(&next)
        shelf = PackDraft.shelve(next, MagicMobilePreferences.current)
        chosenID = next.id
    }

    private func start() {
        PackDraft.saveOptions(options, MagicMobilePreferences.current)
        if options.format == .classic {
            freshClassic = true
            classic = true
            return
        }
        if options.lobby != .solo, canHost, online != nil {
            let next = DraftRoom { RelayTransport() }
            let settings = DraftRoomSettings(seed: CommanderDraft.newSeed(), players: options.players, rules: options.rules,
                                             timer: options.timer, aiFill: options.aiFill)
            Task { await next.host(name: youName, settings: settings) }
            publicRoom = options.lobby == .public
            room = next
            return
        }
        GameAudio.shared.play(.shuffle)
        let next = PackDraft.Saved(seed: CommanderDraft.newSeed(), players: options.players, rules: options.rules, timer: options.timer)
        // A draft left before its second pack makes way; every other one keeps its place on the shelf.
        for old in shelf where old.packsDone < 2 { PackDraft.unshelve(old.id, MagicMobilePreferences.current) }
        shelf = PackDraft.shelve(next, MagicMobilePreferences.current)
        chosenID = next.id
        state = nil
        resumed = true
    }

    private func joinRoom(_ code: String, listed: Bool) {
        let next = DraftRoom { RelayTransport() }
        next.join(code: code, name: youName)
        publicRoom = false
        room = next
    }

    private func leaveRoom() {
        room?.leave()
        room = nil
    }

    private func restart() {
        if let saved { letGo(saved.id) }
        resumed = false
    }

    /// The catalogue and the draft pool off the main thread.
    private func load() async {
        guard catalogue == nil else { return }
        let loaded = await Task.detached(priority: .userInitiated) { () -> (NativeDeckMetadataCatalogue, CommanderDraft.Pool)? in
            guard let catalogue = try? NativeDeckMetadataCatalogue.bundled() else { return nil }
            return (catalogue, CommanderDraft.pool(catalogue, curated: AIDeckPool.all.map(\.deckList)))
        }.value
        guard let loaded else { failed = true; return }
        catalogue = loaded.0
        base = loaded.1
        #if DEBUG
        await fixture()
        #endif
    }

    #if DEBUG
    /// Development fixture (MAGICMOBILE_UI_TEST_OPEN=draft:pack | booster | keep | build | waiting): a draft as far along as that.
    private func fixture() async {
        guard let parts = SocialFixtures.openScreen?.split(separator: ":"), parts.first == "draft", parts.count == 2, let catalogue, let base else { return }
        let kept = ["pack": 0, "keep": 2, "booster": 3, "waiting": 9][String(parts[1])] ?? Int.max
        // A draft is known by its seed, so each of these has its own: with one seed the page went on showing the draft before it.
        let seed = ["pack": 7, "keep": 8, "booster": 9, "waiting": 10][String(parts[1])] ?? 11
        let steps = await Task.detached(priority: .userInitiated) { () -> [PackDraft.Step] in
            let pool = PackDraft.pool(base, catalogue: catalogue, rules: [])
            return Array(((try? PackDraft.aiDraft(pool, catalogue: catalogue, seed: seed, seat: 0))?.steps ?? []).prefix(kept))
        }.value
        var next = PackDraft.Saved(seed: seed, players: 4, rules: [], timer: false)
        next.steps = steps
        shelf = PackDraft.shelve(next, MagicMobilePreferences.current)
        chosenID = next.id
        resumed = parts[1] != "waiting"
    }
    #endif

    /// The saved draft's pool (its house rules applied), the AI drafters' whole drafts (known from the seed, shown as you
    /// go) and your draft replayed from its steps.
    private func prepare() async {
        let key = tableKey
        guard !key.isEmpty, table?.key != key, let saved, let catalogue, let base else { return }
        let prepared = await Task.detached(priority: .userInitiated) { () -> (PackDraft.Pool, [PackDraft.Rival], PackDraft.State?) in
            let pool = PackDraft.pool(base, catalogue: catalogue, rules: saved.rules)
            let rivals = PackDraft.rivals(pool, catalogue: catalogue, seed: saved.rivalSeed, players: saved.players, earned: saved.boosters)
            let state = PackDraft.replay(pool, catalogue: catalogue, seed: saved.seed, seat: saved.seat, steps: saved.steps, earned: saved.boosters)
            return (pool, rivals, state)
        }.value
        guard !Task.isCancelled, key == tableKey else { return }
        state = prepared.2
        table = Table(key: key, pool: prepared.0, rivals: prepared.1)
    }
}

/// The draft's front page (Caleb, 2026-12-31): art and foil packs above, then who you draft with and a few plain rows, one button. A
/// draft you left takes the page over with Continue.
struct DraftLobby: View {
    /// A draft you left.
    struct Waiting: Equatable, Identifiable {
        var id = "classic"
        /// Yours once chosen: its art is the page's.
        var commander: String?
        var picks: [String] = []
        var pack: Int
        var packs: Int
        /// Every pack is open: the deck is what's left.
        var built: Bool
        /// "3 wins, 1 loss", once it has played.
        var record: String?
        /// Boosters its games earned, still sealed.
        var boosters = 0

        /// Where it stands, in a few words.
        var standing: String {
            if !built { return String(localized: "Pack \(pack) of \(packs)") }
            if boosters > 0 { return boosters == 1 ? String(localized: "1 booster to open") : String(localized: "\(boosters) boosters to open") }
            return record ?? String(localized: "Ready to play")
        }
    }

    @Binding var options: PackDraft.Options
    var waiting: Waiting?
    /// The other drafts you keep.
    var others: [Waiting] = []
    var catalogue: NativeDeckMetadataCatalogue?
    let canHost: Bool
    let compact: Bool
    let back: () -> Void
    let start: () -> Void
    var resume: () -> Void = {}
    /// Puts another of your drafts in front, or lets one go for good.
    var choose: (String) -> Void = { _ in }
    var letGo: (String) -> Void = { _ in }
    /// Joins a friend's draft by its code.
    var join: ((String) -> Void)?
    @State private var choosingNew = false
    @State private var choosingRules = false
    @State private var enteringCode = false
    @State private var lettingGo = false

    private var packs: Bool { options.format == .packs }
    private var kind: PackDraft.Options.Lobby { canHost && packs ? options.lobby : .solo }
    private var online: Bool { kind != .solo }

    var body: some View {
        ZStack {
            if let waiting, !choosingNew { carryOn(waiting) } else { create }
            if choosingRules { rules.transition(.opacity).zIndex(2) }
            if enteringCode, let join {
                TableCodePanel(join: { code in enteringCode = false; join(code) }, close: { enteringCode = false }).transition(.opacity).zIndex(3)
            }
        }
        .animation(.easeOut(duration: 0.2), value: choosingNew)
        .animation(.easeOut(duration: 0.2), value: choosingRules)
        .animation(.easeOut(duration: 0.2), value: enteringCode)
        .tavernConfirmation(active: true, title: String(localized: "Let this draft go?"), message: String(localized: "Its deck and boosters can't be brought back."), isPresented: $lettingGo,
                            actions: [TavernDialogAction(title: String(localized: "Let it go"), destructive: true) { if let waiting { letGo(waiting.id) } }],
                            cancelTitle: String(localized: "Keep it"), onCancel: { lettingGo = false })
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("draft.lobby")
    }

    // MARK: The draft you left

    private func carryOn(_ waiting: Waiting) -> some View {
        PlayScaffold(compact: compact, art: waiting.commander.map { PlayHeroArt(commander: $0) } ?? PlayHeroArt(shipped: ArenaPlayMode.draft.art), back: back,
                     backIdentifier: "draft.back", page: .draft) {
            VStack(alignment: .leading, spacing: 8) {
                Text(waiting.commander.map(ShowcaseText.short) ?? String(localized: "Your draft")).font(ArenaMenuStyle.title(32)).lineLimit(2).minimumScaleFactor(0.7)
                    .shadow(color: ArenaMenuStyle.shade.opacity(0.9), radius: 5, y: 1).accessibilityAddTraits(.isHeader)
                Text(waiting.standing).font(ArenaMenuStyle.font(17, .semibold)).foregroundStyle(ArenaMenuStyle.gold).accessibilityIdentifier("draft.standing")
                if !waiting.built { DraftPackDots(total: waiting.packs, current: waiting.pack) }
            }
        } words: { EmptyView() } options: {
            if let catalogue {
                if !others.isEmpty { shelf(catalogue) }
                DraftKeptGrid(commander: waiting.commander, picks: waiting.picks, catalogue: catalogue, columns: 4)
            }
            // Nothing kept yet: the pack you come back for.
            if waiting.picks.isEmpty, !waiting.built {
                PackFan(items: waiting.commander == nil ? [PackItem(look: .commander, title: String(localized: "Commanders"), count: nil, id: "commander")] : PackFan.sample)
                    .frame(maxWidth: .infinity).frame(height: compact ? 330 : 220).contentShape(Rectangle()).onTapGesture { GameAudio.shared.play(.uiConfirm); resume() }
            }
            Button(String(localized: "Let this draft go")) { GameAudio.shared.play(.uiTap); lettingGo = true }
                .font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.dim).buttonStyle(BrandPressStyle())
                .frame(maxWidth: .infinity, minHeight: 48).padding(.top, 14).accessibilityIdentifier("draft.letGo")
        } foot: {
            Button(String(localized: "New Draft")) { GameAudio.shared.play(.uiTap); choosingNew = true }
                .buttonStyle(ArenaButtonStyle(kind: .secondary, fontSize: 18)).accessibilityIdentifier("draft.new")
            Button(waiting.boosters > 0 ? String(localized: "Open Booster") : waiting.record != nil ? String(localized: "Play") : String(localized: "Continue")) { GameAudio.shared.play(.uiConfirm); resume() }
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 24)).frame(height: compact ? 60 : 50).accessibilityIdentifier("draft.continue")
        }
    }

    /// Your other drafts by their commanders, a sideways row; one with a booster to open glows gold.
    private func shelf(_ catalogue: NativeDeckMetadataCatalogue) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(others) { other in
                    Button { GameAudio.shared.play(.uiTap); choose(other.id) } label: {
                        VStack(spacing: 6) {
                            ArenaArt(name: other.commander ?? "", colors: other.commander.flatMap { catalogue.card(named: $0)?.colorIdentity } ?? [], focus: 0.2)
                                .frame(width: 64, height: 64).clipShape(Circle())
                                .overlay(Circle().strokeBorder(other.boosters > 0 ? ArenaMenuStyle.gold : ArenaMenuStyle.veil(0.18), lineWidth: other.boosters > 0 ? 2.5 : 1))
                                .shadow(color: other.boosters > 0 ? ArenaMenuStyle.gold.opacity(0.7) : .clear, radius: 7)
                            Text(other.commander.map(ShowcaseText.short) ?? String(localized: "New draft")).font(ArenaMenuStyle.font(14, .semibold)).lineLimit(1)
                            Text(other.standing).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(other.boosters > 0 ? ArenaMenuStyle.gold : ArenaMenuStyle.dim).lineLimit(1)
                        }
                        .frame(width: 104).contentShape(Rectangle())
                    }
                    .buttonStyle(BrandPressStyle()).accessibilityElement(children: .combine).accessibilityIdentifier("draft.shelf.\(other.id)")
                }
            }
            .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden).scrollClipDisabled().padding(.bottom, 12)
    }

    // MARK: A new one

    private var create: some View {
        PlayScaffold(compact: compact, art: PlayHeroArt(shipped: ArenaPlayMode.draft.art), back: { if waiting != nil { choosingNew = false } else { back() } },
                     backIdentifier: "draft.back", page: .draft, packs: LookPackStageModel(title: String(localized: "Commander Draft"), items: PackFan.sample)) {
            let title = Text(String(localized: "Commander Draft")).font(ArenaMenuStyle.title(34)).lineLimit(2).minimumScaleFactor(0.7)
                .shadow(color: ArenaMenuStyle.shade.opacity(0.9), radius: 5, y: 1).accessibilityAddTraits(.isHeader)
            if compact {
                HStack(alignment: .bottom, spacing: 8) { title.frame(maxWidth: .infinity, alignment: .leading); fan }
            } else {
                VStack(alignment: .leading, spacing: 14) { fan; title }
            }
        } words: {
            if canHost, packs {
                PlayWords(options: [(.solo, String(localized: "Solo"), "draft.lobbyKind.solo"), (.private, String(localized: "Friends"), "draft.lobbyKind.private"),
                                    (.public, String(localized: "Public"), "draft.lobbyKind.public")], selection: $options.lobby, size: 19)
            }
        } options: {
            if packs {
                HStack(spacing: 10) {
                    Text(String(localized: "Players")).font(ArenaMenuStyle.label(16, .medium)).foregroundStyle(ArenaMenuStyle.text)
                    Spacer(minLength: 8)
                    PlayNumbers(options: [2, 3, 4], selection: $options.players, identifier: "draft.players").padding(.trailing, -10)
                }
                .overlay(alignment: .bottom) { Rectangle().fill(ArenaMenuStyle.veil(0.08)).frame(height: 1) }
                PlayRow(title: String(localized: "Leave out"), value: leftOut, identifier: "draft.rules") { choosingRules = true }
            }
            PlayRow(title: String(localized: "Format"), value: packs ? String(localized: "13 packs") : String(localized: "Classic"), symbol: "arrow.left.arrow.right",
                    identifier: "draft.format") { withAnimation(.easeOut(duration: 0.2)) { options.format = packs ? .classic : .packs } }
            if packs {
                ArenaCheckbox(title: String(localized: "Pick timer"), isOn: $options.timer, identifier: "draft.timer").padding(.top, 8)
                if online { ArenaCheckbox(title: String(localized: "AI fills empty seats"), isOn: $options.aiFill, identifier: "draft.aiFill").padding(.top, 4) }
            }
        } foot: {
            if kind == .private, join != nil {
                Button(String(localized: "Join with a code")) { GameAudio.shared.play(.uiOpen); enteringCode = true }
                    .buttonStyle(ArenaButtonStyle(kind: .secondary, fontSize: 18)).accessibilityIdentifier("draft.joinCode")
            }
            Button(online ? String(localized: "Open the Lobby") : String(localized: "Start Draft"), action: start)
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 24)).frame(height: compact ? 60 : 50).accessibilityIdentifier("draft.start")
        }
    }

    /// Three boosters fanned out over the art.
    private var fan: some View {
        let looks: [(PackDraft.Theme, Double, CGFloat, CGFloat)] = [(.graveyard, -13, -42, 6), (.artifacts, 13, 42, 6), (.creatures, 0, 0, 0)]
        return ZStack {
            ForEach(looks, id: \.0) { theme, angle, x, y in
                PackFace(look: .theme(theme), title: theme.title).frame(width: 74, height: 74 * CGFloat(PackPouch.height / PackPouch.width))
                    .shadow(color: .black.opacity(0.6), radius: 8, y: 5).rotationEffect(.degrees(angle)).offset(x: x, y: y)
            }
        }
        .frame(width: 164, height: 128).accessibilityHidden(true)
    }

    private var leftOut: String {
        switch options.rules.count {
        case 0: String(localized: "Nothing")
        case 1: options.rules[0].title
        default: String(localized: "\(options.rules.count) kinds")
        }
    }

    /// The house rules, over the page: a lit one never shows up in a pack.
    private var rules: some View {
        ZStack {
            ArenaMenuStyle.haze(0.84).ignoresSafeArea().onTapGesture { choosingRules = false }.accessibilityHidden(true)
            VStack(spacing: 24) {
                Text(String(localized: "Leave out of every pack")).font(ArenaMenuStyle.title(25)).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                FlowChips(spacing: 10) {
                    ForEach(PackDraft.HouseRule.allCases) { rule in
                        ArenaRuleChip(text: rule.title, on: options.rules.contains(rule), toggle: {
                            if options.rules.contains(rule) { options.rules.removeAll { $0 == rule } } else { options.rules.append(rule) }
                        }, identifier: "draft.rule.\(rule.rawValue)")
                    }
                }
                Button(String(localized: "Done")) { GameAudio.shared.play(.uiConfirm); choosingRules = false }
                    .buttonStyle(ArenaButtonStyle(fontSize: 18)).accessibilityIdentifier("draft.rules.done")
            }
            .foregroundStyle(ArenaMenuStyle.text).frame(maxWidth: 420).padding(28)
        }
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal).accessibilityAction(.escape) { choosingRules = false }
    }
}
