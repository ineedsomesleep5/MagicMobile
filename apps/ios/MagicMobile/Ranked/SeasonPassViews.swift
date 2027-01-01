import SwiftUI

/// The season pass made visible (Caleb, 2026-12-02: "where do the sleeves go and how do I edit them"): each reward as a
/// prize card above the track (Arena's mastery track), the track with a notch a game, the Collection where you equip what
/// you earned, a short ceremony the moment a reward is reached, and a deck's own sleeve and table. Rules: SeasonPass.
/// Web: SeasonPassViews.tsx and SleeveFace.tsx.

// MARK: - The sleeve

/// A season's card sleeve: an opaque cloth in the season's two shades with a quilted lattice, a double trim in its metal,
/// corner studs, MagicMobile's mark engraved in the middle and a sheen. Drawn in units of its own box, so it reads on a
/// library at 40 pt and in a ceremony at 150 pt. `moving` runs the slow sheen (menus only; the board keeps it still).
struct SleeveFace: View {
    let season: String
    var moving = false
    /// The living sleeve (75 XP): a second, slower light drifts through the cloth and the ring breathes; on the board too.
    var living = false
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.ambientResting) private var resting
    @ObservedObject private var heat = DeviceHeat.shared

    var body: some View {
        let palette = SeasonPass.palette(season)
        GeometryReader { geometry in
            let w = geometry.size.width, h = geometry.size.height
            let u = w / 100
            ZStack {
                RadialGradient(colors: [palette.mid, palette.deep], center: UnitPoint(x: 0.5, y: 0.45), startRadius: 0, endRadius: max(w, h) * 0.62)
                // The quilted lattice: light threads one way, dark the other.
                Canvas { context, size in
                    let step = 7.7 * u
                    var light = Path(), dark = Path()
                    var x = -size.height
                    while x < size.width + size.height {
                        light.move(to: CGPoint(x: x, y: size.height)); light.addLine(to: CGPoint(x: x + size.height, y: 0))
                        dark.move(to: CGPoint(x: x, y: 0)); dark.addLine(to: CGPoint(x: x + size.height, y: size.height))
                        x += step
                    }
                    context.stroke(light, with: .color(.white.opacity(0.06)), lineWidth: 0.7 * u)
                    context.stroke(dark, with: .color(.black.opacity(0.28)), lineWidth: 0.7 * u)
                }
                .opacity(0.5)
                // The ring the mark sits in.
                clocked { date in
                    let breathe = living ? Self.breath(date) : 0
                    ZStack {
                        Circle()
                            .fill(RadialGradient(colors: [palette.glow.opacity(0.32 + 0.18 * breathe), .clear], center: .center, startRadius: 0, endRadius: 33 * u))
                            .overlay(Circle().strokeBorder(palette.edge.opacity(0.55), lineWidth: max(0.5, u)))
                            .frame(width: 66 * u, height: 66 * u)
                            .shadow(color: palette.glow.opacity(0.25 + 0.25 * breathe), radius: 3 * u)
                        if living {
                            // The life in the cloth: a soft pool of the season's glow drifting corner to corner.
                            RadialGradient(colors: [palette.glow.opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: 40 * u)
                                .frame(width: 80 * u, height: 80 * u)
                                .offset(x: (-22 + 44 * breathe) * u, y: (34 - 68 * breathe) * u)
                                .blendMode(.screen)
                        }
                    }
                    .frame(width: w, height: h)
                }
                // The double trim.
                RoundedRectangle(cornerRadius: 4 * u, style: .continuous)
                    .strokeBorder(palette.edge, lineWidth: max(0.6, 1.3 * u))
                    .overlay(RoundedRectangle(cornerRadius: 3 * u, style: .continuous).inset(by: 2.6 * u)
                        .strokeBorder(palette.edge.opacity(0.7), lineWidth: max(0.4, 0.6 * u)))
                    .padding(4.5 * u)
                    .shadow(color: palette.glow.opacity(0.5), radius: 1.5 * u)
                // MagicMobile's mark, cast in the season's metal.
                Canvas { context, size in
                    let mark = CGRect(origin: .zero, size: size)
                    let shading = GraphicsContext.Shading.linearGradient(Gradient(colors: [Color(hex: 0xFFF6DC), palette.edge, palette.mid]),
                                                                         startPoint: CGPoint(x: mark.midX, y: mark.minY), endPoint: CGPoint(x: mark.midX, y: mark.maxY))
                    context.fill(BrandMarkPaths.cardFrame(in: mark), with: shading)
                    context.fill(BrandMarkPaths.sparkle(in: mark), with: shading)
                    context.fill(BrandMarkPaths.monogram(in: mark), with: shading)
                }
                .frame(width: 62 * u, height: 62 * u)
                .shadow(color: .black.opacity(0.75), radius: 1.2 * u, y: 0.6 * u)
                .shadow(color: palette.glow.opacity(0.5), radius: 3 * u)
                // Corner studs.
                ForEach(0..<4, id: \.self) { corner in
                    Circle().fill(palette.edge).frame(width: 3.6 * u, height: 3.6 * u)
                        .position(x: w * (corner % 2 == 0 ? 0.15 : 0.85), y: h * (corner < 2 ? 0.11 : 0.89))
                }
                // The sheen: a pale band across the cloth.
                clocked { date in
                    LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: .white.opacity(0.24), location: 0.45),
                                           .init(color: Color(red: 1, green: 0.94, blue: 0.78).opacity(0.08), location: 0.52), .init(color: .clear, location: 0.62)],
                                   startPoint: UnitPoint(x: 0, y: 0.2), endPoint: UnitPoint(x: 1, y: 0.8))
                        .frame(width: w * 2.6)
                        .offset(x: w * (0.9 - 1.8 * Self.sweep(date)))
                        .blendMode(.screen)
                }
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .accessibilityHidden(true)
    }

    /// The sleeve's motion on the shared ambient clock (thirty steps a second, fifteen while hot, still while the menus
    /// rest); nil when it doesn't move. A repeating SwiftUI animation here redrew at the screen's full 120 a second.
    private func clocked<Content: View>(@ViewBuilder _ content: @escaping (Date?) -> Content) -> some View {
        let animating = moving && !reduceMotion
        return TimelineView(AmbientTimelineSchedule(interval: heat.ambientInterval, paused: !animating || resting)) { timeline in
            content(animating ? timeline.date : nil)
        }
    }

    /// The sheen's sweep, 0 to 1 eased in and out over 6 s, then again from the start.
    static func sweep(_ date: Date?) -> Double {
        guard let date else { return 0 }
        return 0.5 - 0.5 * cos(.pi * AmbientTimelineSchedule.phase(at: date, period: 6))
    }

    /// The living sleeve's breath, 0 to 1 and back over 9 s.
    static func breath(_ date: Date?) -> Double {
        guard let date else { return 0 }
        return 0.5 - 0.5 * cos(2 * .pi * AmbientTimelineSchedule.phase(at: date, period: 9))
    }
}

