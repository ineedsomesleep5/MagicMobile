import SwiftUI

// How Ink moves (docs/MOTION.md): everything arrives like a blow. Three strokes cross the page when it changes, the two sides of a table
// are driven together and cut apart, a new rank stands on a splash. Ink is the look with bursts, splashes and a shaking page.

// MARK: From page to page

/// A wide stroke of ink with a bright edge before it and a bone one behind. Half way across it covers the page, and there the new one
/// stands.
struct InkSweep: View {
    let p: CGFloat
    let heading: CGFloat
    @Environment(\.inkTint) private var tint

    var body: some View {
        Canvas { context, size in
            let lean = size.height * 0.16, body = size.width * 1.5 + lean, way = size.width + lean + body
            let eased = p < 0.5 ? 0.5 * pow(2 * p, 1.3) : 1 - 0.5 * pow(2 - 2 * p, 1.3)
            if heading < 0 { context.translateBy(x: size.width, y: 0); context.scaleBy(x: -1, y: 1) }
            let front = -lean + way * eased
            func stroke(_ from: CGFloat, _ to: CGFloat, _ color: UInt32, seed: Int) {
                context.fill(Path { path in
                    let steps = 34
                    for step in 0...steps {
                        let y = size.height * CGFloat(step) / CGFloat(steps), x = to + lean * (1 - y / size.height)
                        let tooth = (LookLetterStage.chance(step, seed) - 0.3) * 26
                        step == 0 ? path.move(to: CGPoint(x: x + tooth, y: y)) : path.addLine(to: CGPoint(x: x + tooth, y: y))
                    }
                    for step in stride(from: steps, through: 0, by: -1) {
                        let y = size.height * CGFloat(step) / CGFloat(steps), x = from + lean * (1 - y / size.height)
                        path.addLine(to: CGPoint(x: x - (LookLetterStage.chance(step, seed + 1) - 0.3) * 22, y: y))
                    }
                    path.closeSubpath()
                }, with: .color(Color(hex: color)))
            }
            stroke(front - body * 1.04, front - body * 0.93, InkStyle.bone, seed: 31)
            stroke(front - body, front - 24, InkStyle.ink, seed: 11)
            stroke(front - 62, front, InkStyle.accent(tint), seed: 21)
        }
    }
}

// MARK: The table meets

/// Their half in the cold colour, yours in your deck's, cut apart by one stroke that climbs as everything in Ink does. Their commander
/// stands to the right over the cut and yours to the left under it, so VS has the free end of the cut and the names have the outer edges.
struct InkVersus: View {
    let model: LookVersusModel
    @Environment(\.inkTint) private var tint

    private var size: CGSize { model.size }
    private var came: Bool { model.phase >= 1 }
    private var met: Bool { model.phase >= 2 }
    private var leaving: Bool { model.phase >= 3 }
    private static let cold = InkStyle.cold

    /// The cut's height at `x`.
    private func cut(_ x: CGFloat) -> CGFloat { size.height * 0.5 - InkClimb.slope * 1.5 * (x - size.width / 2) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(hex: InkStyle.ink).opacity(leaving ? 0 : 1)
            theirs.offset(x: came ? 0 : size.width * 1.25, y: came ? 0 : -size.width * 0.26)
                .offset(x: leaving ? size.width * 0.5 : 0, y: leaving ? -size.height * 0.62 : 0)
            yours.offset(x: came ? 0 : -size.width * 1.25, y: came ? 0 : size.width * 0.26)
                .offset(x: leaving ? -size.width * 0.5 : 0, y: leaving ? size.height * 0.62 : 0)
            if met { seam.opacity(leaving ? 0 : 1) }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }

    // MARK: The halves

    private func half(_ upper: Bool) -> InkQuad {
        let w = size.width, past: CGFloat = 40, far = upper ? -past : size.height + past
        return InkQuad(corners: [CGPoint(x: -past, y: far), CGPoint(x: w + past, y: far), CGPoint(x: w + past, y: cut(w + past)), CGPoint(x: -past, y: cut(-past))])
    }

