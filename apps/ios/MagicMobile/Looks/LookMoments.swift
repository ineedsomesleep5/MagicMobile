import SwiftUI

// The moments a player remembers, as each look stages them: the table meeting, whose turn it is, and a page for a new rank, an award or
// a reward. The app decides when they happen, what they say, how long they stay and what a tap does; a look draws them in
// `<Look>/<Prefix>Motion.swift` and its neighbours. Upright phones only; sideways and with Classic the app keeps its own.

// MARK: The table meets

struct LookVersusModel {
    struct Seat: Identifiable {
        let id: String
        /// The player's name, or an AI's deck; nil when the commander's name already says it.
        let name: String?
        /// The commander's short name, the large line.
        let title: String
        /// The card whose art stands for them.
        let commander: String
        let tier: RankTier?
        let mine: Bool
    }

    /// 0 before anything is there, 1 the sides come (0.33 s), 2 they have met and the names stand, 3 leaving.
    let phase: Int
    let you: Seat
    /// One to three.
    let opponents: [Seat]
    let size: CGSize
    let insets: EdgeInsets
}

/// The whole screen. Nothing may lie over a face: not a name, not VS. Names stand at the outer edges, VS on the seam beside the figures.
struct LookVersus: View {
    let model: LookVersusModel

    var body: some View {
        switch LookSkin.look {
        case .ink: InkVersus(model: model)
        case .ember: EmberVersus(model: model)
        case .arcana: ArcanaVersus(model: model)
        case .tavern: InnVersus(model: model)
        case .observatory: ObservatoryVersus(model: model)
        case .gate: GateVersus(model: model)
        default: ModernVersus(model: model)
        }
    }
}

/// The phone on its side: everyone stands beside everyone, each picture in the look's own frame and each name under it in the look's own
/// letters, on the look's night. Ember stages its cut this way round too.
struct LookSideVersus: View {
    let model: LookVersusModel

    var body: some View { if LookSkin.look == .ember { EmberVersus(model: model) } else { sides } }

    @ViewBuilder private var sides: some View {
        let seats = [model.you] + model.opponents, size = model.size, gap: CGFloat = seats.count > 2 ? 14 : 76
        let side = max(model.insets.leading, model.insets.trailing, 20) + 6, foot = max(model.insets.bottom, 12)
        let wide = (size.width - 2 * side - gap * CGFloat(seats.count - 1)) / CGFloat(seats.count)
        let met = model.phase >= 2, leaving = model.phase >= 3
        ZStack {
            ArenaDim.color
            HStack(alignment: .top, spacing: gap) {
                ForEach(Array(seats.enumerated()), id: \.element.id) { index, seat in
                    VStack(spacing: 8) {
                        picture(seat)
                        name(seat, size: seats.count > 2 ? 24 : 38, met: met).frame(height: seats.count > 2 ? 56 : 70)
                    }
                    .frame(width: wide)
                    .offset(x: model.phase >= 1 ? 0 : (index == 0 ? -1 : 1) * size.width * 0.6)
                    .animation(.timingCurve(0.18, 0.9, 0.25, 1, duration: 0.5).delay(0.05 * Double(index)), value: model.phase)
                }
            }
            .padding(.top, 20).padding(.bottom, foot).frame(width: size.width, height: size.height)
            if seats.count == 2, met { LookBigWord(text: "VS") { Text(verbatim: "VS").font(ArenaMenuStyle.title(36)).foregroundStyle(ArenaMenuStyle.gold).fixedSize() }.offset(y: -36) }
        }
        .frame(width: size.width, height: size.height)
        .opacity(leaving ? 0 : 1).animation(.easeIn(duration: 0.3), value: leaving)
        .clipped()
    }

    private func picture(_ seat: LookVersusModel.Seat) -> some View {
        LookPanel(kind: .menu)
            .overlay {
                ArenaArt(name: seat.commander, variant: .inspection, focus: 0.2).clipShape(RoundedRectangle(cornerRadius: 5)).padding(9)
            }
    }

