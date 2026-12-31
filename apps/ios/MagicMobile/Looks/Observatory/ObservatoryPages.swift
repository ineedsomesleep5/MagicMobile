import SwiftUI

// This look's own pages (LookPages.swift). The library stands in ObservatoryDecks.swift.

// MARK: The head of a page that starts a game

/// Your deck in the great lens under the dome, its colours as moons at the foot, a planet's orbit behind it.
struct ObservatoryStage: View {
    let model: LookStageModel
    let size: CGSize
    let top: CGFloat

    var body: some View {
        let words: CGFloat = model.deck == nil && model.change == nil ? 52 : 84
        let across = min(size.width * 0.72, max(130, size.height - top - words - 8)), middle = CGPoint(x: size.width / 2, y: top + (size.height - top - words) / 2)
        ZStack(alignment: .topLeading) {
            ObservatoryGround(page: .play).frame(width: size.width, height: max(size.height, size.width * 844 / 390)).frame(width: size.width, height: size.height, alignment: .top).clipped()
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                .accessibilityHidden(true)
            ObservatoryOrbitWire(across: across, planets: [(.gold, 205), (.ice, 338)]).position(middle)
            Group {
                if model.change == nil { lens(across) } else { LookStageButton(role: .change, model: model) { lens(across) } }
            }
            .accessibilityHidden(true).position(middle)
            VStack(spacing: 0) {
                Text(model.name).font(ObservatoryStyle.titleFont(29)).foregroundStyle(ObservatoryStyle.title).lineLimit(2).minimumScaleFactor(0.5).multilineTextAlignment(.center)
                    .frame(height: 38).accessibilityAddTraits(.isHeader).accessibilityIdentifier("play.deck.name")
                HStack(spacing: 22) {
                    if let bracket = model.deck?.bracket { LookStageButton(role: .bracket, model: model) { Text(bracket.name).foregroundStyle(ObservatoryStyle.brassBright) } }
                    LookStageButton(role: .change, model: model) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 13, weight: .bold))
                            Text(String(localized: "Change deck"))
                        }
                        .foregroundStyle(ObservatoryStyle.title)
                    }
                }
                .font(ObservatoryStyle.label(16, .bold)).lineLimit(1).minimumScaleFactor(13 / 16)
            }
            .shadow(color: ObservatoryStyle.shade.opacity(0.9), radius: 3, y: 1)
            .padding(.horizontal, 20).frame(width: size.width, height: words, alignment: .top).offset(y: size.height - words)
        }
        .frame(width: size.width, height: size.height)
        .animation(.easeOut(duration: 0.25), value: model.art.key)
    }

    private func lens(_ across: CGFloat) -> some View {
        let glass = across * ObservatoryLensRing.share, colors = model.deck?.colors ?? []
        return ZStack {
            Circle().fill(Color(hex: 0x02040F)).frame(width: glass, height: glass)
            Group {
                if let shipped = model.art.shipped {
                    ArenaFocusedArt(art: shipped).frame(width: glass, height: glass).clipShape(Circle())
                } else {
                    ObservatoryFigureArt(name: model.art.commander ?? "", art: model.deck?.art ?? .active) { art, found in
                        if let art { ObservatoryRoundArt(art: found?.art ?? art, focus: found?.focus ?? 0.5, diameter: glass) }
                    }
                }
            }
            .id(model.art.key).transition(.opacity)
            ObservatoryLensRing(across: across)
            ForEach(Array(colors.enumerated()), id: \.offset) { index, color in
                let turn = CGFloat.pi / 2 - (CGFloat(index) - CGFloat(colors.count - 1) / 2) * 27 / (across * 0.435)
                ArenaPips(colors: [color], size: 24).padding(1.5).background(Circle().fill(ObservatoryStyle.shade))
                    .offset(x: cos(turn) * across * 0.435, y: sin(turn) * across * 0.435)
            }
        }
        .frame(width: across, height: across).contentShape(Circle())
    }
}

/// A planet's path round the great lens: a fine brass ring seen from the side, behind the glass, with planets on it.
struct ObservatoryOrbitWire: View {
    enum Planet: String { case gold = "observatory-planet-gold", ice = "observatory-planet-ice", violet = "observatory-planet-violet" }
    let across: CGFloat
    let planets: [(planet: Planet, degrees: CGFloat)]