    private var theirs: some View {
        let w = size.width, top = max(model.insets.top, 20), others = model.opponents
        let left = w * 0.25, each = (w + 10 - left) / CGFloat(max(1, others.count)), nameHigh: CGFloat = others.count > 1 ? 50 : 58
        return ZStack(alignment: .topLeading) {
            half(true).fill(Color(hex: Self.cold))
            InkCap(above: top, width: w)
            Image("ink-burst").resizable().foregroundStyle(Color(hex: InkStyle.ink)).frame(width: w * 1.1, height: w * 1.1)
                .position(x: w * 0.66, y: size.height * 0.27)
            ForEach(Array(others.enumerated()), id: \.element.id) { index, seat in
                let x = left + each * CGFloat(index), right = x + each - (index == others.count - 1 ? 0 : 7), lean: CGFloat = 16
                InkHero(name: seat.commander, accent: Self.cold,
                        panel: InkQuad(corners: [CGPoint(x: x + lean, y: top + nameHigh + 26), CGPoint(x: right + lean, y: top + nameHigh + 12),
                                                 CGPoint(x: right, y: cut(right) + 2), CGPoint(x: x, y: cut(x) + 2)]),
                        width: w + 30)
            }
            .clipShape(half(true))
            if met {
                if let one = others.first, others.count == 1 {
                    InkVersusName(seat: one, width: w * 0.9, tall: 40, edge: .leading).frame(width: w - 28, alignment: .topTrailing).offset(x: 14, y: top + 8)
                } else {
                    ForEach(Array(others.enumerated()), id: \.element.id) { index, seat in
                        // A strip is narrow: a long name takes two lines, and the last one ends before the screen does.
                        let x = left + each * CGFloat(index) + 10, room = min(each - 4, w - 6 - x)
                        InkVersusName(seat: seat, width: room - 4, tall: 23, edge: .leading, lines: 2).frame(width: room, alignment: .topLeading)
                            .offset(x: x, y: top + 10 - CGFloat(index) * 9)
                    }
                }
            }
        }
    }

    private var yours: some View {
        let w = size.width, foot = size.height - max(model.insets.bottom, 12), accent = InkStyle.accent(tint), names: CGFloat = 86
        return ZStack(alignment: .topLeading) {
            half(false).fill(Color(hex: accent))
            Image("ink-burst").resizable().foregroundStyle(Color(hex: InkStyle.ink)).frame(width: w * 1.15, height: w * 1.15)
                .position(x: w * 0.34, y: size.height * 0.74)
            InkHero(name: model.you.commander, accent: accent,
                    // It hangs under the cut, nearly level: an edge that climbed with the cut took the top of a head with it.
                    panel: InkQuad(corners: [CGPoint(x: -6, y: cut(0) + 18), CGPoint(x: w * 0.76, y: cut(0) + 4),
                                             CGPoint(x: w * 0.72, y: foot - names - 8), CGPoint(x: -6, y: foot - names + 10)]),
                    width: w)
                .clipShape(half(false))
            if met { InkVersusName(seat: model.you, width: w * 0.9, tall: 46, edge: .leading).offset(x: 14, y: foot - names + 4) }
        }
    }

    // MARK: The cut

    private var seam: some View {
        let w = size.width, long = hypot(w + 60, cut(-30) - cut(w + 30)), middle = CGPoint(x: w / 2, y: cut(w / 2))
        return ZStack {
            InkSlashDrawn(length: long).rotationEffect(.radians(-atan(Double(InkClimb.slope * 1.5)))).position(middle)
            InkVersusWord(accent: InkStyle.accent(tint)).position(x: w * 0.125, y: cut(w * 0.125) - 4)
        }
    }
}

/// The commander in Ink's capitals, the player beside their rank under it.
private struct InkVersusName: View {
    let seat: LookVersusModel.Seat
    let width: CGFloat, tall: CGFloat
    let edge: HorizontalAlignment
    var lines = 1

    var body: some View {
        let high = lines == 1 ? tall * 1.3 : tall * 2, line: CGFloat = lines == 1 ? 4.5 : 3
        let fit = InkShout.fit(seat.title, width: width, height: high, tall: tall, edge: line, most: lines)
        return VStack(alignment: edge, spacing: 2) {
            LookBigWord(text: seat.title, delay: seat.mine ? 0.10 : 0.02, pace: 1.4) { InkShout(fit: fit, edge: line, drop: lines == 1 ? 3 : 2).fixedSize() }
                .frame(height: lines == 1 ? fit.height : high, alignment: .bottom)
            HStack(spacing: lines == 1 ? 6 : 3) {
                if let tier = seat.tier { RankEmblem(tier: tier, size: lines == 1 ? 26 : 22) }
                if let player = seat.name {
                    Text(player).font(InkStyle.font(.label, lines == 1 ? 18 : 17)).foregroundStyle(Color(hex: InkStyle.bone)).lineLimit(1).minimumScaleFactor(0.72)
                        .padding(.horizontal, lines == 1 ? 9 : 7).frame(height: 24).background(InkSlab(cut: 4, rise: 0).fill(Color(hex: InkStyle.ink)))
                }
            }
            .lookArrive(seat.mine ? 4 : 2)
        }
        .modifier(InkClimb(slope: 0.05))
    }
}

