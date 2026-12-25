import SwiftUI

/// Commander Draft from the Play panel (the web's draft/DraftHub.tsx): "Create a Draft" (13 packs or Classic; the lobby;
/// 2–4 players; the pick timer; house rules left out of every pack), then the draft, the deck and the game. A solo pack
/// draft is kept as its settings and steps (PackDraft.Saved), so a relaunch carries on; Classic keeps its own
/// (CommanderDraftScreen) and opens straight away while one is under way. Online drafts run through DraftRoom
/// (OnlineDraft) and come back here for the screens.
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
    /// A public room picked in the table browser: joined at once.
    var joinCode: String?
    /// Lists a public room in the table browser while it fills (nil takes it off).
    var list: ((TableListing?) -> Void)?

    @State private var catalogue: NativeDeckMetadataCatalogue?
    @State private var base: CommanderDraft.Pool?
    @State private var failed = false
    @State private var saved = PackDraft.loadSaved(MagicMobilePreferences.current)
    @State private var classic = CommanderDraft.loadSaved(MagicMobilePreferences.current) != nil && PackDraft.loadSaved(MagicMobilePreferences.current) == nil
    @State private var options = PackDraft.loadOptions(MagicMobilePreferences.current)
    /// The saved draft's pool and AI drafters, worked out off the main thread, and the draft replayed in it.
    @State private var table: Table?
    @State private var state: PackDraft.State?
    @State private var room: DraftRoom?
    @State private var publicRoom = false
    @State private var joinedFromBrowser = false
    @Environment(\.magicReduceMotion) private var reduceMotion
    @AppStorage(BoardFXLevel.key) private var effects = BoardFXLevel.defaultValue

    private struct Table {
        let key: String
        let pool: PackDraft.Pool
        let rivals: [PackDraft.Rival]
    }

    /// Reduce Motion, or board effects Off: the draft steps instead of moving.
    private var still: Bool { reduceMotion || BoardFXLevel(rawValue: effects) == .off }

    private var tableKey: String {
        guard let saved, catalogue != nil, base != nil else { return "" }
        return "\(saved.seed)|\(saved.seat)|\(saved.players)|\(saved.rules.map(\.rawValue).joined(separator: ","))"
    }

    var body: some View {
        Group {
            if classic {
                CommanderDraftScreen(compact: compact, close: { classic = false }, play: { play($0, [$1]) })
            } else if failed {
                message(String(localized: "The cards didn't load."))
            } else if let catalogue, let base {
                if let room, let online {
                    OnlineDraft(room: room, catalogue: catalogue, base: base, youName: youName, still: still, compact: compact,
                                play: online, leave: leaveRoom, list: publicRoom ? list : nil)
                } else if let saved {
                    if let table, table.key == tableKey {
                        if let state {
                            drafting(saved: saved, state: state, table: table, catalogue: catalogue, base: base)
                        } else {
                            stale
                        }
                    } else {
                        message(String(localized: "Loading cards…"))
                    }
                } else {
                    DraftLobby(options: $options, canHost: canHost && online != nil, compact: compact, back: close, start: start,
                               join: online == nil ? nil : { joinRoom($0, listed: false) })
                }
            } else {
                message(String(localized: "Loading cards…"))
            }
        }
        .task { await load() }
        .onAppear {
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
                           compact: compact, still: still,
                           setDeck: { deck in update { $0.deck = PackDraft.SavedDeck(deck) } },
                           restart: restart, close: close,
                           play: { deck, opponents in
                               play(CommanderDraftScreen.aiDeck(deck, name: String(localized: "Draft · \(deck.commander)"), id: "draft-you",
                                                                catalogue: catalogue), opponents)
                           })
                .id(saved.seed)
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
                            leave: close)
        }
    }

    private var stale: some View {
        VStack(spacing: 14) {
            Text(String(localized: "This draft no longer matches the cards.")).font(ArenaMenuStyle.font(14, .semibold))
                .foregroundStyle(ArenaMenuStyle.text).multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button(String(localized: "Back"), action: close)
                    .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
                Button(String(localized: "New Draft"), action: restart)
                    .buttonStyle(ArenaButtonStyle(compact: true))
                    .accessibilityIdentifier("draft.new")
            }
        }
        .padding(22)
        .modifier(ArenaGlassPanel(cornerRadius: 14, opacity: 0.92))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func message(_ text: String) -> some View {
        Text(text).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.dim)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Keeping the draft

    private func update(_ change: (inout PackDraft.Saved) -> Void) {
        guard var next = saved else { return }
        change(&next)
        PackDraft.save(next, MagicMobilePreferences.current)
        saved = next
    }

    private func start() {
        PackDraft.saveOptions(options, MagicMobilePreferences.current)
        if options.format == .classic {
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
        PackDraft.save(next, MagicMobilePreferences.current)
        state = nil
        saved = next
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
        PackDraft.save(nil, MagicMobilePreferences.current)
        saved = nil
        state = nil
        table = nil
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
    }

    /// The saved draft's pool (its house rules applied), the AI drafters' whole drafts (known from the seed, shown as you
    /// go) and your draft replayed from its steps.
    private func prepare() async {
        let key = tableKey
        guard !key.isEmpty, table?.key != key, let saved, let catalogue, let base else { return }
        let prepared = await Task.detached(priority: .userInitiated) { () -> (PackDraft.Pool, [PackDraft.Rival], PackDraft.State?) in
            let pool = PackDraft.pool(base, catalogue: catalogue, rules: saved.rules)
            let rivals = PackDraft.rivals(pool, catalogue: catalogue, seed: saved.seed, players: saved.players)
            let state = PackDraft.replay(pool, catalogue: catalogue, seed: saved.seed, seat: saved.seat, steps: saved.steps)
            return (pool, rivals, state)
        }.value
        guard !Task.isCancelled, key == tableKey else { return }
        state = prepared.2
        table = Table(key: key, pool: prepared.0, rivals: prepared.1)
    }
}