    var body: some View {
        let wide = across * 1.62, high = across * 0.62
        ZStack {
            Ellipse().stroke(ObservatoryStyle.casing, lineWidth: 3.4)
            Ellipse().stroke(LinearGradient(colors: [ObservatoryStyle.brassBright, ObservatoryStyle.wire, ObservatoryStyle.wire.opacity(0.6)], startPoint: .leading, endPoint: .trailing), lineWidth: 1.6)
            ForEach(planets.indices, id: \.self) { index in
                let turn = planets[index].degrees * .pi / 180
                Image(planets[index].planet.rawValue).resizable().interpolation(.high).frame(width: across * 0.13, height: across * 0.13)
                    .rotationEffect(.degrees(14)).offset(x: cos(turn) * wide / 2, y: sin(turn) * high / 2)
            }
        }
        .frame(width: wide, height: high).rotationEffect(.degrees(-14)).allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: One of several

struct ObservatoryChoice: View {
    let kind: LookChoice.Kind
    let options: [LookOption]

    var body: some View {
        switch kind {
        case .mode: worlds
        case .level: moons
        }
    }

    /// The ways to play are worlds on one wire. The chosen one comes nearer.
    private var worlds: some View {
        GeometryReader { proxy in
            let column = proxy.size.width / CGFloat(max(1, options.count)), near = min(84, column + 6), far = min(68, column * 0.86)
            ZStack(alignment: .topLeading) {
                ObservatoryHorizon(closed: false).stroke(ObservatoryStyle.casing, lineWidth: 3.4).frame(height: 12).offset(y: 36)
                ObservatoryHorizon(closed: false).stroke(ObservatoryStyle.wire, lineWidth: 1.4).frame(height: 12).offset(y: 36)
                ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                    let x = column * (CGFloat(index) + 0.5), side = option.on ? near : far
                    LookOptionButton(option: option) {
                        VStack(spacing: 0) {
                            world(option, side: side).frame(width: near, height: near)
                            Text(option.title).font(ObservatoryStyle.titleFont(option.on ? 18 : 15)).foregroundStyle(option.on ? ObservatoryStyle.lit : ObservatoryStyle.title)
                                .lineLimit(1).minimumScaleFactor(option.on ? 11 / 18 : 11 / 15).frame(width: column - 4, height: 24)
                        }
                        .frame(width: column)
                    }
                    .offset(x: x - column / 2, y: 36 + ObservatoryHorizon.height(x, width: proxy.size.width) - near / 2)
                }
            }
        }
        .frame(height: 118)
    }

    private func world(_ option: LookOption, side: CGFloat) -> some View {
        let glass = side * ObservatoryWorldMaker.glass * 2
        return ZStack {
            if option.on {
                Circle().fill(RadialGradient(colors: [ObservatoryStyle.glow.opacity(0.7), .clear], center: .center, startRadius: side * 0.38, endRadius: side * 0.62)).padding(-side * 0.14)
            }
            Circle().fill(Color(hex: 0x050A22)).frame(width: glass, height: glass)
            if let art = option.art { ArenaFocusedArt(art: art).frame(width: glass, height: glass).clipShape(Circle()) }
            Circle().fill(RadialGradient(stops: [.init(color: ObservatoryStyle.shade.opacity(option.on ? 0 : 0.18), location: 0.66), .init(color: ObservatoryStyle.shade.opacity(0.8), location: 1)],
                                         center: .center, startRadius: 0, endRadius: glass / 2)).frame(width: glass, height: glass)
            Image("observatory-world").resizable().interpolation(.high)
            if option.on { Circle().stroke(ObservatoryStyle.lit, lineWidth: 2).frame(width: glass, height: glass) }
        }
        .frame(width: side, height: side)
    }

    /// How strong the opponent is: a crescent, a half and a full moon on the rail.
    private var moons: some View {
        HStack(spacing: 0) {
            ForEach(options) { option in
                LookOptionButton(option: option) {
                    VStack(spacing: 5) {
                        ObservatoryMoon(level: option.level, on: option.on).frame(width: 34, height: 34)
                        Text(option.title).font(ObservatoryStyle.titleFont(19)).foregroundStyle(option.on ? ObservatoryStyle.lit : ObservatoryStyle.rest).lineLimit(1).minimumScaleFactor(13 / 19)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .background(alignment: .top) {
            ZStack {
                Capsule().fill(ObservatoryStyle.casing).frame(height: 3.6)
                Capsule().fill(LinearGradient(colors: [ObservatoryStyle.wire.opacity(0), ObservatoryStyle.wire, ObservatoryStyle.wire.opacity(0)], startPoint: .leading, endPoint: .trailing)).frame(height: 1.6)
            }
            .frame(height: 34)
        }
        .frame(minHeight: 66)
    }
}

/// A moon as far lit as the level is high: 1 a crescent, 2 a half, 3 full.
struct ObservatoryMoon: View {
    let level: Int
    let on: Bool

    private struct Phase: Shape {
        /// Where the shadow's edge crosses the middle, from 1 (new) to -1 (full).
        let edge: CGFloat

        func path(in rect: CGRect) -> Path {
            let radius = min(rect.width, rect.height) / 2, middle = CGPoint(x: rect.midX, y: rect.midY), bend = radius * 0.5523, x = middle.x + edge * radius
            return Path { path in
                path.move(to: CGPoint(x: middle.x, y: middle.y - radius))
                path.addArc(center: middle, radius: radius, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
                path.addCurve(to: CGPoint(x: x, y: middle.y), control1: CGPoint(x: middle.x + edge * bend, y: middle.y + radius), control2: CGPoint(x: x, y: middle.y + bend))
                path.addCurve(to: CGPoint(x: middle.x, y: middle.y - radius), control1: CGPoint(x: x, y: middle.y - bend), control2: CGPoint(x: middle.x + edge * bend, y: middle.y - radius))
                path.closeSubpath()
            }
        }
    }

    var body: some View {
        let phase = Phase(edge: level <= 1 ? 0.35 : level == 2 ? 0 : -1)
        ZStack {
            if on { Circle().fill(RadialGradient(colors: [ObservatoryStyle.glow.opacity(0.7), .clear], center: .center, startRadius: 10, endRadius: 30)).padding(-13) }
            Image("observatory-planet-off").resizable().interpolation(.high)
            Circle().fill(Color(hex: 0x0B1538).opacity(0.55)).padding(3)
            Image(on ? "observatory-planet-gold" : "observatory-planet-ice").resizable().interpolation(.high).mask(phase)
            if !on { Circle().fill(ObservatoryStyle.shade.opacity(0.18)).padding(1) }
        }
    }
}

// MARK: Ranked and your profile

/// Your emblem inside its orbit: the traveller climbs round it towards the next tier.
struct ObservatoryRankStage: View {
    let model: LookRankModel
    private static let across: CGFloat = 236, open: CGFloat = 100

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle().fill(RadialGradient(colors: [ObservatoryStyle.glow.opacity(0.28), .clear], center: .center, startRadius: 40, endRadius: 150)).padding(-30)
                orbit
                RankBadge(position: model.position, size: 150, showsPips: false, unplaced: model.placing)
            }
            .frame(width: Self.across, height: Self.across).padding(.top, 14).padding(.bottom, -22)
            Group {
                Text(model.title).font(ObservatoryStyle.titleFont(41)).foregroundStyle(ObservatoryStyle.title).lineLimit(1).minimumScaleFactor(0.5).accessibilityAddTraits(.isHeader)
                Text(model.next).font(ObservatoryStyle.label(17, .bold)).foregroundStyle(ObservatoryStyle.brassBright).lineLimit(2).padding(.top, 2)
                Text(model.season).font(ObservatoryStyle.label(15, .bold)).foregroundStyle(ObservatoryStyle.mist).lineLimit(2).padding(.top, 3)
            }
            .shadow(color: ObservatoryStyle.shade.opacity(0.8), radius: 3, y: 1)
            model.play.frame(height: 60).padding(.top, 18)
            Text(model.record).font(ObservatoryStyle.label(15, .bold)).foregroundStyle(ObservatoryStyle.mist).padding(.top, 12)
        }
        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }

    private var orbit: some View {
        let share = min(1, max(0, model.share.isFinite ? CGFloat(model.share) : 0)), radius = Self.across / 2 - 10, sweep = 360 - Self.open
        let arc = Circle().inset(by: 10), turned = Angle.degrees(90 + Self.open / 2)
        func at(_ share: CGFloat) -> CGSize {
            let turn = (90 + Self.open / 2 + sweep * share) * .pi / 180
            return CGSize(width: cos(turn) * radius, height: sin(turn) * radius)
        }
        return ZStack {
            arc.trim(from: 0, to: sweep / 360).stroke(ObservatoryStyle.casing, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(turned)
            arc.trim(from: 0, to: sweep / 360).stroke(ObservatoryStyle.wire, style: StrokeStyle(lineWidth: 1.8, lineCap: .round)).rotationEffect(turned)
            arc.trim(from: 0, to: sweep / 360 * share).stroke(ObservatoryStyle.wireLit, style: StrokeStyle(lineWidth: 3.6, lineCap: .round)).rotationEffect(turned)
            ForEach(0..<5, id: \.self) { stop in
                let place = CGFloat(stop) / 4
                Circle().fill(place <= share ? ObservatoryStyle.lit : Color(hex: 0x101B48)).overlay(Circle().inset(by: 0.7).stroke(ObservatoryStyle.wire, lineWidth: 1.4)).frame(width: 9, height: 9).offset(at(place))
            }
            ObservatoryTraveller(size: 28).offset(at(share))
        }
        .accessibilityHidden(true)
    }
}

/// Your commander in the great lens on its way round the dome, your name large at the foot.
struct ObservatoryProfileStage: View {
    let model: LookProfileModel

    var body: some View {
        GeometryReader { proxy in
            let across = min(proxy.size.width * 0.72, proxy.size.height - 128), middle = CGPoint(x: proxy.size.width * 0.54, y: 40 + across / 2)
            ZStack(alignment: .topLeading) {
                ObservatoryOrbitWire(across: across, planets: [(.violet, 228), (.gold, 318), (.ice, 128)]).position(middle)
                LookProfileButton(role: .portrait, model: model) { lens(across) }.position(middle)
                VStack(alignment: .leading, spacing: -5) {
                    Text(model.name).font(ObservatoryStyle.titleFont(44)).foregroundStyle(ObservatoryStyle.title).lineLimit(1).minimumScaleFactor(0.45)
                        .accessibilityAddTraits(.isHeader).accessibilityIdentifier("profile.name")
                    LookProfileButton(role: .title, model: model) {
                        HStack(spacing: 7) {
                            Text(model.title ?? String(localized: "Title")).font(ObservatoryStyle.label(17, .bold)).lineLimit(1).minimumScaleFactor(13 / 17)
                            Image(systemName: "pencil").font(.system(size: 14, weight: .bold))
                        }
                        .foregroundStyle(ObservatoryStyle.brassBright)
                    }
                }
                .shadow(color: ObservatoryStyle.shade.opacity(0.95), radius: 4, y: 1)
                .padding(.horizontal, 20).frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottomLeading)
            }
        }
    }

    private func lens(_ across: CGFloat) -> some View {
        let glass = across * ObservatoryLensRing.share
        return ZStack {
            Circle().fill(Color(hex: 0x02040F)).frame(width: glass, height: glass)
            ObservatoryFigureArt(name: model.commander ?? "") { art, found in
                if let art { ObservatoryRoundArt(art: found?.art ?? art, focus: found?.focus ?? 0.5, diameter: glass) }
            }
            .id(model.commander)
            ObservatoryLensRing(across: across)
        }
        .frame(width: across, height: across).contentShape(Circle())
    }
}

// MARK: Lists

struct ObservatoryHead: View {
    let title: String
    let count: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(ObservatoryStyle.titleFont(23)).foregroundStyle(ObservatoryStyle.title).lineLimit(1).minimumScaleFactor(0.7)
            if let count { Text(count, format: .number).font(ObservatoryStyle.label(16, .bold)).monospacedDigit().foregroundStyle(ObservatoryStyle.brassBright) }
            Spacer(minLength: 0)
        }
        .shadow(color: ObservatoryStyle.shade.opacity(0.9), radius: 3, y: 1)
        .frame(minHeight: 36).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

struct ObservatoryRule: View {
    var body: some View {
        LinearGradient(colors: [ObservatoryStyle.wire.opacity(0.7), ObservatoryStyle.wire.opacity(0.1)], startPoint: .leading, endPoint: .trailing).frame(height: 1)
    }
}
