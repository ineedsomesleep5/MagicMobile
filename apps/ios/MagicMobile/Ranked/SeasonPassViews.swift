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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sweep = false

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
                Circle()
                    .fill(RadialGradient(colors: [palette.glow.opacity(0.32), .clear], center: .center, startRadius: 0, endRadius: 33 * u))
                    .overlay(Circle().strokeBorder(palette.edge.opacity(0.55), lineWidth: max(0.5, u)))
                    .frame(width: 66 * u, height: 66 * u)
                    .shadow(color: palette.glow.opacity(0.25), radius: 3 * u)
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
                LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: .white.opacity(0.24), location: 0.45),
                                       .init(color: Color(red: 1, green: 0.94, blue: 0.78).opacity(0.08), location: 0.52), .init(color: .clear, location: 0.62)],
                               startPoint: UnitPoint(x: 0, y: 0.2), endPoint: UnitPoint(x: 1, y: 0.8))
                    .frame(width: w * 2.6)
                    .offset(x: w * (sweep ? -0.9 : 0.9))
                    .blendMode(.screen)
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .onAppear {
            guard moving, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 6).repeatForever(autoreverses: false)) { sweep = true }
        }
        .accessibilityHidden(true)
    }
}

/// A card in a season's sleeve, or the plain Magic back for none.
struct SleeveCard: View {
    let season: String?
    var width: CGFloat = 72
    var moving = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.06, style: .continuous)
        Group {
            if let season { SleeveFace(season: season, moving: moving) } else { ArenaCardBack() }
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
    var width: CGFloat = 72
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sweep = false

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
            LinearGradient(stops: [.init(color: .clear, location: 0.2), .init(color: bands[0], location: 0.35), .init(color: bands[1], location: 0.5),
                                   .init(color: bands[2], location: 0.65), .init(color: .clear, location: 0.8)],
                           startPoint: UnitPoint(x: 0, y: 0.2), endPoint: UnitPoint(x: 1, y: 0.8))
                .frame(width: width * 3)
                .offset(x: width * (sweep ? -1 : 1))
                .blendMode(.colorDodge)
                .opacity(0.75)
                .allowsHitTesting(false)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(gilded ? Color(hex: 0xE8B955) : Color.black.opacity(0.7), lineWidth: gilded ? 2 : 1.5))
        .shadow(color: gilded ? Color(red: 0.98, green: 0.78, blue: 0.35).opacity(0.5) : .clear, radius: 8)
        .shadow(color: .black.opacity(0.6), radius: 7, y: 5)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { sweep = true }
        }
        .accessibilityHidden(true)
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
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(ArenaMenuStyle.gold.opacity(0.7), lineWidth: 1.5))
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

private struct PrizeArt: View {
    let reward: SeasonPass.Reward
    let season: String
    let commander: String?
    let width: CGFloat

    var body: some View {
        switch reward {
        case .sleeve: SleeveCard(season: season, width: width)
        case .gilded: FoilCard(commander: commander, gilded: true, width: width)
        case .tables: TablesFan(width: width)
        }
    }
}

/// A gold disc with a tick (earned) or a dark one with a padlock (still to reach), on a prize's corner.
private struct PrizeSeal: View {
    let earned: Bool

    var body: some View {
        ZStack {
            Circle().fill(earned ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFFE9A8), Color(hex: 0xD9A441)], startPoint: .top, endPoint: .bottom))
                                 : AnyShapeStyle(Color(red: 0.04, green: 0.035, blue: 0.05).opacity(0.85)))
            Image(systemName: earned ? "checkmark" : "lock.fill")
                .font(.system(size: earned ? 12 : 11, weight: .heavy))
                .foregroundStyle(earned ? Color(hex: 0x2A1700) : ArenaMenuStyle.gold)
        }
        .frame(width: 26, height: 26)
        .overlay(Circle().strokeBorder(ArenaMenuStyle.gold.opacity(earned ? 0 : 0.45), lineWidth: 1))
        .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
        .accessibilityHidden(true)
    }
}

