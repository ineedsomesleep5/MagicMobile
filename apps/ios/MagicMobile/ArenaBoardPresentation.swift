import SwiftUI
import UIKit

/// Attachment relationships come only from the current public engine snapshot.
/// Invalid/missing links remain visible in their original lane instead of losing cards.
enum BattlefieldAttachments {
    static func isManaRock(_ card: ZoneCard) -> Bool {
        guard card.card.isArtifact, !card.isCreature, !card.card.isLand else { return false }
        guard let rules = card.card.oracleText else { return false }
        // The public snapshot has printed rules but no permanent mana-ability metadata.
        // Match an activated cost and an explicit mana effect, not incidental "add" text.
        return rules.split(separator: "\n").contains { line in
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { return false }
            let cost = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
            guard !cost.hasPrefix("when "), !cost.hasPrefix("whenever "), !cost.hasPrefix("at "),
                  cost.contains("{t}") || cost.contains("sacrifice") || cost.hasPrefix("tap ") else { return false }
            return parts[1].range(of: #"^\s*add\s+(?:\{[cwubrg]\}|(?:one|two|three|\d+) mana)"#,
                                  options: [.regularExpression, .caseInsensitive]) != nil
        }
    }

    static func isSupport(_ card: ZoneCard) -> Bool {
        !card.isCreature && !card.card.isPlaneswalker &&
        !card.card.typeLine.localizedCaseInsensitiveContains("battle") &&
        !card.card.typeLine.localizedCaseInsensitiveContains("equipment")
    }

    static func roots(_ cards: [ZoneCard]) -> [String: String] {
        let byID = Dictionary(cards.map { ($0.instanceId, $0) }, uniquingKeysWith: { first, _ in first })
        return Dictionary(cards.map { card in
            var current = card.instanceId
            var seen = Set<String>()
            while let parent = byID[current]?.attachedToInstanceId, byID[parent] != nil {
                guard seen.insert(current).inserted, !seen.contains(parent) else {
                    return (card.instanceId, card.instanceId)
                }
                current = parent
            }
            return (card.instanceId, current)
        }, uniquingKeysWith: { first, _ in first })
    }

    static func lane(ownedCards: [ZoneCard], allCards: [ZoneCard], lands: Bool, playerIDs: Set<String> = [], includesManaRocks: Bool = false) -> [ZoneCard] {
        let roots = roots(allCards)
        let laneRoots = Set(ownedCards.filter {
            ($0.card.isLand || (includesManaRocks && isManaRock($0))) == lands && roots[$0.instanceId] == $0.instanceId && !playerIDs.contains($0.attachedToInstanceId ?? "")
        }.map(\.instanceId))
        return allCards.filter { laneRoots.contains(roots[$0.instanceId] ?? $0.instanceId) }
    }

    static func groups(_ cards: [ZoneCard]) -> [BattlefieldCardGroup] {
        let roots = roots(cards)
        let hostIDs = Set(cards.compactMap { card -> String? in
            guard let root = roots[card.instanceId], root != card.instanceId else { return nil }
            return root
        })
        let unattached = cards.filter { !hostIDs.contains(roots[$0.instanceId] ?? $0.instanceId) }
        var densityGroups = BattlefieldDensityPlanner.groups(cards: unattached)
        var result: [BattlefieldCardGroup] = []
        for card in cards {
            if hostIDs.contains(card.instanceId) {
                let children = cards.filter { $0.instanceId != card.instanceId && roots[$0.instanceId] == card.instanceId }
                result.append(BattlefieldCardGroup(id: "attachment:" + card.instanceId, cards: [card] + children))
            } else if let index = densityGroups.firstIndex(where: { $0.cards.contains(card) }) {
                result.append(densityGroups.remove(at: index))
            }
        }
        return result
    }

    static func enchanting(playerID: String, allCards: [ZoneCard]) -> [ZoneCard] {
        ZoneCard.enchanting(playerID: playerID, cards: allCards)
    }
}

enum BattlefieldRowArrangement: Equatable {
    case automatic, landscapeResources, portraitPermanents

    /// Columns a row shows before it scrolls (ArenaPermanentLayout).
    static let visibleColumns = 5

    func rows(_ groups: [BattlefieldCardGroup], flipped: Bool, twoRows: Bool) -> [[BattlefieldCardGroup]] {
        guard twoRows else { return [groups] }
        switch self {
        case .automatic:
            let midpoint = (groups.count + 1) / 2
            return [Array(groups.prefix(midpoint)), Array(groups.dropFirst(midpoint))]
        case .landscapeResources:
            let lands = groups.filter { $0.representative.card.isLand }
            let rocks = groups.filter { !$0.representative.card.isLand }
            if !rocks.isEmpty { return [lands, rocks] }
            let midpoint = (lands.count + 1) / 2
            return [Array(lands.prefix(midpoint)), Array(lands.dropFirst(midpoint))]
        case .portraitPermanents:
            let foreground = groups.filter { !BattlefieldAttachments.isSupport($0.representative) }
            let background = groups.filter { BattlefieldAttachments.isSupport($0.representative) }
            // A front row longer than the screen shows while the back row has room shares the two
            // rows instead, creatures first, so nothing runs off the edge (Caleb, 2026-10-03).
            let frontOverflows = foreground.count > Self.visibleColumns && background.count < foreground.count - 1
            if foreground.isEmpty || background.isEmpty || frontOverflows {
                let ordered = foreground + background
                let midpoint = (ordered.count + 1) / 2
                return [Array(ordered.prefix(midpoint)), Array(ordered.dropFirst(midpoint))]
            }
            return flipped ? [background, foreground] : [foreground, background]
        }
    }
}

enum BoardPlayerStatus {
    static func counters(_ player: PlayerGameState) -> [(name: String, count: Int)] {
        var values = player.counters ?? [:]
        if player.poison > 0, !values.keys.contains(where: { $0.lowercased() == "poison" }) { values["Poison"] = player.poison }
        return values.filter { $0.value > 0 }.sorted { left, right in
            if left.key.lowercased() == "poison" { return right.key.lowercased() != "poison" }
            if right.key.lowercased() == "poison" { return false }
            return left.key < right.key
        }.map { ($0.key, $0.value) }
    }
}

/// Public player effects remain next to that player's HUD and use the same zone
/// inspector as battlefield permanents, including legal target/ability actions.
struct BoardPlayerEffects: View {
    let player: PlayerGameState
    var attachments: [ZoneCard] = []
    var viewZone: ((String, [ZoneCard]) -> Void)? = nil
    var opponents: [PlayerGameState] = []
    var selectOpponent: ((String) -> Void)? = nil
    @Environment(\.magicReduceMotion) private var reduceMotion
    private var counters: [(name: String, count: Int)] { BoardPlayerStatus.counters(player) }
    private var compactIcon: String {
        if opponents.count > 1 { return "person.2.fill" }
        if counters.first?.name.lowercased() == "poison" { return "exclamationmark.shield.fill" }
        return attachments.isEmpty ? "circle.grid.2x2.fill" : "link"
    }
    private var effectsDescription: String {
        var parts = ["\(player.displayName ?? "Player") effects"]
        parts.append(contentsOf: counters.map { "\($0.name) \($0.count)" })
        if player.monarch == true { parts.append("Monarch") }
        if player.initiative == true { parts.append("Initiative") }
        parts.append(contentsOf: attachments.map { "\($0.card.name) attached" })
        return parts.joined(separator: ", ")
    }

    var body: some View {
        if !counters.isEmpty || !attachments.isEmpty || player.monarch == true || player.initiative == true || opponents.count > 1 {
            Menu {
                ForEach(counters, id: \.name) { counter in Text("\(counter.name.capitalized): \(counter.count)") }
                if player.monarch == true { Text("Monarch") }
                if player.initiative == true { Text("Has the initiative") }
                if let viewZone {
                    ForEach(attachments) { card in
                        Button("\(card.card.name) · attached") { viewZone("Enchanting \(player.displayName ?? "player")", attachments) }
                    }
                }
                if opponents.count > 1, let selectOpponent {
                    Section("View opponent") {
                        ForEach(opponents) { opponent in
                            Button(opponent.displayName ?? "Opponent") { selectOpponent(opponent.playerId) }
                        }
                    }
                }
            } label: {
                effectsLabel
            }
            .accessibilityLabel(effectsDescription)
            .accessibilityHint(opponents.count > 1 ? "Choose an opponent or inspect player effects" : "Inspect player effects")
            .accessibilityValue(opponents.count > 1 ? player.displayName ?? "Opponent" : "")
            .accessibilityIdentifier(opponents.count > 1 ? "board.opponentFocus" : "board.player.effects.\(player.playerId)")
        }
    }

