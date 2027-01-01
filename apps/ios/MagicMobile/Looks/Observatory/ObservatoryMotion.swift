import SwiftUI

// How Observatory moves (docs/MOTION.md): on orbits. Things glide along a wire, come to rest without a bounce and light up as they
// arrive; words are stars first. Nothing strikes and nothing bursts.

// MARK: From page to page

/// A lens opens from the middle: a brass ring with its marks, the night sky outside it.
struct ObservatorySweep: View {
    let p: CGFloat

    var body: some View {
        Canvas { context, size in
            // The sweep reaches 170 points past the page at both ends.
            let radius = LookSweep.radius(p, in: CGSize(width: size.width, height: size.height - 340)), middle = CGPoint(x: size.width / 2, y: size.height / 2)
            func ring(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: middle.x - r, y: middle.y - r, width: 2 * r, height: 2 * r)) }
            var outside = Path(CGRect(origin: .zero, size: size))
            outside.addPath(ring(radius))
            context.fill(outside, with: .color(Color(hex: ObservatoryStyle.night).opacity(min(1, p * 7))), style: FillStyle(eoFill: true))
            let fade = Double(min(1, p * 8))
            context.stroke(ring(radius + 7), with: .color(Color(hex: 0x6E5526).opacity(fade)), lineWidth: 14)
            context.stroke(ring(radius + 13), with: .color(ObservatoryStyle.brassBright.opacity(fade)), lineWidth: 1.5)
            context.stroke(ring(radius + 1), with: .color(ObservatoryStyle.brassBright.opacity(fade)), lineWidth: 2)
            context.stroke(Path { path in
                for mark in 0..<72 {
                    let angle = CGFloat(mark) / 72 * 2 * .pi + p * 0.5, from = radius + 3, to = radius + (mark % 6 == 0 ? 11 : 7)
                    path.move(to: CGPoint(x: middle.x + cos(angle) * from, y: middle.y + sin(angle) * from))
                    path.addLine(to: CGPoint(x: middle.x + cos(angle) * to, y: middle.y + sin(angle) * to))
                }
            }, with: .color(ObservatoryStyle.brassBright.opacity(0.8 * fade)), lineWidth: 1)
        }
    }
}

// MARK: The table meets

/// Two lenses travel along one orbit until they stand in line. The names are outside their glass.
struct ObservatoryVersus: View {
    let model: LookVersusModel

    private var size: CGSize { model.size }
    private var came: Bool { model.phase >= 1 }
    private var met: Bool { model.phase >= 2 }
    private var leaving: Bool { model.phase >= 3 }

