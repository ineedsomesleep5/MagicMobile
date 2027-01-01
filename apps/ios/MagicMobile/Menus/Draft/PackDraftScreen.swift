import SwiftUI

/// Drafting pack by pack (DeckStudio/Core/PackDraft.swift; the web's draft/PackDraftScreen.tsx): "Pack 3 of 13" with the
/// pack dots, the players' portraits and the timer ring across the top; the pack in the middle (a 3D foil pouch you tear
/// open, its cards dealt face down from the stack that slid out of it, then flipping plain first, blue next and gold last,
/// the better backs glowing in their tier's colour until they turn); "Deck", the keep dots and "Pick 5 more" at the foot.
/// Hold any card to read it. The draft is only its seed and steps; each step goes to `advance`, which keeps it.
struct PackDraftScreen: View {
    let catalogue: NativeDeckMetadataCatalogue
    let pool: PackDraft.Pool
    let state: PackDraft.State
    let timer: Bool
    /// The other players (the AI drafters).
    let others: [DraftSeat]
    let youName: String
    let still: Bool
    let compact: Bool
    /// The state after a step: the hub keeps its steps.
    let advance: (PackDraft.State) -> Void
    let leave: () -> Void

    /// The pack whose seal you broke (its key), so a new pack starts sealed.
    @State private var torn: String?
    /// Where the opened pack's card stack stood, in the stage's space: the cards are dealt from it face down to their places
    /// (web 2daf981f). Nil without the 3D pack or with motion off.
    @State private var deal: CGRect?
    @State private var dealtAt = Date.distantPast
    @State private var revealed = false
    @State private var chosen: [String] = []
    @State private var reading: Reading?
    /// The holding finger's travel while a card is read (DraftCardReader drags its words up with it).
    @State private var readingLift: CGFloat = 0
    @State private var deckOpen = false
    @State private var moreUsed: Int?
    @StateObject private var clock = DraftClock()
    /// The stage's coordinate space: the pack's card stack and the dealt cards meet in it.
    static let stageSpace = "draft.stage"

    struct Reading: Equatable {
        let name: String
        let held: Bool
    }

    private struct ClockInput: Equatable {
        let seconds: Int?
        let key: String
        let paused: Bool
    }