    private var effectsLabel: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 3) {
                if opponents.count > 1 { Image(sign: "person.2.fill") }
                if let first = counters.first {
                    Text("\(first.name.capitalized) \(first.count)")
                        .contentTransition(.numericText(value: Double(first.count)))
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: first.count)
                } else if !attachments.isEmpty { Image(sign: "link"); Text("\(attachments.count)") }
                else if player.monarch == true { Image(sign: "crown.fill") }
                else if player.initiative == true { Image(sign: "flag.fill") }
            }.fixedSize(horizontal: true, vertical: false)
            HStack(spacing: 2) {
                Image(sign: compactIcon)
                if let first = counters.first { Text("\(first.count)").contentTransition(.numericText(value: Double(first.count))) }
                else if !attachments.isEmpty { Text("\(attachments.count)") }
            }.fixedSize(horizontal: true, vertical: false)
        }
        .font(.board(10, .bold)).foregroundStyle(MagicPalette.antiqueGold)
        .lineLimit(1)
        .padding(.horizontal, 3).frame(minHeight: 44)
        .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 7))
    }
}

/// Priority is a response opportunity inside a real phase/step, not a new phase.
struct BoardResponseCue: Equatable {
    let title: String
    let detail: String

    static func make(_ snapshot: GameSnapshot) -> Self? {
        guard !snapshot.isCompleted, snapshot.isViewer(snapshot.priorityPlayerId),
              let prompt = snapshot.promptEnvelopeV2, snapshot.isViewer(prompt.playerId),
              prompt.responseKind == "priority" || prompt.responseCommand?.type == "pass_priority" else { return nil }
        let rawStep = snapshot.step ?? snapshot.phase
        let step = EngineDisplayText.phaseLabel(rawStep)
        let waiting = !snapshot.stackTopFirst.isEmpty || snapshot.players.contains { !$0.zones.stack.isEmpty }
        let normalized = rawStep.uppercased().filter { $0.isLetter || $0.isNumber }
        let mainPhase = ["PRECOMBATMAIN", "POSTCOMBATMAIN", "MAIN1", "MAIN2"].contains(normalized)
        if !waiting, snapshot.isViewer(snapshot.activePlayerId), mainPhase { return nil }
        return Self(title: waiting ? "Respond to the stack" : "Your response window",
                    detail: step)
    }
}

struct BoardResponseBanner: View {
    let cue: BoardResponseCue
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(cue.title, sign: "bolt.circle.fill").font(.caption.bold())
            Text(cue.detail).font(.caption2).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(MagicPalette.parchment)
        .padding(8)
        .background(MagicPalette.iron.opacity(0.94), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(MagicPalette.antiqueGold.opacity(0.8), lineWidth: 1))
        .allowsHitTesting(false)
        .accessibilityIdentifier("board.response.window")
    }
}

/// Changes are visual feedback only; life always comes from the current snapshot.
struct BoardLifeTotal: View {
    let life: Int
    var suffix = ""
    @Environment(\.magicReduceMotion) private var reduceMotion
    /// Board effects draw their own floating life number; the badge covers Off only.
    @AppStorage(BoardFXLevel.key) private var boardEffects = BoardFXLevel.defaultValue
    @State private var delta = 0
    @State private var changeToken = UUID()

    var body: some View {
        let showsBadge = BoardFXLevel(rawValue: boardEffects) == .off
        Text("\(life)\(suffix)")
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(life)))
            .foregroundStyle(delta == 0 ? MagicPalette.antiqueGold : delta < 0 ? Color.red : Color.green)
            .scaleEffect(delta == 0 || reduceMotion ? 1 : 1.16)
            .overlay(alignment: .topTrailing) {
                if delta != 0 && showsBadge {
                    Text(delta > 0 ? "+\(delta)" : "\(delta)")
                        .font(.caption.bold()).foregroundStyle(delta < 0 ? .red : .green)
                        .padding(3).background(.black.opacity(0.9), in: Capsule())
                        .offset(x: 18, y: -16)
                        .accessibilityHidden(true)
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.65), value: life)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: delta)
            .onChange(of: life) { old, new in
                delta = new - old
                changeToken = UUID()
            }
            .task(id: changeToken) {
                guard delta != 0 else { return }
                do { try await Task.sleep(for: .seconds(1.2)) } catch { return }
                delta = 0
            }
            .accessibilityLabel("\(life) life")
    }
}

/// A second permanent row is used only when both rows retain 44-point targets.
/// Very narrow screens scroll by actual content width, never by card count alone.
struct ArenaPermanentLayout {
    let rows: Int
    let columns: Int
    let cardWidth: CGFloat
    let cardHeight: CGFloat
    let contentWidth: CGFloat

    init(count: Int, width: CGFloat, height: CGFloat, maxCardWidth: CGFloat, ratio: CGFloat) {
        self.init(rowCounts: count > 5 ? [(count + 1) / 2, count / 2] : [count], width: width, height: height, maxCardWidth: maxCardWidth, ratio: ratio)
    }

    init(rowCounts: [Int], width: CGFloat, height: CGFloat, maxCardWidth: CGFloat, ratio: CGFloat) {
        let ratio = max(ratio, 1)
        rows = rowCounts.count > 1 && height >= 2 * 44 * ratio + 20 ? 2 : 1
        columns = max(1, rows == 2 ? (rowCounts.max() ?? 0) : rowCounts.reduce(0, +))
        let heightFit = (height - 16 - CGFloat(rows - 1) * 4) / CGFloat(rows) / ratio
        let visibleColumns = CGFloat(min(5, columns))
        let widthFit = (width - 16 - (visibleColumns - 1) * 4) / visibleColumns
        cardWidth = max(44, min(maxCardWidth, heightFit, widthFit))
        cardHeight = cardWidth * ratio
        contentWidth = 16 + CGFloat(columns) * cardWidth + CGFloat(columns - 1) * 4
    }

    /// A lane BoardField has already measured: exactly this card in exactly these rows.
    init(card: CGSize, rowCounts: [Int], spacing: CGFloat) {
        rows = rowCounts.count > 1 ? 2 : 1
        columns = max(1, rowCounts.max() ?? 0)
        cardWidth = card.width
        cardHeight = card.height
        contentWidth = 16 + CGFloat(columns) * cardWidth + CGFloat(columns - 1) * spacing
    }
}

/// Presentation only. Printed costs never substitute for XMage's payment prompt.
struct HandManaCost: View {
    let cost: String?
    var body: some View {
        if let cost, !cost.isEmpty {
            HStack(spacing: 1) {
                ForEach(Array(Self.symbols(cost).enumerated()), id: \.offset) { _, symbol in
                    if symbol == "//" { Text("/").font(.caption2.bold()).foregroundStyle(.white) }
                    else { ManaSymbolView(symbol: symbol, size: 15) }
                }
            }
            .padding(.horizontal, 3).padding(.vertical, 2)
            .background(.black.opacity(0.88), in: Capsule())
            .accessibilityLabel("Printed mana cost: \(cost)")
        }
    }

    static func symbols(_ cost: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "\\{([0-9WUBRGC/SXP]+)\\}|//") else { return [] }
        let source = cost as NSString
        return regex.matches(in: cost, range: NSRange(location: 0, length: source.length)).map {
            $0.range(at: 1).location == NSNotFound ? "//" : source.substring(with: $0.range(at: 1))
        }
    }
}

/// Keep current public engine icons inside the compact art area, even on narrow cards.
struct BattlefieldAbilityBadgePlan {
    let visible: [XmageCardIcon]
    let hiddenCount: Int

    init(icons: [XmageCardIcon], cardWidth: CGFloat) {
        let slots = min(4, max(1, Int((cardWidth - 4) / (Self.iconSize(for: cardWidth) + 5))))
        let visibleCount = min(icons.count, icons.count > slots ? max(0, slots - 1) : slots)
        visible = Array(icons.prefix(visibleCount))
        hiddenCount = icons.count - visibleCount
    }

    static func iconSize(for cardWidth: CGFloat) -> CGFloat { min(15, max(10, cardWidth * 0.17)) }

    static func accessibleName(for icon: XmageCardIcon) -> String {
        if let name = icon.displayText { return name }
        return icon.iconType.replacingOccurrences(of: "ABILITY_", with: "")
            .replacingOccurrences(of: "_", with: " ").localizedCapitalized
    }
}

private struct BattlefieldAbilityBadges: View {
    let icons: [XmageCardIcon]
    let cardWidth: CGFloat
    @Environment(\.tavernBoard) private var tavern

