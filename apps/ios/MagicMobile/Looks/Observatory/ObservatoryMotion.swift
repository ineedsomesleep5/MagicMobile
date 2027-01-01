import SwiftUI

// How Observatory moves (docs/MOTION.md): on orbits. Things glide along a wire, come to rest without a bounce and light up as they
// arrive; words are stars first. Nothing strikes and nothing bursts.

// MARK: From page to page

/// A lens opens from the middle: a brass ring with its marks.
struct ObservatorySweep: View {
    let p: CGFloat
    /// The night sky outside it.
    let bare: Bool

    var body: some View {
        Canvas { context, size in
            // The sweep reaches 170 points past the page at both ends.
            let radius = LookSweep.radius(p, in: CGSize(width: size.width, height: size.height - 340)), middle = CGPoint(x: size.width / 2, y: size.height / 2)
            func ring(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: middle.x - r, y: middle.y - r, width: 2 * r, height: 2 * r)) }
            var outside = Path(CGRect(origin: .zero, size: size))
            outside.addPath(ring(radius))
            if bare { context.fill(outside, with: .color(Color(hex: ObservatoryStyle.night).opacity(min(1, p * 7))), style: FillStyle(eoFill: true)) }
            LookSweep.hold(size, in: &context)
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

    private func lens(_ seat: LookVersusModel.Seat, across: CGFloat) -> some View { ObservatorySeatLens(seat: seat, across: across, met: met, leaving: leaving) }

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

    private func name(_ seat: LookVersusModel.Seat, size: CGFloat) -> some View { ObservatorySeatName(seat: seat, size: size, met: met, leaving: leaving) }
}

/// A commander behind the great glass.
private struct ObservatorySeatLens: View {
    let seat: LookVersusModel.Seat
    let across: CGFloat
    let met: Bool, leaving: Bool
    /// How much nearer than the whole picture one looks; the head stays in the glass.
    var near: CGFloat = 1

