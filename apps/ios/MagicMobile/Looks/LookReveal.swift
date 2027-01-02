import SwiftUI

private struct WordLookKey: EnvironmentKey { static let defaultValue: AppLook? = nil }
extension EnvironmentValues {
    /// A look shown inside another one: its big words arrive its own way (LookBigWord). Nil is the look the app wears.
    var wordLook: AppLook? { get { self[WordLookKey.self] } set { self[WordLookKey.self] = newValue } }
}

/// A style won in the season pass: the page is that style's own place, as large as the screen, with your commander where the style puts
/// it, and it opens the way the style opens things. A small picture of it on the old look's page did not show what was won (Caleb,
/// 2027-01-01). Nothing here may read the look the app wears: that is another one.
struct LookReveal: View {
    let look: AppLook
    let commander: String?
    /// What this is, over the style's name.
    let kicker: String
    let close: () -> Void
    let use: () -> Void
    @State private var open = false
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let safe = proxy.safeAreaInsets, full = CGSize(width: proxy.size.width + safe.leading + safe.trailing, height: proxy.size.height + safe.top + safe.bottom)
            let wide = full.width > full.height, box = wide ? CGSize(width: min(full.width * 0.54, full.height * 1.06), height: full.height) : full
            // The scene ends where the words begin; on its side they stand beside it.
            let words = wide ? full.height : full.height - max(safe.bottom, 16) - Self.choices - Self.letters - 34
            ZStack(alignment: .topLeading) {
                ground
                if wide { beyond.frame(width: full.width, height: full.height).clipped().allowsHitTesting(false).accessibilityHidden(true) }
                scene(box, words: words, above: safe.top, wide: wide)
                    .frame(width: box.width, height: box.height, alignment: .topLeading).clipped()
                    .mask { if wide { LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing) } else { Color.black } }
                    .allowsHitTesting(false).accessibilityHidden(true)
                if wide {
                    VStack(spacing: 30) { title(room: full.width - box.width - 24 - safe.trailing); choices }
                        .frame(maxWidth: 400).frame(width: full.width - box.width - safe.trailing, height: full.height).offset(x: box.width)
                } else {
                    title(room: full.width - 48).frame(width: full.width, height: Self.letters, alignment: .bottom).offset(y: words)
                    choices.frame(maxWidth: 440).padding(.horizontal, 24).frame(width: full.width, height: Self.choices).offset(y: words + Self.letters + 22)
                }
            }
            .frame(width: full.width, height: full.height, alignment: .topLeading)
            .offset(x: -safe.leading, y: -safe.top)
        }
        .environment(\.wordLook, look)
        .onAppear { if reduceMotion { open = true } else { withAnimation(opening) { open = true } } }
    }

    private static let letters: CGFloat = 104, choices: CGFloat = 60

    private var opening: Animation {
        switch look {
        case .gate: .timingCurve(0.5, 0, 0.1, 1, duration: 1.15).delay(0.35)
        case .observatory: .easeInOut(duration: 1.5).delay(0.3)
        case .arcana: .spring(response: 0.95, dampingFraction: 0.74).delay(0.2)
        case .tavern: .easeOut(duration: 1.1).delay(0.25)
        default: .easeOut(duration: 0.5)
        }
    }

    // MARK: The place

    @ViewBuilder private var ground: some View {
        switch look {
        case .tavern: InnStyle.night
        case .gate: GateStyle.night
        case .observatory: ObservatoryStyle.page
        case .arcana: Color(hex: ArcanaStyle.paper)
        default: Color(hex: EmberStyle.ink)
        }
    }

    /// On its side the place runs on behind the words, out of focus and darker there.
    @ViewBuilder private var beyond: some View {
        switch look {
        case .arcana: ArcanaGround(page: .settings)
        case .tavern: haze("inn-room", over: InnStyle.night, 0.74)
        case .gate: haze("gate-home", over: GateStyle.night, 0.7)
        case .observatory: haze("observatory-scene", over: ObservatoryStyle.page, 0.5)
        default: haze("ember-night", over: Color(hex: EmberStyle.ink), 0.62)
        }
    }

    private func haze(_ picture: String, over dark: Color, _ share: Double) -> some View {
        Color.clear.overlay { Image(picture).resizable().scaledToFill().blur(radius: 26, opaque: true) }.clipped()
            .overlay { LinearGradient(stops: [.init(color: dark.opacity(0), location: 0.3), .init(color: dark.opacity(share), location: 0.6), .init(color: dark.opacity(share + 0.14), location: 1)], startPoint: .leading, endPoint: .trailing) }
    }

    @ViewBuilder private func scene(_ box: CGSize, words: CGFloat, above: CGFloat, wide: Bool) -> some View {
        switch look {
        case .tavern: tavern(box, words: words, above: above, wide: wide)
        case .gate: gate(box, words: words)
        case .observatory: observatory(box, words: words, above: above)
        case .arcana: arcana(box, words: words, above: above)
        default: ember(box, words: words, above: above)
        }
    }

    /// The inn in the dark; the fire catches, and the sign over it is yours.
    private func tavern(_ box: CGSize, words: CGFloat, above: CGFloat, wide: Bool) -> some View {
        let zoom = wide ? min(InnRoom.zoom(box.width), (box.height - 24) / (InnRoom.sign.height + 26)) : InnRoom.zoom(box.width), sign = InnRoom.sign
        // The sign hangs under the status bar, and on a short phone higher, so that the words leave it alone.
        let lift = wide ? sign.midY * zoom - box.height / 2 : max(0, min(sign.minY * zoom - above, sign.maxY * zoom - words + 8))
        return ZStack(alignment: .topLeading) {
            InnRoom(width: 390 * zoom, lift: lift)
            if let commander {
                InnSignArt(source: .card(commander), zoom: zoom, whole: true).clipShape(InnSignShape(), style: FillStyle(eoFill: true))
                    .overlay { InnSignShape().stroke(.black.opacity(0.45), lineWidth: 2) }
                    .offset(x: sign.minX * zoom, y: sign.minY * zoom - lift)
            }
            InnStyle.night.opacity(open ? 0 : 0.93)
            if !wide {
                LinearGradient(stops: [.init(color: InnStyle.night.opacity(0), location: 0), .init(color: InnStyle.night.opacity(0.8), location: 0.34), .init(color: InnStyle.night.opacity(0.96), location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(width: box.width, height: box.height - words + 70).offset(y: words - 70)
            }
        }
        .frame(width: box.width, height: box.height, alignment: wide ? .top : .topLeading)
    }

    /// The gate on its stairs, shut; its leaves part and the light comes through with your commander in it.
    private func gate(_ box: CGSize, words: CGFloat) -> some View {
        let plan = GateHomePlan(size: box, words: words), k = plan.scale, radius = GateHomePlan.radius * k
        let middle = CGPoint(x: box.width / 2, y: plan.sceneTop + GateHomePlan.middle.y * k), below = plan.sceneTop + GateHomePlan.floor * k - middle.y
        return ZStack(alignment: .topLeading) {
            GateHomeScene(plan: plan, commander: commander, colors: ["W", "U", "B", "R", "G"])
            HStack(spacing: 0) {
                Image("gate-leaf-left").resizable().frame(width: radius, height: 2 * radius).offset(x: open ? -radius : 0)
                Image("gate-leaf-right").resizable().frame(width: radius, height: 2 * radius).offset(x: open ? radius : 0)
            }
            .background { Color.white.opacity(open ? 0 : 1) }
            .clipShape(Circle())
            .frame(width: 2 * radius, height: radius + below, alignment: .top).clipped()
            .position(x: middle.x, y: middle.y + (below - radius) / 2)
            RadialGradient(colors: [Color(hex: 0xFFF6D8, opacity: 0.95), Color(hex: 0xFFE08A, opacity: 0.4), Color(hex: 0xFFE08A, opacity: 0)], center: .center, startRadius: 0, endRadius: radius * 1.9)
                .frame(width: radius * 3.8, height: radius * 3.8).scaleEffect(x: open ? 1 : 0.05, y: 1).position(middle).opacity(open ? 0.16 : 0.9).blendMode(.plusLighter)
        }
    }

    /// An eclipse over the great lens ends, and your commander looks through it.
    private func observatory(_ box: CGSize, words: CGFloat, above: CGFloat) -> some View {
        let plan = ObservatoryHomePlan(size: box, words: words, above: above), glass = plan.glass * 1.02
        return ZStack(alignment: .topLeading) {
            ObservatoryScene(plan: plan, commander: commander, colors: ["W", "U", "B", "R", "G"], above: 0, below: 0, headed: false)
                .brightness(open ? 0 : -0.28).saturation(open ? 1 : 0.5)
            Circle().fill(Color(hex: 0x040716)).frame(width: glass, height: glass).offset(x: open ? glass * 1.04 : 0, y: open ? -glass * 0.1 : 0)
                .frame(width: glass, height: glass).clipShape(Circle()).position(plan.lens)
            Circle().stroke(Color(hex: 0xFFE9B0), lineWidth: 2).blur(radius: 1.5).frame(width: glass, height: glass)
                .background { Circle().stroke(Color(hex: 0xFFD27A), lineWidth: 12).blur(radius: 14) }
                .position(plan.lens).opacity(open ? 0 : 1)
        }
    }

    /// The sun rises in the garden and your card turns over before it.
    private func arcana(_ box: CGSize, words: CGFloat, above: CGFloat) -> some View {
        let top = above + 18, tall = words - top - 16, card = min(box.width * 0.66, tall / ArcanaTarot.ratio), middle = CGPoint(x: box.width / 2, y: top + tall / 2), sun = card * 2.05
        return ZStack(alignment: .topLeading) {
            ArcanaGarden(width: box.width).offset(y: box.height - box.width * 651 / 390 + 10)
            Image("arcana-sun").resizable().interpolation(.high).frame(width: sun, height: sun)
                .scaleEffect(open ? 1 : 0.4).rotationEffect(.degrees(open ? 0 : -50)).opacity(open ? 1 : 0).position(x: middle.x, y: middle.y - (open ? 0 : -tall * 0.3))
            ArcanaTarot(name: commander, title: commander.map(ShowcaseText.short) ?? look.title, width: card)
                .rotation3DEffect(.degrees(open ? 0 : 88), axis: (x: 0, y: 1, z: 0), perspective: 0.5).opacity(open ? 1 : 0).position(middle)
            // The words stand on calm paper.
            if words < box.height { LinearGradient(stops: [.init(color: Color(hex: ArcanaStyle.paper, opacity: 0), location: 0), .init(color: Color(hex: ArcanaStyle.paper, opacity: 0.94), location: 0.2), .init(color: Color(hex: ArcanaStyle.paper, opacity: 0.8), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: box.width, height: max(0, box.height - words + 30)).offset(y: words - 30) }
        }
    }

    /// The moonlit city, and your commander lands before it.
    private func ember(_ box: CGSize, words: CGFloat, above: CGFloat) -> some View {
        let top = above + 14, foot = CGRect(x: 0, y: words - 12, width: box.width, height: max(0, box.height - words + 12))
        return ZStack(alignment: .topLeading) {
            EmberNight(size: box).scaleEffect(open ? 1 : 1.12, anchor: UnitPoint(x: 0.5, y: 0.3))
            EmberHero(commander: commander, colors: [], scene: EmberScene(size: box, free: CGRect(x: 0, y: top, width: box.width, height: max(40, words - 18 - top)), words: [foot], foot: min(box.height, words + 60)),
                      from: CGSize(width: -box.width, height: 0), pace: 1)
            if words < box.height { LinearGradient(stops: [.init(color: Color(hex: EmberStyle.ink, opacity: 0), location: 0), .init(color: Color(hex: EmberStyle.ink, opacity: 0.9), location: 0.4), .init(color: Color(hex: EmberStyle.ink), location: 1)], startPoint: .top, endPoint: .bottom)
                .frame(width: box.width, height: max(0, box.height - words + 70)).offset(y: words - 70) }
        }
    }

    // MARK: Its words

    private func title(room: CGFloat) -> some View {
        VStack(spacing: look == .ember ? 14 : 2) {
            kickerWords.lineLimit(1).minimumScaleFactor(0.8)
            name(room: room)
        }
        .frame(maxWidth: room)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(kicker), \(look.title)").accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var kickerWords: some View {
        switch look {
        case .tavern: Text(kicker).font(InnStyle.label(17, .heavy)).foregroundStyle(InnStyle.second).shadow(color: InnStyle.night, radius: 3)
        case .gate: Text(kicker).font(GateStyle.font(.label, size: 17)).foregroundStyle(.white).shadow(color: GateStyle.night, radius: 3)
        case .observatory: Text(kicker).font(ObservatoryStyle.label(17, .semibold)).foregroundStyle(ObservatoryStyle.mist).shadow(color: ObservatoryStyle.shade, radius: 3)
        case .arcana: Text(kicker).font(ArcanaStyle.font(.text, 18)).foregroundStyle(Color(hex: ArcanaStyle.deepCoral))
        default: Text(kicker).font(EmberStyle.font(.label, 18)).textCase(.uppercase).foregroundStyle(Color(hex: EmberStyle.cyan)).emberEdge()
        }
    }

    @ViewBuilder private func name(room: CGFloat) -> some View {
        switch look {
        case .tavern:
            LookBigWord(text: look.title, delay: 0.5) {
                Text(look.title).font(InnStyle.font(.title, 62)).foregroundStyle(InnStyle.gilt).shadow(color: InnStyle.outline, radius: 0.5, y: 2.5).lineLimit(1).minimumScaleFactor(0.5)
            }
            .shadow(color: InnStyle.night.opacity(0.95), radius: 7, y: 3)
        case .gate:
            LookBigWord(text: look.title, delay: 0.8) {
                Text(look.title).font(GateStyle.font(.title, size: 58)).foregroundStyle(GateStyle.goldFace).shadow(color: GateStyle.night, radius: 1, y: 2).lineLimit(1).minimumScaleFactor(0.5)
            }
        case .observatory:
            LookBigWord(text: look.title, delay: 0.9) {
                Text(look.title).font(ObservatoryStyle.font(.title, size: 58)).foregroundStyle(ObservatoryStyle.brassBright).lineLimit(1).minimumScaleFactor(0.5)
            }
            .shadow(color: ObservatoryStyle.shade.opacity(0.95), radius: 7)
        case .arcana:
            LookBigWord(text: look.title, delay: 0.6) { ArcanaStyle.words(look.title, .title, 62).foregroundStyle(ArcanaStyle.inkColor).lineLimit(1).minimumScaleFactor(0.5) }
        default:
            EmberHeadline(text: look.title, size: 72, room: room, align: .center, fall: 0.42).padding(.bottom, 12)
        }
    }

    // MARK: Its buttons

    private var choices: some View {
        HStack(spacing: 12) {
            Button(String(localized: "Continue")) { close() }.buttonStyle(LookRevealButtonStyle(look: look, kind: .secondary)).frame(maxWidth: 142)
                .accessibilityIdentifier("pass.ceremony.close")
            Button(String(localized: "Use It")) { use() }.buttonStyle(LookRevealButtonStyle(look: look, kind: .primary))
                .accessibilityIdentifier("pass.ceremony.use")
        }
        .frame(height: Self.choices)
    }
}

/// A button as the style that was won draws it.
private struct LookRevealButtonStyle: ButtonStyle {
    let look: AppLook
    let kind: ArenaButtonKind

    func makeBody(configuration: Configuration) -> some View {
        let size: CGFloat = kind == .primary ? 23 : 18, model = LookMenuButtonModel(kind: kind, font: font(size), pressed: configuration.isPressed, pad: 12), label = AnyView(configuration.label)
        Group {
            switch look {
            case .tavern: InnMenuButton(model: model, label: label)
            case .gate: GateMenuButton(model: model, label: label)
            case .observatory: ObservatoryMenuButton(model: model, label: label)
            case .arcana: ArcanaMenuButton(model: model, label: label)
            default: EmberMenuButton(model: model, label: label)
            }
        }
        .contentShape(Rectangle())
    }

    private func font(_ size: CGFloat) -> Font {
        switch look {
        case .tavern: InnStyle.font(.title, size)
        case .gate: GateStyle.font(.title, size: size)
        case .observatory: ObservatoryStyle.font(.title, size: size)
        case .arcana: ArcanaStyle.font(.title, size)
        default: EmberStyle.font(.title, size * 1.3)
        }
    }
}