    private var plan: BattlefieldAbilityBadgePlan { .init(icons: icons, cardWidth: cardWidth) }
    private var size: CGFloat { BattlefieldAbilityBadgePlan.iconSize(for: cardWidth) }

    var body: some View {
        HStack(spacing: 1) {
            ForEach(Array(plan.visible.enumerated()), id: \.offset) { _, icon in
                Group {
                    if icon.textBadge == "Menace" {
                        Image(sign: "person.2.fill")
                            .font(.system(size: size * 0.72, weight: .bold))
                    } else if let asset = XmageCardIcon.assetName(for: icon.iconType),
                              let image = UIImage(named: asset) {
                        Image(uiImage: image).renderingMode(.template).resizable().scaledToFit()
                            .padding(2)
                    }
                }
                .foregroundStyle(MagicPalette.parchment)
                .frame(width: size + 4, height: size + 4)
                .background {
                    if tavern { TavernCoinBack() } else { Circle().fill(MagicPalette.iron.opacity(0.88)) }
                }
            }
            if plan.hiddenCount > 0 {
                Text("+\(plan.hiddenCount)")
                    .font(.board(max(7, size * 0.55), .black))
                    .foregroundStyle(MagicPalette.iron)
                    .frame(width: size + 4, height: size + 4)
                    .background(MagicPalette.antiqueGold, in: Circle())
            }
        }
        .accessibilityHidden(true)
    }
}

/// Named combat keywords on an attacking or blocking card (CombatKeywordBadgePlan). Strike
/// keywords are filled red and deathtouch violet, the pair that decides most trades. Keywords
/// that do not fit keep their icon in the card's ability row.
private struct CombatKeywordBadges: View {
    let plan: CombatKeywordBadgePlan
    let cardWidth: CGFloat

    var body: some View {
        let size = CombatKeywordBadgePlan.fontSize(cardWidth: cardWidth)
        VStack(alignment: .leading, spacing: 2) {
            ForEach(plan.visible, id: \.self) { keyword in
                badge(plan.label(keyword).uppercased(), size: size, style: Self.style(keyword))
            }
        }
        .frame(maxWidth: cardWidth - 4, alignment: .leading)
        .accessibilityHidden(true)
    }

    private func badge(_ text: String, size: CGFloat, style: (fill: Color, text: Color)) -> some View {
        Text(text)
            .font(.board(size, .black))
            .lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(style.text)
            .padding(.horizontal, 3.5).frame(height: size + 5)
            .background(style.fill, in: Capsule())
            .overlay(Capsule().stroke(.black.opacity(0.5), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1)
    }

    static func style(_ keyword: CombatKeyword) -> (fill: Color, text: Color) {
        switch keyword {
        case .doubleStrike, .firstStrike: return (Color(red: 0.86, green: 0.28, blue: 0.12), .white)
        case .deathtouch: return (Color(red: 0.24, green: 0.1, blue: 0.3), Color(red: 0.86, green: 0.7, blue: 1))
        default: return (Color.black.opacity(0.8), MagicPalette.parchment)
        }
    }
}

/// Compact public permanent face; the complete printed card remains in inspection.
/// Keeping a nearly square footprint also prevents a tap from displacing its neighbors.
struct ArenaBattlefieldCard: View {
    let card: ZoneCard
    var selected = false
    var legal = false
    /// A non-mana ability XMage would let you activate now (its canPlayObjects): the yellow glow.
    var ability = false
    var targetable = false
    let zoneName: String
    let width: CGFloat
    let height: CGFloat
    /// A pile's cards, for the new looks (today's board marks piles in BattlefieldRow).
    var count = 1
    @Environment(\.look) private var look
    @Environment(\.lookSeen) private var seen
    @Environment(\.magicReduceMotion) private var reduceMotion
    /// Tavern table: parchment frame, ink banner and stat gems, like the board concept.
    @Environment(\.tavernBoard) private var tavern
    /// The Arena board: the tile lies back with the leaning table, and a tapped one tilts a little and greys under a big
    /// tap mark (the reference's look) instead of turning; an attacker keeps its colour while it attacks.
    @Environment(\.arenaBoard) private var arena
    @Environment(\.arenaTableTheme) private var tableTheme
    /// Card Frames (Settings, kept per board mode): off draws the reference game's card instead of the tavern frame.
    @Environment(\.cardFrames) private var cardFrames
    /// A mana payment is open: what can pay glows orange.
    @Environment(\.arenaPaying) private var paying
    @Environment(\.untapWave) private var untapWave

    private var showsTapped: Bool { card.tapped == true && !(arena && card.isAttacking == true) }

    /// The Arena board's glow border (ArenaOutlineGlow): what you're choosing, attackers and blockers, then what you can
    /// use, orange while paying. Lands you could tap glow softer, so a full mana row doesn't shout.
    private var arenaGlow: (tone: ArenaOutlineGlow.Tone, strength: Double)? {
        guard arena, !card.isPhasedOut else { return nil }
        if selected { return (.selected, 1) }
        if card.isAttacking == true { return (.attacking, 1) }
        if !(card.blocking ?? []).isEmpty { return (.blocking, 1) }
        if targetable { return (.target, 1) }
        guard legal else { return nil }
        if paying { return (.payable, 1) }
        if ability { return (.ability, 0.95) }
        return (.playable, card.card.isLand ? 0.65 : 0.85)
    }

    private var arenaGlowOutline: ArenaOutlineGlow.Outline {
        framedTavern ? .frame(TavernFrameKind(card)) : .tile(arched: isTokenCard && plainTile)
    }

    /// Frames off: the reference game's battlefield card. A card is cropped below its art: a name bar tinted by its
    /// colour, the art, a silver power/toughness box hanging off the corner. A token sits in an arched frame.
    private var plainTile: Bool { tavern && !cardFrames }
    private var isTokenCard: Bool { card.card.isToken == true || card.card.typeLine.localizedCaseInsensitiveContains("token") }

    private var accent: Color {
        card.isPhasedOut ? .gray : targetable ? .red : selected ? MagicPalette.antiqueGold
            : legal ? (tavernFrame ? Color(red: 1, green: 0.68, blue: 0.32) : MagicPalette.legalEmerald)
            : tavern ? Color(red: 0.36, green: 0.24, blue: 0.11) : .white.opacity(0.35)
    }

    /// Walnut Tavern with its kit installed: art only, in a carved walnut frame.
    private var tavernFrame: Bool { tavern && TavernUIKit.available && cardFrames }

    /// The tile wears its painted frame, whose ribbon and gems overhang the tile's edges.
    private var framedTavern: Bool { tavernFrame && TavernFrameKind(card).image != nil }

    /// The card's colours as a thin enamel line inside the frame: one colour, gold for
    /// several, grey for none. Lands without a cost take their basic land types.
    /// The card's one colour, "M" for several, "L" for a land without one, "A" for none.
    private var colorKey: String {
        var colors = Set<String>()
        let cost = card.card.manaCost?.uppercased() ?? ""
        for symbol in ["W", "U", "B", "R", "G"] where cost.contains(symbol) { colors.insert(symbol) }
        for color in card.card.tokenColors ?? [] {
            switch color.lowercased() {
            case "w", "white": colors.insert("W")
            case "u", "blue": colors.insert("U")
            case "b", "black": colors.insert("B")
            case "r", "red": colors.insert("R")
            case "g", "green": colors.insert("G")
            default: break
            }
        }
        if colors.isEmpty {
            for (land, symbol) in [("Plains", "W"), ("Island", "U"), ("Swamp", "B"), ("Mountain", "R"), ("Forest", "G")]
            where card.card.typeLine.localizedCaseInsensitiveContains(land) { colors.insert(symbol) }
        }
        if colors.count > 1 { return "M" }
        return colors.first ?? (card.card.typeLine.localizedCaseInsensitiveContains("land") ? "L" : "A")
    }

    private var colorEdge: Color {
        switch colorKey {
        case "M": Color(red: 0.93, green: 0.74, blue: 0.32)
        case "W": Color(red: 0.96, green: 0.92, blue: 0.78)
        case "U": Color(red: 0.25, green: 0.52, blue: 0.95)
        case "B": Color(red: 0.42, green: 0.30, blue: 0.48)
        case "R": Color(red: 0.86, green: 0.22, blue: 0.14)
        case "G": Color(red: 0.22, green: 0.66, blue: 0.30)
        default: Color(red: 0.62, green: 0.62, blue: 0.66)
        }
    }