    private func name(_ seat: LookVersusModel.Seat, size: CGFloat, met: Bool) -> some View {
        VStack(spacing: 1) {
            if met { LookBigWord(text: seat.title, delay: seat.mine ? 0 : 0.1, pace: 1.3) { title(seat.title, size) } } else { title(seat.title, size).opacity(0) }
            if let player = seat.name {
                HStack(spacing: 5) {
                    if let tier = seat.tier { RankEmblem(tier: tier, size: 20) }
                    Text(player).font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaGlass.text.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.87)
                }
                .opacity(met ? 1 : 0)
            }
        }
    }

    private func title(_ text: String, _ size: CGFloat) -> some View {
        Text(text).font(ArenaMenuStyle.title(size)).foregroundStyle(ArenaGlass.text).lineLimit(1).minimumScaleFactor(0.5)
    }
}

// MARK: Whose turn it is

/// Over the middle of the table for 0.7 seconds while the turn's first card is drawn. About 360 by 90; nothing behind it is dimmed.
struct LookTurnWord: View {
    let title: String
    let mine: Bool

    var body: some View {
        switch LookSkin.look {
        case .ink: InkTurnWord(title: title, mine: mine)
        case .ember: EmberTurnWord(title: title, mine: mine)
        case .arcana: ArcanaTurnWord(title: title, mine: mine)
        case .tavern: InnTurnWord(title: title, mine: mine)
        case .observatory: ObservatoryTurnWord(title: title, mine: mine)
        case .gate: GateTurnWord(title: title, mine: mine)
        default: ModernTurnWord(title: title, mine: mine)
        }
    }
}

// MARK: A new rank, an award, a reward

struct LookMomentModel: Equatable {
    /// `rise`: a better rank, an award or a reward. `fall`: a rank lost.
    enum Kind { case rise, fall }
    let kind: Kind
    /// The rank's, the award's or the reward's own colour.
    let tint: Color
    /// The badge, medal or prize has landed.
    let landed: Bool
    /// Where its middle is, as a share of the height.
    var middle: CGFloat = 0.42
}

/// The whole screen behind the badge: the look's ground, and what answers when the badge lands. It may keep moving slowly, but only with
/// layers the system turns by itself; nothing is drawn again every frame once it has settled.
struct LookMomentGround: View {
    let model: LookMomentModel

    var body: some View {
        Group {
            switch LookSkin.look {
            case .ink: InkMomentGround(model: model)
            case .ember: EmberMomentGround(model: model)
            case .arcana: ArcanaMomentGround(model: model)
            case .tavern: InnMomentGround(model: model)
            case .observatory: ObservatoryMomentGround(model: model)
            case .gate: GateMomentGround(model: model)
            default: ModernMomentGround(model: model)
            }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: Until a look has its own

struct LookPlainVersus: View {
    let model: LookVersusModel

    var body: some View {
        let half = model.size.height / 2, came = model.phase >= 1, leaving = model.phase >= 3
        ZStack(alignment: .top) {
            ArenaGlass.ground
            HStack(spacing: 2) { ForEach(model.opponents) { side($0, height: half) } }
                .frame(height: half).offset(y: came && !leaving ? 0 : -half)
            side(model.you, height: half).frame(height: half).offset(y: came && !leaving ? half : 2 * half)
        }
        .frame(width: model.size.width, height: model.size.height).clipped()
    }

    private func side(_ seat: LookVersusModel.Seat, height: CGFloat) -> some View {
        ArenaArt(name: seat.commander, variant: .inspection, focus: 0.2)
            .overlay(alignment: seat.mine ? .bottomLeading : .topLeading) {
                Text(seat.title).font(ArenaMenuStyle.title(34)).foregroundStyle(ArenaMenuStyle.onArt).shadow(color: .black, radius: 6)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .padding(.horizontal, 20).padding(.top, model.insets.top + 8).padding(.bottom, model.insets.bottom + 16)
            }
    }
}

struct LookPlainTurnWord: View {
    let title: String
    let mine: Bool

    var body: some View {
        LookBigWord(text: title, pace: 1.7) {
            Text(title).font(ArenaMenuStyle.title(38)).foregroundStyle(ArenaMenuStyle.onArt).shadow(color: .black.opacity(0.85), radius: 5).lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(width: 360, height: 90)
    }
}

struct LookPlainMomentGround: View {
    let model: LookMomentModel

    var body: some View {
        LookGround(page: .choice)
            .overlay {
                GeometryReader { proxy in
                    RadialGradient(colors: [model.tint.opacity(model.kind == .rise ? 0.35 : 0.1), .clear], center: UnitPoint(x: 0.5, y: model.middle), startRadius: 0, endRadius: proxy.size.width * 0.9)
                        .opacity(model.landed ? 1 : 0)
                }
            }
    }
}
