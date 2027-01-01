import SwiftUI

// Settings' head, a table to join, the top of a deck's page and a card in a list, in this world (LookWorlds.swift).

/// The head of Settings and of every page over another: its name under the dome, and the brass horizon with the planet over it. What
/// scrolls goes down behind the horizon.
struct ObservatoryPanelHead: View {
    let model: LookPanelHeadModel

    var body: some View {
        HStack(spacing: 4) {
            LookPanelHeadButton(role: .back, model: model) { ObservatoryIconFace(symbol: "chevron.left", lit: false) }
            ObservatoryTitle(text: model.title, size: 31).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            LookPanelHeadButton(role: .close, model: model) { ObservatoryIconFace(symbol: "xmark", lit: false) }
        }
        .padding(.leading, model.back == nil ? 20 : 8).padding(.trailing, 8).padding(.top, 4)
        .frame(height: 58, alignment: .top)
        .padding(.bottom, 10)
        .background(alignment: .bottom) {
            GeometryReader { proxy in
                let x: CGFloat = model.back == nil ? 30 : 68
                ZStack(alignment: .topLeading) {
                    ObservatoryHorizon(closed: false).stroke(ObservatoryStyle.casing, lineWidth: 3)
                    ObservatoryHorizon(closed: false).stroke(LinearGradient(stops: [.init(color: ObservatoryStyle.lit, location: 0), .init(color: ObservatoryStyle.wire, location: 0.3), .init(color: ObservatoryStyle.wire.opacity(0.5), location: 1)],
                                                                            startPoint: .leading, endPoint: .trailing), lineWidth: 1.6)
                    ObservatoryTraveller(size: 14).position(x: x, y: ObservatoryHorizon.height(x, width: proxy.size.width))
                }
            }
            .frame(height: 12).padding(.bottom, 4).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

// MARK: A table to join

/// An open table is a small system: the host's commander is its sun, every chair a planet on the orbit. A lit planet carries its
/// player's initial, a dark one is free.
struct ObservatoryTableTile: View {
    let model: LookTableTileModel
    private static let across: CGFloat = 158, sun: CGFloat = 104, orbit: CGFloat = 62

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            system
            VStack(alignment: .leading, spacing: 3) {
                Text(model.title).font(ObservatoryStyle.titleFont(22)).foregroundStyle(ObservatoryStyle.title).lineLimit(2).minimumScaleFactor(0.75)
                Text(model.host).font(ObservatoryStyle.label(16, .bold)).foregroundStyle(ObservatoryStyle.brassBright).lineLimit(1).minimumScaleFactor(13 / 16)
                if !(model.mood + model.leftOut).isEmpty {
                    Text((model.mood + model.leftOut).joined(separator: " · ")).font(ObservatoryStyle.label(14)).foregroundStyle(ObservatoryStyle.mist).lineLimit(2).minimumScaleFactor(13 / 14)
                }
                Spacer(minLength: 6)
                HStack(spacing: 8) {
                    if let waited = model.waited { Text(waited).font(ObservatoryStyle.label(14, .bold)).monospacedDigit().foregroundStyle(ObservatoryStyle.mist).lineLimit(1).minimumScaleFactor(0.8) }
                    Spacer(minLength: 0)
                    model.join
                }
            }
            .padding(.vertical, 6)
        }
        .frame(maxWidth: .infinity, minHeight: Self.across, alignment: .leading).fixedSize(horizontal: false, vertical: true)
    }

    private var system: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [(free ? ObservatoryStyle.glow : Color(hex: 0x5C82D8)).opacity(0.3), .clear], center: .center, startRadius: 34, endRadius: 78))
            Circle().stroke(ObservatoryStyle.casing, lineWidth: 4).frame(width: 2 * Self.orbit, height: 2 * Self.orbit)
            Circle().stroke(ObservatoryMetal.rim, lineWidth: 1.8).frame(width: 2 * Self.orbit, height: 2 * Self.orbit)
            sun
            ForEach(Array(model.seats.enumerated()), id: \.offset) { index, name in
                let turn = (-135 + 360 * CGFloat(index) / CGFloat(max(1, model.seats.count))) * .pi / 180
                seat(name, index).offset(x: cos(turn) * Self.orbit, y: sin(turn) * Self.orbit)
            }
        }
        .frame(width: Self.across, height: Self.across).accessibilityHidden(true)
    }

    private var free: Bool { model.seats.contains { $0 == nil } }

    @ViewBuilder private var sun: some View {
        let glass = Self.sun * ObservatoryWorldMaker.glass * 2
        ZStack {
            Circle().fill(Color(hex: 0x050A22)).frame(width: glass, height: glass)
            if let commander = model.commander {
                ArenaArt(name: commander, focus: 0.2).frame(width: glass, height: glass).clipShape(Circle())
            } else if model.draft {
                ArenaFocusedArt(art: ArenaHomeArt(asset: "home-art-atraxa", focus: UnitPoint(x: 0.5, y: 0.2))).frame(width: glass, height: glass).clipShape(Circle())
            } else {
                Circle().fill(RadialGradient(colors: [Color(hex: 0x5C82D8), Color(hex: 0x101F52)], center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: glass * 0.6)).frame(width: glass, height: glass)
            }
            Circle().fill(RadialGradient(stops: [.init(color: ObservatoryStyle.shade.opacity(0), location: 0.74), .init(color: ObservatoryStyle.shade.opacity(0.8), location: 1)], center: .center, startRadius: 0, endRadius: glass / 2))
                .frame(width: glass, height: glass)
            Image("observatory-world").resizable().interpolation(.high)
        }
        .frame(width: Self.sun, height: Self.sun)
    }

    @ViewBuilder private func seat(_ name: String?, _ index: Int) -> some View {
        let initial = name.map { $0.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?" }
        ObservatorySeat(initial: initial, seat: index, size: initial == nil ? 33 : 37).background(Circle().fill(ObservatoryStyle.page).padding(1))
    }
}