/// A card in a season's sleeve, or our plain card back (brand-card-back) for none.
struct SleeveCard: View {
    let season: String?
    var width: CGFloat = 72
    var moving = true
    /// The living sleeve (75 XP): its light drifts and its mark breathes.
    var living = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.06, style: .continuous)
        Group {
            if let season { SleeveFace(season: season, moving: moving || living, living: living) } else { ArenaCardBack() }
        }
        .frame(width: width, height: width * 1.395)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.black.opacity(0.7), lineWidth: 1))
        .shadow(color: season.map { SeasonPass.palette($0).glow.opacity(0.4) } ?? .clear, radius: 9)
        .shadow(color: .black.opacity(0.6), radius: 8, y: 6)
    }
}

/// A commander's whole card with its foil running: rainbow, or gold for the gilded reward. The whole face, never the art
/// crop: a card-shaped frame would zoom into the crop, and into your own picture.
struct FoilCard: View {
    let commander: String?
    let gilded: Bool
    /// The gilded deck's gold edge.
    var gilt = false
    var width: CGFloat = 72
    @Environment(\.magicReduceMotion) private var reduceMotion

    private var bands: [Color] {
        gilded ? [Color(red: 1, green: 0.77, blue: 0.33).opacity(0.6), Color(red: 1, green: 0.96, blue: 0.81).opacity(0.75), Color(red: 0.84, green: 0.59, blue: 0.2).opacity(0.6)]
            : [Color(red: 1, green: 0.43, blue: 0.82).opacity(0.55), Color(red: 0.43, green: 0.92, blue: 1).opacity(0.6), Color(red: 1, green: 0.93, blue: 0.47).opacity(0.55)]
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.07, style: .continuous)
        // The card sized first and the sweep laid over it: the sweep is three cards wide, and as a ZStack sibling it made the
        // stack that wide, so the card filled it and only its middle showed (Caleb, 2026-12-02: "an issue with the card").
        NativeCardArtworkView(name: commander ?? "", variant: .board, contentMode: .fill) { _, _ in
            ArenaColorGlass(colors: [])
        }
        .frame(width: width, height: width * 1.395)
        .overlay {
            // The foil runs across and back every 6.4 s on the shared ambient clock (not a repeating animation at 120 a second).
            if reduceMotion { foil(0) } else { AmbientLoop(period: 6.4) { phase in foil(0.5 - 0.5 * cos(2 * .pi * phase)) } }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(gilded || gilt ? Color(hex: 0xE8B955) : Color.black.opacity(0.7), lineWidth: gilt ? 2.5 : gilded ? 2 : 1.5))
        .shadow(color: gilded || gilt ? Color(red: 0.98, green: 0.78, blue: 0.35).opacity(gilt ? 0.65 : 0.5) : .clear, radius: gilt ? 11 : 8)
        .shadow(color: .black.opacity(0.6), radius: 7, y: 5)
        .accessibilityHidden(true)
    }

    /// The foil band at `sweep`: 0 to the right of the card, 1 to the left.
    private func foil(_ sweep: Double) -> some View {
        LinearGradient(stops: [.init(color: .clear, location: 0.2), .init(color: bands[0], location: 0.35), .init(color: bands[1], location: 0.5),
                               .init(color: bands[2], location: 0.65), .init(color: .clear, location: 0.8)],
                       startPoint: UnitPoint(x: 0, y: 0.2), endPoint: UnitPoint(x: 1, y: 0.8))
            .frame(width: width * 3)
            .offset(x: width * (1 - 2 * sweep))
            .blendMode(.colorDodge)
            .opacity(0.75)
            .allowsHitTesting(false)
    }
}

/// The table worlds as a small fan (the third reward).
struct TablesFan: View {
    var width: CGFloat = 72

    var body: some View {
        let worlds = ArenaTableTheme.allCases.filter { $0 != .walnut }
        ZStack {
            ForEach(Array(worlds.enumerated()), id: \.element) { index, table in
                let offset = CGFloat(index) - CGFloat(worlds.count - 1) / 2
                TablePlate(table: table)
                    .frame(width: width, height: width * 0.62)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .shadow(color: .black.opacity(0.6), radius: 6, y: 4)
                    .rotationEffect(.degrees(Double(offset) * 9))
                    .offset(x: offset * width * 0.16, y: abs(offset) * 4)
            }
        }
        .frame(width: width * 1.5, height: width * 1.395)
        .accessibilityHidden(true)
    }
}