// MARK: - The pass on the Ranked hall

/// Three prize cards over a gold track with a notch a game; reached prizes glow, the next one says how many games are
/// left. Collection opens what you've earned.
struct SeasonPassTrack: View {
    let progress: SeasonPass.Progress
    let doubleWeekends: Bool
    let commander: String?
    let openCollection: () -> Void
    private static let card: CGFloat = 76

    var body: some View {
        let shown = min(progress.points, SeasonPass.length)
        let next = SeasonPass.nextReward(progress.points)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    ArenaCaps(text: String(localized: "Season pass"))
                    Group {
                        if let next {
                            Text(next.left == 1 ? String(localized: "1 game to ") : String(localized: "\(next.left) games to "))
                                + Text(next.title).foregroundColor(ArenaMenuStyle.gold).bold()
                        } else {
                            Text(String(localized: "Every reward this season is yours"))
                        }
                    }
                    .font(ArenaMenuStyle.title(15, .semibold)).foregroundStyle(ArenaMenuStyle.text)
                    .lineLimit(2).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                if doubleWeekends && SeasonPass.isWeekend(Date()) {
                    Text(String(localized: "2× weekend"))
                        .font(ArenaMenuStyle.font(11, .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(LinearGradient(colors: [Color(hex: 0xFFB24A), Color(hex: 0xE0601C)], startPoint: .top, endPoint: .bottom), in: Capsule())
                        .fixedSize()
                }
                (Text("\(shown)").font(.system(size: 26, weight: .bold, design: .serif)).foregroundColor(ArenaMenuStyle.text)
                 + Text("/\(SeasonPass.length)").font(.system(size: 13, weight: .medium, design: .serif)).foregroundColor(ArenaMenuStyle.dim))
                    .fixedSize()
            }
            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .bottomLeading) {
                    ForEach(SeasonPass.rewards, id: \.at) { step in
                        let reached = progress.points >= step.at
                        let isNext = next?.reward == step.reward
                        let itemWidth = step.reward == .tables ? Self.card * 1.5 : max(Self.card, 92)
                        // The last prize sits inside the end of the track, the others centred over their notch.
                        let centre = min(width - itemWidth / 2, max(itemWidth / 2, width * CGFloat(step.at) / CGFloat(SeasonPass.length)))
                        Button { GameAudio.shared.play(.uiOpen); openCollection() } label: {
                            VStack(spacing: 5) {
                                PrizeArt(reward: step.reward, season: progress.season, commander: commander, width: Self.card)
                                    .overlay(alignment: .topTrailing) { PrizeSeal(earned: reached).offset(x: step.reward == .tables ? -6 : 9, y: -9) }
                                    .shadow(color: reached ? ArenaMenuStyle.gold.opacity(0.5) : .clear, radius: 12)
                                    .background(alignment: .bottom) {
                                        Ellipse().fill(RadialGradient(colors: [ArenaMenuStyle.gold.opacity(isNext ? 0.32 : 0.16), .clear],
                                                                      center: .center, startRadius: 0, endRadius: Self.card * 0.8))
                                            .frame(width: Self.card * 1.7, height: 40).offset(y: 18)
                                    }
                                Text(step.title).font(ArenaMenuStyle.font(12, .bold)).lineLimit(1).fixedSize()
                                    .foregroundStyle(reached ? ArenaMenuStyle.gold : ArenaMenuStyle.text)
                                    .padding(.top, 4)
                                Text(reached ? String(localized: "Earned")
                                     : step.at - progress.points == 1 ? String(localized: "1 game") : String(localized: "\(step.at - progress.points) games"))
                                    .font(ArenaMenuStyle.font(10.5, .bold))
                                    .foregroundStyle(reached ? Color(hex: 0x2A1700) : ArenaMenuStyle.dim)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Capsule().fill(reached ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFFE08F), Color(hex: 0xD9A441)], startPoint: .top, endPoint: .bottom))
                                                                       : AnyShapeStyle(Color.black.opacity(0.45))))
                                    .overlay(Capsule().strokeBorder(Color(red: 1, green: 0.89, blue: 0.67).opacity(reached ? 0 : 0.14), lineWidth: 1))
                            }
                            .frame(width: itemWidth)
                        }
                        .buttonStyle(BrandPressStyle())
                        .offset(x: centre - itemWidth / 2)
                        .accessibilityLabel(reached ? String(localized: "\(step.title), earned") : String(localized: "\(step.title), at \(step.at) games"))
                        .accessibilityIdentifier("ranked.hall.pass.\(step.reward.rawValue)")
                    }
                }
                .frame(width: width, height: geometry.size.height, alignment: .bottomLeading)
            }
            .frame(height: Self.card * 1.395 + 66)
            .padding(.top, 16)
            track(shown: shown)
                .padding(.top, 16).padding(.horizontal, 4)
            HStack {
                Spacer()
                Button(String(localized: "Collection")) { GameAudio.shared.play(.uiOpen); openCollection() }
                    .buttonStyle(ArenaPillButtonStyle())
                    .accessibilityIdentifier("ranked.hall.collection")
            }
            .padding(.top, 4)
        }
        .arenaCard(padding: 16, cornerRadius: 14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Season pass, \(shown) of \(SeasonPass.length) games"))
        .accessibilityIdentifier("ranked.hall.pass")
    }

    /// The track: a dark groove, the gold fill with a bead where you stand, a notch a game and a diamond at each reward.
    private func track(shown: Int) -> some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let fill = width * CGFloat(shown) / CGFloat(SeasonPass.length)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.07)).frame(height: 12)
                    .overlay(Capsule().stroke(Color.black.opacity(0.6), lineWidth: 1))
                Capsule().fill(LinearGradient(colors: [Color(hex: 0xBA7A1F), Color(hex: 0xF5C45C), Color(hex: 0xFFE8A6)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(12, fill), height: 12)
                    .shadow(color: ArenaMenuStyle.gold.opacity(0.55), radius: 5)
                    .opacity(shown > 0 ? 1 : 0)
                Canvas { context, size in
                    for game in 1..<SeasonPass.length {
                        let x = size.width * CGFloat(game) / CGFloat(SeasonPass.length)
                        context.fill(Path(CGRect(x: x - 0.5, y: 2, width: 1, height: size.height - 4)),
                                     with: .color(game < shown ? Color(red: 0.31, green: 0.16, blue: 0).opacity(0.35) : .white.opacity(0.08)))
                    }
                }
                .frame(height: 12)
                Circle().fill(Color(hex: 0xFFF3CF)).frame(width: 16, height: 16)
                    .overlay(Circle().strokeBorder(Color(hex: 0xD9A441), lineWidth: 2))
                    .shadow(color: ArenaMenuStyle.gold.opacity(0.9), radius: 6)
                    .position(x: max(8, fill), y: 6)
                    .opacity(shown > 0 && shown < SeasonPass.length ? 1 : 0)
                ForEach(SeasonPass.rewards, id: \.at) { step in
                    let reached = progress.points >= step.at
                    ZStack {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(reached ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFFE08F), Color(hex: 0xD9A441)], startPoint: .top, endPoint: .bottom))
                                          : AnyShapeStyle(Color(red: 0.11, green: 0.1, blue: 0.12)))
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(reached ? Color(hex: 0xFFE8A6) : ArenaMenuStyle.gold.opacity(0.4), lineWidth: 1.5))
                            .frame(width: 24, height: 24).rotationEffect(.degrees(45))
                            .shadow(color: reached ? ArenaMenuStyle.gold.opacity(0.8) : .clear, radius: 5)
                        Text(reached ? "✓" : "\(step.at)").font(ArenaMenuStyle.font(9.5, .heavy))
                            .foregroundStyle(reached ? Color(hex: 0x2A1700) : ArenaMenuStyle.dim)
                    }
                    .position(x: min(width - 14, width * CGFloat(step.at) / CGFloat(SeasonPass.length)), y: 6)
                }
            }
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