    var body: some View {
        let w = size.width, top = max(model.insets.top, 20), foot = size.height - max(model.insets.bottom, 12), middle = (top + foot) / 2, many = model.opponents.count > 1
        // A name's room is 62 high, the gap between the glasses 46.
        let glass = min((foot - top - 2 * 62 - 46) / 2, w * 0.76)
        ZStack(alignment: .topLeading) {
            ObservatoryGround(page: .play).frame(width: w, height: size.height).clipped().opacity(leaving ? 0 : 1)
            Orbit().trim(from: 0, to: came ? 1 : 0).stroke(ObservatoryStyle.wireLit, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .frame(width: w, height: size.height).opacity(leaving ? 0 : 0.75).animation(.easeInOut(duration: 0.6), value: came)
            if many { row(top: top, bottom: middle - 23) } else if let one = model.opponents.first {
                lens(one, across: glass).position(x: w * 0.5 + 14, y: top + 62 + glass / 2).offset(x: came ? 0 : w * 1.1, y: came ? 0 : -130)
                name(one, size: 36).frame(width: w - 32, height: 58).position(x: w / 2, y: top + 29)
            }
            lens(model.you, across: glass).position(x: w * 0.5 - 14, y: foot - 62 - glass / 2).offset(x: came ? 0 : -w * 1.1, y: came ? 0 : 130)
            name(model.you, size: 36).frame(width: w - 32, height: 58).position(x: w / 2, y: foot - 29)
            if met, !leaving {
                LookBigWord(text: "VS", pace: 1.2) { Text(verbatim: "VS").font(ObservatoryStyle.font(.title, size: 31)).foregroundStyle(ObservatoryStyle.brassBright).fixedSize() }
                    .background { RadialGradient(colors: [ObservatoryStyle.glow.opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: 60).frame(width: 120, height: 120) }
                    .position(x: w / 2, y: middle)
            }
        }
        .animation(.timingCurve(0.22, 0.8, 0.2, 1, duration: 0.62), value: came)
        .animation(.easeIn(duration: 0.28), value: leaving)
        .frame(width: w, height: size.height, alignment: .topLeading)
        .clipped()
    }

    private struct Orbit: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.maxX + 20, y: rect.height * 0.12))
                path.addCurve(to: CGPoint(x: rect.minX - 20, y: rect.height * 0.88), control1: CGPoint(x: -rect.width * 0.55, y: rect.height * 0.34),
                              control2: CGPoint(x: rect.width * 1.55, y: rect.height * 0.66))
            }
        }
    }

    private func lens(_ seat: LookVersusModel.Seat, across: CGFloat) -> some View {
        let glass = across * 0.865
        return ObservatoryFigureArt(name: seat.commander, finds: false) { art, _ in
            ZStack {
                Circle().fill(Color(hex: ObservatoryStyle.night)).frame(width: glass, height: glass)
                if let art { ObservatoryRoundArt(art: art, head: nil, diameter: glass).transition(.opacity) }
                Circle().fill(RadialGradient(stops: [.init(color: ObservatoryStyle.shade.opacity(0), location: 0.82), .init(color: ObservatoryStyle.shade.opacity(0.7), location: 1)],
                                             center: .center, startRadius: 0, endRadius: glass / 2)).frame(width: glass, height: glass)
                Image("observatory-ring").resizable().interpolation(.high).frame(width: across, height: across)
            }
        }
        .frame(width: across, height: across)
        .background { Circle().fill(ObservatoryStyle.glow.opacity(met ? 0.5 : 0)).blur(radius: 22).animation(.easeOut(duration: 0.4), value: met) }
        // The glass is looked through: it grows past the eye as the table opens.
        .scaleEffect(leaving ? 1.5 : 1).opacity(leaving ? 0 : 1)
    }

    private func row(top: CGFloat, bottom: CGFloat) -> some View {
        let w = size.width, count = CGFloat(model.opponents.count), each = (w - 12) / count, across = min(each - 4, 178)
        return ZStack(alignment: .topLeading) {
            ForEach(Array(model.opponents.enumerated()), id: \.element.id) { index, seat in
                let x = 6 + each * (CGFloat(index) + 0.5), low = CGFloat(index == 1 && count > 2 ? 34 : 0)
                lens(seat, across: across).position(x: x, y: top + 76 + across / 2 + low)
                name(seat, size: 21).frame(width: each - 6, height: 52).position(x: x, y: top + 76 + across + low + 30)
            }
            .offset(x: came ? 0 : w * 1.1, y: came ? 0 : -90)
        }
        .frame(width: w, height: bottom, alignment: .topLeading)
    }

    private func name(_ seat: LookVersusModel.Seat, size: CGFloat) -> some View {
        VStack(spacing: 1) {
            Group {
                if met { LookBigWord(text: seat.title, delay: seat.mine ? 0.1 : 0, pace: 1.3) { title(seat.title, size) } } else { title(seat.title, size).opacity(0) }
            }
            .shadow(color: ObservatoryStyle.shade, radius: 4)
            if let player = seat.name {
                HStack(spacing: 5) {
                    if let tier = seat.tier { RankEmblem(tier: tier, size: size > 30 ? 22 : 17) }
                    Text(player).font(ObservatoryStyle.font(.name, size: size > 30 ? 17 : 14)).foregroundStyle(ObservatoryStyle.mist).lineLimit(1).minimumScaleFactor(0.85)
                }
                .opacity(met ? 1 : 0)
            }
        }
        .opacity(leaving ? 0 : 1)
    }

    private func title(_ text: String, _ size: CGFloat) -> some View {
        Text(text).font(ObservatoryStyle.font(.title, size: size)).foregroundStyle(ObservatoryStyle.title).lineLimit(1).minimumScaleFactor(0.5)
    }
}

// MARK: Whose turn it is

/// The words come on as stars while a planet runs along the wire under them.
struct ObservatoryTurnWord: View {
    let title: String
    let mine: Bool
    @State private var along: CGFloat = 0

    var body: some View {
        LookBigWord(text: title, pace: 1.6) {
            Text(title).font(ObservatoryStyle.font(.title, size: 44)).foregroundStyle(mine ? ObservatoryStyle.brassBright : Color(hex: ObservatoryStyle.ice))
                .lineLimit(1).minimumScaleFactor(0.5)
        }
        .shadow(color: ObservatoryStyle.shade.opacity(0.95), radius: 7)
        .frame(width: 340, height: 60)
        .overlay(alignment: .bottom) { ObservatoryWire(share: along, traveller: 15, rise: 9, inset: 10).frame(width: 300, height: 26).offset(y: 20) }
        .frame(width: 360, height: 90)
        .onAppear { withAnimation(.easeInOut(duration: 0.55)) { along = 1 } }
    }
}

// MARK: A new rank, an award, a reward

/// An eclipse: what was won stands on the dark disc and the corona comes up round it. After a loss only the night sky.
struct ObservatoryMomentGround: View {
    let model: LookMomentModel
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, landed = model.landed || reduceMotion, won = model.kind == .rise
            // The disc's middle is at 0.49, 0.425 of the painting and 0.52 of its width across.
            let wide = min(size.width * 1.34, 620), tall = wide * 1500 / 1170, y = size.height * model.middle
            ZStack(alignment: .topLeading) {
                ObservatoryGround(page: .draft).frame(width: size.width, height: size.height).clipped().saturation(won ? 1 : 0.35).brightness(won ? 0 : -0.06)
                if won {
                    Image("observatory-corona").resizable().interpolation(.high).frame(width: wide, height: tall)
                        .mask { RadialGradient(stops: [.init(color: .black, location: 0.62), .init(color: .clear, location: 1)], center: UnitPoint(x: 0.49, y: 0.425), startRadius: 0, endRadius: wide * 0.56) }
                        .scaleEffect(landed ? 1 : 0.82, anchor: UnitPoint(x: 0.49, y: 0.425)).opacity(landed ? 1 : 0)
                        .offset(x: size.width / 2 - wide * 0.49, y: y - tall * 0.425)
                        .animation(reduceMotion ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.9), value: model.landed)
                }
            }
        }
    }
}
