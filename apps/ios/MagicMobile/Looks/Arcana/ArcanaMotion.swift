import SwiftUI

// How Arcana moves (docs/MOTION.md): gold leaf runs over the paper and what it has passed is there; cards are dealt and laid straight.
// Calm and exact, with a few glints; nothing bursts.

// MARK: From page to page

/// The gilder's edge: a narrow band of leaf crosses, the finished page behind it.
struct ArcanaSweep: View {
    let p: CGFloat
    let heading: CGFloat
    /// Blank paper before it.
    let bare: Bool

    var body: some View {
        Canvas { context, size in
            let x = LookSweep.edge(p, width: size.width, heading: heading), ahead: CGFloat = heading > 0 ? 1 : -1
            let blank = CGRect(x: heading > 0 ? x : 0, y: 0, width: heading > 0 ? size.width - x : x, height: size.height)
            if bare { context.fill(Path(blank), with: .color(Color(hex: ArcanaStyle.paper).opacity(min(1, p * 7)))) }
            LookSweep.hold(size, in: &context)
            let band = CGRect(x: min(x, x + ahead * 30), y: 0, width: 30, height: size.height)
            let far = ahead > 0 ? band.maxX : band.minX
            context.fill(Path(band), with: .linearGradient(Gradient(colors: [Color(hex: 0xC08B28), Color(hex: 0xFFF1C2), Color(hex: ArcanaStyle.foilLine), Color(hex: ArcanaStyle.foilLine, opacity: 0)]),
                                                           startPoint: CGPoint(x: x, y: 0), endPoint: CGPoint(x: far, y: 0)))
            for index in 0..<9 {
                let y = size.height * (0.06 + 0.88 * LookLetterStage.chance(index, 3)), side = ahead * (34 + 46 * LookLetterStage.chance(index, 4))
                let flare = max(0, sin((p * 2.4 + LookLetterStage.chance(index, 5)) * .pi))
                context.fill(LookLetterStage.star(CGPoint(x: x + side, y: y), 3 + 7 * flare), with: .color(Color(hex: 0xC08B28, opacity: Double(flare))))
            }
        }
    }
}

// MARK: The table meets

/// Their card is laid on the right, yours on the left, each with its name on its own panel; the sun between them says what comes.
struct ArcanaVersus: View {
    let model: LookVersusModel

    private var size: CGSize { model.size }
    private var came: Bool { model.phase >= 1 }
    private var met: Bool { model.phase >= 2 }
    private var leaving: Bool { model.phase >= 3 }

    var body: some View {
        Group { if size.width > size.height { sideways } else { upright } }
            .animation(.timingCurve(0.2, 0.9, 0.25, 1, duration: 0.5), value: came)
            .animation(.easeIn(duration: 0.28), value: leaving)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
    }

    /// The phone on its side: two cards as high as the page, and the names on the diagonal between them, each beside its own card.
    private var sideways: some View {
        let w = size.width, h = size.height, edge = max(model.insets.leading, model.insets.trailing, 16), top: CGFloat = 16, foot = h - max(model.insets.bottom, 14)
        let many = model.opponents.count > 1, wide = min((foot - top) / ArcanaTarot.ratio, many ? w * 0.28 : w), high = foot - top, room = w - 2 * (edge + wide) - 24
        return ZStack(alignment: .topLeading) {
            ArcanaGround(page: .play).frame(width: w, height: h).clipped().opacity(leaving ? 0 : 1)
            sun.position(x: many ? edge + wide + 62 : w / 2, y: h / 2)
            if many {
                row(top: top, bottom: foot, from: edge + wide + 118, wide: w - 2 * edge - wide - 118)
            } else if let one = model.opponents.first {
                card(one, wide, plate: one.name).rotationEffect(.degrees(came ? 1.6 : 24), anchor: .bottomTrailing).position(x: w - edge - wide / 2, y: top + high / 2)
                    .offset(x: came && !leaving ? 0 : w * 0.7, y: came ? 0 : -90)
                beside(one, .trailing).frame(width: room, height: h / 2 - 66, alignment: .topTrailing).offset(x: edge + wide + 12, y: top + 8)
                beside(model.you, .leading).frame(width: room, height: h / 2 - 66, alignment: .bottomLeading).offset(x: edge + wide + 12, y: h / 2 + 66 - (h - foot) - 2)
            }
            card(model.you, wide, plate: many ? nil : model.you.name).rotationEffect(.degrees(came ? -1.6 : -24), anchor: .bottomLeading).position(x: edge + wide / 2, y: top + high / 2)
                .offset(x: came && !leaving ? 0 : -w * 0.7, y: came ? 0 : 90)
        }
    }