// MARK: - Collection

/// The Collection: what the pass gave you and what you wear. Sleeves (one a season, or none), the gilded foil, and the
/// table you play on once you may choose it. Choices stay on this phone. Opened from Ranked, Profile or a ceremony.
struct SeasonCollectionView: View {
    let progress: SeasonPass.Progress
    let commander: String?
    let back: () -> Void
    @AppStorage(ArenaTableDraw.pickKey) private var tablePick = ArenaTableDraw.random
    @State private var sleeveChoice = SeasonPass.sleeveChoice()
    @State private var gildedOn = MagicMobilePreferences.current.object(forKey: SeasonPass.gildedKey) as? Bool != false
    @Environment(\.verticalSizeClass) private var verticalSize

    var body: some View {
        let earned = SeasonPass.sleeves()
        let wearing = SeasonPass.chosenSleeve(earned, choice: sleeveChoice)
        let hasGilded = SeasonPass.has(.gilded)
        let hasTables = SeasonPass.tablesUnlocked(progress)
        let wide = verticalSize == .compact
        TavernLobbyPage(title: String(localized: "Collection"), backTitle: String(localized: "Ranked"), back: back, contentWidth: wide ? 920 : nil) {
            if wide {
                HStack(alignment: .top, spacing: 22) {
                    VStack(alignment: .leading, spacing: 22) { choices(earned: earned, wearing: wearing, hasGilded: hasGilded, hasTables: hasTables) }
                    preview(wearing: wearing, gilded: hasGilded && gildedOn, hasTables: hasTables).frame(width: 300)
                }
            } else {
                preview(wearing: wearing, gilded: hasGilded && gildedOn, hasTables: hasTables)
                choices(earned: earned, wearing: wearing, hasGilded: hasGilded, hasTables: hasTables)
            }
        }
        .accessibilityIdentifier("collection")
    }