    /// The showcase look on the table (Caleb, 2026-12-30: "can the cards on the battlefield also get an update to the look";
    /// web `.acard .plain`): art to the edges, sinking into ink of the card's colour, live white type and a thin edge.
    private var tileInk: (ground: Color, accent: Color) {
        let (ground, accent): (UInt32, UInt32) = switch colorKey {
        case "M": (0x1F1809, 0xFAD685)
        case "W": (0x1F1B11, 0xF0DFA8)
        case "U": (0x0D1726, 0x6FB2F5)
        case "B": (0x17121D, 0xB795DD)
        case "R": (0x240F0C, 0xFF8064)
        case "G": (0x0C1B12, 0x6ED88A)
        case "L": (0x17140F, 0xCBB58C)
        default: (0x14171D, 0xAAB4C4)
        }
        return (Color(hex: ground), Color(hex: accent))
    }

    private var plainFace: some View {
        let shape = ArenaTileShape(arched: isTokenCard, corner: width * 0.07), ink = tileInk
        return ZStack(alignment: .topLeading) {
            ink.ground
            TavernArtCrop(card: card, zoneName: zoneName, tagReserve: BattlefieldCardFaceLayout.tagTrailingReserve(
                cardWidth: width, showsCounters: !card.counterBadges.isEmpty), copyTag: !arena)
                .frame(width: width, height: height * 0.92).clipped()
            LinearGradient(stops: [.init(color: .black.opacity(isTokenCard ? 0 : 0.72), location: 0), .init(color: .black.opacity(isTokenCard ? 0 : 0.28), location: 0.2),
                                   .init(color: .clear, location: 0.36), .init(color: ink.ground.opacity(0), location: 0.54), .init(color: ink.ground, location: 0.92)],
                           startPoint: .top, endPoint: .bottom)
            if !isTokenCard {
                // On top, where a stack of lands or a card with an Aura over it still shows it.
                Text(card.card.name)
                    .font(.plaque(max(7, width * 0.1), .bold))
                    .foregroundStyle(Color(red: 0.98, green: 0.96, blue: 0.92))
                    .shadow(color: .black, radius: 1.2, y: 0.5)
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .padding(.horizontal, width * 0.05).padding(.top, width * 0.035)
            }
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(ink.accent, lineWidth: max(1, width * 0.014)))
        .overlay(shape.inset(by: -0.6).stroke(.black.opacity(0.8), lineWidth: 0.8))
    }

    /// The plain card's power/toughness box, or loyalty or defense shield, hanging off its corner. Drawn after the
    /// playable or target outline so the line never crosses it.
    @ViewBuilder private var plainStats: some View {
        if card.showsPowerToughness, let power = card.displayPower, let toughness = card.displayToughness {
            powerToughnessBox(power, toughness)
                .offset(x: width * 0.02, y: height * 0.05)
        } else if let shield = shieldCounter {
            counterShield(shield.value, battle: shield.battle)
                .offset(x: width * 0.03, y: height * 0.1)
        }
    }

    /// A planeswalker's loyalty, or a battle's defense: the reference shows it on a shield where a creature's stats sit.
    private var shieldCounter: (value: Int, battle: Bool)? {
        guard !card.isCreature else { return nil }
        let battle = card.card.typeLine.localizedCaseInsensitiveContains("battle")
        guard card.card.isPlaneswalker || battle else { return nil }
        let name = battle ? "defense" : "loyalty"
        guard let value = card.counters?.first(where: { $0.key.lowercased().contains(name) })?.value else { return nil }
        return (value, battle)
    }

    /// The counter chips leave out the one the shield already shows.
    private var chipBadges: [CardCounterBadge] {
        guard plainTile, let shield = shieldCounter else { return card.counterBadges }
        let name = shield.battle ? "defense" : "loyalty"
        return card.counterBadges.filter { !$0.name.lowercased().contains(name) }
    }

    private func counterShield(_ value: Int, battle: Bool) -> some View {
        let fill = battle ? [Color(red: 0.78, green: 0.22, blue: 0.14), Color(red: 0.42, green: 0.08, blue: 0.05)]
                          : [tileInk.accent.opacity(0.45), .clear]
        return Text("\(value)")
            .font(.plaque(max(9, width * 0.17), .heavy))
            .monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(.white)
            .padding(.bottom, width * 0.05)
            .frame(width: max(18, width * 0.3), height: max(20, width * 0.34))
            .background(ArenaShieldShape().fill(LinearGradient(colors: fill, startPoint: .top, endPoint: .bottom)).background(ArenaShieldShape().fill(tileInk.ground)))
            .overlay(ArenaShieldShape().stroke(battle ? Color(white: 0.86) : tileInk.accent, lineWidth: 1.2))
            .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
            .accessibilityLabel(battle ? "\(value) defense" : "\(value) loyalty")
    }