/// A table's plate as a picture, for choosing it.
struct TablePlate: View {
    let table: ArenaTableTheme

    var body: some View {
        Image(table.plate(landscape: true)).resizable().scaledToFill()
    }
}

/// One table's world as a tilted plate (the 20 and 35 XP rewards), as wide as a card stands tall.
struct TableCard: View {
    let table: ArenaTableTheme
    var width: CGFloat = 72

    var body: some View {
        TablePlate(table: table)
            .frame(width: width * 1.3, height: width * 0.81)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .shadow(color: .black.opacity(0.6), radius: 7, y: 5)
            .rotation3DEffect(.degrees(18), axis: (x: 1, y: 0, z: 0))
            .frame(width: width * 1.3, height: width * 1.395)
            .accessibilityHidden(true)
    }
}

/// The gilded deck (100 XP): your commander and two gold-edged cards behind it, the season's trophy at their foot.
struct GildedDeck: View {
    let commander: String?
    var width: CGFloat = 72

    var body: some View {
        ZStack {
            back(rotate: -11, x: -0.2)
            back(rotate: 9, x: 0.2)
            FoilCard(commander: commander, gilded: true, gilt: true, width: width)
            Image(sign: "trophy.fill")
                .font(.system(size: width * 0.3, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFFF1C4), Color(hex: 0xE8B955), Color(hex: 0x8A5A14)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.7), radius: 2, y: 1)
                .offset(y: width * 0.62)
        }
        .frame(width: width * 1.3, height: width * 1.395)
        .accessibilityHidden(true)
    }

    private func back(rotate: Double, x: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.06, style: .continuous)
        return ArenaCardBack()
            .frame(width: width * 0.9, height: width * 0.9 * 1.395)
            .colorMultiply(Color(red: 1, green: 0.85, blue: 0.6))
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color(hex: 0xE8B955), lineWidth: 1.5))
            .shadow(color: Color(red: 0.98, green: 0.78, blue: 0.35).opacity(0.35), radius: 6)
            .rotationEffect(.degrees(rotate))
            .offset(x: x * width, y: 4)
    }
}

private struct PrizeArt: View {
    let reward: SeasonPass.Reward
    let season: String
    let commander: String?
    let width: CGFloat

    var body: some View {
        switch reward {
        case .sleeve: SleeveCard(season: season, width: width)
        case .livingSleeve: SleeveCard(season: season, width: width, living: true)
        case .gilded: FoilCard(commander: commander, gilded: true, width: width)
        case .gildedDeck: GildedDeck(commander: commander, width: width)
        case .tables: TablesFan(width: width * 0.74)
        case .tableVolcano: TableCard(table: .volcano, width: width)
        case .tableUtopia: TableCard(table: .utopia, width: width)
        }
    }
}

/// A gold disc with a tick (earned) or a dark one with a padlock (still to reach), on a prize's corner.
private struct PrizeSeal: View {
    let earned: Bool

    var body: some View {
        ZStack {
            Circle().fill(earned ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFFE9A8), Color(hex: 0xD9A441)], startPoint: .top, endPoint: .bottom))
                                 : AnyShapeStyle(ArenaGlass.ground.opacity(0.9)))
            Image(sign: earned ? "checkmark" : "lock.fill")
                .font(.system(size: earned ? 12 : 11, weight: .heavy))
                .foregroundStyle(earned ? Color(hex: 0x2A1700) : ArenaMenuStyle.gold)
        }
        .frame(width: 26, height: 26)
        .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
        .accessibilityHidden(true)
    }
}

// MARK: - The pass on the Ranked hall

/// Seven prizes over a plain bar of XP: they stand evenly apart and the XP between two fills the gap between them; the ones
/// reached glow, the others say how much XP is left. On a phone the row scrolls, opened at the next prize. Collection opens
/// what you've earned.
struct SeasonPassTrack: View {
    let progress: SeasonPass.Progress
    let doubleWeekends: Bool
    let commander: String?
    let openCollection: () -> Void
    private static let card: CGFloat = 76
    private static let column: CGFloat = 116
    private typealias Step = (at: Int, reward: SeasonPass.Reward, title: String)

    var body: some View {
        let next = SeasonPass.nextReward(progress.points)
        VStack(alignment: .leading, spacing: 0) {
            heading(next)
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    VStack(spacing: 14) {
                        HStack(alignment: .bottom, spacing: 0) { ForEach(SeasonPass.rewards, id: \.at) { step in prize(step).id(step.reward) } }
                        track
                    }
                    .frame(width: Self.column * CGFloat(SeasonPass.rewards.count))
                    .padding(.top, 20).padding(.bottom, 6)
                }
                .scrollIndicators(.hidden).scrollClipDisabled()
                .scrollBounceBehavior(.basedOnSize)
                .onAppear { if let next { reader.scrollTo(next.reward, anchor: .center) } }
            }
            Button(String(localized: "Collection")) { GameAudio.shared.play(.uiOpen); openCollection() }
                .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
                .accessibilityIdentifier("ranked.hall.collection")
                .padding(.top, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Season pass, \(progress.points) XP"))
        .accessibilityIdentifier("ranked.hall.pass")
    }

