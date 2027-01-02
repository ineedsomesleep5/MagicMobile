import SwiftUI

// What isn't a printed card but stands like one, and the small faces of people: each look keeps its own in `<Look>/<Prefix>Cards.swift`.

// MARK: An ability, a mode, an effect

struct LookAbilityModel {
    /// What it comes from, for its art; nil for a mode of a spell still being cast.
    let source: ZoneCard?
    let name: String
    /// "Ability", "Mode 2", "Effect".
    let kind: String
    let text: String
    let size: CGSize
    /// The colour of its source's frame.
    let tint: Color
    /// The keyword's sign, where it has one.
    let icon: UIImage?
    /// "+1", "−4" on a planeswalker's.
    let loyalty: String?
}

/// An ability where a card would stand: on the stack, in "Choose an ability", as a mode, as a replacement effect. From 96 by 134 to 250 by
/// 350; fills `model.size`. It must read as a thing of this world and never as a printed card: what it does is the largest thing on it.
struct LookAbilityCard: View {
    let model: LookAbilityModel

    var body: some View {
        switch LookSkin.look {
        case .ink: InkAbilityCard(model: model)
        case .arcana: ArcanaAbilityCard(model: model)
        case .tavern: InnAbilityCard(model: model)
        case .observatory: ObservatoryAbilityCard(model: model)
        case .ember: EmberAbilityCard(model: model)
        case .gate: GateAbilityCard(model: model)
        default: ModernAbilityCard(model: model)
        }
    }
}

/// The ability's words with their symbols, as large as fits.
struct LookAbilityWords: View {
    let model: LookAbilityModel
    var scale: CGFloat = 0.078
    var color = ArenaGlass.text

    var body: some View {
        GameRulesText(source: PromptDisplayText.clean(model.text), symbolSize: max(10, model.size.width * scale))
            .font(ArenaMenuStyle.label(max(10, model.size.width * scale), .semibold)).foregroundStyle(color).minimumScaleFactor(0.5)
    }
}

struct LookPlainAbilityCard: View {
    let model: LookAbilityModel

    var body: some View {
        let w = model.size.width
        ZStack {
            LookPanel(kind: .slip)
            VStack(alignment: .leading, spacing: w * 0.04) {
                if let source = model.source {
                    TavernArtCrop(card: source, zoneName: "Stack", tagReserve: 0).frame(height: model.size.height * 0.34).clipped()
                        .overlay(alignment: .bottom) { Rectangle().fill(model.tint).frame(height: 2) }
                }
                Text(model.name).font(ArenaMenuStyle.title(max(11, w * 0.085))).foregroundStyle(ArenaMenuStyle.gold).lineLimit(1).minimumScaleFactor(0.6)
                LookAbilityWords(model: model)
                Spacer(minLength: 0)
                if let loyalty = model.loyalty { Text(loyalty).font(ArenaMenuStyle.title(max(13, w * 0.13))).foregroundStyle(ArenaGlass.text).frame(maxWidth: .infinity, alignment: .trailing) }
            }
            .padding(w * 0.07)
        }
        .frame(width: model.size.width, height: model.size.height)
    }
}

// MARK: The back of a card

/// A card face down: your library, an opponent's hand, cards not dealt yet. Fills its frame (63 by 88), from 24 to 200 points wide, so a
/// strong simple figure. MagicMobile's M may stand on it; never Magic's own back.
struct LookCardBack: View {
    var body: some View {
        switch LookSkin.look {
        case .ink: InkCardBack()
        case .arcana: ArcanaCardBack()
        case .tavern: InnCardBack()
        case .observatory: ObservatoryCardBack()
        case .ember: EmberCardBack()
        case .gate: GateCardBack()
        default: ModernCardBack()
        }
    }
}

struct LookPlainCardBack: View {
    var body: some View {
        GeometryReader { proxy in Image("brand-card-back").resizable().clipShape(RoundedRectangle(cornerRadius: proxy.size.width * 0.06)) }
    }
}

