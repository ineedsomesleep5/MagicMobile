import SwiftUI

// How Modern moves (docs/MOTION.md): like a magazine being laid out. A thin line is drawn, and what belongs to it comes out from behind
// it. Nothing bounces, glows or bursts.

// MARK: From page to page

/// The fold passing over the page: one hairline with a breath of light behind it.
struct ModernSweep: View {
    let p: CGFloat
    let heading: CGFloat

    var body: some View {
        GeometryReader { proxy in
            LinearGradient(colors: [ModernStyle.ink.opacity(0), ModernStyle.ink.opacity(0.10)], startPoint: .leading, endPoint: .trailing)
                .frame(width: 120)
                .overlay(alignment: .trailing) { ModernStyle.gold.frame(width: 1.5) }
                .scaleEffect(x: heading > 0 ? -1 : 1)
                .offset(x: heading > 0 ? proxy.size.width * (1 - p) : proxy.size.width * p - 120)
                .opacity(1 - p * p)
        }
    }
}

// MARK: The table meets

/// A spread: one line across the page, their picture over it and yours under it, every name in the white space outside.
struct ModernVersus: View {
    let model: LookVersusModel

    private var size: CGSize { model.size }
    private var came: Bool { model.phase >= 1 }
    private var met: Bool { model.phase >= 2 }
    private var leaving: Bool { model.phase >= 3 }

    var body: some View {
        let middle = size.height / 2, top = max(model.insets.top, 20), foot = max(model.insets.bottom, 14), many = model.opponents.count > 1
        let head: CGFloat = top + (many ? 62 : 90), end: CGFloat = foot + 90
        ZStack(alignment: .topLeading) {
            ModernStyle.ground.opacity(leaving ? 0 : 1)
            HStack(spacing: 2) { ForEach(model.opponents) { picture($0, height: middle - 1 - head, fade: .top) } }
                .frame(width: size.width, height: middle - 1 - head)
                .offset(y: came && !leaving ? 0 : middle - head).clipped().offset(y: head)
            picture(model.you, height: size.height - end - middle - 1, fade: .bottom)
                .frame(width: size.width, height: size.height - end - middle - 1)
                .offset(y: came && !leaving ? 0 : -(size.height - end - middle)).clipped().offset(y: middle + 1)
            if many {
                HStack(alignment: .bottom, spacing: 2) { ForEach(model.opponents) { name($0, size: 21, centred: true).padding(.horizontal, 7).frame(maxWidth: .infinity) } }
                    .frame(width: size.width, height: 56, alignment: .bottom).offset(y: top)
            } else if let one = model.opponents.first {
                name(one, size: 50, centred: false).padding(.horizontal, 20).frame(width: size.width, height: 84, alignment: .bottomLeading).offset(y: top)
            }
            name(model.you, size: 50, centred: false).padding(.horizontal, 20).frame(width: size.width, height: 84, alignment: .topLeading).offset(y: size.height - end + 4)
            rule.offset(y: middle - 15)
        }
        .animation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.5), value: came)
        .animation(.timingCurve(0.5, 0, 0.8, 0.4, duration: 0.26), value: leaving)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }

    private func picture(_ seat: LookVersusModel.Seat, height: CGFloat, fade: UnitPoint) -> some View {
        ArenaArt(name: seat.commander, variant: .inspection, focus: 0.2)
            .overlay {
                LinearGradient(stops: [.init(color: ModernStyle.ground, location: 0), .init(color: ModernStyle.ground.opacity(0.35), location: 0.10), .init(color: ModernStyle.ground.opacity(0), location: 0.24)],
                               startPoint: fade, endPoint: fade == .top ? .bottom : .top)
            }
    }

    private func name(_ seat: LookVersusModel.Seat, size: CGFloat, centred: Bool) -> some View {
        VStack(alignment: centred ? .center : .leading, spacing: 0) {
            if !seat.mine { player(seat, small: centred) }
            Group {
                if met { LookBigWord(text: seat.title, delay: seat.mine ? 0.1 : 0, pace: 1.3) { title(seat.title, size) } } else { title(seat.title, size).opacity(0) }
            }
            if seat.mine { player(seat, small: false) }
        }
        .opacity(leaving ? 0 : 1)
    }

    private func title(_ text: String, _ size: CGFloat) -> some View {
        Text(text).font(ModernStyle.font(.serif(.heavy), size: size)).tracking(-0.03 * size).foregroundStyle(ModernStyle.accentFill(0xF2DCAE))
            .lineLimit(1).minimumScaleFactor(0.45)
    }

    @ViewBuilder private func player(_ seat: LookVersusModel.Seat, small: Bool) -> some View {
        if let player = seat.name {
            HStack(spacing: 6) {
                if let tier = seat.tier { RankEmblem(tier: tier, size: small ? 18 : 24) }
                Text(player).font(ModernStyle.font(.serif(.semibold), size: small ? 14 : 18)).foregroundStyle(Color(hex: 0xC9C3B8)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .opacity(met ? 1 : 0)
        }
    }

    private var rule: some View {
        HStack(spacing: 12) {
            ModernStyle.gold.frame(height: 1.5).scaleEffect(x: came && !leaving ? 1 : 0, anchor: .leading)
            Text(verbatim: "vs").font(ModernStyle.font(.serif(.bold), size: 25)).italic().foregroundStyle(ModernStyle.gold).fixedSize().opacity(met && !leaving ? 1 : 0).offset(y: -3)
            ModernStyle.gold.frame(height: 1.5).scaleEffect(x: came && !leaving ? 1 : 0, anchor: .trailing)
        }
        .frame(width: size.width, height: 30)
        .background { ModernStyle.ground.frame(width: 56, height: 30).opacity(met && !leaving ? 1 : 0) }
    }
}

// MARK: Whose turn it is

struct ModernTurnWord: View {
    let title: String
    let mine: Bool

    var body: some View {
        LookBigWord(text: title, pace: 1.6) {
            Text(title).font(ModernStyle.font(.serif(.heavy), size: 46)).tracking(-1.3)
                .foregroundStyle(mine ? ModernStyle.accentFill(0xF2DCAE) : ModernStyle.accentFill(0xC4D0F4))
                .lineLimit(1).minimumScaleFactor(0.5)
        }
        .shadow(color: .black.opacity(0.9), radius: 7, y: 1)
        .frame(width: 350, height: 90)
    }
}

// MARK: A new rank, an award, a reward

/// The page goes dark round one light, and a hairline is drawn round what was won.
struct ModernMomentGround: View {
    let model: LookMomentModel
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let u = LookMomentModel.unit(proxy.size), spot = model.spot(in: proxy.size), landed = model.landed || reduceMotion, won = model.kind == .rise, ring = u * 0.76
            ZStack {
                ModernStyle.ground
                RadialGradient(colors: [model.tint.opacity(won ? 0.34 : 0.10), model.tint.opacity(won ? 0.10 : 0.03), .clear], center: .center, startRadius: 0, endRadius: u * 0.8)
                    .frame(width: u * 1.6, height: u * 1.6).position(spot).opacity(landed ? 1 : 0).animation(.easeOut(duration: 0.5), value: model.landed)
                if won {
                    Circle().trim(from: 0, to: landed ? 1 : 0).stroke(ModernStyle.gold.opacity(0.9), lineWidth: 1.5).rotationEffect(.degrees(-90))
                        .frame(width: ring, height: ring).position(spot)
                        .animation(reduceMotion ? nil : .timingCurve(0.3, 0, 0.1, 1, duration: 0.8), value: model.landed)
                }
            }
        }
    }
}