    /// The pass and your XP, then what is next; a double weekend says so beside the number.
    private func heading(_ next: (reward: SeasonPass.Reward, title: String, left: Int)?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(String(localized: "Season pass")).font(ArenaMenuStyle.title(21)).foregroundStyle(ArenaMenuStyle.text).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                if doubleWeekends && SeasonPass.isWeekend(Date()) {
                    Text(String(localized: "2× XP")).font(ArenaMenuStyle.font(15, .bold)).foregroundStyle(ArenaMenuStyle.emberWord)
                        .accessibilityIdentifier("ranked.hall.pass.double")
                }
                (Text("\(progress.points)").font(ArenaMenuStyle.title(29)).foregroundColor(ArenaMenuStyle.text)
                 + Text(" XP").font(ArenaMenuStyle.font(15, .medium)).foregroundColor(ArenaMenuStyle.dim))
                    .accessibilityIdentifier("ranked.hall.pass.xp")
            }
            .lineLimit(1)
            Group {
                if let next {
                    Text(String(localized: "\(next.left) XP to ")) + Text(next.title).foregroundColor(ArenaMenuStyle.gold)
                } else {
                    Text(String(localized: "Every reward this season is yours"))
                }
            }
            .font(ArenaMenuStyle.font(15, .medium)).foregroundStyle(ArenaMenuStyle.dim)
        }
    }

    private func prize(_ step: Step) -> some View {
        let reached = progress.points >= step.at
        return Button { GameAudio.shared.play(.uiOpen); openCollection() } label: {
            VStack(spacing: 2) {
                PrizeArt(reward: step.reward, season: progress.season, commander: commander, width: Self.card)
                    .frame(height: Self.card * 1.395)
                    .overlay(alignment: .topTrailing) { PrizeSeal(earned: reached).offset(x: 6, y: -9) }
                    .shadow(color: reached ? ArenaMenuStyle.gold.opacity(0.5) : .clear, radius: 12)
                    .padding(.bottom, 8)
                Text(step.title).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(reached ? ArenaMenuStyle.gold : ArenaMenuStyle.text)
                Text(reached ? String(localized: "Earned") : String(localized: "\(step.at - progress.points) XP to go"))
                    .font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            .frame(width: Self.column)
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityLabel(reached ? String(localized: "\(step.title), earned") : String(localized: "\(step.title), at \(step.at) XP"))
        .accessibilityIdentifier("ranked.hall.pass.\(step.reward.rawValue)")
    }

    /// The XP as a plain bar, with a mark under each prize that turns gold once it is reached.
    private var track: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                PlainBar(share: SeasonPass.trackFill(progress.points))
                ForEach(Array(SeasonPass.rewards.enumerated()), id: \.element.at) { index, step in
                    let reached = progress.points >= step.at
                    Circle().fill(reached ? ArenaMenuStyle.gold : Color(red: 0.30, green: 0.30, blue: 0.33))
                        .overlay(Circle().strokeBorder(ArenaGlass.ground, lineWidth: 3))
                        .frame(width: 18, height: 18)
                        .position(x: geometry.size.width * CGFloat(SeasonPass.prizeSpot(index)), y: 9)
                }
            }
        }
        .frame(height: 18)
        .accessibilityHidden(true)
    }
}

// MARK: - Collection

/// The Collection: what the pass gave you and what you wear. Sleeves (one a season, or none) and their light, the
/// commander's finish, the deck's finish, and the table you play on in Quick Match and Ranked. Choices stay on this
/// phone. Opened from Ranked, Profile or a ceremony.
struct SeasonCollectionView: View {
    let progress: SeasonPass.Progress
    let commander: String?
    let back: () -> Void
    @AppStorage(ArenaTableDraw.pickKey) private var tablePick = ArenaTableDraw.random
    @State private var sleeveChoice = SeasonPass.sleeveChoice()
    @State private var gildedOn = MagicMobilePreferences.current.object(forKey: SeasonPass.gildedKey) as? Bool != false
    @State private var livingOn = MagicMobilePreferences.current.object(forKey: SeasonPass.livingKey) as? Bool != false
    @State private var gildedDeckOn = MagicMobilePreferences.current.object(forKey: SeasonPass.gildedDeckKey) as? Bool != false
    @Environment(\.verticalSizeClass) private var verticalSize

    private func owns(_ reward: SeasonPass.Reward) -> Bool { SeasonPass.owns(reward, progress) }
    /// The XP a reward still locks a choice at; nil once owned.
    private func lockedAt(_ reward: SeasonPass.Reward) -> Int? { owns(reward) ? nil : SeasonPass.rewardAt(reward) }

    var body: some View {
        let earned = SeasonPass.sleeves()
        let wearing = SeasonPass.chosenSleeve(earned, choice: sleeveChoice)
        let owned = SeasonPass.ownedTables(ArenaTableTheme.allCases.map(\.rawValue), progress: progress)
        let look = Look(sleeve: wearing, living: owns(.livingSleeve) && livingOn, gilded: owns(.gilded) && gildedOn,
                        gildedDeck: owns(.gildedDeck) && gildedDeckOn,
                        table: owned.contains(tablePick) ? ArenaTableTheme(rawValue: tablePick) : nil)
        let wide = verticalSize == .compact
        // Upright a look's own head names the page and leads back.
        TavernLobbyPage(title: wide || LookSkin.look == .today ? String(localized: "Collection") : "", backTitle: String(localized: "Ranked"), back: back,
                        showsBack: wide || LookSkin.look == .today, contentWidth: wide ? 920 : nil) {
            if wide {
                HStack(alignment: .top, spacing: 22) {
                    VStack(alignment: .leading, spacing: 26) { cards(earned: earned, look: look); tables(look, owned: owned) }
                    preview(look, wide: true).frame(width: 300)
                }
            } else {
                preview(look, wide: false)
                VStack(alignment: .leading, spacing: 26) { cards(earned: earned, look: look); tables(look, owned: owned) }.padding(.top, 10)
            }
        }
        .accessibilityIdentifier("collection")
    }

    private struct Look { let sleeve: String?; let living: Bool; let gilded: Bool; let gildedDeck: Bool; let table: ArenaTableTheme? }

