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
    private var seconds: Int? { timer ? DraftTimes.seconds(stage) : nil }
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
            Rectangle().fill(ArenaGlass.hairline).frame(height: 1).opacity(0.25)
            GeometryReader { proxy in
                stageView(proxy.size)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .coordinateSpace(.named(Self.stageSpace))
                    .contentShape(Rectangle())
                    // A tap anywhere while the cards flip in shows them all.
                    .simultaneousGesture(TapGesture().onEnded { reveal() }, including: showing && !revealed ? .all : .subviews)
            }
            Rectangle().fill(ArenaGlass.hairline).frame(height: 1).opacity(0.25)
            footer
        }
        .background(DraftHaze())
        .overlay {
            if deckOpen {
                DraftDeckDrawer(state: state, catalogue: catalogue, compact: compact, close: { deckOpen = false },
                                read: { reading = Reading(name: $0, held: false) })
                    .transition(still ? .opacity : .opacity.combined(with: .move(edge: compact ? .bottom : .trailing)))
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
        DraftSeat(id: "you", name: youName, commander: state.commander, progress: Double(state.pack - 1) / Double(PackDraft.packs),
                  kind: .you, color: DraftSeat.youColor)
    }

    private var line: String {
        switch stage {
        case .commander: return String(localized: "Choose a commander")
        case .booster: return String(localized: "Choose a booster")
        case .keep, .done: return String(localized: "Keep \(need)")
        }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 6) {
            DraftTitle(title: String(localized: "Pack \(min(state.pack, PackDraft.packs)) of \(PackDraft.packs)"), detail: line)
            DraftPackDots(total: PackDraft.packs, current: state.pack)
        }
    }

    private var clockPieces: some View {
        HStack(spacing: 8) {
            if let seconds {
                DraftTimerRing(left: clock.left, total: seconds + (moreUsed == state.pack ? DraftTimes.more : 0))
                if moreUsed != state.pack {
                    Button(String(localized: "More time")) {
                        moreUsed = state.pack
                        clock.add(DraftTimes.more)
                    }
                    .buttonStyle(ArenaPillButtonStyle())
                    .accessibilityIdentifier("draft.moreTime")
                }
            }
        }
    }

    private var leaveButton: some View {
        ArenaCloseButton(identifier: "draft.leave", action: leave)
            .accessibilityLabel(String(localized: "Leave the draft"))
    }

    @ViewBuilder private var header: some View {
        if compact {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    title
                    Spacer(minLength: 6)
                    leaveButton
                }
                HStack(spacing: 10) {
                    DraftSeatRow(seats: [you] + others, size: 36)
                    Spacer(minLength: 6)
                    clockPieces
                }
            }
            .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 6)
        } else {
            HStack(spacing: 14) {
                title
                Spacer(minLength: 8)
                DraftSeatRow(seats: [you] + others)
                Spacer(minLength: 8)
                clockPieces
                leaveButton
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
        }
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
                    .buttonStyle(ArenaButtonStyle(compact: true))
                    .disabled(chosen.count != need)
                    .accessibilityIdentifier("draft.keep")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 4)
    }

    private var keepLabel: String {
        if chosen.count == need, let first = chosen.first {
            return stage == .commander ? String(localized: "Keep \(first)") : String(localized: "Keep these \(need)")
        }
        return stage == .commander ? String(localized: "Choose one") : String(localized: "Pick \(need - chosen.count) more")
    }

    // MARK: The pack

    @ViewBuilder private func stageView(_ size: CGSize) -> some View {
        if stage == .booster {
            boosters
        } else if sealed {
            let item = PackItem(look: stage == .commander ? .commander : .theme(state.opened?.theme ?? .everything), title: packTitle,
                                count: stage == .commander ? String(localized: "Six commanders") : String(localized: "12 cards · keep 5"),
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

    private var packTitle: String {
        guard let opened = state.opened else { return String(localized: "Commanders") }
        return opened.rolled ? String(localized: "\(opened.theme.title) · Rolled") : opened.theme.title
    }

    /// The offered boosters and the roll, side by side; a tap chooses one.
    private var boosters: some View {
        let offers = state.offers ?? []
        let items = offers.map { theme in
            PackItem(look: .theme(theme), title: theme.title, count: String(localized: "12 cards · keep 5"), id: "draft.booster.\(theme.rawValue)")
        } + [PackItem(look: .roll, title: String(localized: "Roll for one"), count: String(localized: "One gold card"), id: "draft.booster.roll")]
        return PackStage(items: items, mode: .choose, still: still, choose: { index in
            push(.booster(offers.indices.contains(index) ? .theme(offers[index]) : .roll))
        })
        .id(packKey)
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

/// Your deck so far, grouped by what the cards are, with a small mana curve. Tap a card to read it.
struct DraftDeckDrawer: View {
    let state: PackDraft.State
    let catalogue: NativeDeckMetadataCatalogue
    let compact: Bool
    let close: () -> Void
    let read: (String) -> Void

    var body: some View {
        let groups = DraftGroups.of(state.picks, catalogue: catalogue)
        ZStack(alignment: compact ? .bottom : .trailing) {
            Color.black.opacity(0.5)
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(String(localized: "Your deck · \(state.picks.count + (state.commander == nil ? 0 : 1))"))
                        .font(ArenaMenuStyle.title(18, .bold)).foregroundStyle(ArenaMenuStyle.text)
                    Spacer()
                    ArenaCloseButton(identifier: "draft.deckDrawer.close", action: close)
                }
                if let commander = state.commander {
                    Button { read(commander) } label: {
                        HStack(spacing: 10) {
                            NativeCardArtworkView(name: commander, variant: .board, contentMode: .fill, artOnly: true) { _, _ in Color.black.opacity(0.4) }
                                .frame(width: 64, height: 46)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                ArenaCaps(text: String(localized: "Commander"), size: 9)
                                Text(commander).font(ArenaMenuStyle.font(14, .bold)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(BrandPressStyle())
                }
                curve
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if state.picks.isEmpty {
                            Text(String(localized: "Nothing kept yet")).font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.dim)
                                .padding(.top, 6)
                        }
                        ForEach(groups, id: \.key) { group in
                            HStack {
                                ArenaCaps(text: DraftGroups.title(group.key), size: 9.5)
                                Spacer()
                                Text("\(group.names.count)").font(ArenaMenuStyle.font(11, .bold)).monospacedDigit().foregroundStyle(ArenaMenuStyle.dim)
                            }
                            .padding(.top, 8).padding(.bottom, 3)
                            ForEach(group.names, id: \.self) { name in
                                Button { read(name) } label: {
                                    HStack {
                                        Text(name).font(ArenaMenuStyle.font(12.5, .semibold)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1)
                                        Spacer(minLength: 4)
                                        if let cost = catalogue.card(named: name)?.manaCost, !cost.isEmpty {
                                            NativeDeckManaCost(cost: cost).scaleEffect(0.8, anchor: .trailing)
                                        }
                                    }
                                    .padding(.horizontal, 8).frame(height: 32)
                                    .background(LinearGradient(colors: [Color.white.opacity(0.09), Color.white.opacity(0.02)],
                                                               startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 5))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.bottom, 16)
                }
                .mask(ArenaScrollFade(depth: 20))
            }
            .padding(16)
            .frame(width: compact ? nil : 340)
            .frame(maxHeight: compact ? 560 : .infinity, alignment: .top)
            .modifier(ArenaGlassPanel(cornerRadius: 14, opacity: 0.96))
            .padding(compact ? 8 : 10)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityIdentifier("draft.deckDrawer")
        }
    }

    /// Spells by mana value, 0 to 7+.
    private var curve: some View {
        var counts = Array(repeating: 0, count: 8)
        for name in state.picks {
            let card = catalogue.card(named: name)
            if card?.types?.contains("LAND") == true { continue }
            counts[min(7, Int((card?.manaValue ?? 0).rounded()))] += 1
        }
        let top = max(1, counts.max() ?? 1)
        return HStack(alignment: .bottom, spacing: 6) {
            ForEach(0..<8, id: \.self) { index in
                VStack(spacing: 3) {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 2).fill(ArenaMenuStyle.goldFill)
                        .frame(height: max(2, 40 * CGFloat(counts[index]) / CGFloat(top)))
                        .opacity(counts[index] == 0 ? 0.25 : 1)
                    Text(index == 7 ? "7+" : "\(index)").font(ArenaMenuStyle.font(9.5, .bold)).foregroundStyle(ArenaMenuStyle.dim)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 58)
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Mana curve"))
        .accessibilityValue(counts.enumerated().map { "\($0.offset == 7 ? "7+" : "\($0.offset)"): \($0.element)" }.joined(separator: ", "))
    }
}
