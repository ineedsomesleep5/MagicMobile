import SwiftUI

// How The Gate moves (docs/MOTION.md): stone stands apart and light comes through. Heavy leaves that glide without a sound, words that
// open from a crack; nothing flies and nothing bursts.

// MARK: The leaves

/// The two halves of the great door over the whole frame, `gap` (0 to 1) of its width apart, light along the edges they open from.
struct GateParting: View {
    let gap: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height, picture = max(w, h * 0.75)
            ZStack(alignment: .topLeading) {
                ForEach([false, true], id: \.self) { right in
                    Image("gate-doors").resizable().interpolation(.high).frame(width: picture, height: max(h, picture / 0.75))
                        .frame(width: picture / 2, height: h, alignment: right ? .trailing : .leading).clipped()
                        .frame(width: w / 2, height: h, alignment: right ? .leading : .trailing).clipped()
                        .overlay(alignment: right ? .leading : .trailing) {
                            LinearGradient(colors: [Color(hex: 0xFFF6CF), Color(hex: 0xFFD978, opacity: 0.5), .clear], startPoint: right ? .leading : .trailing, endPoint: right ? .trailing : .leading)
                                .frame(width: 46).opacity(Double(min(1, gap * 9)))
                        }
                        .offset(x: (right ? w / 2 : 0) + (right ? 1 : -1) * w / 2 * gap)
                }
            }
            .frame(width: w, height: h, alignment: .topLeading)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: From page to page

/// The doors stand in front of the new page and part over it.
struct GateSweep: View {
    let p: CGFloat

    var body: some View { GateParting(gap: p).opacity(Double(min(1, p * 9))) }
}

// MARK: The table meets

/// The gate they stand in, at the head of the stairs: a painting with an opening for each of them, measured in its own points.
struct GateFar {
    let name: String
    var size = CGSize(width: 1024, height: 1536)
    /// The top of the roof, and the foot of the openings.
    let roof: CGFloat, foot: CGFloat
    let rooms: [CGRect]

    /// The phone upright: those you meet.
    static func holding(_ count: Int) -> GateFar {
        switch count {
        case ...1: GateFar(name: "gate-far-one", roof: 181, foot: 1041, rooms: [CGRect(x: 167, y: 363, width: 681, height: 678)])
        case 2: GateFar(name: "gate-far-two", roof: 316, foot: 1118, rooms: [CGRect(x: 74, y: 455, width: 421, height: 663), CGRect(x: 530, y: 455, width: 421, height: 663)])
        default: GateFar(name: "gate-far-three", roof: 302, foot: 1013, rooms: [CGRect(x: 56, y: 486, width: 283, height: 527), CGRect(x: 363, y: 471, width: 296, height: 542), CGRect(x: 683, y: 486, width: 284, height: 527)])
        }
    }

    /// On its side: everyone, you first.
    static func beside(_ count: Int) -> GateFar {
        let size = CGSize(width: 1536, height: 1024)
        return switch count {
        case ...2: GateFar(name: "gate-side-two", size: size, roof: 142, foot: 724, rooms: [CGRect(x: 108, y: 281, width: 637, height: 443), CGRect(x: 791, y: 281, width: 636, height: 443)])
        case 3: GateFar(name: "gate-side-three", size: size, roof: 165, foot: 686, rooms: [81, 551, 1023].map { CGRect(x: $0, y: 290, width: 435, height: 396) })
        default: GateFar(name: "gate-side-four", size: size, roof: 174, foot: 667, rooms: [83, 435, 783, 1131].map { CGRect(x: $0, y: 318, width: 323, height: 349) })
        }
    }
}

/// The painting as wide as the page, its openings holding whoever stands there.
struct GateHall: View {
    let far: GateFar
    let seats: [LookVersusModel.Seat]
    let width: CGFloat
    let lit: Bool