// MARK: The deck's page

/// You look through the instrument: your commander in the great eyepiece, clear of the buttons above, and its foot goes down into the night
/// where the deck's name stands.
struct ObservatoryDeckHero: View {
    let model: LookDeckHeroModel
    let size: CGSize

    var body: some View {
        let across = min(size.width * 0.84, size.height * 0.86), glass = across * ObservatoryLensRing.share, middle = CGPoint(x: size.width / 2, y: size.height * 0.232 + glass / 2)
        ZStack(alignment: .topLeading) {
            ObservatoryOrbitWire(across: across * 0.78, planets: [(.gold, 198), (.ice, 342)]).position(middle)
            Circle().fill(Color(hex: 0x060B26)).frame(width: across * 0.97, height: across * 0.97).position(middle)
            ObservatoryLensArt(name: model.commander, art: model.art, colors: model.colors, diameter: glass).position(middle)
            ObservatoryLensRing(across: across).position(middle)
        }
        .frame(width: size.width, height: size.height).clipped()
        // One picture before it fades, or the orbit shows through the glass.
        .compositingGroup()
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.56), .init(color: .black.opacity(0.24), location: 0.7), .init(color: .clear, location: 0.9)], startPoint: .top, endPoint: .bottom))
        .accessibilityHidden(true)
    }
}

/// A commander behind round glass. Until the large picture has come, the small one the list already has stands there; before that, glass in
/// the deck's colour.
struct ObservatoryLensArt: View {
    let name: String
    var art: CardArtSelection = .active
    var colors: [String] = []
    let diameter: CGFloat
    var finds = true

    var body: some View {
        ObservatoryFigureArt(name: name, art: art, finds: finds) { large, found in
            ZStack {
                if let large {
                    ObservatoryRoundArt(art: found?.art ?? large, head: found?.head ?? ArtFocus.head(large), diameter: diameter)
                } else {
                    Circle().fill(RadialGradient(colors: [Color(uiColor: ObservatoryWorldMaker.tint(colors.first)).opacity(0.42), Color(hex: 0x0A1336), Color(hex: 0x03061A)], center: .center, startRadius: 0, endRadius: diameter * 0.52))
                    if !name.isEmpty {
                        NativeCardArtworkView(name: name, variant: .board, contentMode: .fill, artOnly: true, art: art) { _, _ in Color.clear }
                            .frame(width: diameter, height: diameter).clipShape(Circle())
                    }
                }
            }
        }
        .frame(width: diameter, height: diameter)
    }
}

// MARK: A card in a list

/// A card as a line: its art in a small lens ringed in its colours, its name, its cost once.
struct ObservatoryCardRow: View {
    let model: LookCardRowModel

    var body: some View {
        HStack(spacing: 11) {
            ArenaArt(name: model.name, colors: model.colors, focus: 0.32, art: model.art).frame(width: 46, height: 46).clipShape(Circle())
                .overlay(Circle().stroke(ObservatoryMetal.groove, lineWidth: 1.4).padding(-0.5))
                .overlay(ring.padding(-2.3))
                .overlay(Circle().stroke(ObservatoryMetal.rim, lineWidth: 1.8).padding(-4.4))
                .overlay(alignment: .bottomTrailing) { if model.quantity > 1 { count } }
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.name).font(ObservatoryStyle.titleFont(18)).foregroundStyle(ObservatoryStyle.title).lineLimit(2).minimumScaleFactor(13 / 18)
                if let note = model.note { Text(note).font(ObservatoryStyle.label(14, .bold)).foregroundStyle(Color(hex: 0xFFB59C)).lineLimit(1).minimumScaleFactor(13 / 14) }
            }
            Spacer(minLength: 6)
            ShowcaseCost(cost: model.cost, size: 18)
            model.trailing
        }
        .frame(minHeight: 60).contentShape(Rectangle())
    }

    private var ring: some View {
        let shown = ["W", "U", "B", "R", "G"].filter(model.colors.contains), rings = shown.isEmpty ? ["C"] : shown
        return ZStack {
            ForEach(Array(rings.enumerated()), id: \.offset) { index, color in
                Circle().trim(from: CGFloat(index) / CGFloat(rings.count), to: CGFloat(index + 1) / CGFloat(rings.count))
                    .stroke(Color(uiColor: ObservatoryWorldMaker.tint(color)), lineWidth: 2.2).rotationEffect(.degrees(-90))
            }
        }
    }

    private var count: some View {
        Text(model.quantity, format: .number).font(ObservatoryStyle.font(.number, size: 15)).foregroundStyle(ObservatoryStyle.title)
            .padding(.horizontal, 5).frame(minWidth: 22, minHeight: 22)
            .background(Capsule(style: .circular).fill(Color(hex: 0x0D1A48)).overlay(Capsule(style: .circular).inset(by: 0.6).stroke(ObservatoryStyle.brassBright, lineWidth: 1.2)))
            .offset(x: 6, y: 4)
    }
}