    @ViewBuilder
    private func cards(earned: [String], look: Look) -> some View {
        section(String(localized: "Sleeves")) {
            CollectionItem(title: String(localized: "No sleeve"), on: look.sleeve == nil, id: "collection.sleeve.none") { wear("off") } art: {
                SleeveCard(season: nil, width: 76)
            }
            ForEach(earned, id: \.self) { season in
                CollectionItem(title: SeasonPass.sleeveName(season), on: look.sleeve == season, id: "collection.sleeve.\(season)") { wear(season) } art: {
                    SleeveCard(season: season, width: 76, living: look.living)
                }
            }
            if !earned.contains(progress.season) {
                CollectionItem(title: SeasonPass.sleeveName(progress.season), on: false, locked: true,
                               note: String(localized: "At \(SeasonPass.rewardAt(.sleeve)) XP"), id: "collection.sleeve.locked") {} art: {
                    SleeveCard(season: progress.season, width: 76, moving: false)
                }
            }
        }
        section(String(localized: "Sleeve light")) {
            CollectionItem(title: String(localized: "Still"), on: !look.living, id: "collection.living.off") { set(SeasonPass.livingKey, false) { livingOn = $0 } } art: {
                SleeveCard(season: look.sleeve ?? progress.season, width: 76, moving: false)
            }
            CollectionItem(title: String(localized: "Living"), on: look.living, locked: lockedAt(.livingSleeve) != nil,
                           note: lockedAt(.livingSleeve).map { String(localized: "At \($0) XP") }, id: "collection.living.on") {
                set(SeasonPass.livingKey, true) { livingOn = $0 }
            } art: {
                SleeveCard(season: look.sleeve ?? progress.season, width: 76, living: owns(.livingSleeve))
            }
        }
        section(String(localized: "Commander finish")) {
            CollectionItem(title: String(localized: "Foil"), on: !look.gilded, id: "collection.finish.foil") { set(SeasonPass.gildedKey, false) { gildedOn = $0 } } art: {
                FoilCard(commander: commander, gilded: false, width: 76)
            }
            CollectionItem(title: String(localized: "Gilded foil"), on: look.gilded, locked: lockedAt(.gilded) != nil,
                           note: lockedAt(.gilded).map { String(localized: "At \($0) XP") }, id: "collection.finish.gilded") {
                set(SeasonPass.gildedKey, true) { gildedOn = $0 }
            } art: {
                FoilCard(commander: commander, gilded: true, width: 76)
            }
        }
        section(String(localized: "Deck finish")) {
            CollectionItem(title: String(localized: "Plain"), on: !look.gildedDeck, id: "collection.deck.plain") { set(SeasonPass.gildedDeckKey, false) { gildedDeckOn = $0 } } art: {
                FoilCard(commander: commander, gilded: false, width: 76).frame(width: 76 * 1.3)
            }
            CollectionItem(title: String(localized: "Gilded deck"), on: look.gildedDeck, locked: lockedAt(.gildedDeck) != nil,
                           note: lockedAt(.gildedDeck).map { String(localized: "At \($0) XP") }, id: "collection.deck.gilded") {
                set(SeasonPass.gildedDeckKey, true) { gildedDeckOn = $0 }
            } art: {
                GildedDeck(commander: commander, width: 76)
            }
        }
    }

    private func tables(_ look: Look, owned: [String]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            PassHeading(text: String(localized: "Table"))
            TableChoices(options: ([ArenaTableDraw.random] + ArenaTableTheme.allCases.map(\.rawValue)).map(Optional.some),
                         selection: look.table?.rawValue ?? ArenaTableDraw.random,
                         lockedAt: { option in
                             guard let option, option != ArenaTableDraw.random, !owned.contains(option) else { return nil }
                             return SeasonPass.tableUnlockAt(option)
                         }, idPrefix: "collection.table") { tablePick = $0 ?? ArenaTableDraw.random }
        }
    }

    private func section<Items: View>(_ title: String, @ViewBuilder items: () -> Items) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            PassHeading(text: title)
            ScrollView(.horizontal) { HStack(alignment: .top, spacing: 18) { items() }.padding(.vertical, 6) }
                .scrollIndicators(.hidden).scrollClipDisabled()
        }
    }

    /// What you wear, on your table and the table's name under it: the sleeved library beside your commander's finish. Upright
    /// the table runs to the page's edges and sinks into it.
    private func preview(_ look: Look, wide: Bool) -> some View {
        let table = look.table?.title ?? String(localized: "Random table"), sleeve = look.sleeve.map(SeasonPass.sleeveName) ?? String(localized: "No sleeve")
        let finish = look.gildedDeck ? String(localized: "Gilded deck") : look.gilded ? String(localized: "Gilded foil") : String(localized: "Foil")
        return VStack(spacing: wide ? 10 : 0) {
            LookStage(table: look.table ?? .walnut, sleeve: look.sleeve, living: look.living, commander: commander,
                      gilded: look.gilded, gilt: look.gildedDeck,
                      finishTitle: finish, card: wide ? 92 : 112, bleeds: !wide)
                .padding(.horizontal, wide ? 0 : -16)
            Text(table).font(ArenaMenuStyle.title(17)).foregroundStyle(ArenaMenuStyle.gold)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([String(localized: "Wearing"), sleeve, finish, table].joined(separator: ", "))
    }

    private func wear(_ value: String) {
        GameAudio.shared.play(.uiTap)
        sleeveChoice = value
        SeasonPass.setSleeveChoice(value)
    }
    private func set(_ key: String, _ on: Bool, _ state: (Bool) -> Void) {
        GameAudio.shared.play(.uiTap)
        state(on)
        MagicMobilePreferences.current.set(on, forKey: key)
    }
}

/// A heading over a row of things to wear.
private struct PassHeading: View {
    let text: String

