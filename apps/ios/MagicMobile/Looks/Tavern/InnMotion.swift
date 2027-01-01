import SwiftUI

// How Tavern moves (docs/MOTION.md): everything has weight. Boards hang on chains and swing until they are still, letters are cast brass
// and drop one after the other, and what lands on wood raises a little dust. No white heat and no comic bursts: those are Ink's.

// MARK: Dust off the boards

/// A puff to both sides from where something heavy came down. `p` runs from 0 to 1.
struct InnDust: View, Animatable {
    var p: CGFloat
    var seed = 0

    var animatableData: CGFloat {
        get { p }
        set { p = newValue }
    }

    var body: some View {
        Canvas { context, size in
            guard p > 0, p < 1 else { return }
            let out = 1 - pow(1 - p, 3)
            for index in 0..<26 {
                let a = LookLetterStage.chance(index, seed + 1), b = LookLetterStage.chance(index, seed + 2), c = LookLetterStage.chance(index, seed + 3)
                let side: CGFloat = index.isMultiple(of: 2) ? 1 : -1, far = size.width * (0.10 + 0.42 * a) * out
                let radius = (3 + 11 * b) * (0.5 + out), y = size.height * 0.62 - (8 + 34 * c) * out
                let spot = CGRect(x: size.width / 2 + side * far - radius, y: y - radius * 0.6, width: radius * 2, height: radius * 1.2)
                context.fill(Path(ellipseIn: spot), with: .radialGradient(Gradient(colors: [Color(hex: 0xE6C79A, opacity: 0.34 * (1 - p)), .clear]),
                                                                           center: CGPoint(x: spot.midX, y: spot.midY), startRadius: 0, endRadius: radius))
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Two lengths of chain a board hangs on.
struct InnChains: View {
    var body: some View {
        Canvas { context, size in
            for x in [CGFloat(4), size.width - 4] {
                var y: CGFloat = 0, face = true
                while y < size.height {
                    let link = CGRect(x: x - (face ? 3.2 : 1.1), y: y, width: face ? 6.4 : 2.2, height: 12), path = Path(roundedRect: link, cornerRadius: face ? 3.2 : 1.1)
                    context.stroke(path, with: .color(InnStyle.outline), lineWidth: 3.4)
                    context.stroke(path, with: .linearGradient(Gradient(colors: [Color(hex: 0xFFE2A0), Color(hex: 0x9A6226)]), startPoint: CGPoint(x: link.minX, y: y),
                                                               endPoint: CGPoint(x: link.maxX, y: link.maxY)), lineWidth: 1.8)
                    y += 9.5; face.toggle()
                }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A picture painted on a board, in oak with brass caps.
struct InnPaintedBoard<Picture: View>: View {
    var post: CGFloat = 12
    @ViewBuilder let picture: () -> Picture

    var body: some View {
        let arch = UnevenRoundedRectangle(topLeadingRadius: 26, bottomLeadingRadius: 8, bottomTrailingRadius: 8, topTrailingRadius: 26, style: .continuous)
        let cap = Image("inn-corner").resizable().frame(width: post * 2.3, height: post * 2.3).shadow(color: .black.opacity(0.6), radius: 1.5, y: 1.5)
        picture().padding(post - 2)
            .overlay { arch.inset(by: post).stroke(.black.opacity(0.8), lineWidth: 8).blur(radius: 5) }
            .background(Color.black).clipShape(arch)
            .overlay { Image("inn-oak").resizable().mask { arch.strokeBorder(lineWidth: post) } }
            .overlay { arch.strokeBorder(LinearGradient(colors: [Color(hex: 0xFFB060, opacity: 0.4), .clear, .black.opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: post) }
            .overlay { arch.inset(by: post).strokeBorder(InnStyle.brass, lineWidth: 2) }
            .overlay { arch.strokeBorder(InnStyle.outline, lineWidth: 1.25) }
            .overlay(alignment: .bottom) { HStack { cap.scaleEffect(y: -1); Spacer(minLength: 0); cap.scaleEffect(x: -1, y: -1) }.padding(-2) }
            .background { arch.fill(.black.opacity(0.6)).offset(x: 3, y: 9).blur(radius: 10) }
    }
}

// MARK: The table meets

/// Their painted boards swing down on chains from the beam, yours is set down on the table, and a brass boss is driven into the bar
/// between them. Every name has a plank of its own outside the picture, so nothing lies over a face.
struct InnVersus: View {
    let model: LookVersusModel
    @State private var dust: CGFloat = 0

    private var size: CGSize { model.size }
    private var came: Bool { model.phase >= 1 }
    private var met: Bool { model.phase >= 2 }
    private var leaving: Bool { model.phase >= 3 }
    private static let plank: CGFloat = 50, edge: CGFloat = 14

    var body: some View {
        Group { if size.width > size.height { sideways } else { upright } }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
            .onChange(of: met) { _, now in if now { withAnimation(.easeOut(duration: 0.7)) { dust = 1 } } }
    }

    private var upright: some View {
        let w = size.width, middle = size.height / 2, top = max(model.insets.top, 20) + 4, foot = size.height - max(model.insets.bottom, 14)
        return ZStack(alignment: .topLeading) {
            ground.opacity(leaving ? 0 : 1)
            theirs(top: top, height: middle - 32 - top)
                // They hang: the swing dies away slowly.
                .rotationEffect(.degrees(came ? 0 : -3.2), anchor: UnitPoint(x: 0.5, y: -0.3))
                .animation(.spring(response: 0.62, dampingFraction: 0.34), value: came)
                .offset(y: came ? 0 : -middle * 1.15)
                .animation(.spring(response: 0.40, dampingFraction: 0.74), value: came)
                .offset(y: leaving ? -middle * 1.2 : 0).animation(.easeIn(duration: 0.28), value: leaving)
            yours(height: foot - middle - 32)
                .scaleEffect(came ? 1 : 1.18).offset(y: came ? 0 : middle * 1.1)
                .animation(.spring(response: 0.36, dampingFraction: 0.78), value: came)
                .offset(y: middle + 32 + (leaving ? middle * 1.2 : 0)).animation(.easeIn(duration: 0.28), value: leaving)
            InnDust(p: dust, seed: 4).frame(width: w, height: 150).offset(y: middle - 92)
            bar(stands: false).frame(width: w, height: 90).offset(y: middle - 45).opacity(leaving ? 0 : 1)
        }
    }

    /// The phone on its side: the same post stands between two boards as high as the page, theirs on chains, yours set down beside it.
    private var sideways: some View {
        let w = size.width, h = size.height, many = model.opponents.count > 1, edge = max(model.insets.leading, model.insets.trailing, 14), post: CGFloat = 84
        let top: CGFloat = 20, high = h - top - max(model.insets.bottom, 12), room = w - 2 * edge - post, mine = many ? room * 0.36 : room / 2
        return ZStack(alignment: .topLeading) {
            ground.opacity(leaving ? 0 : 1)
            HStack(spacing: 8) {
                ForEach(model.opponents) { seat in
                    VStack(spacing: 5) { board(seat); plank(seat, small: many) }
                        .background(alignment: .top) { GeometryReader { InnChains().frame(width: $0.size.width * 0.72, height: top + 20).offset(x: $0.size.width * 0.14, y: -top) } }
                }
            }
            .frame(width: room - mine, height: high).offset(x: edge + mine + post, y: top)
            .rotationEffect(.degrees(came ? 0 : 3.2), anchor: UnitPoint(x: 0.75, y: -0.3))
            .animation(.spring(response: 0.62, dampingFraction: 0.34), value: came)
            .offset(y: came ? 0 : -h * 1.15)
            .animation(.spring(response: 0.40, dampingFraction: 0.74), value: came)
            .offset(y: leaving ? -h * 1.2 : 0).animation(.easeIn(duration: 0.28), value: leaving)
            VStack(spacing: 5) { board(model.you); plank(model.you, small: false) }
                .frame(width: mine, height: high)
                .scaleEffect(came ? 1 : 1.18).offset(x: edge, y: came ? top : h * 1.15)
                .animation(.spring(response: 0.36, dampingFraction: 0.78), value: came)
                .offset(y: leaving ? h * 1.2 : 0).animation(.easeIn(duration: 0.28), value: leaving)
            InnDust(p: dust, seed: 4).frame(width: mine + 2 * edge, height: 150).offset(y: h - 110)
            bar(stands: true).frame(width: 90, height: h).offset(x: edge + mine + post / 2 - 45).opacity(leaving ? 0 : 1)
        }
    }

    private var ground: some View {
        ZStack {
            Image("inn-wall").resizable().scaledToFill().frame(width: size.width, height: size.height, alignment: .top).clipped()
            InnStyle.night.opacity(0.34)
            RadialGradient(colors: [Color(hex: 0xFF9A3C, opacity: met ? 0.46 : 0.2), .clear], center: .center, startRadius: 10, endRadius: size.width * 0.95)
        }
    }

    private func theirs(top: CGFloat, height: CGFloat) -> some View {
        let count = CGFloat(max(1, model.opponents.count)), gap: CGFloat = 8, wide = (size.width - 2 * Self.edge - gap * (count - 1)) / count
        return HStack(alignment: .top, spacing: gap) {
            ForEach(model.opponents) { seat in
                VStack(spacing: 5) {
                    plank(seat, small: count > 1)
                    board(seat)
                }
                .frame(width: wide, height: height)
                .background(alignment: .top) { InnChains().frame(width: wide * 0.72, height: top + Self.plank + 14).offset(y: -top) }
            }
        }
        .frame(width: size.width).offset(y: top)
    }

    private func yours(height: CGFloat) -> some View {
        VStack(spacing: 5) { board(model.you); plank(model.you, small: false) }
            .frame(width: size.width - 2 * Self.edge, height: height).frame(width: size.width)
    }

    private func board(_ seat: LookVersusModel.Seat) -> some View {
        InnPaintedBoard(post: model.opponents.count > 1 && !seat.mine ? 8 : 12) { ArenaArt(name: seat.commander, variant: .inspection, focus: 0.2) }
    }

    private func plank(_ seat: LookVersusModel.Seat, small: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return VStack(spacing: -1) {
            HStack(spacing: 7) {
                if let tier = seat.tier, !small { RankEmblem(tier: tier, size: 30) }
                Group {
                    if met {
                        LookBigWord(text: seat.title, delay: seat.mine ? 0.12 : 0, pace: 1.3) { title(seat.title, small ? 17 : 26) }
                    } else { title(seat.title, small ? 17 : 26).opacity(0) }
                }
            }
            if let player = seat.name {
                Text(player).font(InnStyle.label(small ? 13 : 15, .heavy)).foregroundStyle(InnStyle.ink.opacity(0.9)).innOnWood().lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, small ? 6 : 22).frame(maxWidth: small ? .infinity : nil).frame(height: Self.plank)
        .background {
            InnPlank(dark: 0.22).clipShape(shape).overlay { shape.strokeBorder(InnStyle.outline, lineWidth: 1.25) }
                .shadow(color: .black.opacity(0.6), radius: 4, y: 3)
        }
        .overlay { if !small { HStack { InnNail(size: 6); Spacer(minLength: 0); InnNail(size: 6) }.padding(.horizontal, 8) } }
    }

    private func title(_ text: String, _ size: CGFloat) -> some View {
        Text(text).font(InnStyle.font(.title, size)).foregroundStyle(InnStyle.gilt).shadow(color: .black.opacity(0.95), radius: 1, y: 1).lineLimit(1).minimumScaleFactor(0.55)
    }

    /// The bar the two sides meet on, and the boss that is driven into it.
    private func bar(stands: Bool) -> some View {
        ZStack {
            Image("inn-beam").resizable().frame(width: stands ? size.height : size.width, height: 42).shadow(color: .black.opacity(0.7), radius: 6, y: 4)
                .scaleEffect(x: came ? 1 : 0, anchor: .center).rotationEffect(.degrees(stands ? 90 : 0)).animation(.spring(response: 0.34, dampingFraction: 0.9), value: came)
            ZStack {
                Circle().fill(RadialGradient(colors: [Color(hex: 0xFFE9AE), Color(hex: 0xD08F38), Color(hex: 0x6E3F14)], center: UnitPoint(x: 0.36, y: 0.28), startRadius: 2, endRadius: 62))
                Circle().strokeBorder(InnStyle.rolled, lineWidth: 5)
                Circle().inset(by: 9).stroke(Color.black.opacity(0.35), lineWidth: 1.5)
                Text(verbatim: "VS").font(InnStyle.font(.title, 35)).foregroundStyle(Color(hex: 0x3A1606)).shadow(color: Color(hex: 0xFFF0C4, opacity: 0.8), radius: 0, y: 1.2)
            }
            .frame(width: 80, height: 80).overlay { Circle().strokeBorder(InnStyle.outline, lineWidth: 1.5) }
            .shadow(color: .black.opacity(0.75), radius: 7, y: 6)
            .scaleEffect(met ? 1 : 2.4).rotationEffect(.degrees(met ? 0 : -28)).opacity(met ? 1 : 0)
            .animation(.spring(response: 0.26, dampingFraction: 0.72), value: met)
        }
    }
}

// MARK: Whose turn it is

/// Brass letters dropped on a studded strap.
struct InnTurnWord: View {
    let title: String
    let mine: Bool
    @State private var laid = false
    @State private var dust: CGFloat = 0

    var body: some View {
        LookBigWord(text: title, delay: 0.04, pace: 1.7) {
            Text(title).font(InnStyle.font(.title, 42))
                .foregroundStyle(mine ? InnStyle.gilt : LinearGradient(colors: [Color(hex: 0xE9FBF7), Color(hex: 0x9CD4CE), Color(hex: 0x5C9C98)], startPoint: .top, endPoint: .bottom))
                .shadow(color: InnStyle.outline, radius: 0.5, y: 2)
                .lineLimit(1).minimumScaleFactor(0.5)
        }
        .shadow(color: InnStyle.night.opacity(0.95), radius: 6, y: 2)
        .frame(width: 340, height: 64)
        .background(alignment: .bottom) {
            Image("inn-strip").resizable().frame(width: 300, height: 10).shadow(color: .black.opacity(0.8), radius: 4, y: 3).scaleEffect(x: laid ? 1 : 0).offset(y: 4)
        }
        .overlay(alignment: .bottom) { InnDust(p: dust, seed: 9).frame(width: 360, height: 70).offset(y: 30) }
        .frame(width: 360, height: 90)
        .onAppear {
            withAnimation(.easeOut(duration: 0.14)) { laid = true }
            withAnimation(.easeOut(duration: 0.5).delay(0.18)) { dust = 1 }
        }
    }
}

// MARK: A new rank, an award, a reward

/// The inn at night. The wreath comes down round what was won and the fire answers it; after a loss the fire is out.
struct InnMomentGround: View {
    let model: LookMomentModel
    @State private var dust: CGFloat = 0
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height, spot = model.spot(in: proxy.size), x = spot.x, y = spot.y, landed = model.landed || reduceMotion, won = model.kind == .rise, ring = min(LookMomentModel.unit(proxy.size) * 0.86, 360)
            ZStack(alignment: .topLeading) {
                Image("inn-wall").resizable().scaledToFill().frame(width: w, height: h, alignment: .top).clipped()
                    .overlay(InnStyle.night.opacity(0.42))
                    .saturation(won ? 1 : 0.2).colorMultiply(won ? .white : Color(hex: 0x93A9C4))
                if won {
                    RadialGradient(colors: [Color(hex: 0xFFA443, opacity: 0.55), model.tint.opacity(0.16), .clear], center: .center, startRadius: 12, endRadius: ring * 0.84)
                        .frame(width: ring * 1.75, height: ring * 1.75).position(x: x, y: y).opacity(landed ? 1 : 0.25)
                        .animation(.easeOut(duration: 0.5), value: model.landed)
                    Image("inn-wreath").resizable().scaledToFit().frame(width: ring)
                        .shadow(color: .black.opacity(0.6), radius: 8, y: 8)
                        .rotationEffect(.degrees(landed ? 0 : 5), anchor: .top).offset(y: landed ? 0 : -h * 0.8)
                        .position(x: x, y: y)
                        // It falls most of a screen: with more bounce than this it dips into the words below it.
                        .animation(reduceMotion ? nil : .spring(response: 0.46, dampingFraction: 0.78), value: model.landed)
                    InnDust(p: dust, seed: 2).frame(width: ring * 1.16, height: 160).position(x: x, y: y + ring * 0.40)
                }
            }
        }
        .onChange(of: model.landed, initial: true) { _, now in
            guard now, !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.8).delay(0.22)) { dust = 1 }
        }
    }
}
