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

/// A painted arch as tall as it has to be: its head and its foot as they were painted, more courses of stone between them. The picture
/// stands behind the stone, sharp to its edge, in the shade the arch throws on it.
struct GateStorey<Picture: View>: View {
    /// The one broad arch, or a narrow one of several.
    let broad: Bool
    let size: CGSize
    @ViewBuilder let picture: () -> Picture

    var body: some View {
        let own = broad ? CGSize(width: 280, height: 140) : CGSize(width: 140, height: 184), scale = size.width / own.width, tall = size.height / scale
        let open = broad ? CGRect(x: 23.3, y: 27, width: 234, height: 107.7) : CGRect(x: 16, y: 27, width: 109.7, height: 146.7)
        ZStack(alignment: .topLeading) {
            picture().frame(width: open.width * scale + 2, height: (open.height + tall - own.height) * scale + 2).clipped()
                .offset(x: open.minX * scale - 1, y: open.minY * scale - 1)
            // Cut at the joints between two courses, so the added ones meet where stones meet.
            Image(broad ? "gate-wide" : "gate-bay").resizable(capInsets: EdgeInsets(top: broad ? 72 : 102, leading: 0, bottom: broad ? 35 : 44, trailing: 0), resizingMode: .tile)
                .interpolation(.high).frame(width: own.width, height: tall).scaleEffect(scale, anchor: .topLeading)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// The doors open on two storeys of one gatehouse above the clouds: theirs over yours, and between them the light the gate lets through.
struct GateVersus: View {
    let model: LookVersusModel

    private var size: CGSize { model.size }
    private var came: Bool { model.phase >= 1 }
    private var met: Bool { model.phase >= 2 }
    private var leaving: Bool { model.phase >= 3 }

    var body: some View {
        let w = size.width, top = max(model.insets.top, 20), below = max(model.insets.bottom, 14), many = model.opponents.count > 1
        let head = top + (many ? 56 : 70), foot = size.height - below - 78, gap: CGFloat = 54, middle = (head + foot) / 2, each = w / CGFloat(max(1, model.opponents.count))
        ZStack(alignment: .topLeading) {
            sky(head)
            clouds(gap).position(x: w / 2, y: middle)
            HStack(spacing: 0) {
                ForEach(model.opponents) { seat in GateStorey(broad: !many, size: CGSize(width: each, height: middle - gap / 2 - head)) { art(seat) } }
            }
            .colorMultiply(Color(hex: many ? 0xFFFAF2 : 0xFFF0DA)).overlay { lit(from: .bottom) }
            .compositingGroup().shadow(color: GateStyle.shadow.opacity(0.7), radius: 9, y: 3).offset(y: head)
            GateStorey(broad: true, size: CGSize(width: w, height: foot - middle - gap / 2)) { art(model.you) }
                .colorMultiply(Color(hex: 0xFFF0DA)).overlay { lit(from: .top) }
                .compositingGroup().shadow(color: GateStyle.shadow.opacity(0.6), radius: 9, y: -2).offset(y: middle + gap / 2)
            glow.position(x: w / 2, y: middle)
            HStack(alignment: .bottom, spacing: 0) { ForEach(model.opponents) { name($0, size: many ? 21 : 38).padding(.horizontal, 5).frame(width: each) } }
                .frame(width: w, height: head - top - 7, alignment: .bottom).offset(y: top)
            Image("gate-foot").resizable().interpolation(.high).frame(width: w, height: max(w * 336 / 1170, size.height - foot)).offset(y: foot)
            name(model.you, size: 38).frame(width: w, height: 72).offset(y: foot + 8)
            sun.position(x: w / 2, y: middle)
            GateParting(gap: came ? 1 : 0).animation(.timingCurve(0.5, 0, 0.2, 1, duration: 0.55), value: came)
            LinearGradient(colors: [.white, Color(hex: 0xFFF1C2)], startPoint: .top, endPoint: .bottom).opacity(leaving ? 0.9 : 0)
        }
        .frame(width: w, height: size.height, alignment: .topLeading)
        .clipped()
        .opacity(leaving ? 0 : 1).animation(.easeIn(duration: 0.32), value: leaving)
    }

    /// The evening over the gate of Home, deeper at the top, where the names stand.
    private func sky(_ head: CGFloat) -> some View {
        let wide = max(size.width, (head + 30) * 1170 / 480)
        return GateStyle.navy.overlay(alignment: .top) {
            Image("gate-home").resizable().interpolation(.high).frame(width: wide, height: wide * 2130 / 1170).frame(width: size.width, height: head + 30, alignment: .top).clipped()
                .overlay { LinearGradient(colors: [GateStyle.navy.opacity(0.78), GateStyle.navy.opacity(0.44)], startPoint: .top, endPoint: .bottom) }
        }
        .frame(width: size.width, height: size.height)
    }

    /// Clouds at sunrise between the storeys.
    private func clouds(_ gap: CGFloat) -> some View {
        Image("gate-head").resizable().interpolation(.high).frame(width: size.width * 1.25, height: size.width * 1.25 * 450 / 1170).offset(y: -size.width * 0.045)
            .frame(width: size.width, height: gap + 6).clipped()
    }

    /// The stone is lit from the light between the storeys: bright beside it, in evening shade at the far end.
    private func lit(from edge: UnitPoint) -> some View {
        LinearGradient(stops: [.init(color: Color(hex: 0xFFEFC4), location: 0), .init(color: .white, location: 0.22), .init(color: Color(hex: 0xC9CDE6), location: 1)],
                       startPoint: edge, endPoint: edge == .top ? .bottom : .top).blendMode(.multiply)
    }

    /// The sun comes up between them, and a little of it lies on the stone it touches.
    private var glow: some View {
        ZStack {
            Ellipse().fill(RadialGradient(colors: [Color(hex: 0xFFE2A0, opacity: 0.55), Color(hex: 0xFFD27A, opacity: 0.22), .clear], center: .center, startRadius: 30, endRadius: 200))
                .frame(width: 400, height: 400).scaleEffect(x: 1.1, y: 0.42)
            Circle().fill(RadialGradient(colors: [Color(hex: 0xFFF6D8, opacity: 0.95), Color(hex: 0xFFE2A0, opacity: 0.45), .clear], center: .center, startRadius: 40, endRadius: 84)).frame(width: 168, height: 168)
        }
        .blendMode(.screen)
        .scaleEffect(met ? 1 : 0.3).opacity(met ? 1 : 0).animation(.timingCurve(0.2, 0.7, 0.2, 1, duration: 0.5), value: met)
        .allowsHitTesting(false)
    }

    /// Light first, then who stands in it.
    private func art(_ seat: LookVersusModel.Seat) -> some View {
        ArenaArt(name: seat.commander, variant: .inspection, focus: 0.2)
            .overlay { GateStyle.openLight.opacity(met ? 0 : 1).animation(.easeOut(duration: 0.6), value: met) }
    }

    private func name(_ seat: LookVersusModel.Seat, size: CGFloat) -> some View {
        VStack(spacing: 0) {
            Group {
                if met { LookBigWord(text: seat.title, delay: seat.mine ? 0.1 : 0, pace: 1.3) { title(seat.title, size) } } else { title(seat.title, size).opacity(0) }
            }
            if let player = seat.name {
                HStack(spacing: 5) {
                    if let tier = seat.tier { RankEmblem(tier: tier, size: size > 30 ? 22 : 18) }
                    Text(player).font(GateStyle.font(.label, size: size > 30 ? 16 : 14)).foregroundStyle(Color(hex: 0xDCE9FF)).lineLimit(1).minimumScaleFactor(0.9)
                        .shadow(color: GateStyle.navy, radius: 2, y: 1)
                }
                .opacity(met ? 1 : 0).animation(.easeOut(duration: 0.3), value: met)
            }
        }
    }

    /// Gold laid on the blue.
    private func title(_ text: String, _ size: CGFloat) -> some View {
        Text(text).font(GateStyle.font(.title, size: size)).foregroundStyle(LinearGradient(colors: [.white, Color(hex: 0xFFE9B0)], startPoint: .top, endPoint: .bottom))
            .shadow(color: Color(hex: GateStyle.outline), radius: 0.5, y: 1.5).lineLimit(1).minimumScaleFactor(0.5)
    }

    /// The sun of the card back, in its ring of stone.
    private var sun: some View {
        Image("gate-back").resizable().interpolation(.high).frame(width: 118, height: 118 * 756 / 540).frame(width: 96, height: 96).clipShape(Circle())
            .overlay { Text(verbatim: "VS").font(GateStyle.font(.title, size: 36)).foregroundStyle(GateStyle.ink).shadow(color: .white.opacity(0.8), radius: 0, y: 1) }
            .shadow(color: GateStyle.shadow.opacity(0.75), radius: 7, y: 4)
            .scaleEffect(met ? 1 : 0.7).opacity(met ? 1 : 0).animation(.easeOut(duration: 0.35), value: met)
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
                } else { Color(hex: 0x14264A, opacity: 0.55).blendMode(.multiply) }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
        }
    }
}