    /// Power and toughness: large live type on a tab of the card's ink that hangs off the corner, so nothing hides it. Gold for
    /// a legend; toughness turns red while damaged.
    private func powerToughnessBox(_ power: String, _ toughness: String) -> some View {
        let text = isLegendary ? Color(red: 1, green: 0.89, blue: 0.63) : .white, ink = tileInk
        let shape = RoundedRectangle(cornerRadius: max(3, width * 0.065))
        return HStack(spacing: 0) {
            Text(power)
            Text("/").opacity(0.6)
            Text(toughness).foregroundStyle((card.damage ?? 0) > 0 ? Color(red: 1, green: 0.48, blue: 0.4) : text)
        }
        .foregroundStyle(text)
        .font(.plaque(max(10, width * 0.18), .heavy))
        .monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.6)
        .padding(.horizontal, width * 0.055)
        .frame(minWidth: width * 0.4, minHeight: max(14, height * 0.21))
        .background(shape.fill(LinearGradient(colors: [ink.accent.opacity(0.24), .clear], startPoint: .top, endPoint: .bottom)).background(shape.fill(ink.ground)))
        .overlay(shape.strokeBorder(ink.accent, lineWidth: max(0.9, width * 0.013)))
        .overlay(shape.inset(by: -0.6).stroke(.black.opacity(0.8), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
    }

    /// The tavern tile (option B, Caleb 2026-10-02): the card's art in an arched frame of its
    /// type (TavernFrameKind), its name on a parchment ribbon and power and toughness on hex
    /// gems. Hand cards keep the printed card; only permanents wear a frame.
    @ViewBuilder private var tavernFace: some View {
        let kind = TavernFrameKind(card)
        if let frame = kind.image {
            framedFace(kind, frame: frame)
        } else {
            drawnTavernFace
        }
    }

    private func framedFace(_ kind: TavernFrameKind, frame: UIImage) -> some View {
        let window = kind.window
        let ribbonWidth = width
        let ribbonHeight = ribbonWidth * TavernCardParts.ribbonAspect
        return ZStack(alignment: .topLeading) {
            TavernArtCrop(card: card, zoneName: zoneName, tagReserve: BattlefieldCardFaceLayout.tagTrailingReserve(
                cardWidth: width, showsCounters: !card.counterBadges.isEmpty), copyTag: !arena)
                .frame(width: width * window.width, height: height * window.height)
                .offset(x: width * window.minX, y: height * window.minY)
            Image(uiImage: frame).resizable().interpolation(.high)
                .frame(width: width, height: height)
                .allowsHitTesting(false)
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .overlay(alignment: .top) {
            if kind.showsRibbon(card), let ribbon = TavernCardParts.ribbon {
                ZStack {
                    Image(uiImage: ribbon).resizable().interpolation(.high)
                    Text(card.card.name)
                        .font(.plaque(max(7.5, width * 0.105), .bold))
                        .foregroundStyle(Self.tavernInk)
                        .lineLimit(1).minimumScaleFactor(0.55)
                        .frame(width: ribbonWidth * 0.62)
                        .offset(y: -ribbonHeight * 0.06)
                }
                .frame(width: ribbonWidth, height: ribbonHeight)
                .offset(y: height * TavernFrameKind.ribbonCenterY - ribbonHeight / 2)
                .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) {
            if showsFooter {
                HStack(alignment: .bottom, spacing: 0) {
                    if card.showsPowerToughness, let power = card.displayPower {
                        hexGem(power, power: true)
                    }
                    Spacer(minLength: 0)
                    if card.isCreature && card.summoningSickness == true {
                        Image(sign: "hourglass").font(.system(size: max(8, width * 0.12), weight: .bold))
                            .foregroundStyle(Color(red: 1, green: 0.86, blue: 0.56))
                            .shadow(color: .black, radius: 1)
                            .padding(.bottom, height * 0.03)
                    }
                    Spacer(minLength: 0)
                    if card.showsPowerToughness, let toughness = card.displayToughness {
                        hexGem(toughness, power: false)
                    }
                }
                .offset(y: width * 0.09)
            }
        }
    }

    /// A stat on a faceted hex gem in a brass bezel; drawn gems stand in while art is missing.
    @ViewBuilder private func hexGem(_ value: String, power: Bool) -> some View {
        let gemWidth = max(16, width * 0.27)
        if let image = power ? TavernCardParts.powerGem : TavernCardParts.toughnessGem {
            ZStack {
                Image(uiImage: image).resizable().interpolation(.high)
                Text(value)
                    .font(.plaque(gemWidth * 0.52, .black))
                    .foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .shadow(color: .black.opacity(0.9), radius: 1, y: 1)
                    .padding(.horizontal, gemWidth * 0.18)
            }
            .frame(width: gemWidth, height: gemWidth * TavernCardParts.gemAspect)
        } else {
            statGem(value, color: power ? Color(red: 0.16, green: 0.36, blue: 0.72) : Color(red: 0.70, green: 0.12, blue: 0.08))
        }
    }

    /// The drawn tavern tile, while the frame art is missing: art in a carved walnut frame with a
    /// brass inner rim, the colour line, brass corner caps, a parchment nameplate and stat gems.
    private var drawnTavernFace: some View {
        let plateHeight = max(13, width * 0.19)
        let cap = max(2.6, width * 0.045)
        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 5)
                .fill(LinearGradient(colors: [Color(red: 0.32, green: 0.19, blue: 0.10), Color(red: 0.15, green: 0.085, blue: 0.045)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.black.opacity(0.55), lineWidth: 1))
            TavernArtCrop(card: card, zoneName: zoneName, tagReserve: BattlefieldCardFaceLayout.tagTrailingReserve(
                cardWidth: width, showsCounters: !card.counterBadges.isEmpty))
                .clipShape(RoundedRectangle(cornerRadius: 2.5))
                .overlay(RoundedRectangle(cornerRadius: 2.5).strokeBorder(colorEdge, lineWidth: 1.5))
                .overlay(RoundedRectangle(cornerRadius: 3.5).strokeBorder(TavernPalette.brassLine, lineWidth: 1.1).padding(-1.6))
                .padding(4)
            Text(card.card.name)
                .font(.plaque(max(8, width * 0.115), .semibold))
                .foregroundStyle(Self.tavernInk)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.horizontal, 5)
                .frame(maxWidth: .infinity)
                .frame(height: plateHeight)
                .background {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(LinearGradient(colors: [Color(red: 0.96, green: 0.90, blue: 0.76), Color(red: 0.83, green: 0.72, blue: 0.52)],
                                             startPoint: .top, endPoint: .bottom))
                }
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(TavernPalette.brassLine, lineWidth: 0.9))
                .shadow(color: .black.opacity(0.45), radius: 1.5, y: 1)
                .padding(.horizontal, 6)
                .padding(.top, 2)
        }
        .overlay(alignment: .topLeading) { brassCap(cap) }
        .overlay(alignment: .topTrailing) { brassCap(cap) }
        .overlay(alignment: .bottomLeading) { brassCap(cap) }
        .overlay(alignment: .bottomTrailing) { brassCap(cap) }
        .overlay(alignment: .bottom) {
            if showsFooter {
                HStack(spacing: 2) {
                    if card.showsPowerToughness, let power = card.displayPower {
                        statGem(power, color: Color(red: 0.16, green: 0.36, blue: 0.72))
                    }
                    Spacer(minLength: 0)
                    if card.isCreature && card.summoningSickness == true {
                        Image(sign: "hourglass").font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color(red: 1, green: 0.86, blue: 0.56))
                            .shadow(color: .black, radius: 1)
                    }
                    Spacer(minLength: 0)
                    if card.showsPowerToughness, let toughness = card.displayToughness {
                        statGem(toughness, color: Color(red: 0.70, green: 0.12, blue: 0.08))
                    }
                }
                .padding(.horizontal, 1)
                .offset(y: 3)
            }
        }
        .frame(width: width, height: height)
    }