    /// The commander in the page's own letters and the rank; the player's name is on the card's plate.
    private func beside(_ seat: LookVersusModel.Seat, _ edge: HorizontalAlignment) -> some View {
        VStack(alignment: edge, spacing: 4) {
            Group {
                if met { LookBigWord(text: seat.title, delay: seat.mine ? 0.1 : 0, pace: 1.3) { words(seat.title, 38) } } else { words(seat.title, 38).opacity(0) }
            }
            if let tier = seat.tier { RankEmblem(tier: tier, size: 46).opacity(met ? 1 : 0).animation(.easeOut(duration: 0.3), value: met) }
        }
        .opacity(leaving ? 0 : 1)
    }

    private var sun: some View {
        Image("arcana-sun").resizable().interpolation(.high).frame(width: 126, height: 126)
            .scaleEffect(met ? 1 : 0.3).rotationEffect(.degrees(met ? 0 : -70)).opacity(met && !leaving ? 1 : 0)
            .overlay {
                if met, !leaving {
                    LookBigWord(text: "VS", delay: 0.12) { Text(verbatim: "VS").font(ArcanaStyle.font(.title, 30)).foregroundStyle(Color(hex: ArcanaStyle.ivory)).fixedSize() }
                }
            }
            .animation(.spring(response: 0.5, dampingFraction: 0.9), value: met)
    }

    private var upright: some View {
        let w = size.width, top = max(model.insets.top, 20) + 6, foot = size.height - max(model.insets.bottom, 12) - 4, middle = (top + foot) / 2
        let tall = (foot - top) / 2 - 10, wide = min(tall / ArcanaTarot.ratio, w * 0.66), high = ArcanaTarot.height(wide), many = model.opponents.count > 1
        return ZStack(alignment: .topLeading) {
            ArcanaGround(page: .play).frame(width: w, height: size.height).clipped().opacity(leaving ? 0 : 1)
            sun.position(x: many ? w * 0.84 : w * 0.165, y: many ? middle + 64 : middle - 16)
            if many { row(top: top, bottom: middle - 6, from: 0, wide: w) } else if let one = model.opponents.first {
                card(one, wide).position(x: w - wide / 2 - 12, y: top + high / 2)
                    .rotationEffect(.degrees(came ? 1.6 : 24), anchor: .topTrailing).offset(x: came ? 0 : w, y: came ? 0 : -120)
                    .offset(x: leaving ? w * 1.1 : 0)
                person(one, width: w - wide - 26).position(x: (w - wide - 12) / 2, y: top + 74)
            }
            card(model.you, wide).position(x: wide / 2 + 12, y: foot - high / 2)
                .rotationEffect(.degrees(came ? -1.6 : -24), anchor: .bottomLeading).offset(x: came ? 0 : -w, y: came ? 0 : 120)
                .offset(x: leaving ? -w * 1.1 : 0)
            person(model.you, width: w - wide - 26).position(x: w - (w - wide - 12) / 2, y: foot - 74)
        }
    }

    private func card(_ seat: LookVersusModel.Seat, _ width: CGFloat, plate: String? = nil) -> some View {
        ArcanaTarot(name: seat.commander.isEmpty ? nil : seat.commander, title: plate ?? ModernName.short(seat.title, legendary: true) { ArcanaArt.width($0, .title, 15 * width / 232) < width * 0.62 }, width: width)
            .shadow(color: Color(hex: ArcanaStyle.ink, opacity: 0.35), radius: 12, x: 2, y: 9)
    }

    private func row(top: CGFloat, bottom: CGFloat, from x: CGFloat, wide w: CGFloat) -> some View {
        let count = CGFloat(model.opponents.count), wide = min((w - 24 - 8 * (count - 1)) / count, 168), high = ArcanaTarot.height(wide)
        return HStack(alignment: .top, spacing: 8) {
            ForEach(Array(model.opponents.enumerated()), id: \.element.id) { index, seat in
                VStack(spacing: 7) {
                    ArcanaTarot(name: seat.commander, title: "", width: wide).shadow(color: Color(hex: ArcanaStyle.ink, opacity: 0.3), radius: 8, y: 6)
                    Group {
                        if met { LookBigWord(text: seat.title, delay: 0.05 * Double(index), pace: 1.3) { words(seat.title, 20, lines: 2) } } else { words(seat.title, 20, lines: 2).opacity(0) }
                    }
                    person(seat, width: wide)
                }
                .frame(width: wide)
                .rotationEffect(.degrees(came ? 0 : 14)).offset(x: came ? 0 : size.width, y: came ? 0 : -90)
                .animation(.timingCurve(0.2, 0.9, 0.25, 1, duration: 0.5).delay(0.06 * Double(index)), value: came)
                .offset(y: leaving ? -size.height * 0.6 : 0)
            }
        }
        .frame(width: w, height: bottom - top, alignment: .center).offset(x: x, y: top + max(0, (bottom - top - high - 80) * -0.2))
    }