/// The phone on its side: the same cut, steep now, from the head right of the middle to the foot left of it. You have the page's left and
/// they its right, and two or three of them share theirs in strips that lean as the cut does. Every name stands at the foot, on its
/// own side's outer corner.
struct InkSideVersus: View {
    let model: LookVersusModel
    @Environment(\.inkTint) private var tint

    private static let past: CGFloat = 40
    private var size: CGSize { model.size }
    private var came: Bool { model.phase >= 1 }
    private var met: Bool { model.phase >= 2 }
    private var leaving: Bool { model.phase >= 3 }
    private var count: Int { max(1, model.opponents.count) }
    private var lean: CGFloat { size.height * (count > 1 ? 0.3 : 0.44) }
    private var middle: CGFloat { size.width * (count == 1 ? 0.5 : count == 2 ? 0.42 : 0.37) }
    private var each: CGFloat { (size.width - model.insets.trailing * 0.6 - middle) / CGFloat(count) }
    private var foot: CGFloat { size.height - max(model.insets.bottom, 10) }

    /// The cut at `y`, and the lines beside it that part their strips.
    private func line(_ step: Int, _ y: CGFloat) -> CGFloat { middle + each * CGFloat(step) + lean * (0.5 - y / size.height) }
    /// Where the pictures end above, climbing a little to the right as all in Ink does.
    private func head(_ x: CGFloat) -> CGFloat { size.height * 0.15 - 0.05 * (x - size.width / 2) }

    var body: some View {
        let w = size.width
        ZStack(alignment: .topLeading) {
            Color(hex: InkStyle.ink).opacity(leaving ? 0 : 1)
            // They are driven a little into each other and spring apart as the blade goes through.
            theirs.offset(x: !came ? w * 0.8 : leaving ? w * 0.9 : met ? 0 : -9)
            yours.offset(x: !came ? -w * 0.8 : leaving ? -w * 0.9 : met ? 0 : 9)
            if met { seam.opacity(leaving ? 0 : 1) }
        }
        .frame(width: w, height: size.height, alignment: .topLeading)
        .clipped()
    }

    // MARK: The halves

    /// From one line to the next, or to the page's own edge.
    private func slab(_ from: Int?, _ to: Int?, top: (CGFloat) -> CGFloat, foot: CGFloat, gap: CGFloat = 0) -> InkQuad {
        func x(_ step: Int?, _ y: CGFloat, _ edge: CGFloat) -> CGFloat { step.map { line($0, y) } ?? edge }
        let left = x(from, size.height * 0.15, -Self.past), right = x(to, size.height * 0.15, size.width + Self.past) - gap
        return InkQuad(corners: [CGPoint(x: x(from, top(left), left), y: top(left)), CGPoint(x: x(to, top(right), right + gap) - gap, y: top(right)),
                                 CGPoint(x: x(to, foot, right + gap) - gap, y: foot), CGPoint(x: x(from, foot, left), y: foot)])
    }