    var body: some View {
        Text(text).font(ArenaMenuStyle.title(20)).foregroundStyle(ArenaMenuStyle.text).accessibilityAddTraits(.isHeader)
    }
}

/// A sleeve beside a commander on a table's plate.
private struct LookStage: View {
    let table: ArenaTableTheme
    let sleeve: String?
    var living = false
    let commander: String?
    let gilded: Bool
    var gilt = false
    let finishTitle: String
    let card: CGFloat
    /// The table runs to the page's edges and sinks into the ground, rather than standing as a picture of its own.
    var bleeds = false

    var body: some View {
        HStack(alignment: .top, spacing: card * 0.3) {
            labelled(sleeve.map(SeasonPass.sleeveName) ?? String(localized: "No sleeve")) { SleeveCard(season: sleeve, width: card, living: living) }
            labelled(finishTitle) { FoilCard(commander: commander, gilded: gilded, gilt: gilt, width: card) }
        }
        .padding(.vertical, bleeds ? 30 : 20)
        .frame(maxWidth: .infinity)
        .background {
            // In a new look the cards stand on its own page.
            if LookSkin.look == .today { TablePlate(table: table).overlay {
                if bleeds {
                    LinearGradient(stops: [.init(color: ArenaGlass.ground, location: 0), .init(color: ArenaGlass.ground.opacity(0.15), location: 0.3),
                                           .init(color: ArenaGlass.ground.opacity(0.35), location: 0.62), .init(color: ArenaGlass.ground, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                } else { LookSkin.current.light ? ArenaGlass.ground.opacity(0.6) : Color.black.opacity(0.3) }
            } }
        }
        .clipShape(RoundedRectangle(cornerRadius: bleeds ? 0 : 16, style: .continuous))
    }

    private func labelled<Art: View>(_ text: String, @ViewBuilder art: () -> Art) -> some View {
        VStack(spacing: 10) {
            art()
            Text(text).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.text)
                .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8).shadow(color: ArenaMenuStyle.shade, radius: 3).frame(width: card * 1.2)
        }
    }
}

/// The short lit bar under what is chosen.
private struct ChosenBar: View {
    let on: Bool

    var body: some View {
        Capsule().fill(on ? ArenaMenuStyle.emberWord : .clear).frame(width: 30, height: 3).shadow(color: on ? ArenaMenuStyle.ember : .clear, radius: 5)
            .accessibilityHidden(true)
    }
}

/// One thing you can wear: its picture over its name, lit over a short bar when worn, dimmed with a padlock until earned.
private struct CollectionItem<Art: View>: View {
    let title: String
    let on: Bool
    var locked = false
    var note: String? = nil
    let id: String
    let choose: () -> Void
    @ViewBuilder let art: () -> Art

    var body: some View {
        let worn = on && !locked
        Button(action: choose) {
            VStack(spacing: 5) {
                art()
                    .brightness(locked ? -0.15 : 0)
                    .shadow(color: worn ? ArenaMenuStyle.ember.opacity(0.55) : .clear, radius: 12)
                    .overlay(alignment: .topTrailing) { if locked { PrizeSeal(earned: false).offset(x: 6, y: -6) } }
                    .padding(.bottom, 6)
                Text(title).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(worn ? ArenaMenuStyle.bright : locked ? ArenaMenuStyle.dim : ArenaMenuStyle.text)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 108)
                if let note { Text(note).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim) } else { ChosenBar(on: worn) }
            }
            .frame(minWidth: 76)
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .disabled(locked)
        .accessibilityLabel(title)
        .accessibilityValue(worn ? String(localized: "Wearing") : note ?? "")
        .accessibilityAddTraits(worn ? [.isSelected] : [])
        .accessibilityIdentifier(id)
    }
}

/// The tables to choose from as plates: Default (★, follow the Collection) when offered, Random (?), and each world.
private struct TableChoices: View {
    let options: [String?]
    let selection: String?
    /// The XP an option still unlocks at; nil when it's yours to pick.
    let lockedAt: (String?) -> Int?
    let idPrefix: String
    let choose: (String?) -> Void

    private func isOn(_ option: String?) -> Bool {
        guard lockedAt(option) == nil else { return false }
        if option == selection { return true }
        // A pick that names no table (the Collection's "random") lights Random.
        return option == ArenaTableDraw.random && !options.contains(nil) && ArenaTableTheme(rawValue: selection ?? "") == nil
    }

    var body: some View {
        ScrollView(.horizontal) { HStack(alignment: .top, spacing: 14) { ForEach(options, id: \.self) { choice($0) } }.padding(.vertical, 4) }
            .scrollIndicators(.hidden).scrollClipDisabled()
    }