    var body: some View {
        let scale = width / far.size.width, tall = far.size.height * scale
        ZStack(alignment: .topLeading) {
            // The sky goes on over the painting as its own reflection.
            painting.frame(width: width, height: tall).scaleEffect(y: -1).offset(y: -tall)
            painting.frame(width: width, height: tall)
            ZStack(alignment: .topLeading) {
                ForEach(Array(zip(seats, far.rooms)), id: \.0.id) { seat, room in
                    GateGuest(seat: seat, lit: lit)
                        // The light of the stairs reaches them from below.
                        .overlay(alignment: .bottom) { LinearGradient(colors: [Color(hex: 0xFFD27A, opacity: 0), Color(hex: 0xFFD27A, opacity: 0.34)], startPoint: .top, endPoint: .bottom).frame(height: room.height * scale * 0.3) }
                        .frame(width: room.width * scale + 4, height: room.height * scale + 4).offset(x: room.minX * scale - 2, y: room.minY * scale - 2)
                }
            }
            .frame(width: width, height: tall, alignment: .topLeading).mask { Image(far.name + "-mask").resizable().interpolation(.high) }
            Image(far.name + "-shade").resizable().interpolation(.high).frame(width: width, height: tall)
        }
        .frame(width: width, height: tall, alignment: .topLeading)
    }

    private var painting: some View { Image(far.name).resizable().interpolation(.high) }
}

/// Light first, then who stands in it.
struct GateGuest: View {
    let seat: LookVersusModel.Seat
    let lit: Bool

    var body: some View {
        ArenaArt(name: seat.commander, variant: .inspection, focus: 0.2)
            .overlay { GateStyle.openLight.opacity(lit ? 0 : 1).animation(.easeOut(duration: 0.6), value: lit) }
    }
}

/// Who it is: gold letters, and the player with their rank under them.
struct GateGuestName: View {
    let seat: LookVersusModel.Seat
    let size: CGFloat
    let met: Bool

    var body: some View {
        VStack(spacing: size > 30 ? 1 : 0) {
            Group {
                if met { LookBigWord(text: seat.title, delay: seat.mine ? 0.1 : 0, pace: 1.3) { title } } else { title.opacity(0) }
            }
            if let player = seat.name {
                HStack(spacing: 5) {
                    if let tier = seat.tier { RankEmblem(tier: tier, size: size > 30 ? 24 : 18) }
                    Text(player).font(GateStyle.font(.label, size: size > 30 ? 17 : 14)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.93)
                        .shadow(color: GateStyle.navy.opacity(0.9), radius: 2, y: 1)
                }
                .opacity(met ? 1 : 0).animation(.easeOut(duration: 0.3), value: met)
            }
        }
    }

    private var title: some View {
        Text(seat.title).font(GateStyle.font(.title, size: size)).foregroundStyle(LinearGradient(colors: [.white, Color(hex: 0xFFE3A0)], startPoint: .top, endPoint: .bottom))
            .shadow(color: Color(hex: GateStyle.outline, opacity: 0.9), radius: 0.5, y: 1.5).shadow(color: GateStyle.navy.opacity(0.7), radius: 7, y: 2).lineLimit(1).minimumScaleFactor(0.5)
    }
}

/// VS cut into the gold of a keystone: dark, with the light on its lower edge. It glows until they have met.
struct GateCarvedVersus: View {
    let size: CGFloat
    let came: Bool, met: Bool

    var body: some View {
        Text(verbatim: "VS").font(GateStyle.font(.title, size: size)).foregroundStyle(LinearGradient(colors: [Color(hex: 0x3A1E04), Color(hex: 0x7A4708)], startPoint: .top, endPoint: .bottom))
            .shadow(color: Color(hex: 0xFFF3C4), radius: 0, y: 1.2).fixedSize()
            .background { Circle().fill(RadialGradient(colors: [.white, Color(hex: 0xFFE9A8, opacity: 0.6), .clear], center: .center, startRadius: 0, endRadius: 70)).frame(width: 140, height: 140).opacity(met ? 0 : 1) }
            .opacity(came ? 1 : 0).animation(.easeOut(duration: 0.5), value: met)
    }
}

/// Two gates face each other above the clouds. Theirs stands open at the head of the stairs, the sun behind it; yours is so near that only
/// its arch crosses the page, VS on its keystone, and you fill all there is under it.
struct GateVersus: View {
    let model: LookVersusModel