    private func words(_ text: String, _ size: CGFloat, lines: Int = 1) -> some View {
        Text(ArcanaStyle.curly(text)).font(ArcanaStyle.font(.word, size)).foregroundStyle(ArcanaStyle.inkColor).lineLimit(lines).minimumScaleFactor(0.6).multilineTextAlignment(.center)
    }

    @ViewBuilder private func person(_ seat: LookVersusModel.Seat, width: CGFloat) -> some View {
        if seat.name != nil || seat.tier != nil {
            VStack(spacing: 5) {
                if let tier = seat.tier, width > 90 { RankEmblem(tier: tier, size: 46) }
                if let player = seat.name {
                    Text(player).font(ArcanaStyle.font(.text, 16)).foregroundStyle(ArcanaStyle.inkColor).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.82)
                }
            }
            .frame(width: width).opacity(met && !leaving ? 1 : 0).animation(.easeOut(duration: 0.3), value: met)
        }
    }
}

// MARK: Whose turn it is

/// Gilded letters between two stars.
struct ArcanaTurnWord: View {
    let title: String
    let mine: Bool
    @State private var lit = false

    var body: some View {
        HStack(spacing: 12) {
            star
            LookBigWord(text: title, pace: 1.5) {
                Text(ArcanaStyle.curly(title)).font(ArcanaStyle.font(.title, 44))
                    .foregroundStyle(Color(hex: mine ? 0xFFDF92 : 0xDCE6FF)).lineLimit(1).minimumScaleFactor(0.5)
            }
            .shadow(color: Color(hex: ArcanaStyle.shade, opacity: 0.95), radius: 6, y: 1)
            star
        }
        .frame(width: 360, height: 90)
        .onAppear { withAnimation(.easeOut(duration: 0.4).delay(0.15)) { lit = true } }
    }

    private var star: some View {
        ArcanaStar().fill(Color(hex: mine ? 0xFFDF92 : 0xDCE6FF)).frame(width: 20, height: 20).shadow(color: Color(hex: ArcanaStyle.shade, opacity: 0.9), radius: 4)
            .scaleEffect(lit ? 1 : 0).rotationEffect(.degrees(lit ? 0 : -90))
    }
}

// MARK: A new rank, an award, a reward

/// The sun opens behind what was won, over the garden. After a loss the same garden by moonlight, its gold gone.
struct ArcanaMomentGround: View {
    let model: LookMomentModel
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, spot = model.spot(in: proxy.size), landed = model.landed || reduceMotion, won = model.kind == .rise, sun = LookMomentModel.unit(size) * 1.16
            let paper = Color(hex: won ? ArcanaStyle.paper : 0xD9DFEB)
            ZStack(alignment: .topLeading) {
                paper
                ArcanaGarden(width: size.width).offset(y: size.height - size.width * 651 / 390 + 10).opacity(won ? 1 : 0.5).saturation(won ? 1 : 0.08).blendMode(won ? .normal : .multiply)
                ZStack {
                    Image("arcana-sun").resizable().interpolation(.high).frame(width: sun, height: sun).saturation(won ? 1 : 0.06).opacity(won ? 1 : 0.34)
                    Circle().fill(paper).frame(width: sun * 0.49, height: sun * 0.49)
                }
                .scaleEffect(landed ? 1 : 0.5).rotationEffect(.degrees(landed ? 0 : -38)).opacity(landed ? 1 : 0)
                .position(spot)
                .animation(reduceMotion ? nil : .timingCurve(0.16, 1, 0.3, 1, duration: 0.9), value: model.landed)
                // The words stand on calm paper.
                if size.width < size.height {
                    LinearGradient(stops: [.init(color: paper.opacity(0), location: 0), .init(color: paper.opacity(0.94), location: 0.16), .init(color: paper.opacity(0.9), location: 0.7),
                                           .init(color: paper.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                        .frame(height: size.height * 0.36).offset(y: spot.y + sun * 0.27)
                } else {
                    LinearGradient(colors: [paper.opacity(0), paper.opacity(0.92)], startPoint: .leading, endPoint: .trailing).frame(width: sun * 0.24)
                        .overlay(alignment: .leading) { paper.opacity(0.92).frame(width: size.width).offset(x: sun * 0.24) }.offset(x: spot.x + sun * 0.27)
                }
            }
        }
    }
}