    @ViewBuilder
    private func choices(earned: [String], wearing: String?, hasGilded: Bool, hasTables: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ArenaCaps(text: String(localized: "Sleeves"))
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    CollectionItem(title: String(localized: "No sleeve"), on: wearing == nil, id: "collection.sleeve.none") { wear("off") } art: {
                        SleeveCard(season: nil, width: 76)
                    }
                    ForEach(earned, id: \.self) { season in
                        CollectionItem(title: SeasonPass.sleeveName(season), on: wearing == season, id: "collection.sleeve.\(season)") { wear(season) } art: {
                            SleeveCard(season: season, width: 76)
                        }
                    }
                    if !earned.contains(progress.season) {
                        CollectionItem(title: SeasonPass.sleeveName(progress.season), on: false, locked: true,
                                       note: String(localized: "\(max(0, 10 - progress.points)) games to go"), id: "collection.sleeve.locked") {} art: {
                            SleeveCard(season: progress.season, width: 76, moving: false)
                        }
                    }
                }
                .padding(.vertical, 6).padding(.horizontal, 2)
            }
            .scrollIndicators(.hidden)
        }
        VStack(alignment: .leading, spacing: 10) {
            ArenaCaps(text: String(localized: "Commander finish"))
            HStack(spacing: 12) {
                CollectionItem(title: String(localized: "Foil"), on: !hasGilded || !gildedOn, id: "collection.finish.foil") { setGilded(false) } art: {
                    FoilCard(commander: commander, gilded: false, width: 76)
                }
                CollectionItem(title: String(localized: "Gilded foil"), on: hasGilded && gildedOn, locked: !hasGilded,
                               note: hasGilded ? nil : String(localized: "At 25 games"), id: "collection.finish.gilded") { setGilded(true) } art: {
                    FoilCard(commander: commander, gilded: true, width: 76)
                }
            }
            .padding(.vertical, 6).padding(.horizontal, 2)
        }
        VStack(alignment: .leading, spacing: 10) {
            ArenaCaps(text: String(localized: "Table"))
            if !hasTables {
                Text(String(localized: "Choose your table in Quick Match and Ranked at 50 games."))
                    .font(ArenaMenuStyle.font(12.5, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            }
            TableChoices(options: ([ArenaTableDraw.random] + ArenaTableTheme.allCases.map(\.rawValue)).map(Optional.some), selection: tablePick,
                         locked: !hasTables, idPrefix: "collection.table") { tablePick = $0 ?? ArenaTableDraw.random }
        }
    }

    /// What you wear, on your table (Arena's cosmetics preview): the sleeved library beside your commander's finish.
    private func preview(wearing: String?, gilded: Bool, hasTables: Bool) -> some View {
        let table = hasTables ? ArenaTableTheme(rawValue: tablePick) : nil
        return VStack(spacing: 10) {
            ArenaCaps(text: String(localized: "Wearing"))
            LookStage(table: table ?? .walnut, sleeve: wearing, commander: commander, gilded: gilded, finishTitle: gilded ? String(localized: "Gilded foil") : String(localized: "Foil"), card: 92)
            Text(table?.title ?? String(localized: "Random table")).font(ArenaMenuStyle.title(16)).foregroundStyle(ArenaMenuStyle.gold)
        }
        .arenaCard(padding: 14, cornerRadius: 14)
        .accessibilityElement(children: .combine)
    }

    private func wear(_ value: String) {
        GameAudio.shared.play(.uiTap)
        sleeveChoice = value
        SeasonPass.setSleeveChoice(value)
    }
    private func setGilded(_ on: Bool) {
        GameAudio.shared.play(.uiTap)
        gildedOn = on
        MagicMobilePreferences.current.set(on, forKey: SeasonPass.gildedKey)
    }
}