    var body: some View {
        let glass = across * 0.865
        ObservatoryFigureArt(name: seat.commander, finds: false) { art, _ in
            ZStack {
                Circle().fill(Color(hex: ObservatoryStyle.night)).frame(width: glass, height: glass)
                if let art {
                    Group { if near > 1 { closer(art, glass) } else { ObservatoryRoundArt(art: art, head: nil, diameter: glass) } }.transition(.opacity)
                }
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

    private func closer(_ art: UIImage, _ glass: CGFloat) -> some View {
        let ratio = art.size.width / max(art.size.height, 1), known = ArtFocus.head(art), head = known ?? CGPoint(x: 0.5, y: 0.34)
        // Where nobody knows the head, one stays further off.
        let high = glass * max(1, 1 / ratio) * (known == nil ? min(near, 1.25) : near), wide = high * ratio
        return Image(uiImage: art).resizable().interpolation(.high).frame(width: wide, height: high)
            .offset(x: min(0, max(glass - wide, glass / 2 - wide * head.x)), y: min(0, max(glass - high, glass * 0.46 - high * head.y)))
            .frame(width: glass, height: glass, alignment: .topLeading).clipShape(Circle())
    }
}

/// The commander's name, and the player with their rank under it.
private struct ObservatorySeatName: View {
    let seat: LookVersusModel.Seat
    let size: CGFloat
    let met: Bool, leaving: Bool

    var body: some View {
        VStack(spacing: 1) {
            Group {
                if met { LookBigWord(text: seat.title, delay: seat.mine ? 0.1 : 0, pace: 1.3) { title } } else { title.opacity(0) }
            }
            .shadow(color: ObservatoryStyle.shade, radius: 4)
            if let player = seat.name {
                HStack(spacing: 5) {
                    if let tier = seat.tier { RankEmblem(tier: tier, size: size > 30 ? 22 : 17) }
                    Text(player).font(ObservatoryStyle.font(.name, size: size > 30 ? 17 : 14)).foregroundStyle(ObservatoryStyle.mist).lineLimit(1).minimumScaleFactor(size > 30 ? 0.8 : 0.93)
                }
                .opacity(met ? 1 : 0)
            }
        }
        .opacity(leaving ? 0 : 1)
    }

    private var title: some View {
        Text(seat.title).font(ObservatoryStyle.font(.title, size: size)).foregroundStyle(ObservatoryStyle.title).lineLimit(1).minimumScaleFactor(max(0.5, 13 / size))
    }
}

/// The phone on its side: two great glasses on one orbit, you at the left. Two or three others are smaller glasses on that orbit.
struct ObservatorySideVersus: View {
    let model: LookVersusModel

    private var came: Bool { model.phase >= 1 }
    private var met: Bool { model.phase >= 2 }
    private var leaving: Bool { model.phase >= 3 }
    private var duel: Bool { model.opponents.count < 2 }
    /// Where a glass stands, and the size of the name under it.
    private struct Place {
        let middle: CGPoint, across: CGFloat, letters: CGFloat
        var words: CGFloat { letters > 30 ? 60 : 48 }
    }

    var body: some View {
        let w = model.size.width, h = model.size.height, places = places(), word = meeting(places)
        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                ObservatoryGround(page: .play).frame(width: w, height: h).clipped()
                Image("observatory-chart").resizable().frame(width: w, height: w * 1.5).opacity(0.1).frame(width: w, height: h).clipped()
                // Night behind VS: the painting's brightest arm runs there.
                Ellipse().fill(RadialGradient(colors: [ObservatoryStyle.page, ObservatoryStyle.page.opacity(0.8), ObservatoryStyle.page.opacity(0)], center: .center, startRadius: 0, endRadius: h * 0.5))
                    .frame(width: h, height: h).scaleEffect(x: 0.72, y: 1.25).position(word)
                orbit
                // Your light is the sun's, theirs the moon's; VS stands where they meet.
                Group {
                    light(0xE08A1E).position(x: word.x - h * 0.17, y: word.y)
                    light(0x3C86FF).position(x: word.x + h * 0.17, y: word.y)
                }
                .blendMode(.plusLighter).opacity(met ? 1 : 0).animation(.easeOut(duration: 0.45), value: met)
            }
            .opacity(leaving ? 0 : 1)
            ForEach(Array(zip([model.you] + model.opponents, places).enumerated()), id: \.element.0.id) { index, pair in
                let (seat, place) = pair, side: CGFloat = seat.mine ? -1 : 1
                ObservatorySeatLens(seat: seat, across: place.across, met: met, leaving: leaving, near: place.across > h * 0.6 ? 1.9 : 1.6).position(place.middle)
                    .offset(x: came ? 0 : side * w * 0.75, y: came ? 0 : -side * h * 0.3)
                    .animation(.timingCurve(0.22, 0.8, 0.2, 1, duration: 0.62).delay(0.05 * Double(max(0, index - 1))), value: came)
                ObservatorySeatName(seat: seat, size: place.letters, met: met, leaving: leaving).frame(width: place.across * 0.94, height: place.words)
                    .position(x: place.middle.x, y: place.middle.y + (place.across + place.words) / 2)
            }
            if met, !leaving {
                LookBigWord(text: "VS", pace: 1.2) { Text(verbatim: "VS").font(ObservatoryStyle.font(.title, size: duel ? 46 : 34)).foregroundStyle(ObservatoryStyle.brassBright).fixedSize() }
                    .shadow(color: ObservatoryStyle.shade, radius: 5).position(word)
            }
        }
        .frame(width: w, height: h, alignment: .topLeading)
        .clipped()
        .animation(.easeIn(duration: 0.28), value: leaving)
    }

    /// You, then everyone else from left to right.
    private func places() -> [Place] {
        let w = model.size.width, h = model.size.height, count = model.opponents.count, foot = h - max(model.insets.bottom, 8)
        let left = max(model.insets.leading, 6), right = w - max(model.insets.trailing, 6)
        let great = min(h * (count < 3 ? 0.77 : 0.7), foot - 66, duel ? (right - left - 76) / 2 : w * 0.38), y = foot - 60 - great / 2
        let you = Place(middle: CGPoint(x: left + great / 2, y: y), across: great, letters: duel ? 38 : 32)
        guard !duel else { return [you, Place(middle: CGPoint(x: right - great / 2, y: y), across: great, letters: 38)] }
        let from = left + great + 10, each = (right - from) / CGFloat(count), across = min(each * 1.04, h * 0.52), low = min(foot - 48 - across / 2, h * 0.6)
        // Every second one stands higher, its name beside its neighbours' glasses.
        return [you] + (0..<count).map { Place(middle: CGPoint(x: from + each * (CGFloat($0) + 0.5), y: $0 == 1 ? low - h * 0.17 : low), across: across, letters: count == 2 ? 27 : 22) }
    }

    /// VS: between two great glasses, or over the first small one.
    private func meeting(_ places: [Place]) -> CGPoint {
        duel ? CGPoint(x: (places[0].middle.x + places[1].middle.x) / 2, y: places[0].middle.y) : CGPoint(x: places[1].middle.x - 4, y: places[1].middle.y - places[1].across / 2 - 28)
    }

    private func light(_ color: UInt32) -> some View {
        Circle().fill(RadialGradient(colors: [Color(hex: color, opacity: 0.55), Color(hex: color, opacity: 0)], center: .center, startRadius: 0, endRadius: model.size.height * 0.5))
            .frame(width: model.size.height, height: model.size.height)
    }

    /// One wire behind everyone, drawn as they come; a planet of each side stands on it. With several it keeps above their names.
    private var orbit: some View {
        let w = model.size.width, h = model.size.height, wide = w * 0.97, high = h * (duel ? 0.66 : 0.56)
        func planet(_ name: String, _ size: CGFloat, at degrees: CGFloat) -> some View {
            Image(name).resizable().frame(width: size, height: size).offset(x: wide / 2 * cos(degrees * .pi / 180), y: high / 2 * sin(degrees * .pi / 180)).opacity(met ? 1 : 0)
        }
        return ZStack {
            Ellipse().trim(from: 0, to: came ? 1 : 0).stroke(ObservatoryStyle.casing, lineWidth: 4)
            Ellipse().trim(from: 0, to: came ? 1 : 0).stroke(ObservatoryStyle.wireLit, lineWidth: 1.8)
            planet("observatory-planet-gold", 28, at: -96)
            planet("observatory-planet-ice", 24, at: duel ? 85 : -42)
        }
        .frame(width: wide, height: high).rotationEffect(.degrees(-7)).position(x: w / 2, y: h * (duel ? 0.4 : 0.35))
        .animation(.easeInOut(duration: 0.6), value: came).animation(.easeOut(duration: 0.3), value: met)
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
            // The result's corona without its planets and their orbits, which ran through the words (scripts/looks/eclipse.swift). The disc is
            // 0.66 of the painting across.
            let wide = LookMomentModel.unit(size) * 1.06, spot = model.spot(in: size)
            ZStack(alignment: .topLeading) {
                ObservatoryGround(page: .draft).frame(width: size.width, height: size.height).clipped().saturation(won ? 1 : 0.35).brightness(won ? 0 : -0.06)
                if won {
                    Image("observatory-eclipse").resizable().interpolation(.high).frame(width: wide, height: wide)
                        .mask { RadialGradient(stops: [.init(color: .black, location: 0.72), .init(color: .clear, location: 1)], center: .center, startRadius: 0, endRadius: wide * 0.46) }
                        .scaleEffect(landed ? 1 : 0.82).opacity(landed ? 1 : 0)
                        .offset(x: spot.x - wide / 2, y: spot.y - wide / 2)
                        .animation(reduceMotion ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.9), value: model.landed)
                }
            }
        }
    }
}