    private var stage: PackDraft.Stage { state.stage }
    private var packKey: String {
        switch stage {
        case .commander: return "\(state.pack)-c"
        case .booster: return "\(state.pack)-b"
        case .keep: return "\(state.pack)-k"
        case .done: return "done"
        }
    }
    /// Sealed until torn; still (Reduce Motion) opens at once.
    private var sealed: Bool { !still && (stage == .commander || stage == .keep) && torn != packKey }
    private var showing: Bool { !sealed && (stage == .commander || stage == .keep) }
    private var cards: [String] { stage == .commander ? state.commanderPack : state.opened?.cards ?? [] }
    private var need: Int { stage == .commander ? 1 : state.keepCount }
    /// A booster your own game earned waits for nobody.
    private var seconds: Int? { timer && !state.isEarned ? DraftTimes.seconds(stage) : nil }
    private var step: Double { stage == .commander ? 0.22 : 0.16 }
    /// The deal's length, which every flip waits for.
    private var lead: Double { deal != nil && !still ? DraftDeal.seconds(cards.count) : 0 }
    /// When each card flips (the web's flips, Caleb 2026-12-03): plain cards first, then blue, then gold after a beat, gold
    /// slower; the reveal ends 0.6 s after the last flip.
    private var flips: (delays: [Double], end: Double, golds: [Double]) {
        func rank(_ tier: PackDraft.Tier) -> Int { tier == .gold ? 2 : tier == .blue ? 1 : 0 }
        let tiers = cards.map { pool.tier($0) }
        let order = tiers.indices.sorted { (rank(tiers[$0]), $0) < (rank(tiers[$1]), $1) }
        var delays = Array(repeating: 0.0, count: tiers.count)
        var golds: [Double] = []
        var at = 0.12 + lead
        for (k, i) in order.enumerated() {
            let tier = tiers[i]
            if k > 0, tier != tiers[order[k - 1]] { at += tier == .gold ? 0.55 : 0.2 }
            delays[i] = at
            if tier == .gold { golds.append(at) }
            at += tier == .gold ? 0.5 : step
        }
        return (delays, at + 0.6, golds)
    }
    private var deckCount: Int { state.picks.count + (state.commander == nil ? 0 : 1) }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let prompt {
                Text(prompt).font(ArenaMenuStyle.title(compact ? 27 : 22)).foregroundStyle(ArenaMenuStyle.text).shadow(color: ArenaMenuStyle.shade.opacity(0.7), radius: 4, y: 1)
                    .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 20).padding(.top, compact ? 14 : 0)
                    .accessibilityAddTraits(.isHeader).transition(.opacity)
            }
            GeometryReader { proxy in
                stageView(proxy.size)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .coordinateSpace(.named(Self.stageSpace))
                    .contentShape(Rectangle())
                    // A tap anywhere while the cards flip in shows them all.
                    .simultaneousGesture(TapGesture().onEnded { reveal() }, including: showing && !revealed ? .all : .subviews)
            }
            footer
        }
        .modifier(EmberPullStage(pack: packKey))
        .background(DraftHaze(look: look))
        .overlay {
            if deckOpen {
                DraftDeckView(commander: state.commander, picks: state.picks, catalogue: catalogue, compact: compact, still: still,
                              close: { deckOpen = false }, read: { reading = Reading(name: $0, held: false) })
                    .transition(still ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .overlay {
            if let reading {
                DraftCardReader(name: reading.name, info: catalogue.card(named: reading.name), held: reading.held, compact: compact,
                                lift: readingLift, close: { self.reading = nil })
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: reading)
        .animation(still ? .easeOut(duration: 0.12) : .easeOut(duration: 0.24), value: deckOpen)
        .onChange(of: packKey, initial: true) {
            chosen = []
            revealed = still
            deal = nil
        }
        .onChange(of: ClockInput(seconds: seconds, key: packKey, paused: sealed || reading != nil || deckOpen), initial: true) { _, input in
            clock.configure(seconds: input.seconds, key: input.key, paused: input.paused)
        }
        .onChange(of: clock.expirations) { timeUp() }
        // The flips end on their own, with the big-spell sound as each gold card turns; a tap shows them all at once.
        .task(id: showing && !revealed ? packKey : "") {
            guard showing, !revealed else { return }
            let flips = self.flips
            var now = 0.0
            for sound in flips.golds.map({ $0 + 0.25 }) {
                try? await Task.sleep(for: .seconds(sound - now))
                if Task.isCancelled { return }
                now = sound
                GameAudio.shared.play(.spellBig)
            }
            try? await Task.sleep(for: .seconds(max(0, flips.end - now)))
            if !Task.isCancelled { revealed = true }
        }
        // The card-draw sound as each dealt card lands.
        .task(id: deal) {
            guard deal != nil, !still else { return }
            let count = cards.count, gap = DraftDeal.gap(count)
            var now = 0.0
            for i in 0..<count {
                let at = Double(i) * gap + DraftDeal.fly * 0.6
                try? await Task.sleep(for: .seconds(at - now))
                if Task.isCancelled { return }
                now = at
                GameAudio.shared.play(.cardDraw)
            }
        }
        .onDisappear { clock.stop() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("draft.screen")
    }

    // MARK: Head and foot

    private var you: DraftSeat {
        DraftSeat(id: "you", name: youName, commander: state.commander, progress: min(1, Double(state.pack - 1) / Double(PackDraft.packs)),
                  kind: .you, color: DraftSeat.youColor)
    }

    /// The pack on the stage: the page takes its colours.
    private var look: PackLook {
        switch stage {
        case .commander: return .commander
        case .booster, .done: return .roll
        case .keep: return .theme(state.opened?.theme ?? .everything)
        }
    }

    /// What to do now, said once and large; the open cards need no words.
    private var prompt: String? {
        if stage == .booster { return String(localized: "Choose a booster") }
        if sealed { return String(localized: "Tear it open") }
        return stage == .commander ? String(localized: "Choose your commander") : nil
    }

    private var clockPieces: some View {
        HStack(spacing: 6) {
            if let seconds {
                // More time is offered as it runs short, once a pack.
                if moreUsed != state.pack && clock.left <= 20 && !sealed {
                    Button(String(localized: "More time")) {
                        moreUsed = state.pack
                        clock.add(DraftTimes.more)
                    }
                    .buttonStyle(ArenaPillButtonStyle())
                    .accessibilityIdentifier("draft.moreTime")
                } else {
                    DraftSeatRow(seats: [you] + others, size: 34, spacing: -9)
                }
                DraftTimerRing(left: clock.left, total: seconds + (moreUsed == state.pack ? DraftTimes.more : 0))
            } else {
                DraftSeatRow(seats: [you] + others, size: 34, spacing: -9)
            }
        }
    }

    private var header: some View {
        DraftBar(title: state.isEarned ? String(localized: "Your booster") : String(localized: "Pack \(min(state.pack, PackDraft.packs)) of \(PackDraft.packs)"),
                 dots: state.isEarned ? nil : (PackDraft.packs, state.pack), compact: compact, leave: leave) { clockPieces }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Button(String(localized: "Deck \(deckCount)")) { deckOpen = true }
                .buttonStyle(ArenaPillButtonStyle())
                .accessibilityIdentifier("draft.deck")
            if showing { DraftKeepDots(need: need, chosen: chosen.count) }
            Spacer(minLength: 6)
            if showing {
                Button(keepLabel, action: confirm)
                    .buttonStyle(ArenaPlayButtonStyle(fontSize: 18)).frame(width: compact ? 142 : 190, height: 50)
                    .disabled(chosen.count != need)
                    .accessibilityIdentifier("draft.keep")
            }
        }
        .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 8).frame(minHeight: 62)
    }

    private var keepLabel: String {
        chosen.count == need ? String(localized: "Keep") : String(localized: "Pick \(need - chosen.count)")
    }

    // MARK: The pack

    @ViewBuilder private func stageView(_ size: CGSize) -> some View {
        if stage == .booster {
            boosters
        } else if sealed {
            let item = PackItem(look: stage == .commander ? .commander : .theme(state.opened?.theme ?? .everything), title: packTitle,
                                count: stage == .commander ? String(localized: "Six commanders") : keepLine,
                                id: "draft.pack.\(packKey)")
            PackStage(items: [item], mode: .tear, still: still, opened: { from in
                deal = from
                dealtAt = Date()
                torn = packKey
            })
            .id(packKey)
        } else if showing {
            // A skipped deal starts a new grid, so the cards stand in their places at once.
            cardGrid(size).id(deal == nil ? packKey : packKey + ".deal")
        }
    }

    private var keepLine: String { String(localized: "12 cards · keep \(state.isEarned ? state.earned[state.pack - PackDraft.packs - 1] : PackDraft.keep)") }

    private var packTitle: String {
        guard let opened = state.opened else { return String(localized: "Commanders") }
        return opened.rolled ? String(localized: "\(opened.theme.title) · Rolled") : opened.theme.title
    }

    /// The offered boosters. Upright they stand down the page, each beside its name and what is in it, with the roll under them;
    /// sideways they stand in a row, the roll among them.
    @ViewBuilder private var boosters: some View {
        let offers = state.offers ?? []
        let packs = offers.map { theme in
            PackItem(look: .theme(theme), title: theme.title, count: keepLine, id: "draft.booster.\(theme.rawValue)", line: theme.line)
        }
        let roll = PackItem(look: .roll, title: String(localized: "Roll for one"), count: String(localized: "One gold card"), id: "draft.booster.roll")
        let choose: (Int) -> Void = { index in push(.booster(offers.indices.contains(index) ? .theme(offers[index]) : .roll)) }
        if compact {
            VStack(spacing: 6) {
                PackStage(items: packs, mode: .choose, still: still, choose: choose).id(packKey)
                Button { GameAudio.shared.play(.uiOpen); choose(offers.count) } label: {
                    HStack(spacing: 8) {
                        Image(sign: "dice.fill").font(.system(size: 17, weight: .semibold))
                        Text(String(localized: "Roll for one"))
                    }
                }
                .buttonStyle(ArenaButtonStyle(kind: .secondary, fontSize: 18))
                .accessibilityIdentifier("draft.booster.roll")
            }
        } else {
            PackStage(items: packs + [roll], mode: .choose, still: still, choose: choose).id(packKey)
        }
    }

    /// The open pack: one sideways row in landscape, three to a row upright. While the cards are dealt, the first out lies on
    /// top.
    @ViewBuilder private func cardGrid(_ size: CGSize) -> some View {
        let names = cards
        let delays = flips.delays
        let gap = DraftDeal.gap(names.count)
        let dealing = deal != nil
        if compact {
            let space: CGFloat = 12
            let width = (size.width - 32 - space * 2) / 3
            let rows = (names.count + 2) / 3
            ScrollView(.vertical) {
                VStack(spacing: space + 6) {
                    ForEach(0..<rows, id: \.self) { row in
                        HStack(spacing: space) {
                            ForEach(Array(names.enumerated().filter { $0.offset / 3 == row }), id: \.element) { index, name in
                                card(name, index: index, delay: delays[index]).frame(width: width)
                                    .modifier(DealFlight(from: deal, delay: Double(index) * gap))
                                    .zIndex(dealing ? Double(names.count - index) : 0)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .zIndex(dealing ? Double(rows - row) : 0)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .mask(ArenaScrollFade(depth: 24, top: 10))
            .accessibilityIdentifier("draft.cards")
        } else {
            let height = max(80, min(300, size.height - 40))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(Array(names.enumerated()), id: \.element) { index, name in
                        card(name, index: index, delay: delays[index]).frame(width: height * 63 / 88, height: height)
                            .modifier(DealFlight(from: deal, delay: Double(index) * gap))
                            .zIndex(dealing ? Double(names.count - index) : 0)
                    }
                }
                .padding(.horizontal, 18).padding(.top, 22).padding(.bottom, 14)
                .frame(minWidth: size.width)
            }
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("draft.cards")
        }
    }

    private func card(_ name: String, index: Int, delay: Double) -> some View {
        PremiumCard(name: name, info: pool.entries[name] ?? catalogue.card(named: name), tier: pool.tier(name),
                    selected: chosen.contains(name),
                    dim: revealed && chosen.count >= need && need > 1 && !chosen.contains(name),
                    revealDelay: delay, revealNow: revealed, still: still,
                    identifier: "draft.card.\(index)",
                    tap: { toggle(name) },
                    read: { readingLift = 0; reading = Reading(name: name, held: $0) },
                    release: {
                        // Dragged up far enough, the reading stays with its words open; otherwise letting go closes it.
                        if reading?.held == true { reading = readingLift <= -DraftCardReader.pinLift ? Reading(name: name, held: false) : nil }
                        readingLift = 0
                    },
                    lift: { readingLift = $0 })
    }

    // MARK: Choosing

    /// Shows every card face up; mid-deal the cards jump to their places.
    private func reveal() {
        guard !revealed else { return }
        if deal != nil, Date().timeIntervalSince(dealtAt) < DraftDeal.seconds(cards.count) { deal = nil }
        revealed = true
    }

    private func toggle(_ name: String) {
        guard revealed else { reveal(); return }
        if chosen.contains(name) {
            GameAudio.shared.play(.uiToggle)
            chosen.removeAll { $0 == name }
        } else if need == 1 {
            GameAudio.shared.play(.cardPickup)
            chosen = [name]
        } else if chosen.count >= need {
            GameAudio.shared.play(.uiError)
        } else {
            GameAudio.shared.play(.cardPickup)
            chosen.append(name)
        }
    }

    private func confirm() {
        guard chosen.count == need, let first = chosen.first else { return }
        GameAudio.shared.play(.uiConfirm)
        push(stage == .commander ? .commander(first) : .keep(chosen))
    }

    private func push(_ step: PackDraft.Step) {
        guard let next = try? PackDraft.apply(step, to: state, pool, catalogue) else { return }
        advance(next)
    }

    /// Time's up: keep what you chose and fill the rest with the best cards, or take the commander you chose, or let the
    /// pack choose for you.
    private func timeUp() {
        let next: PackDraft.State?
        switch stage {
        case .keep:
            let fill = chosen + PackDraft.bestKeep(state, pool).filter { !chosen.contains($0) }
            next = try? PackDraft.keepCards(state, Array(fill.prefix(need)), pool, catalogue)
        case .commander where chosen.first != nil:
            next = try? PackDraft.chooseCommander(state, chosen[0], pool, catalogue)
        default:
            next = try? PackDraft.autoStep(state, pool, catalogue)
        }
        if let next { advance(next) }
    }
}

/// The deal out of an opened pack (the web's DEAL): each card leaves the stack `gap` seconds after the one before and takes
/// `fly` to reach its place.
enum DraftDeal {
    static let fly = 0.5
    static func gap(_ cards: Int) -> Double { cards > 6 ? 0.045 : 0.07 }
    static func seconds(_ cards: Int) -> Double { fly + Double(max(0, cards - 1)) * gap(cards) }
}

/// One dealt card: it starts on the stack's box (`from`, in the draft stage's space) and flies face down to its place,
/// `delay` after the deal starts, on the web's cubic-bezier(.2,.75,.25,1). Hidden until its place is measured, so it never
/// shows there first.
private struct DealFlight: ViewModifier {
    let from: CGRect?
    let delay: Double
    @State private var place: CGRect?
    @State private var landed = false

    func body(content: Content) -> some View {
        let flying = from != nil && !landed
        let start: (scale: CGFloat, offset: CGSize)? = flying ? from.flatMap { from in
            place.map { place in (from.width / max(1, place.width), CGSize(width: from.midX - place.midX, height: from.midY - place.midY)) }
        } : nil
        content
            .scaleEffect(start?.scale ?? 1)
            .offset(start?.offset ?? .zero)
            .opacity(flying && place == nil ? 0 : 1)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(PackDraftScreen.stageSpace)) } action: { if !landed { place = $0 } }
            .task(id: from) {
                guard from != nil else { landed = true; return }
                // Its place first, and a frame drawn on the stack.
                for _ in 0..<30 where place == nil { try? await Task.sleep(for: .milliseconds(16)) }
                try? await Task.sleep(for: .seconds(delay + 1.0 / 60))
                if Task.isCancelled { return }
                withAnimation(.timingCurve(0.2, 0.75, 0.25, 1, duration: DraftDeal.fly)) { landed = true }
            }
    }
}

/// The picks grouped by what they are, each group by name (JavaScript's order).
enum DraftGroups {
    static let order = ["Creatures", "Instants", "Sorceries", "Artifacts", "Enchantments", "Planeswalkers", "Lands", "Other"]

    static func of(_ picks: [String], catalogue: NativeDeckMetadataCatalogue) -> [(key: String, names: [String])] {
        func label(_ name: String) -> String {
            let types = catalogue.card(named: name)?.types ?? []
            if types.contains("LAND") { return "Lands" }
            if types.contains("CREATURE") { return "Creatures" }
            if types.contains("PLANESWALKER") { return "Planeswalkers" }
            if types.contains("INSTANT") { return "Instants" }
            if types.contains("SORCERY") { return "Sorceries" }
            if types.contains("ARTIFACT") { return "Artifacts" }
            if types.contains("ENCHANTMENT") { return "Enchantments" }
            return "Other"
        }
        let grouped = Dictionary(grouping: picks, by: label)
        return order.compactMap { key in grouped[key].map { (key, $0.sorted(by: PackDraft.codeUnitsBefore)) } }
    }

    static func title(_ key: String) -> String { String(localized: String.LocalizationValue(key)) }
}