/// A sleeve beside a commander on a table's plate.
private struct LookStage: View {
    let table: ArenaTableTheme
    let sleeve: String?
    let commander: String?
    let gilded: Bool
    let finishTitle: String
    let card: CGFloat

    var body: some View {
        HStack(spacing: card * 0.3) {
            labelled(sleeve.map(SeasonPass.sleeveName) ?? String(localized: "No sleeve")) { SleeveCard(season: sleeve, width: card) }
            labelled(finishTitle) { FoilCard(commander: commander, gilded: gilded, width: card) }
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity)
        .background { TablePlate(table: table).overlay(Color.black.opacity(0.25)) }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(ArenaMenuStyle.gold.opacity(0.2), lineWidth: 1))
    }

    private func labelled<Art: View>(_ text: String, @ViewBuilder art: () -> Art) -> some View {
        VStack(spacing: 8) {
            art()
            Text(text).font(ArenaMenuStyle.font(11, .bold)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1)
                .padding(.horizontal, 8).padding(.vertical, 4).background(Capsule().fill(Color.black.opacity(0.6)))
        }
    }
}

/// One thing you can wear: its picture over its name, gold-edged when worn, dimmed with a padlock until earned.
private struct CollectionItem<Art: View>: View {
    let title: String
    let on: Bool
    var locked = false
    var note: String? = nil
    let id: String
    let choose: () -> Void
    @ViewBuilder let art: () -> Art

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 7) {
                art()
                    .brightness(locked ? -0.15 : 0)
                    .overlay(alignment: .topTrailing) { if locked { PrizeSeal(earned: false).offset(x: 6, y: -6) } }
                Text(title).font(ArenaMenuStyle.font(11.5, .semibold)).foregroundStyle(ArenaMenuStyle.text)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 100)
                if on && !locked {
                    Text(String(localized: "Wearing")).font(ArenaMenuStyle.font(9.5, .heavy)).tracking(0.8).textCase(.uppercase)
                        .foregroundStyle(Color(hex: 0x2A1700)).padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Capsule().fill(LinearGradient(colors: [Color(hex: 0xFFE08F), Color(hex: 0xD9A441)], startPoint: .top, endPoint: .bottom)))
                } else if let note {
                    Text(note).font(ArenaMenuStyle.font(10.5, .semibold)).foregroundStyle(ArenaMenuStyle.dim)
                }
            }
            .padding(.horizontal, 10).padding(.top, 12).padding(.bottom, 10)
            .frame(minWidth: 108)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(red: 0.08, green: 0.07, blue: 0.09).opacity(0.85)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(on && !locked ? Color(hex: 0xF5C45C) : ArenaMenuStyle.gold.opacity(0.16), lineWidth: on && !locked ? 1.5 : 1))
            .shadow(color: on && !locked ? Color(hex: 0xF5C45C).opacity(0.35) : .clear, radius: 9)
        }
        .buttonStyle(BrandPressStyle())
        .disabled(locked)
        .accessibilityLabel(title)
        .accessibilityValue(on && !locked ? String(localized: "Wearing") : note ?? "")
        .accessibilityAddTraits(on && !locked ? [.isSelected] : [])
        .accessibilityIdentifier(id)
    }
}

