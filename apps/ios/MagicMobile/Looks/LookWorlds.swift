import SwiftUI

// The pages every look shared until 2026-12-31 and now builds for itself: the head of Settings and every page that opens over another,
// a table you can join, the top of a deck's own page, a card as a line of a list. `LookPackStage` (the draft) and `LookDecksPage`,
// `LookPlayStage`, `LookRankStage`, `LookProfileStage` are in LookPages.swift. Each look keeps its own in `<Look>/<Prefix>World.swift`.
// The app gives the words and the touches; the look gives the place.

// MARK: Settings, Friends, News, Downloads, How to play

struct LookPanelHeadModel {
    let title: String
    /// Nil on a first page.
    var back: (() -> Void)?
    let close: () -> Void
    var closeIdentifier = "panel.close"
}

/// The head of a page opened over another, standing on `LookGround(page: .settings)`. As wide as the page, 58 to 76 high under the
/// status bar; what the ground paints at the top belongs to it. Draw both touches in a `LookPanelHeadButton`.
struct LookPanelHead: View {
    let model: LookPanelHeadModel

    var body: some View {
        switch LookSkin.look {
        case .ink: InkPanelHead(model: model)
        case .arcana: ArcanaPanelHead(model: model)
        case .tavern: InnPanelHead(model: model)
        case .observatory: ObservatoryPanelHead(model: model)
        case .ember: EmberPanelHead(model: model)
        case .gate: GatePanelHead(model: model)
        default: ModernPanelHead(model: model)
        }
    }
}

struct LookPanelHeadButton<Face: View>: View {
    enum Role { case back, close }
    let role: Role
    let model: LookPanelHeadModel
    @ViewBuilder let face: () -> Face

    var body: some View {
        if role == .close {
            Button { GameAudio.shared.play(.uiBack); model.close() } label: { face().frame(minWidth: 48, minHeight: 48).contentShape(Rectangle()) }
                .buttonStyle(BrandPressStyle()).accessibilityLabel(String(localized: "Close")).accessibilityIdentifier(model.closeIdentifier)
        } else if let back = model.back {
            Button { GameAudio.shared.play(.uiBack); back() } label: { face().frame(minWidth: 48, minHeight: 48).contentShape(Rectangle()) }
                .buttonStyle(BrandPressStyle()).accessibilityLabel(String(localized: "Back")).accessibilityIdentifier("panel.back")
        }
    }
}

struct LookPlainPanelHead: View {
    let model: LookPanelHeadModel

    var body: some View {
        HStack(spacing: 8) {
            LookPanelHeadButton(role: .back, model: model) { LookIconFace(symbol: "chevron.left") }
            LookTitle(text: model.title, size: 30).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            LookPanelHeadButton(role: .close, model: model) { LookIconFace(symbol: "xmark") }
        }
        .padding(.leading, model.back == nil ? 20 : 10).padding(.trailing, 10).padding(.top, 6)
    }
}

// MARK: A table you can join

struct LookTableTileModel {
    /// "Bracket 3 only", "Commander Draft".
    let title: String
    let host: String
    /// "Casual", "Voice chat".
    let mood: [String]
    /// What the table leaves out: "No stax & prison".
    let leftOut: [String]
    /// The host's commander. Nil for a draft, and for a host with an older app.
    let commander: String?
    let draft: Bool
    /// Every chair: who sits there, or nil for an open one.
    let seats: [String?]
    /// "4 min".
    let waited: String?
    /// Join, or Pick a deck when yours doesn't fit: the look's own button with its touch. 92 to 132 wide, 42 high.
    let join: AnyView
}

/// One open table on the Tables page: as wide as the page less 20 a side, 150 to 190 high, and no two looks alike. Seats matter most:
/// who is there and how many chairs are free, at a glance.
struct LookTableTile: View {
    let model: LookTableTileModel

    var body: some View {
        switch LookSkin.look {
        case .ink: InkTableTile(model: model)
        case .arcana: ArcanaTableTile(model: model)
        case .tavern: InnTableTile(model: model)
        case .observatory: ObservatoryTableTile(model: model)
        case .ember: EmberTableTile(model: model)
        case .gate: GateTableTile(model: model)
        default: ModernTableTile(model: model)
        }
    }
}