// MARK: A picture that opens a page

/// "Host a table", "Lessons": a picture with its name, a thing to walk into. 96 to 262 high; half a page or a whole page wide.
struct LookDoor<Art: View>: View {
    let title: String
    var wide = false
    @ViewBuilder let art: () -> Art

    var body: some View {
        let art = AnyView(art())
        switch LookSkin.look {
        case .ink: InkDoor(title: title, wide: wide, art: art)
        case .arcana: ArcanaDoor(title: title, wide: wide, art: art)
        case .tavern: InnDoor(title: title, wide: wide, art: art)
        case .observatory: ObservatoryDoor(title: title, wide: wide, art: art)
        case .ember: EmberDoor(title: title, wide: wide, art: art)
        case .gate: GateDoor(title: title, wide: wide, art: art)
        default: ModernDoor(title: title, wide: wide, art: art)
        }
    }
}

struct LookPlainDoor: View {
    let title: String
    var wide = false
    let art: AnyView

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            art
            LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: .black.opacity(0.85), location: 1)], startPoint: .top, endPoint: .bottom)
            Text(title).font(ArenaMenuStyle.title(wide ? 25 : 20)).foregroundStyle(.white).multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.75).padding(12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: A person

/// Someone whose picture isn't known: their initial, or an empty chair (nil). 26 to 72 across. Two people at a table are told apart by
/// `seat` (0 to 3).
struct LookSeat: View {
    let name: String?
    let seat: Int
    let size: CGFloat

    private var initial: String? { name.map { $0.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?" } }

    var body: some View {
        Group {
            switch LookSkin.look {
            case .ink: InkSeat(initial: initial, seat: seat, size: size)
            case .arcana: ArcanaSeat(initial: initial, seat: seat, size: size)
            case .tavern: InnSeat(initial: initial, seat: seat, size: size)
            case .observatory: ObservatorySeat(initial: initial, seat: seat, size: size)
            case .ember: EmberSeat(initial: initial, seat: seat, size: size)
            case .gate: GateSeat(initial: initial, seat: seat, size: size)
            default: ModernSeat(initial: initial, seat: seat, size: size)
            }
        }
        .frame(width: size, height: size)
    }
}

struct LookPlainSeat: View {
    let initial: String?
    let seat: Int
    let size: CGFloat

    var body: some View {
        if let initial {
            Text(initial).font(ArenaMenuStyle.title(size * 0.46)).foregroundStyle(ArenaMenuStyle.text).frame(width: size, height: size).background(LookWell(round: true))
        } else {
            Circle().strokeBorder(ArenaMenuStyle.veil(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        }
    }
}

// MARK: The deck's name on its page

/// As large as the page allows, over the foot of `LookDeckHero`: one or two lines, left.
struct LookDeckName: View {
    let text: String

    var body: some View {
        switch LookSkin.look {
        case .ink: InkDeckName(text: text)
        case .arcana: ArcanaDeckName(text: text)
        case .tavern: InnDeckName(text: text)
        case .observatory: ObservatoryDeckName(text: text)
        case .ember: EmberDeckName(text: text)
        case .gate: GateDeckName(text: text)
        default: ModernDeckName(text: text)
        }
    }
}

struct LookPlainDeckName: View {
    let text: String
    var body: some View { Text(text).font(ArenaMenuStyle.title(40)).foregroundStyle(ArenaMenuStyle.text).lineLimit(2).minimumScaleFactor(0.55).multilineTextAlignment(.leading) }
}

/// An ability hung on the table: Tavern's is a sign on two chains and swings as it arrives; the other looks' lie still.
struct LookSwing: ViewModifier {
    let hangs: Bool
    let settled: Bool

    func body(content: Content) -> some View {
        let swings = hangs && LookSkin.look == .tavern
        content.rotationEffect(.degrees(swings && !settled ? 9 : 0), anchor: .top)
            .animation(swings ? .spring(response: 0.5, dampingFraction: 0.32) : nil, value: settled)
    }
}