    private func choice(_ option: String?) -> some View {
        let table = option.flatMap(ArenaTableTheme.init(rawValue:)), on = isOn(option), lock = lockedAt(option)
        return Button { GameAudio.shared.play(.uiTap); choose(option) } label: {
            VStack(spacing: 5) {
                plate(table, mark: option == nil ? "★" : "?")
                    .frame(width: 140, height: 82)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .brightness(lock != nil ? -0.25 : 0)
                    .shadow(color: on ? ArenaMenuStyle.ember.opacity(0.55) : .clear, radius: 12)
                    .overlay(alignment: .topTrailing) { if lock != nil { PrizeSeal(earned: false).offset(x: 6, y: -6) } }
                    .padding(.bottom, 6)
                Text(option == nil ? String(localized: "Default") : table?.title ?? String(localized: "Random"))
                    .font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(on ? ArenaMenuStyle.bright : lock != nil ? ArenaMenuStyle.dim : ArenaMenuStyle.text)
                if let lock { Text(String(localized: "At \(lock) XP")).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim) }
                else { ChosenBar(on: on) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .disabled(lock != nil)
        .accessibilityLabel(option == nil ? String(localized: "Default table") : table?.title ?? String(localized: "Random table"))
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityIdentifier("\(idPrefix).\(option ?? "default")")
    }

    @ViewBuilder private func plate(_ table: ArenaTableTheme?, mark: String) -> some View {
        if let table { TablePlate(table: table) } else {
            ArenaMenuStyle.veil(0.07).overlay { Text(mark).font(ArenaMenuStyle.title(32)).foregroundStyle(ArenaMenuStyle.gold) }
        }
    }
}

// MARK: - The ceremony

/// A reward reached: the prize turns in on its own light, its name, and where it shows.
struct PassCeremony: View {
    let reward: SeasonPass.Reward
    let season: String
    let commander: String?
    let close: () -> Void
    let openCollection: () -> Void
    @State private var shown = false
    @Environment(\.magicReduceMotion) private var reduceMotion
    /// Compact height: the phone held sideways.
    @Environment(\.verticalSizeClass) private var verticalSize

    var body: some View {
        let title = reward == .sleeve ? SeasonPass.sleeveName(season) : SeasonPass.title(reward)
        let note = switch reward {
        case .sleeve: String(localized: "Your library wears it in every game.")
        case .tableVolcano, .tableUtopia: String(localized: "Pick it in Quick Match and Ranked.")
        case .gilded: String(localized: "Your commander's foil turns to gold.")
        case .tables: String(localized: "Pick any table in Quick Match and Ranked.")
        case .livingSleeve: String(localized: "Your sleeve's light now moves.")
        case .gildedDeck: String(localized: "Gold on every card you play, and the season's trophy on your profile.")
        }
        Group {
            if LookSkin.look == .today {
                ZStack {
                    ArenaGlass.ground.opacity(0.95).ignoresSafeArea()
                    RadialGradient(colors: [ArenaMenuStyle.gold.opacity(0.32), Color(red: 1, green: 0.5, blue: 0.2).opacity(0.08), .clear],
                                   center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: 360)
                        .ignoresSafeArea()
                        .opacity(shown ? 1 : 0)
                    VStack(spacing: 8) {
                        Text(String(localized: "Season pass reward")).font(ArenaMenuStyle.font(16, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
                        prize(width: verticalSize == .compact ? 104 : 170).padding(.vertical, 18)
                        words(title, note: note)
                        choices.frame(maxWidth: 440).frame(height: 54).padding(.top, 22)
                    }
                    .padding(24)
                }
            } else {
                // The card's corners stay inside the ring.
                LookMomentStage(kind: .rise, tint: ArenaMenuStyle.gold, landed: shown, title: String(localized: "Season pass reward")) {
                    prize(width: 146)
                } words: { _ in words(title, note: note) } foot: { choices }
            }
        }
        .onAppear {
            GameAudio.shared.play(.victory)
            withAnimation(reduceMotion ? nil : .spring(response: 0.8, dampingFraction: 0.62).delay(0.12)) { shown = true }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("pass.ceremony")
    }

    private func prize(width: CGFloat) -> some View {
        PrizeArt(reward: reward, season: season, commander: commander, width: width)
            .scaleEffect(shown ? 1 : 0.6)
            .rotation3DEffect(.degrees(shown ? 0 : 70), axis: (x: 0, y: 1, z: 0))
            .opacity(shown ? 1 : 0)
    }

    private func words(_ title: String, note: String) -> some View {
        VStack(spacing: 8) {
            Text(title).font(ArenaMenuStyle.title(36)).foregroundStyle(ArenaMenuStyle.text)
                .shadow(color: Color(red: 0.98, green: 0.78, blue: 0.35).opacity(LookSkin.look == .today ? 0.45 : 0), radius: 12)
                .multilineTextAlignment(.center).lookArrive(2, onPage: false)
            Text(note).font(ArenaMenuStyle.font(16, .medium)).foregroundStyle(ArenaMenuStyle.dim).multilineTextAlignment(.center)
        }
    }

    private var choices: some View {
        HStack(spacing: 12) {
            Button(String(localized: "Continue")) { close() }
                .buttonStyle(ArenaPlayButtonStyle(cancel: true, fontSize: 17)).frame(maxWidth: 148)
                .accessibilityIdentifier("pass.ceremony.close")
            Button(String(localized: "Open Collection")) { close(); openCollection() }
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 19))
                .accessibilityIdentifier("pass.ceremony.collection")
        }
    }
}

// MARK: - A deck's own look

/// A deck's own sleeve and table, from its deck box (Caleb, 2026-12-02: "edit your sleeve and mat in the deck tab"):
/// each "Default" to follow the Collection. Saved at once (DeckLooks); games with this deck wear them.
struct DeckLookSheet: View {
    let deckID: String
    let deckName: String
    let commander: String?
    let progress: SeasonPass.Progress
    let close: () -> Void
    @State private var look = DeckLooks.Look()

    var body: some View {
        let looks = DeckLooks()
        let earned = SeasonPass.sleeves()
        let collection = SeasonPass.sleeveChoice()
        let wearing = looks.sleeve(deckID: deckID, earned: earned, collectionChoice: collection)
        let owned = SeasonPass.ownedTables(ArenaTableTheme.allCases.map(\.rawValue), progress: progress)
        let shownTable = look.table.flatMap { owned.contains($0) ? ArenaTableTheme(rawValue: $0) : nil } ?? .walnut
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                Text(deckName).font(ArenaMenuStyle.title(27)).foregroundStyle(ArenaMenuStyle.text).lineLimit(2).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                ArenaCloseButton(identifier: "decklook.close", action: close)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    LookStage(table: shownTable, sleeve: wearing, commander: commander, gilded: false, finishTitle: String(localized: "Commander"), card: 96)
                    PassHeading(text: String(localized: "Sleeve")).padding(.top, 14)
                    ScrollView(.horizontal) { sleeveItems(earned: earned, collection: collection) }
                        .scrollIndicators(.hidden).scrollClipDisabled()
                    PassHeading(text: String(localized: "Table")).padding(.top, 14)
                    TableChoices(options: [nil, ArenaTableDraw.random] + ArenaTableTheme.allCases.map(\.rawValue), selection: look.table,
                                 lockedAt: { option in
                                     guard let option else { return nil }
                                     if option == ArenaTableDraw.random { return owned.isEmpty ? SeasonPass.rewardAt(.tableVolcano) : nil }
                                     return owned.contains(option) ? nil : SeasonPass.tableUnlockAt(option)
                                 }, idPrefix: "decklook.table") { table in change(table: .some(table)) }
                }
                .padding(.horizontal, 20).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .mask(ArenaScrollFade(depth: 24))
            // To the sheet's edges with its margin inside, so a row that runs on is never cut at the margin.
            .padding(.horizontal, -20)
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The decks stand behind it, blurred and dark, with no box round it (`arenaPanel`); a tap beside it closes it.
        .background {
            PageVeil(haze: 0.5).ignoresSafeArea()
                .onTapGesture(perform: close).accessibilityHidden(true)
        }
        .onAppear { look = looks.get(deckID) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "\(deckName): sleeve and table"))
        .accessibilityIdentifier("decklook")
    }

    private func sleeveItems(earned: [String], collection: String?) -> some View {
        HStack(alignment: .top, spacing: 18) {
            sleeveItem(nil, String(localized: "Default"), face: SeasonPass.chosenSleeve(earned, choice: collection))
            sleeveItem("off", String(localized: "No sleeve"), face: nil)
            ForEach(earned, id: \.self) { season in sleeveItem(season, SeasonPass.sleeveName(season), face: season) }
            if !earned.contains(progress.season) {
                CollectionItem(title: SeasonPass.sleeveName(progress.season), on: false, locked: true,
                               note: String(localized: "At \(SeasonPass.rewardAt(.sleeve)) XP"), id: "decklook.sleeve.locked") {} art: {
                    SleeveCard(season: progress.season, width: 76, moving: false)
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func sleeveItem(_ value: String?, _ title: String, face: String?) -> some View {
        CollectionItem(title: title, on: look.sleeve == value, id: "decklook.sleeve.\(value ?? "default")") { change(sleeve: .some(value)) } art: {
            SleeveCard(season: face, width: 76, moving: false)
        }
    }

    private func change(sleeve: String?? = .none, table: String?? = .none) {
        GameAudio.shared.play(.uiTap)
        let looks = DeckLooks()
        looks.set(deckID, sleeve: sleeve, table: table)
        look = looks.get(deckID)
    }
}

// MARK: - A game's XP

/// The XP a game earned, on its result (Caleb, 2026-12-03: "make sure the XP actually gains something"; web GameResult
/// PassGain): the number, doubled on a weekend, and the pass's bar filling from before to after toward the reward it
/// names (its ceremony waits in the menus).
struct SeasonPassGain: View {
    let gain: SeasonPass.Gain
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var filled = false
    @State private var popped = false

    private var line: Text {
        if let reached = gain.reached {
            return Text(String(localized: "Unlocked: ")) + Text(reached.title).foregroundColor(ArenaMenuStyle.gold)
        }
        if let next = SeasonPass.nextReward(gain.after) {
            return Text(String(localized: "\(next.left) XP to ")) + Text(next.title).foregroundColor(ArenaMenuStyle.gold)
        }
        return Text(String(localized: "Every reward is yours"))
    }

    var body: some View {
        HStack(spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(verbatim: "+\(gain.gained)").font(ArenaMenuStyle.title(32)).monospacedDigit()
                Text(verbatim: "XP").font(ArenaMenuStyle.font(15, .semibold))
            }
            .foregroundStyle(ArenaMenuStyle.gold)
            .shadow(color: Color(red: 1, green: 0.78, blue: 0.35).opacity(0.6), radius: 10)
            .scaleEffect(popped || reduceMotion ? 1 : 0.4)
            .opacity(popped || reduceMotion ? 1 : 0)
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    line.font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if gain.doubled { Text(verbatim: "2×").font(ArenaMenuStyle.font(14, .bold)).foregroundStyle(ArenaMenuStyle.emberWord) }
                }
                if let span = gain.span {
                    GeometryReader { proxy in
                        let width = { (points: Int) in
                            proxy.size.width * min(1, max(0, CGFloat(points - span.from) / CGFloat(max(1, span.to - span.from))))
                        }
                        if LookSkin.look == .today {
                            ZStack(alignment: .leading) {
                                Capsule().fill(ArenaMenuStyle.veil(0.12))
                                Capsule().fill(ArenaMenuStyle.gold).frame(width: width(filled ? gain.after : gain.before))
                            }
                        } else { LookBar(share: width(filled ? gain.after : gain.before) / max(1, proxy.size.width), tint: ArenaMenuStyle.gold) }
                    }
                    .frame(height: LookSkin.look == .today ? 6 : 12)
                    .accessibilityHidden(true)
                }
            }
            .frame(minWidth: 180)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "\(gain.gained) XP earned"))
        .accessibilityIdentifier("board.result.xp")
        .task {
            guard !reduceMotion else { filled = true; return }
            withAnimation(.spring(response: 0.7, dampingFraction: 0.55).delay(0.2)) { popped = true }
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 1.1)) { filled = true }
        }
    }
}