/// "Create a Draft": every choice on one glass page.
struct DraftLobby: View {
    @Binding var options: PackDraft.Options
    let canHost: Bool
    let compact: Bool
    let back: () -> Void
    let start: () -> Void
    /// Joins a friend's draft by its code.
    var join: ((String) -> Void)?
    @State private var code = ""

    private var packs: Bool { options.format == .packs }
    private var validCode: Bool { code.range(of: "^[A-Z0-9]{6}$", options: .regularExpression) != nil }
    private var online: Bool { packs && canHost && options.lobby != .solo }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Button {
                    GameAudio.shared.play(.uiBack)
                    back()
                } label: {
                    Image(systemName: "chevron.left").font(.system(size: 16, weight: .heavy)).foregroundStyle(ArenaMenuStyle.text)
                        .frame(width: 40, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Back"))
                .accessibilityIdentifier("draft.back")
                Text(String(localized: "Create a Draft")).font(ArenaMenuStyle.title(22, .bold)).foregroundStyle(ArenaMenuStyle.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if canHost, let join {
                    TextField(String(localized: "CODE"), text: $code)
                        .font(ArenaMenuStyle.font(15, .bold)).monospaced()
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .foregroundStyle(ArenaMenuStyle.text)
                        .frame(width: 84, height: 34).padding(.horizontal, 8)
                        .background(Capsule().fill(Color.black.opacity(0.35)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                        .onChange(of: code) { _, next in
                            let clean = String(next.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(6))
                            if clean != next { code = clean }
                        }
                        .onSubmit { if validCode { join(code) } }
                        .accessibilityLabel(String(localized: "Draft code"))
                        .accessibilityIdentifier("draft.joinCode")
                    Button(String(localized: "Join")) { join(code) }
                        .buttonStyle(ArenaPillButtonStyle())
                        .disabled(!validCode)
                        .accessibilityIdentifier("draft.join")
                }
            }
            .padding(.leading, 6).padding(.trailing, 14).padding(.top, 6)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    section(String(localized: "Format")) {
                        ArenaSegmented(options: [(String(localized: "13 Packs"), PackDraft.Options.Format.packs),
                                                 (String(localized: "Classic"), PackDraft.Options.Format.classic)],
                                       selection: $options.format, identifier: "draft.format", stretch: true)
                    }
                    if packs {
                        section(String(localized: "Lobby")) {
                            LobbyKindRow(selection: $options.lobby, canHost: canHost)
                        }
                        section(String(localized: "Players")) {
                            ArenaSegmented(options: [("2", 2), ("3", 3), ("4", 4)], selection: $options.players,
                                           identifier: "draft.players", stretch: true)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            // A solo table is always filled by AI drafters.
                            ArenaCheckbox(title: String(localized: "AI fills seats"), isOn: online ? $options.aiFill : .constant(true),
                                          identifier: "draft.aiFill")
                                .disabled(!online)
                            ArenaCheckbox(title: String(localized: "Pick timer"), isOn: $options.timer, identifier: "draft.timer")
                        }
                        section(String(localized: "Leave out of every pack")) {
                            InspectorChipFlow(spacing: 8) {
                                ForEach(PackDraft.HouseRule.allCases) { rule in
                                    ruleChip(rule)
                                }
                            }
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("draft.rules")
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 20)
            }
            .scrollBounceBehavior(.basedOnSize)
            .mask(ArenaScrollFade(depth: 20))
            Button(online ? String(localized: "Open the Lobby") : String(localized: "Start Draft"), action: start)
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 19))
                .frame(height: 48)
                .padding(.horizontal, 18).padding(.bottom, 14).padding(.top, 4)
                .accessibilityIdentifier("draft.start")
        }
        .frame(maxWidth: 480)
        .modifier(ArenaGlassPanel(cornerRadius: 16, opacity: 0.92))
        .padding(.horizontal, compact ? 10 : 16).padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DraftHaze())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("draft.lobby")
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ArenaCaps(text: title, size: 10.5)
            content()
        }
    }

    private func ruleChip(_ rule: PackDraft.HouseRule) -> some View {
        let on = options.rules.contains(rule)
        return Button {
            GameAudio.shared.play(.uiToggle)
            if on { options.rules.removeAll { $0 == rule } } else { options.rules.append(rule) }
        } label: {
            HStack(spacing: 5) {
                if on { Image(systemName: "xmark").font(.system(size: 10, weight: .heavy)) }
                Text(rule.title).font(ArenaMenuStyle.font(13, .semibold)).lineLimit(1)
            }
            .foregroundStyle(on ? Color(red: 1, green: 0.84, blue: 0.8) : ArenaMenuStyle.text)
            .padding(.horizontal, 12).frame(minHeight: 34)
            .background(Capsule().fill(on ? Color(red: 0.75, green: 0.2, blue: 0.12).opacity(0.28) : Color.black.opacity(0.25)))
            .overlay(Capsule().strokeBorder(on ? Color(red: 1, green: 0.48, blue: 0.35) : Color.white.opacity(0.18), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("draft.rule.\(rule.rawValue)")
    }
}

/// Public, Private, Solo as Arena's word tabs; the two online lobbies stay off without the table relay.
private struct LobbyKindRow: View {
    @Binding var selection: PackDraft.Options.Lobby
    let canHost: Bool

    var body: some View {
        let shown = canHost ? selection : .solo
        let kinds: [(label: String, value: PackDraft.Options.Lobby)] = [(String(localized: "Public"), .public),
                                                                        (String(localized: "Private"), .private),
                                                                        (String(localized: "Solo"), .solo)]
        HStack(spacing: 0) {
            ForEach(kinds, id: \.value) { kind in
                let on = kind.value == shown
                let open = canHost || kind.value == .solo
                Button {
                    GameAudio.shared.play(.uiTap)
                    selection = kind.value
                } label: {
                    Text(kind.label)
                        .font(ArenaMenuStyle.font(14, on ? .bold : .semibold))
                        .foregroundStyle(on ? ArenaMenuStyle.text : ArenaMenuStyle.dim)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .overlay(alignment: .bottom) { ArenaTabBar(on: on) }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle())
                .disabled(!open)
                .opacity(open ? 1 : 0.4)
                .accessibilityAddTraits(on ? [.isSelected] : [])
                .accessibilityIdentifier("draft.lobbyKind.\(kind.value.rawValue)")
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(ArenaGlass.hairline).frame(height: 1).opacity(0.35).offset(y: -2) }
        .animation(.easeOut(duration: 0.16), value: shown)
    }
}