/// The tables to choose from as plates: Default (★, follow the Collection) when offered, Random (?), and each world.
private struct TableChoices: View {
    let options: [String?]
    let selection: String?
    let locked: Bool
    let idPrefix: String
    let choose: (String?) -> Void

    private func isOn(_ option: String?) -> Bool {
        guard !locked else { return false }
        if option == selection { return true }
        // A pick that names no table (the Collection's "random") lights Random.
        return option == ArenaTableDraw.random && !options.contains(nil) && ArenaTableTheme(rawValue: selection ?? "") == nil
    }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(options, id: \.self) { option in
                    let table = option.flatMap(ArenaTableTheme.init(rawValue:))
                    let on = isOn(option)
                    Button { GameAudio.shared.play(.uiTap); choose(option) } label: {
                        VStack(spacing: 6) {
                            Group {
                                if let table { TablePlate(table: table) }
                                else {
                                    ZStack {
                                        RadialGradient(colors: [Color(hex: 0x3A2C1D), Color(hex: 0x15110D)], center: .center, startRadius: 0, endRadius: 60)
                                        Text(option == nil ? "★" : "?").font(.system(size: 28, weight: .heavy, design: .serif)).foregroundStyle(ArenaMenuStyle.gold)
                                    }
                                }
                            }
                            .frame(width: 120, height: 68)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            Text(option == nil ? String(localized: "Default") : table?.title ?? String(localized: "Random"))
                                .font(ArenaMenuStyle.font(11.5, .semibold)).foregroundStyle(ArenaMenuStyle.text)
                        }
                        .padding(7)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(red: 0.08, green: 0.07, blue: 0.09).opacity(0.85)))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(on ? Color(hex: 0xF5C45C) : ArenaMenuStyle.gold.opacity(0.16), lineWidth: on ? 1.5 : 1))
                        .brightness(locked ? -0.25 : 0)
                    }
                    .buttonStyle(BrandPressStyle())
                    .disabled(locked)
                    .accessibilityLabel(option == nil ? String(localized: "Default table") : table?.title ?? String(localized: "Random table"))
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                    .accessibilityIdentifier("\(idPrefix).\(option ?? "default")")
                }
            }
            .padding(.vertical, 4).padding(.horizontal, 2)
        }
        .scrollIndicators(.hidden)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let title = reward == .sleeve ? SeasonPass.sleeveName(season) : SeasonPass.title(reward)
        let note = switch reward {
        case .sleeve: String(localized: "Your library wears it in every game.")
        case .gilded: String(localized: "Your commander's foil turns to gold on the table.")
        case .tables: String(localized: "Pick your table in Quick Match and Ranked.")
        }
        ZStack {
            Color.black.opacity(0.82).ignoresSafeArea()
            RadialGradient(colors: [ArenaMenuStyle.gold.opacity(0.32), Color(red: 1, green: 0.5, blue: 0.2).opacity(0.08), .clear],
                           center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: 360)
                .ignoresSafeArea()
                .opacity(shown ? 1 : 0)
            VStack(spacing: 14) {
                ArenaCaps(text: String(localized: "Season pass reward"))
                PrizeArt(reward: reward, season: season, commander: commander, width: 140)
                    .scaleEffect(shown ? 1 : 0.6)
                    .rotation3DEffect(.degrees(shown ? 0 : 70), axis: (x: 0, y: 1, z: 0))
                    .opacity(shown ? 1 : 0)
                    .padding(.vertical, 6)
                Text(title).font(ArenaMenuStyle.title(30)).foregroundStyle(ArenaMenuStyle.gold)
                    .shadow(color: Color(red: 0.98, green: 0.78, blue: 0.35).opacity(0.45), radius: 12)
                    .multilineTextAlignment(.center)
                Text(note).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.text).multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    Button(String(localized: "Continue")) { close() }
                        .buttonStyle(ArenaButtonStyle(kind: .secondary))
                        .accessibilityIdentifier("pass.ceremony.close")
                    Button(String(localized: "Open Collection")) { close(); openCollection() }
                        .buttonStyle(ArenaButtonStyle())
                        .accessibilityIdentifier("pass.ceremony.collection")
                }
                .padding(.top, 6)
            }
            .padding(24)
        }
        .onAppear {
            GameAudio.shared.play(.victory)
            withAnimation(reduceMotion ? nil : .spring(response: 0.8, dampingFraction: 0.62).delay(0.12)) { shown = true }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("pass.ceremony")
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
        let tables = SeasonPass.tablesUnlocked(progress)
        let shownTable = tables ? look.table.flatMap(ArenaTableTheme.init(rawValue:)) ?? .walnut : .walnut
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    ArenaCaps(text: String(localized: "Deck look"))
                    Text(deckName).font(ArenaMenuStyle.title(22)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer()
                ArenaCloseButton(identifier: "decklook.close", action: close)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    LookStage(table: shownTable, sleeve: wearing, commander: commander, gilded: false, finishTitle: String(localized: "Commander"), card: 76)
                    ArenaCaps(text: String(localized: "Sleeve"))
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            sleeveItem(nil, String(localized: "Default"), face: SeasonPass.chosenSleeve(earned, choice: collection))
                            sleeveItem("off", String(localized: "No sleeve"), face: nil)
                            ForEach(earned, id: \.self) { season in sleeveItem(season, SeasonPass.sleeveName(season), face: season) }
                            if !earned.contains(progress.season) {
                                CollectionItem(title: SeasonPass.sleeveName(progress.season), on: false, locked: true,
                                               note: String(localized: "\(max(0, 10 - progress.points)) games"), id: "decklook.sleeve.locked") {} art: {
                                    SleeveCard(season: progress.season, width: 58, moving: false)
                                }
                            }
                        }
                        .padding(.vertical, 6).padding(.horizontal, 2)
                    }
                    .scrollIndicators(.hidden)
                    ArenaCaps(text: String(localized: "Table"))
                    if !tables {
                        Text(String(localized: "Unlocks at 50 season pass games.")).font(ArenaMenuStyle.font(12.5, .medium)).foregroundStyle(ArenaMenuStyle.dim)
                    }
                    TableChoices(options: [nil, ArenaTableDraw.random] + ArenaTableTheme.allCases.map(\.rawValue), selection: look.table,
                                 locked: !tables, idPrefix: "decklook.table") { table in change(table: .some(table)) }
                }
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)
        }
        .padding(18)
        .frame(maxWidth: 560)
        .modifier(ArenaGlassPanel(cornerRadius: 18, opacity: 0.96))
        .padding(16)
        .onAppear { look = looks.get(deckID) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "\(deckName): sleeve and table"))
        .accessibilityIdentifier("decklook")
    }

    private func sleeveItem(_ value: String?, _ title: String, face: String?) -> some View {
        CollectionItem(title: title, on: look.sleeve == value, id: "decklook.sleeve.\(value ?? "default")") { change(sleeve: .some(value)) } art: {
            SleeveCard(season: face, width: 58, moving: false)
        }
    }

    private func change(sleeve: String?? = .none, table: String?? = .none) {
        GameAudio.shared.play(.uiTap)
        let looks = DeckLooks()
        looks.set(deckID, sleeve: sleeve, table: table)
        look = looks.get(deckID)
    }
}