    private func ground(_ half: InkQuad, _ color: UInt32, burst: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            half.fill(Color(hex: color))
            Image("ink-burst").resizable().foregroundStyle(Color(hex: InkStyle.ink)).frame(width: size.height * 1.5, height: size.height * 1.5)
                .position(x: burst, y: size.height * 0.5).clipShape(half)
        }
    }

    /// The picture is made for an upright panel that runs on under the page, so that the commander is large and their head comes to the strip's
    /// middle where heads are, not where the strip's foot is. The strip itself cuts it.
    private func hero(_ seat: LookVersusModel.Seat, _ color: UInt32, _ from: Int?, _ to: Int?, gap: CGFloat = 0) -> some View {
        let end = foot - 30, heads = size.height * (count > 1 ? 0.3 : 0.27)
        let left = from.map { line($0, heads) } ?? model.insets.leading * 0.6, right = to.map { line($0, heads) } ?? size.width - model.insets.trailing * 0.6, middle = (left + right) / 2
        let half = max(middle - (from.map { line($0, end) } ?? -10), (to.map { line($0, 0) } ?? size.width + 10) - middle), low = size.height * (count > 1 ? 1.12 : 1.2)
        let panel = InkQuad(corners: [CGPoint(x: middle - half, y: head(middle - half)), CGPoint(x: middle + half, y: head(middle + half)), CGPoint(x: middle + half, y: low), CGPoint(x: middle - half, y: low)])
        return ZStack(alignment: .topLeading) {
            slab(from, to, top: head, foot: end, gap: gap).fill(Color(hex: InkStyle.ink)).offset(x: 6, y: 7)
            InkHero(name: seat.commander, accent: color, panel: panel, width: size.width, reach: size.height * 0.13)
                .clipShape(slab(from, to, top: { _ in -Self.past }, foot: end, gap: gap))
        }
    }

    private var theirs: some View {
        let w = size.width, all = slab(0, nil, top: { _ in -Self.past }, foot: size.height + Self.past), end = w - max(model.insets.trailing, 14)
        return ZStack(alignment: .topLeading) {
            ground(all, InkStyle.cold, burst: (line(0, size.height / 2) + w) / 2)
            ForEach(Array(model.opponents.enumerated()), id: \.element.id) { index, seat in
                hero(seat, InkStyle.cold, index, index == count - 1 ? nil : index + 1, gap: index == count - 1 ? 0 : 7)
            }
            .clipShape(all)
            if met {
                if let one = model.opponents.first, count == 1 {
                    InkVersusName(seat: one, width: w * 0.36, tall: 44, edge: .trailing).frame(width: w * 0.4, height: 92, alignment: .bottomTrailing)
                        .offset(x: end - w * 0.4, y: foot - 92)
                } else {
                    ForEach(Array(model.opponents.enumerated()), id: \.element.id) { index, seat in
                        // It begins where the strip does at its upper edge and ends where the strip does at the foot.
                        let x = line(index, foot - 76) + 9, room = (index == count - 1 ? end : line(index + 1, foot)) - x - 6
                        InkVersusName(seat: seat, width: room, tall: 25, edge: .leading, lines: 2).frame(width: room, height: 84, alignment: .bottomLeading).offset(x: x, y: foot - 84)
                    }
                }
            }
        }
    }

    private var yours: some View {
        let all = slab(nil, 0, top: { _ in -Self.past }, foot: size.height + Self.past), accent = InkStyle.accent(tint)
        let x = max(model.insets.leading, 14), room = line(0, foot) - x - 12
        return ZStack(alignment: .topLeading) {
            ground(all, accent, burst: line(0, size.height / 2) / 2)
            hero(model.you, accent, nil, 0).clipShape(all)
            if met {
                InkVersusName(seat: model.you, width: room, tall: 44, edge: .leading).frame(width: room, height: 92, alignment: .bottomLeading).offset(x: x, y: foot - 92)
            }
        }
    }

    // MARK: The cut

    private var seam: some View {
        let h = size.height, y = h * 0.6, up = Double(atan2(h, lean))
        return ZStack {
            InkSlashDrawn(length: hypot(h, lean) + 90).rotationEffect(.radians(-up)).position(x: middle, y: h / 2)
            InkVersusWord(accent: InkStyle.accent(tint)).scaleEffect(count > 1 ? 0.78 : 1).position(x: line(0, y), y: y)
        }
    }
}

/// The blade's line, drawn in a tenth of a second.
struct InkSlashDrawn: View {
    let length: CGFloat
    @State private var drawn = false
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Image("ink-slash").resizable().foregroundStyle(Color(hex: InkStyle.ink)).frame(width: length, height: 40)
            Image("ink-slash").resizable().foregroundStyle(Color(hex: InkStyle.bone)).frame(width: length, height: 24)
        }
        .scaleEffect(x: drawn || reduceMotion ? 1 : 0.02, anchor: .leading)
        .onAppear { withAnimation(.easeOut(duration: 0.12)) { drawn = true } }
    }
}

/// VS on a blot, stamped on.
private struct InkVersusWord: View {
    let accent: UInt32