struct LookPlainTableTile: View {
    let model: LookTableTileModel

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        ZStack(alignment: .bottomLeading) {
            ArenaArt(name: model.commander ?? "Command Tower", focus: 0.2)
            LinearGradient(stops: [.init(color: .black.opacity(0.1), location: 0.2), .init(color: .black.opacity(0.88), location: 0.85)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                Spacer(minLength: 0)
                Text(model.title).font(ArenaMenuStyle.title(23, .bold)).lineLimit(1).minimumScaleFactor(0.75)
                Text(([model.host] + model.mood).joined(separator: " · ")).font(ArenaMenuStyle.font(14, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                HStack(spacing: 6) {
                    ForEach(Array(model.seats.enumerated()), id: \.offset) { seat, name in ArenaSeatAvatar(name: name, seat: seat, size: 28) }
                    Spacer(minLength: 8)
                    model.join
                }
            }
            .foregroundStyle(.white).padding(12)
        }
        .frame(height: 186).clipShape(shape)
    }
}

// MARK: The deck's own page

struct LookDeckHeroModel {
    let commander: String
    let colors: [String]
    var art: CardArtSelection = .active
}

/// The top of a deck's page behind its name: your commander in this world. It fills its frame, up under the clock. The back button and
/// two more stand in the top 110 points; the name and a line of facts stand on the lowest 45 percent, in `ArenaMenuStyle.text`, so keep
/// that part calm and let it end in the page's ground. It scrolls away with the page and fades.
struct LookDeckHero: View {
    let model: LookDeckHeroModel
    let size: CGSize

    var body: some View {
        switch LookSkin.look {
        case .ink: InkDeckHero(model: model, size: size)
        case .arcana: ArcanaDeckHero(model: model, size: size)
        case .tavern: InnDeckHero(model: model, size: size)
        case .observatory: ObservatoryDeckHero(model: model, size: size)
        case .ember: EmberDeckHero(model: model, size: size)
        case .gate: GateDeckHero(model: model, size: size)
        default: ModernDeckHero(model: model, size: size)
        }
    }
}

struct LookPlainDeckHero: View {
    let model: LookDeckHeroModel
    let size: CGSize

    var body: some View {
        ArenaArt(name: model.commander, colors: model.colors, variant: .inspection, focus: 0.1, art: model.art)
            .frame(width: size.width, height: size.height).clipped()
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.5), .init(color: .clear, location: 0.86)], startPoint: .top, endPoint: .bottom))
    }
}

// MARK: A card as a line of a list

struct LookCardRowModel {
    let name: String
    let quantity: Int
    /// A word of warning under the name ("Banned in Commander").
    var note: String?
    let colors: [String]
    let cost: String?
    var art: CardArtSelection = .active
    /// Plus and minus, or nothing: with their touches.
    let trailing: AnyView
}

/// A card as one line of a list: its art, its name, its cost once. As wide as its row, 54 to 62 high.
struct LookCardRow: View {
    let model: LookCardRowModel

    var body: some View {
        switch LookSkin.look {
        case .ink: InkCardRow(model: model)
        case .arcana: ArcanaCardRow(model: model)
        case .tavern: InnCardRow(model: model)
        case .observatory: ObservatoryCardRow(model: model)
        case .ember: EmberCardRow(model: model)
        case .gate: GateCardRow(model: model)
        default: ModernCardRow(model: model)
        }
    }
}

struct LookPlainCardRow: View {
    let model: LookCardRowModel

    var body: some View {
        HStack(spacing: 10) {
            ArenaArt(name: model.name, colors: model.colors, focus: 0.32, art: model.art).frame(width: 74, height: 52).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            if model.quantity > 1 { Text("\(model.quantity)").font(ArenaMenuStyle.title(18)).monospacedDigit().foregroundStyle(ArenaMenuStyle.gold) }
            VStack(alignment: .leading, spacing: 2) {
                Text(model.name).font(ArenaMenuStyle.title(17)).lineLimit(1).minimumScaleFactor(0.75)
                if let note = model.note { Text(note).font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(DeckStudioPalette.warning).lineLimit(1) }
            }
            Spacer(minLength: 6)
            ShowcaseCost(cost: model.cost, size: 17)
            model.trailing
        }
        .foregroundStyle(ArenaMenuStyle.text).frame(minHeight: 58).contentShape(Rectangle())
    }
}