    private func brassCap(_ radius: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [Color(red: 1, green: 0.9, blue: 0.62), Color(red: 0.62, green: 0.42, blue: 0.14),
                                          Color(red: 0.32, green: 0.2, blue: 0.06)],
                                 center: .init(x: 0.35, y: 0.3), startRadius: 0, endRadius: radius * 1.2))
            .frame(width: radius * 2, height: radius * 2)
            .padding(1.5)
            .allowsHitTesting(false)
    }

    private static let tavernInk = Color(red: 0.17, green: 0.10, blue: 0.05)

    private func statGem(_ value: String, color: Color) -> some View {
        Text(value)
            .font(.plaque(max(10, width * 0.15), .heavy))
            .foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.6)
            .frame(width: max(17, width * 0.25), height: max(17, width * 0.25))
            .background(RadialGradient(colors: [color.opacity(0.95), color.opacity(0.55), .black.opacity(0.8)],
                                       center: .init(x: 0.4, y: 0.35), startRadius: 0, endRadius: width * 0.16), in: Circle())
            .overlay(Circle().strokeBorder(Color(red: 0.86, green: 0.70, blue: 0.40), lineWidth: 1.2))
            .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1)
    }

    private var isLegendary: Bool { card.card.typeLine.localizedCaseInsensitiveContains("legendary") }

    /// Ability badges sit above the ribbon on a framed tile, above the gems on a drawn one.
    private var tavernBadgeInset: CGFloat {
        if framedTavern {
            return height * (1 - TavernFrameKind.ribbonCenterY) + width * 0.13
        }
        return showsFooter ? max(17, width * 0.25) + 4 : 6
    }

    /// Three or more icons would run under the stats, so they move up over the art.
    private var crowdedBadges: Bool { card.showsPowerToughness && abilityIcons.count > 2 }

    /// Stats and summoning sickness need the footer. Tapped state is a badge over the art,
    /// so a tapped land keeps its art instead of trading it for an empty black strip.
    var showsFooter: Bool {
        card.showsPowerToughness || (card.isCreature && card.summoningSickness == true)
    }

    var accessibilityDescription: String {
        card.accessibilityLabel(zoneName: zoneName, selected: selected, legal: legal) +
            card.visibleXmageIcons.filter { $0.displayText == nil }
                .map { ", \(BattlefieldAbilityBadgePlan.accessibleName(for: $0))" }.joined()
    }

    /// Labeled combat keywords while the card attacks or blocks, gained ones included.
    private var combatPlan: CombatKeywordBadgePlan? {
        // A framed tile keeps keywords as icons in its ability row, in combat too.
        guard card.isInCombat, !card.isPhasedOut, !framedTavern, !plainTile else { return nil }
        let plan = CombatKeywordBadgePlan(keywords: card.combatKeywords, cardWidth: width, cardHeight: height)
        return plan.visible.isEmpty ? nil : plan
    }

    /// The icon row leaves out keywords the combat badges already name.
    private var abilityIcons: [XmageCardIcon] {
        guard let combatPlan else { return card.visibleXmageIcons }
        var named = Set(combatPlan.visible.map(\.iconType))
        if combatPlan.visible.contains(.doubleStrike) { named.insert(CombatKeyword.firstStrike.iconType) }
        return card.visibleXmageIcons.filter { !named.contains($0.iconType.uppercased()) }
    }

    var body: some View {
        Group {
            if look == .today { todayBody } else { lookBody }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityDescription)
        .accessibilityValue(((card.isPhasedOut ? ["Phased out; inspect only"] : []) +
                             card.visibleXmageIcons.map(BattlefieldAbilityBadgePlan.accessibleName(for:))).joined(separator: ", "))
        .accessibilityIdentifier(card.accessibilityIdentifier(zoneName: zoneName))
        .accessibilityAddTraits(.isButton)
    }

    /// The new looks (docs/THEMES.md): the same facts, drawn by the look.
    private var lookBody: some View {
        LookPermanent(model: LookPermanentModel(card: card, zoneName: zoneName, size: CGSize(width: width, height: height), mark: lookMark,
                                                tapped: showsTapped, sick: card.isCreature && card.summoningSickness == true,
                                                commander: BattlefieldRow.isCommander(card), count: count, seen: seen))
            .frame(width: width, height: height)
            .opacity(card.isPhasedOut ? 0.42 : 1)
            .animation(tapAnimation, value: card.tapped)
    }

    /// Tapping is at once; a row that untaps together does it as a wave (BoardFXWave).
    private var tapAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: BoardFXWave.turn).delay(card.tapped == true ? 0 : BoardFXWave.delay(untapWave[card.instanceId] ?? 0))
    }

    /// What today's glow says, in words. A land you may tap shows nothing until you pay: its border already speaks.
    private var lookMark: LookPermanentModel.Mark {
        guard !card.isPhasedOut else { return .none }
        if selected { return .selected }
        if card.isAttacking == true { return .attacking }
        if !(card.blocking ?? []).isEmpty { return .blocking }
        if targetable { return .target }
        guard legal else { return .none }
        if paying { return .payable }
        if ability { return .ability }
        return card.card.isLand && !card.isCreature ? .none : .playable
    }

    private var todayBody: some View {
        Group {
        if plainTile {
            plainFace
        } else if tavernFrame {
            tavernFace
        } else {
        VStack(spacing: 0) {
            Text(card.card.name)
                .font(.plaque(max(8, width * 0.115), .semibold))
                .foregroundStyle(tavern ? Self.tavernInk : .white)
                .lineLimit(1).minimumScaleFactor(0.62)
                .frame(maxWidth: .infinity, alignment: tavern ? .center : .leading).padding(.horizontal, 3)
                .frame(height: 15)
            ZStack(alignment: .top) {
                // BattlefieldCardFaceLayout.tileFrame: the token copy tag ends before the counter column.
                CardTile(card: card, selected: false, zoneName: zoneName,
                         width: width * 1.08, height: width * 1.51, ignoreTappedRotation: true,
                         tokenCopyTagTrailingReserve: BattlefieldCardFaceLayout.tagTrailingReserve(
                            cardWidth: width, showsCounters: !card.counterBadges.isEmpty), printed: true)
                    .offset(y: -width * 0.19)
                    .allowsHitTesting(false).accessibilityIdentifier("").accessibilityHidden(true)
            }
            .frame(width: width, height: max(12, height - 15 - (showsFooter ? 20 : 0)), alignment: .top).clipped()
            .overlay { if tavern { Rectangle().strokeBorder(Self.tavernInk.opacity(0.55), lineWidth: 1) } }
            .padding(.horizontal, tavern ? 3 : 0)
            if showsFooter && tavern {
                HStack(spacing: 2) {
                    if card.showsPowerToughness, let power = card.displayPower {
                        statGem(power, color: Color(red: 0.16, green: 0.36, blue: 0.72))
                    }
                    Spacer(minLength: 0)
                    if card.isCreature && card.summoningSickness == true {
                        Image(sign: "hourglass").font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color(red: 0.55, green: 0.32, blue: 0.08))
                    }
                    Spacer(minLength: 0)
                    if card.showsPowerToughness, let toughness = card.displayToughness {
                        statGem(toughness, color: Color(red: 0.70, green: 0.12, blue: 0.08))
                    }
                }
                .padding(.horizontal, 2).frame(height: 20)
                .offset(y: -3)
            } else if showsFooter {
                HStack(spacing: 2) {
                    if card.isCreature && card.summoningSickness == true {
                        Image(sign: "hourglass").foregroundStyle(MagicPalette.warningAmber)
                    }
                    Spacer(minLength: 0)
                    if card.showsPowerToughness, let power = card.displayPower, let toughness = card.displayToughness {
                        Text("\(power)/\(toughness)").font(.board(max(11, width * 0.17), .black, design: .rounded))
                    }
                }
                .font(.board(10, .bold))
                .padding(.horizontal, 4).frame(height: 20)
            }
        }
        }
        }
        .foregroundStyle(.white)
        .frame(width: width, height: height)
        .background {
            if tavernFrame || plainTile {
                Color.clear
            } else if tavern {
                LinearGradient(colors: [Color(red: 0.93, green: 0.86, blue: 0.70), Color(red: 0.78, green: 0.67, blue: 0.48)],
                               startPoint: .top, endPoint: .bottom)
            } else {
                Color(red: 0.07, green: 0.08, blue: 0.10)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: framedTavern ? 0 : tavern ? 4 : 7).inset(by: framedTavern || plainTile ? -width : 0))
        // A framed tile's drop shadow is a pre-blurred image: a live shadow per tile is an
        // offscreen pass each, too slow with dozens of tokens.
        .shadow(color: .black.opacity(tavern && !framedTavern ? 0.55 : 0), radius: 3, x: 1, y: 3)
        .background {
            // On the Arena board the shadow follows the frame's outline too.
            if framedTavern && arena {
                ArenaOutlineGlow(outline: arenaGlowOutline, tone: .shadow, strength: 0.6).offset(x: 1, y: 3)
            } else if framedTavern {
                TavernTileGlow(color: .black, strength: 0.55).offset(x: 1, y: 3)
            }
        }
        .overlay(alignment: .bottomLeading) {
            BattlefieldAbilityBadges(icons: abilityIcons, cardWidth: width)
                .padding(.leading, tavernFrame ? 5 : plainTile ? 3 : 2)
                .padding(.bottom, tavernFrame ? tavernBadgeInset : plainTile ? (crowdedBadges ? height * 0.2 : 3) : (showsFooter ? 22 : 2))
                .allowsHitTesting(false)
        }
        .overlay(alignment: .topLeading) {
            if let combatPlan {
                CombatKeywordBadges(plan: combatPlan, cardWidth: width)
                    .padding(.leading, 2).padding(.top, 17)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .top) {
            // A token copy says so inside its frame, under the arch (Caleb, 2026-10-21: "oken copy" ran off the crop).
            if arena && card.tokenCopySourceName != nil && (plainTile || framedTavern) {
                Text("COPY")
                    .font(.plaque(max(6.5, width * 0.1), .heavy))
                    .tracking(0.8)
                    .foregroundStyle(MagicPalette.antiqueGold)
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, width * 0.06).padding(.vertical, 1.5)
                    .background(Capsule().fill(.black.opacity(0.72)))
                    .overlay(Capsule().strokeBorder(MagicPalette.antiqueGold.opacity(0.55), lineWidth: 0.6))
                    .padding(.top, height * (framedTavern ? 0.2 : isTokenCard ? 0.16 : 0.24))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topTrailing) {
            if !chipBadges.isEmpty {
                CardCounterBadgeStrip(badges: Array(chipBadges.prefix(2)), cardWidth: width)
                    .frame(maxWidth: card.tokenCopySourceName == nil ? nil : BattlefieldCardFaceLayout.counterColumnWidth(cardWidth: width),
                           alignment: .trailing)
                    .padding(.top, BattlefieldCardFaceLayout.counterTop).allowsHitTesting(false)
            }
        }
        .overlay {
            if arena && showsTapped {
                Image(sign: "arrow.clockwise")
                    .font(.system(size: width * 0.42, weight: .bold))
                    .foregroundStyle(.white.opacity(0.55))
                    .shadow(color: .black.opacity(0.7), radius: 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if card.tapped == true && !arena {
                Image(sign: "arrow.turn.down.right")
                    .font(.system(size: max(8, width * 0.12), weight: .black))
                    .foregroundStyle(MagicPalette.parchment)
                    .frame(width: max(15, width * 0.24), height: max(15, width * 0.24))
                    .background {
                        if tavern { TavernCoinBack() } else {
                            Circle().fill(.black.opacity(0.78)).overlay(Circle().stroke(MagicPalette.antiqueGold.opacity(0.7), lineWidth: 1))
                        }
                    }
                    .padding(.trailing, 3).padding(.bottom, showsFooter ? 23 : 3)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .overlay {
            // A framed tile glows around its frame only while it is playable, a target or
            // selected; the painted frame is its border otherwise.
            if plainTile {
                // The Arena board's glow border marks these instead of a line.
                if !arena && (legal || targetable || selected) {
                    ArenaTileShape(arched: isTokenCard, corner: width * 0.07).stroke(accent, lineWidth: 2)
                }
            } else if arena, arenaGlow != nil {
                EmptyView()
            } else if !framedTavern {
                RoundedRectangle(cornerRadius: 7).stroke(accent, lineWidth: legal || targetable || selected ? 2 : 1)
            }
        }
        .overlay {
            // Legendary permanents wear a gold edge unless a play/target state owns the border.
            if isLegendary && !framedTavern && !plainTile && !(legal || targetable || selected) && !card.isPhasedOut {
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(AngularGradient(colors: [MagicPalette.antiqueGold, Color(red: 1, green: 0.93, blue: 0.62),
                                                           Color(red: 0.62, green: 0.44, blue: 0.14), MagicPalette.antiqueGold],
                                                  center: .center), lineWidth: 2)
                    .shadow(color: MagicPalette.antiqueGold.opacity(0.45), radius: 4)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottomTrailing) { if plainTile { plainStats } }
        // A tapped tile greys the prototype's way (grayscale 0.75, brightness 0.62): a multiply, so dark art still reads.
        .saturation(showsTapped ? (arena ? 0.25 : 0.15) : 1)
        .brightness(showsTapped && !arena ? -0.16 : 0)
        .colorMultiply(arena ? (showsTapped ? tableTheme.tappedLight : tableTheme.cardLight) : .white)
        .background {
            // A framed tile glows while it is playable, a target or selected: light only, no line.
            // Drawn after the tapped tile's grey so a tapped target still glows red.
            if let arenaGlow {
                ArenaOutlineGlow(outline: arenaGlowOutline, tone: arenaGlow.tone, strength: arenaGlow.strength)
            } else if arena {
                EmptyView()
            } else if framedTavern && (legal || targetable || selected) && !card.isPhasedOut {
                TavernTileGlow(color: accent)
            } else if plainTile && (legal || targetable || selected) && !card.isPhasedOut {
                // Light that follows the card's own outline.
                ArenaTileShape(arched: isTokenCard, corner: width * 0.07).fill(accent).blur(radius: width * 0.08).opacity(0.95)
            }
        }
        .rotationEffect(.degrees(showsTapped ? (arena ? 12 : -7) : 0))
        .shadow(color: framedTavern || plainTile ? .clear : accent.opacity(legal || targetable ? 0.45 : 0.1), radius: 5)
        .modifier(ArenaCardShadowEffect(shadow: arena ? tableTheme.cardShadow : nil))
        .opacity(card.isPhasedOut ? 0.42 : 1)
        .overlay(alignment: .center) {
            if card.isPhasedOut {
                Text("Phased out").font(.board(10, .bold)).foregroundStyle(.white)
                    .padding(3).background(.black.opacity(0.88), in: Capsule()).allowsHitTesting(false)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: card.isPhasedOut)
        .animation(tapAnimation, value: card.tapped)
        // On the Arena table the tile lies on the table with the plate's own camera (ArenaTableLean).
        .modifier(ArenaTableLeanEffect())
    }
}

enum ArenaHandLayout {
    static func spacing(count: Int, width: CGFloat, cardWidth: CGFloat, expanded: Bool) -> CGFloat {
        guard !expanded, count > 1 else { return 8 }
        // Never reduce the exposed touch strip below 44 points; oversized hands scroll.
        let stride = max(44, min(cardWidth + 8, (width - cardWidth - 12) / CGFloat(count - 1)))
        return stride - cardWidth
    }
    static func restingHeight(cardHeight: CGFloat) -> CGFloat { cardHeight * 0.62 + 48 }
    /// The tavern hand shows whole cards, with room above for cost gems and the fan's dip.
    static func tavernHeight(cardHeight: CGFloat) -> CGFloat { cardHeight + 22 }
}

enum HandScrubberGeometry {
    static func thumbWidth(trackWidth: CGFloat) -> CGFloat {
        min(max(trackWidth * 0.22, 34), min(72, max(trackWidth, 1)))
    }

    static func progress(location: CGFloat, trackWidth: CGFloat, grabOffset: CGFloat) -> CGFloat {
        let travel = max(1, trackWidth - thumbWidth(trackWidth: trackWidth))
        return min(1, max(0, (location - grabOffset) / travel))
    }
}

struct CombatViewportAnchor: Equatable {
    let point: CGPoint
    let isClipped: Bool
}

enum CombatViewportAnchors {
    // Shared lane order: opponent permanents, opponent lands, your permanents, your lands.
    private static let landscapeResourcePrefix = "landscape-resource:"

    static func laneIndices(human: [ZoneCard], opponent: [ZoneCard]) -> [String: Int] {
        var result: [String: Int] = [:]
        let cards = human + opponent
        for card in BattlefieldAttachments.lane(ownedCards: opponent, allCards: cards, lands: false) { result[card.instanceId] = 0 }
        for card in BattlefieldAttachments.lane(ownedCards: opponent, allCards: cards, lands: true) { result[card.instanceId] = 1 }
        for card in BattlefieldAttachments.lane(ownedCards: human, allCards: cards, lands: false) { result[card.instanceId] = 2 }
        for card in BattlefieldAttachments.lane(ownedCards: human, allCards: cards, lands: true) { result[card.instanceId] = 3 }
        // A mana rock stays in the portrait permanent lane, but uses the right resource
        // lane in landscape. Carry that alternate ownership through the shared overlays.
        let roots = BattlefieldAttachments.roots(cards)
        let byID = Dictionary(cards.map { ($0.instanceId, $0) }, uniquingKeysWith: { first, _ in first })
        for card in cards where byID[roots[card.instanceId] ?? card.instanceId].map(BattlefieldAttachments.isManaRock) == true {
            result[landscapeResourcePrefix + card.instanceId] = 1
        }
        return result
    }

    static func resolve(bounds: [String: CGRect], authorizedIDs: Set<String>, viewports: [CGRect], laneIndices: [String: Int] = [:]) -> [String: CombatViewportAnchor] {
        var result: [String: CombatViewportAnchor] = [:]
        for (id, rect) in bounds where authorizedIDs.contains(id) && !rect.isEmpty && !rect.isInfinite && !rect.isNull {
            // Ownership must survive horizontal scrolling and side-by-side lanes.
            // Geometry alone cannot distinguish an offscreen creature from an animated land.
            let sideBySideResources = viewports.count == 4 && abs(viewports[0].midY - viewports[1].midY) < 1
            let landscapeResource = sideBySideResources && laneIndices[landscapeResourcePrefix + id] != nil
            let index = landscapeResource ? (laneIndices[id].map { $0 + 1 }) : laneIndices[id]
            guard let index = index ?? (viewports.count == 1 ? 0 : nil), viewports.indices.contains(index) else { continue }
            let lane = viewports[index]
            guard rect.midY >= lane.minY && rect.midY <= lane.maxY else { continue }
            // Lanes scroll sideways: off screen means a fifth or more scrolled out of view, not a
            // tapped tile in a second row overhanging the lane by a few points.
            let shown = lane.intersection(rect)
            let clipped = shown.isNull || shown.width < rect.width * 0.8
            let point = CGPoint(x: min(max(rect.midX, lane.minX + 12), lane.maxX - 12),
                                y: min(max(rect.midY, lane.minY + 12), lane.maxY - 12))
            result[id] = CombatViewportAnchor(point: point, isClipped: clipped)
        }
        return result
    }
}

struct CombatEdgeIndicators: View {
    let cards: [ZoneCard]
    let combatIDs: Set<String>
    let bounds: [String: CGRect]
    let viewports: [CGRect]
    let laneIndices: [String: Int]
    let inspect: (ZoneCard) -> Void
    @Environment(\.tavernBoard) private var tavern

    var body: some View {
        let anchors = CombatViewportAnchors.resolve(bounds: bounds, authorizedIDs: combatIDs.intersection(Set(cards.map(\.instanceId))), viewports: viewports, laneIndices: laneIndices)
        ForEach(CombatEdgeCluster.groups(anchors: anchors)) { cluster in
            let members = cards.filter { cluster.cardIDs.contains($0.instanceId) }
            if tavern && TavernUIKit.available {
                // A brass coin with crossed swords marks fighters scrolled out of view.
                TavernMenu {
                    ForEach(members) { card in
                        TavernMenuItem(title: "Inspect \(card.card.name)", systemImage: "magnifyingglass") { inspect(card) }
                    }
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(sign: "figure.fencing")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color(red: 1, green: 0.55, blue: 0.4))
                            .frame(width: 30, height: 30)
                            .background { TavernCoinBack() }
                            .shadow(color: Color.red.opacity(0.6), radius: 5)
                            .frame(width: 44, height: 44)
                        if members.count > 1 {
                            TavernCoin(value: members.count, size: 16)
                        }
                    }
                }
                .position(cluster.point)
                .accessibilityLabel("\(members.count) offscreen combat cards. Choose a card to inspect")
                .accessibilityIdentifier("board.combat.offscreen.\(cluster.id)")
            } else {
            Menu {
                ForEach(members) { card in
                    Button("Inspect \(card.card.name)") { inspect(card) }
                }
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(sign: "arrow.left.and.right.circle.fill")
                        .font(.system(size: 24)).foregroundStyle(.white, Color.red)
                        .frame(width: 44, height: 44)
                    if members.count > 1 { Text("\(members.count)").font(.caption2.bold()).padding(3).background(.black, in: Circle()) }
                }
            }
            .position(cluster.point)
            .accessibilityLabel("\(members.count) offscreen combat cards. Choose a card to inspect")
            .accessibilityIdentifier("board.combat.offscreen.\(cluster.id)")
            }
        }
    }
}

struct CombatEdgeCluster: Identifiable {
    let id: String
    let point: CGPoint
    let cardIDs: [String]

    static func groups(anchors: [String: CombatViewportAnchor]) -> [CombatEdgeCluster] {
        let clipped = anchors.filter { $0.value.isClipped }
        let groups = Dictionary(grouping: clipped.keys) { id in
            let point = clipped[id]!.point
            return "\(Int(point.x.rounded())):\(Int(point.y.rounded()))"
        }
        return groups.keys.sorted().compactMap { key in
            guard let ids = groups[key]?.sorted(), let first = ids.first, let anchor = clipped[first] else { return nil }
            return CombatEdgeCluster(id: key, point: anchor.point, cardIDs: ids)
        }
    }
}

/// Which tavern frame a permanent wears (Caleb, 2026-10-02): creatures gold, creature tokens
/// walnut, artifacts silver, enchantments rose-gold, lands stone. A creature of any other type
/// (an artifact creature, an animated land) is framed as the creature it is now.
enum TavernFrameKind: String, CaseIterable {
    case creature, token, artifact, enchantment, land, spell

    init(_ card: ZoneCard) {
        let identity = card.card
        if card.isCreature {
            self = identity.isToken == true || identity.typeLine.localizedCaseInsensitiveContains("token") ? .token : .creature
        } else if identity.isLand {
            self = .land
        } else if identity.isArtifact {
            self = .artifact
        } else if identity.isEnchantment {
            self = .enchantment
        } else if identity.typeLine.localizedCaseInsensitiveContains("Instant") || identity.typeLine.localizedCaseInsensitiveContains("Sorcery") {
            // Only ever held up at the centre while it is cast: a parchment scroll.
            self = .spell
        } else {
            self = .creature
        }
    }

    var assetName: String { "tavern-frame-\(rawValue)" }

    /// Looked up once: dozens of tiles draw a frame on every board update.
    private static let images: [TavernFrameKind: UIImage] = Dictionary(uniqueKeysWithValues: allCases.compactMap { kind in
        UIImage(named: kind.assetName).map { (kind, $0) }
    })
    var image: UIImage? { Self.images[self] }

    /// The arched art window's bounding box in each frame image, as fractions of the tile
    /// (printed by scripts/brand/card_frames.sh, widened 1% under the rim). The frame covers
    /// the art outside the arch.
    var window: CGRect {
        switch self {
        case .creature: CGRect(x: 0.078, y: 0.156, width: 0.847, height: 0.75)
        case .token: CGRect(x: 0.087, y: 0.142, width: 0.835, height: 0.762)
        case .artifact: CGRect(x: 0.093, y: 0.164, width: 0.829, height: 0.728)
        case .enchantment: CGRect(x: 0.084, y: 0.17, width: 0.829, height: 0.733)
        case .land: CGRect(x: 0.09, y: 0.15, width: 0.82, height: 0.756)
        case .spell: CGRect(x: 0.093, y: 0.164, width: 0.814, height: 0.736)
        }
    }

    /// The name ribbon's centre, as a fraction of the tile height, across the art's lower part.
    static let ribbonCenterY: CGFloat = 0.72

    /// Basic lands are known by their art; every other permanent names itself on the ribbon.
    func showsRibbon(_ card: ZoneCard) -> Bool {
        self != .land || !card.card.typeLine.localizedCaseInsensitiveContains("basic")
    }
}

/// The painted parts every framed tile shares (scripts/brand/card_frames.sh).
enum TavernCardParts {
    static let ribbon = UIImage(named: "tavern-card-ribbon")
    static let powerGem = UIImage(named: "tavern-gem-power")
    static let toughnessGem = UIImage(named: "tavern-gem-toughness")
    static let ribbonAspect: CGFloat = 164.0 / 846.0
    static let gemAspect: CGFloat = 306.0 / 266.0
}

/// Only a card's illustration: the card image scaled so its art box (on a modern frame, 85%
/// of the width and 44% of the height, centred a third of the way down) fills the window.
struct TavernArtCrop: View {
    let card: ZoneCard
    let zoneName: String
    var tagReserve: CGFloat = 0
    /// The copy's own "Token copy" tag; the Arena tile marks the copy inside its frame instead (the crop cut the tag off).
    var copyTag = true
    /// The card image is missing: its stand-in prints the name large, so the crop would show
    /// stray letters. Show a quiet art stand-in instead (the nameplate still names it).
    @State private var artMissing = false
    @Environment(\.arenaBoard) private var arena

    /// The Arena tile takes the card's art itself. A token copy and a face-down card keep their own faces.
    private var artAlone: Bool {
        arena && card.tokenCopySourceName == nil && card.card.faceDown != true
            && !NativeCardArtworkPolicy.showsBack(card: card) && NativeCardArtworkPolicy.permitsLookup(card: card)
    }

    var body: some View {
        if artAlone {
            ArtWindow(focus: 0.3) {
                NativeCardArtworkView(card: card, variant: .board, contentMode: .fill, artOnly: true) { _, _ in
                    ArenaColorGlass(colors: ArenaCardFace.colors(card)).overlay { if LookSkin.look != .today, card.card.typeLine.contains("Land") { landName } }
                }
            }
        } else { crop }
    }

    /// A new look's land wears no name, so until its picture is there it says what it is.
    private var landName: some View {
        Text(card.card.name).font(ArenaMenuStyle.label(10, .semibold)).foregroundStyle(.white).multilineTextAlignment(.center)
            .lineLimit(3).minimumScaleFactor(0.6).padding(.horizontal, 5)
    }

    private var crop: some View {
        GeometryReader { proxy in
            let window = proxy.size
            let ratio = BattlefieldLayoutMetrics.magicCardHeightToWidth
            let cardWidth = max(window.width / 0.85, window.height / (0.44 * ratio))
            let cardHeight = cardWidth * ratio
            CardTile(card: card, selected: false, zoneName: zoneName, width: cardWidth, height: cardHeight,
                     ignoreTappedRotation: true, tokenCopyTagTrailingReserve: tagReserve, tokenCopyTag: copyTag, printed: true)
                .frame(width: cardWidth, height: cardHeight)
                .position(x: window.width / 2, y: window.height / 2 + (0.5 - 0.335) * cardHeight)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .onPreferenceChange(CardArtPlaceholderShownKey.self) { artMissing = $0 }
                .transformPreference(CardArtPlaceholderShownKey.self) { $0 = false }
            if artMissing {
                ZStack {
                    LinearGradient(colors: [Color(red: 0.20, green: 0.24, blue: 0.17), Color(red: 0.09, green: 0.10, blue: 0.08)],
                                   startPoint: .top, endPoint: .bottom)
                    Image(sign: "sparkle")
                        .font(.system(size: min(window.width, window.height) * 0.32, weight: .light))
                        .foregroundStyle(BrandTheme.brassGradient)
                        .opacity(0.7)
                }
                .allowsHitTesting(false)
            }
        }
        .clipped()
    }
}

/// The reference game's battlefield card outline: a rounded rectangle, or an arched top for a token.
struct ArenaTileShape: InsettableShape {
    var arched: Bool
    var corner: CGFloat
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard arched else { return Path(roundedRect: r, cornerRadius: max(0, corner - insetAmount)) }
        let shoulder = r.height * 0.34
        var path = Path()
        path.move(to: CGPoint(x: r.minX, y: r.maxY))
        path.addLine(to: CGPoint(x: r.minX, y: r.minY + shoulder))
        path.addQuadCurve(to: CGPoint(x: r.midX, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        path.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + shoulder), control: CGPoint(x: r.maxX, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        path.closeSubpath()
        return path
    }

    func inset(by amount: CGFloat) -> ArenaTileShape {
        var shape = self
        shape.insetAmount += amount
        return shape
    }
}

/// The loyalty and defense shield: a flat top with notched corners, straight sides, then a point.
struct ArenaShieldShape: Shape {
    func path(in rect: CGRect) -> Path {
        let notch = rect.width * 0.14
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + notch, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - notch, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + notch))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.55))
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY - rect.height * 0.12))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.55),
                          control: CGPoint(x: rect.minX, y: rect.maxY - rect.height * 0.12))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + notch))
        path.closeSubpath()
        return path
    }
}