    private var size: CGSize { model.size }
    private var came: Bool { model.phase >= 1 }
    private var met: Bool { model.phase >= 2 }
    private var leaving: Bool { model.phase >= 3 }
    private var many: Bool { model.opponents.count > 1 }

    var body: some View {
        let w = size.width, far = GateFar.holding(model.opponents.count), scale = w / 1024, top = max(model.insets.top, 20), head: CGFloat = many ? 62 : 78
        // Their roof stands right under their names, and your arch where their stairs come down to you.
        let sky = top + head - far.roof * scale, arch = far.foot * scale + sky + (many ? 6 : -16)
        ZStack(alignment: .topLeading) {
            theirs(far, sky: sky)
                .scaleEffect(came ? 1 : 1.12, anchor: UnitPoint(x: 0.5, y: 0.35)).animation(.timingCurve(0.2, 0.7, 0.2, 1, duration: 1.1), value: came)
            HStack(alignment: .bottom, spacing: 0) { ForEach(model.opponents) { GateGuestName(seat: $0, size: many ? 21 : 42, met: met).padding(.horizontal, 5).frame(maxWidth: .infinity) } }
                .padding(.horizontal, model.opponents.count > 2 ? 12 : 0).frame(width: w, height: head - 8, alignment: .bottom).offset(y: top)
            yours(arch)
                .offset(y: came ? 0 : size.height * 0.16).animation(.timingCurve(0.2, 0.7, 0.2, 1, duration: 0.9), value: came)
            GateParting(gap: came ? 1 : 0).animation(.timingCurve(0.5, 0, 0.2, 1, duration: 0.55), value: came)
            LinearGradient(colors: [.white, Color(hex: 0xFFF1C2)], startPoint: .top, endPoint: .bottom).opacity(leaving ? 0.9 : 0)
        }
        .frame(width: w, height: size.height, alignment: .topLeading)
        .clipped()
        .opacity(leaving ? 0 : 1).animation(.easeIn(duration: 0.32), value: leaving)
    }

