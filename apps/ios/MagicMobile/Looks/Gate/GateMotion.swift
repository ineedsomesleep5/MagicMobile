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

/// The doors open on two arches in one wall. Each name is cut into the stone outside its arch.
struct GateVersus: View {
    let model: LookVersusModel

    private var size: CGSize { model.size }
    private var came: Bool { model.phase >= 1 }
    private var met: Bool { model.phase >= 2 }
    private var leaving: Bool { model.phase >= 3 }

    var body: some View {
        let w = size.width, top = max(model.insets.top, 20), foot = size.height - max(model.insets.bottom, 14), middle = (top + foot) / 2, many = model.opponents.count > 1
        let count = CGFloat(max(1, model.opponents.count)), each = (w - 36 - 8 * (count - 1)) / count
        ZStack(alignment: .topLeading) {
            GateStyle.wall.overlay { Image("gate-hall").resizable().interpolation(.high) }.frame(width: w, height: size.height).clipped()
            HStack(spacing: 8) {
                ForEach(model.opponents) { seat in
                    VStack(spacing: 4) {
                        name(seat, size: many ? 20 : 36).frame(height: many ? 50 : 62)
                        arch(seat)
                    }
                    .frame(width: each)
                }
            }
            .frame(width: w, height: middle - 22 - top).offset(y: top)
            VStack(spacing: 4) { arch(model.you); name(model.you, size: 36).frame(height: 62) }
                .frame(width: w - 36, height: foot - middle - 22).frame(width: w).offset(y: middle + 22)
            lintel.offset(y: middle - 24)
            GateParting(gap: came ? 1 : 0).animation(.timingCurve(0.5, 0, 0.2, 1, duration: 0.55), value: came)
            LinearGradient(colors: [.white, Color(hex: 0xFFF1C2)], startPoint: .top, endPoint: .bottom).opacity(leaving ? 0.9 : 0)
        }
        .frame(width: w, height: size.height, alignment: .topLeading)
        .clipped()
        .opacity(leaving ? 0 : 1).animation(.easeIn(duration: 0.32), value: leaving)
    }

    /// Light first, then who stands in it.
    private func arch(_ seat: LookVersusModel.Seat) -> some View {
        let rim: CGFloat = model.opponents.count > 1 && !seat.mine ? 7 : 11
        return ZStack {
            GateArch().fill(GateStyle.stoneFace).shadow(color: Color(hex: 0x6F6350, opacity: 0.45), radius: 7, y: 5)
            ArenaArt(name: seat.commander, variant: .inspection, focus: 0.2)
                .overlay { GateStyle.openLight.opacity(met ? 0 : 1).animation(.easeOut(duration: 0.6), value: met) }
                .overlay { GateArch(inset: rim).stroke(Color.white.opacity(0.9), lineWidth: 10).blur(radius: 6) }
                .clipShape(GateArch(inset: rim))
                .padding(.bottom, rim).clipped()
            GateArch(inset: rim).stroke(GateStyle.gold, lineWidth: 2)
            GateArch().stroke(GateStyle.stoneLine.opacity(0.7), lineWidth: 1)
        }
    }

    private func name(_ seat: LookVersusModel.Seat, size: CGFloat) -> some View {
        VStack(spacing: 0) {
            Group {
                if met { LookBigWord(text: seat.title, delay: seat.mine ? 0.1 : 0, pace: 1.3) { title(seat.title, size) } } else { title(seat.title, size).opacity(0) }
            }
            if let player = seat.name {
                HStack(spacing: 5) {
                    if let tier = seat.tier { RankEmblem(tier: tier, size: size > 30 ? 22 : 17) }
                    Text(player).font(GateStyle.font(.label, size: size > 30 ? 16 : 13)).foregroundStyle(GateStyle.offInk).lineLimit(1).minimumScaleFactor(0.9)
                }
                .opacity(met ? 1 : 0).animation(.easeOut(duration: 0.3), value: met)
            }
        }
    }

    /// Cut into the wall: dark letters, the lower edge of the cut in the light.
    private func title(_ text: String, _ size: CGFloat) -> some View {
        Text(text).font(GateStyle.font(.title, size: size)).foregroundStyle(GateStyle.ink).shadow(color: .white.opacity(0.9), radius: 0, y: 1).lineLimit(1).minimumScaleFactor(0.5)
    }

    private var lintel: some View {
        ZStack {
            Image("gate-stone").resizable().frame(height: 30).overlay(alignment: .top) { Color.white.opacity(0.8).frame(height: 1.5) }.overlay(alignment: .bottom) { GateStyle.stoneLine.opacity(0.5).frame(height: 1.5) }
                .shadow(color: Color(hex: 0x6F6350, opacity: 0.4), radius: 4, y: 3)
            GateKeystone().fill(GateStyle.goldFace).overlay { GateKeystone().stroke(GateStyle.goldLine, lineWidth: 1.5) }.frame(width: 78, height: 48)
                .overlay { Text(verbatim: "VS").font(GateStyle.font(.title, size: 27)).foregroundStyle(GateStyle.ink) }
                .scaleEffect(met ? 1 : 0.7).opacity(met ? 1 : 0).animation(.easeOut(duration: 0.35), value: met)
        }
        .frame(width: size.width, height: 48)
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