    var body: some View {
        LookBigWord(text: "VS", pace: 1.2) {
            InkShout(fit: InkShout.fit("VS", width: 92, height: 74, tall: 58, edge: 5), edge: 5, drop: 4).fixedSize().frame(width: 92, height: 74)
        }
        .background { Image("ink-mark-blot").resizable().foregroundStyle(Color(hex: InkStyle.ink)).frame(width: 108, height: 96) }
        .rotationEffect(.degrees(-7))
    }
}

// MARK: Whose turn it is

/// The words stamped over a stroke that runs across the table.
struct InkTurnWord: View {
    let title: String
    let mine: Bool
    @Environment(\.inkTint) private var tint
    @State private var drawn = false
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        let fit = InkShout.fit(title, width: 300, height: 56, tall: 40, most: 1)
        LookBigWord(text: title, delay: 0.05, pace: 1.7) { InkShout(fit: fit, drop: 3).fixedSize() }
            .frame(width: 360, height: 90)
            .background {
                Image("ink-slash").resizable().foregroundStyle(Color(hex: mine ? InkStyle.accent(tint) : InkStyle.cold))
                    .frame(width: 430, height: 46)
                    .mask(alignment: .leading) { Rectangle().frame(width: drawn || reduceMotion ? 430 : 0) }
            }
            .modifier(InkClimb(slope: 0.08))
            .onAppear { withAnimation(.easeOut(duration: 0.16)) { drawn = true } }
    }
}

// MARK: A new rank, an award, a reward

/// The bright field torn across the page; the burst stands up behind the badge as it lands. A rank lost is the same page, cold and
/// still.
struct InkMomentGround: View {
    let model: LookMomentModel
    @Environment(\.inkTint) private var tint
    @Environment(\.magicReduceMotion) private var reduceMotion

    private var field: UInt32 { model.kind == .fall ? 0x34323E : InkStyle.accent(tint) }

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, u = LookMomentModel.unit(proxy.size), x = model.spot(in: proxy.size).x, y = model.spot(in: proxy.size).y, landed = model.landed || reduceMotion
            // On its side the field stands at the left, cut off before the words: they and the button need the ink.
            let h = proxy.size.height, aside = w > h, lean = h * 0.26, cut = x * 1.7
            let band = aside
                ? InkQuad(corners: [CGPoint(x: -20, y: -20), CGPoint(x: cut + lean * (0.5 + 20 / h), y: -20), CGPoint(x: cut - lean * (0.5 + 20 / h), y: h + 20), CGPoint(x: -20, y: h + 20)])
                : InkQuad(corners: [CGPoint(x: -20, y: y - u * 0.52), CGPoint(x: w + 20, y: y - u * 0.68), CGPoint(x: w + 20, y: y + u * 0.18), CGPoint(x: -20, y: y + u * 0.32)])
            let edge = aside ? 0 : y - u * 0.68
            ZStack(alignment: .topLeading) {
                Color(hex: InkStyle.ink)
                band.fill(Color(hex: field)).offset(x: landed ? 0 : -w * 1.1)
                // Its dots are largest along the band's own upper edge and run out downward: no straight line ends them.
                Image("ink-halftone").resizable().foregroundStyle(Color(hex: InkStyle.ink, opacity: 0.22)).frame(width: max(w, u * 1.2), height: max(w, u * 1.2) / 3)
                    .scaleEffect(y: -1).position(x: w / 2, y: edge + max(w, u * 1.2) / 6).mask { band }.opacity(landed ? 1 : 0)
                Image("ink-burst").resizable().foregroundStyle(Color(hex: InkStyle.ink)).frame(width: u * 1.25, height: u * 1.25)
                    .scaleEffect(landed ? 1 : 0.2).rotationEffect(.degrees(landed ? 0 : -24)).opacity(landed ? 1 : 0).position(x: x, y: y)
                if aside, landed {
                    InkSlashDrawn(length: hypot(h, lean) + 90).rotationEffect(.radians(-Double(atan2(h, lean)))).position(x: cut, y: h / 2)
                }
                Image("ink-mark-blot").resizable().foregroundStyle(Color(hex: field)).frame(width: u * 0.72, height: u * 0.62)
                    .scaleEffect(landed ? 1 : 0.1).opacity(landed && model.kind == .rise ? 0.9 : 0).position(x: x, y: y)
            }
            .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.66), value: model.landed)
        }
    }
}