    private func theirs(_ far: GateFar, sky: CGFloat) -> some View {
        GateHall(far: far, seats: model.opponents, width: size.width, lit: met).offset(y: sky)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .overlay(alignment: .top) { LinearGradient(colors: [GateStyle.navy.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom).frame(height: max(model.insets.top, 20) + 90) }
    }

    /// The near arch is wider than the page. Its picture is 1536 by 440: the keystone ends 319 points down it, the ring's middle runs at 212
    /// beside the keystone and at 318 at its ends. Your picture begins behind the keystone's foot, so that it covers no face.
    private func yours(_ top: CGFloat) -> some View {
        let w = size.width, wide = w * 1.16, unit = wide / 1536, left = (w - wide) / 2, room = size.height - top, below = max(model.insets.bottom, 14)
        let under = GateUnder(crown: 212 * unit, ends: 318 * unit, left: left, wide: wide), high = (room - 246 * unit) * 1.1
        return ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                GateGuest(seat: model.you, lit: met).frame(width: w, height: high).offset(y: 246 * unit)
                LinearGradient(stops: [.init(color: GateStyle.ink.opacity(0), location: 0), .init(color: GateStyle.ink.opacity(0.7), location: 0.55), .init(color: GateStyle.ink.opacity(0.9), location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(width: w, height: 140 + below).offset(y: room - 140 - below)
                // The shade the arch throws on you.
                under.stroke(Color(hex: 0x101B3A, opacity: 0.75), lineWidth: 64 * unit).blur(radius: 9).offset(y: 30 * unit)
            }
            .frame(width: w, height: room, alignment: .topLeading).clipShape(under)
            Image("gate-near").resizable().interpolation(.high).frame(width: wide, height: 440 * unit).shadow(color: GateStyle.dusk.opacity(0.6), radius: 8, y: -1)
                .overlay(alignment: .topLeading) { GateCarvedVersus(size: 128 * unit, came: came, met: met).frame(width: 150 * unit, height: 190 * unit).offset(x: 693 * unit, y: 86 * unit) }
                .offset(x: left)
            GateGuestName(seat: model.you, size: 44, met: met).padding(.horizontal, 20).frame(width: w, height: 84, alignment: .bottom).offset(y: room - below - 90)
        }
        .frame(width: w, height: room, alignment: .topLeading)
        .offset(y: top)
    }
}

/// The phone on its side: everyone stands in one gatehouse, and the names lie on its stairs.
struct GateSideVersus: View {
    let model: LookVersusModel

    var body: some View {
        let seats = [model.you] + model.opponents, size = model.size, far = GateFar.beside(seats.count), scale = size.width / far.size.width
        let came = model.phase >= 1, met = model.phase >= 2, leaving = model.phase >= 3, two = seats.count == 2
        // The stairs keep room for the names over the home bar.
        let foot = size.height - max(model.insets.bottom, 12) - (two ? 66 : 54)
        ZStack(alignment: .topLeading) {
            GateHall(far: far, seats: seats, width: size.width, lit: met).offset(y: foot - far.foot * scale)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .scaleEffect(came ? 1 : 1.1, anchor: UnitPoint(x: 0.5, y: 0.5)).animation(.timingCurve(0.2, 0.7, 0.2, 1, duration: 1.1), value: came)
            LinearGradient(stops: [.init(color: GateStyle.dusk.opacity(0), location: 0), .init(color: GateStyle.dusk.opacity(0.62), location: 0.5), .init(color: GateStyle.dusk.opacity(0.85), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(height: size.height - foot + 8).offset(y: foot - 8)
            ForEach(Array(zip(seats, far.rooms)), id: \.0.id) { seat, room in
                GateGuestName(seat: seat, size: two ? 38 : 26, met: met).padding(.horizontal, 6)
                    .frame(width: room.width * scale, height: size.height - foot - max(model.insets.bottom, 12)).offset(x: room.minX * scale, y: foot)
            }
            if two {
                Image("gate-key").resizable().interpolation(.high).frame(width: 96, height: 108).shadow(color: GateStyle.dusk.opacity(0.6), radius: 7, y: 3)
                    .overlay { GateCarvedVersus(size: 37, came: came, met: met).offset(y: -4) }
                    .position(x: size.width / 2, y: foot - 40)
            }
            GateParting(gap: came ? 1 : 0).animation(.timingCurve(0.5, 0, 0.2, 1, duration: 0.55), value: came)
            LinearGradient(colors: [.white, Color(hex: 0xFFF1C2)], startPoint: .top, endPoint: .bottom).opacity(leaving ? 0.9 : 0)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
        .opacity(leaving ? 0 : 1).animation(.easeIn(duration: 0.32), value: leaving)
    }
}

/// All there is under a near arch: its upper edge runs in the middle of the ring.
struct GateUnder: Shape {
    let crown: CGFloat, ends: CGFloat, left: CGFloat, wide: CGFloat

    func path(in rect: CGRect) -> Path {
        let half = wide / 2, drop = ends - crown, radius = (half * half + drop * drop) / (2 * drop), middle = CGPoint(x: left + half, y: crown + radius), lean = asin(half / radius)
        return Path { path in
            path.addArc(center: middle, radius: radius, startAngle: .radians(-.pi / 2 - lean), endAngle: .radians(-.pi / 2 + lean), clockwise: false)
            path.addLine(to: CGPoint(x: left + wide, y: rect.maxY + 2))
            path.addLine(to: CGPoint(x: left, y: rect.maxY + 2))
            path.closeSubpath()
        }
    }
}

// MARK: Whose turn it is

/// Light opens along a line and the words stand in it.
struct GateTurnWord: View {
    let title: String
    let mine: Bool
    @State private var open = false

    var body: some View {
        LookBigWord(text: title, pace: 1.6) {
            Text(title).font(GateStyle.font(.title, size: 44)).foregroundStyle(GateStyle.ink).shadow(color: .white.opacity(0.9), radius: 0, y: 1).lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(width: 330, height: 64)
        .background {
            Ellipse().fill(RadialGradient(stops: [.init(color: .white, location: 0), .init(color: Color(hex: mine ? 0xFFF1C2 : 0xDCE9FF, opacity: 0.94), location: 0.55),
                                                  .init(color: Color(hex: mine ? 0xFFD978 : 0x9FC0F2, opacity: 0), location: 1)], center: .center, startRadius: 0, endRadius: 215))
                .frame(width: 430, height: 430).scaleEffect(x: 1, y: open ? 0.28 : 0.004)
        }
        .frame(width: 360, height: 90)
        .onAppear { withAnimation(.timingCurve(0.3, 0, 0.1, 1, duration: 0.34)) { open = true } }
    }
}

// MARK: A new rank, an award, a reward

/// The gate at the top of the stairs: shut until what was won lands in it, then full of light. After a loss it stays shut, at night.
struct GateMomentGround: View {
    let model: LookMomentModel
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, landed = model.landed || reduceMotion, won = model.kind == .rise
            // The opening's middle is at 0.5, 0.385 of the painting and 0.675 of its width across.
            let wide = LookMomentModel.unit(size) * 1.24, tall = wide * 1505 / 1290, spot = model.spot(in: size), disc = wide * 0.675
            ZStack(alignment: .topLeading) {
                LinearGradient(stops: [.init(color: Color(hex: 0x7FA9DE), location: 0), .init(color: Color(hex: 0xBFD0EA), location: 0.3), .init(color: Color(hex: 0xF3E7D3), location: 0.66),
                                       .init(color: Color(hex: 0xEBDCC4), location: 1)], startPoint: .top, endPoint: .bottom)
                Image("gate-landing").resizable().interpolation(.high).frame(width: wide, height: tall)
                    .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.06), .init(color: .black, location: 0.84), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                    .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.08), .init(color: .black, location: 0.92), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing).opacity(wide < size.width ? 1 : 0).overlay { if wide >= size.width { Color.black } } }
                    .offset(x: spot.x - wide / 2, y: spot.y - tall * 0.385)
                HStack(spacing: disc * (won && landed ? 1 : 0)) {
                    Image("gate-leaf-left").resizable().frame(width: disc / 2, height: disc)
                    Image("gate-leaf-right").resizable().frame(width: disc / 2, height: disc)
                }
                .fixedSize().frame(width: disc, height: disc).clipShape(Circle()).position(spot)
                .animation(reduceMotion ? nil : .timingCurve(0.4, 0, 0.1, 1, duration: 0.8), value: model.landed)
                if won {
                    RadialGradient(colors: [.white.opacity(0.9), Color(hex: 0xFFE79A, opacity: 0.4), .clear], center: .center, startRadius: disc * 0.2, endRadius: disc * 0.95)
                        .frame(width: disc * 2, height: disc * 2).position(spot).opacity(landed ? 0.75 : 0).animation(.easeOut(duration: 0.8), value: model.landed)
                } else {
                    // After sunset: blue on the stone, and night at the foot, where the words stand.
                    Color(hex: 0x2A3A6A, opacity: 0.82).blendMode(.multiply)
                    LinearGradient(stops: [.init(color: Color(hex: 0x101A3C, opacity: 0), location: 0.5), .init(color: Color(hex: 0x101A3C, opacity: 0.55), location: 0.7),
                                           .init(color: Color(hex: 0x101A3C, opacity: 0.9), location: 1)], startPoint: .top, endPoint: .bottom)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
        }
    }
}
