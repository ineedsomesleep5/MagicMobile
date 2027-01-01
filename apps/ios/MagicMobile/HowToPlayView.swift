import SwiftUI

/// "How to play" (Caleb, 2026-10-03; on the page itself since 2026-12-30): a chooser of tutorials as pictures, each a run
/// of pages with an animated scene built from the table's own pieces (cards, players, its button, the chosen look's table) over a few
/// words. `HowToPlayView()` opens the chooser; `HowToPlayView(tutorialID:)` opens straight into one tutorial, which is how
/// the first-launch walkthrough opens.
struct HowToPlayView: View {
    private let startID: String?
    /// Starts the guided first game (GuidedGame.swift); the chooser offers it when set.
    private let playGuided: (() -> Void)?
    /// Starts a lesson (Lessons.swift); the chooser offers the lessons when set.
    private let playLesson: ((String) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.arenaPanelClose) private var panelClose
    /// Closes the Arena menu panel this page is shown in, or the sheet elsewhere.
    private func closePanel() { if let panelClose { panelClose() } else { dismiss() } }
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var tutorial: HowToPlayTutorial?
    @State private var lessons = false

    init(tutorialID: String? = nil, playGuided: (() -> Void)? = nil, playLesson: ((String) -> Void)? = nil) {
        startID = tutorialID
        self.playGuided = playGuided
        self.playLesson = playLesson
        _tutorial = State(initialValue: HowToPlayText.tutorials.first { $0.id == tutorialID })
    }

    var body: some View {
        ZStack {
            if lessons, let playLesson {
                LessonListView(play: { id in close(); playLesson(id) }, playGuided: playGuided.map { play in { close(); play() } },
                               back: { open(nil) })
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            } else if let tutorial {
                HowToPlayBook(tutorial: tutorial, backToChooser: startID == nil ? { open(nil) } : nil, close: close)
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            } else {
                HowToPlayChooser(choose: { open($0) }, playGuided: playGuided.map { play in { close(); play() } },
                                 openLessons: playLesson == nil ? nil : { openLessons() }, close: close)
                    .transition(reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity))
            }
        }
        .preferredColorScheme(ArenaMenuStyle.scheme)
    }

    private func open(_ next: HowToPlayTutorial?) {
        GameAudio.shared.play(.pageFlip)
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { tutorial = next; lessons = false }
    }

    private func openLessons() {
        GameAudio.shared.play(.pageFlip)
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { lessons = true }
    }

    private func close() {
        GameAudio.shared.play(.uiClose)
        closePanel()
    }
}

// MARK: - Chooser

/// The tutorials as pictures with their name on them, side by side when the phone lies sideways and stacked when it stands.
/// The lessons (or the guided first game) lead when the menu offers them.
private struct HowToPlayChooser: View {
    let choose: (HowToPlayTutorial) -> Void
    let playGuided: (() -> Void)?
    let openLessons: (() -> Void)?
    let close: () -> Void
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var wide: Bool { verticalSizeClass == .compact }

    var body: some View {
        VStack(spacing: 0) {
            ArenaPanelHeader(title: HowToPlayText.title, closeIdentifier: "howToPlay.close")
            if wide {
                HStack(spacing: 14) { books }.frame(minHeight: 180, idealHeight: 240, maxHeight: .infinity)
                    .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 16)
            } else {
                ScrollView {
                    VStack(spacing: 14) { books }.padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 24).frame(maxWidth: 600).frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
                .mask(ArenaScrollFade(depth: 20))
            }
        }
    }

    @ViewBuilder private var books: some View {
        if let openLessons {
            // The lessons first: short scripted games on the real board, the guided game as their last step.
            // Zoomed in so the printing's frame stays outside the tile, framed on the bears' faces.
            book(id: "lessons", title: LessonText.title, art: "Grizzly Bears", colors: ["G"], leads: true, scale: 1.16, focus: 0, choose: openLessons)
        } else if let playGuided {
            book(id: "guided", title: GuidedGameText.title, subtitle: GuidedGameText.subtitle, art: "Emmara, Soul of the Accord", colors: ["G", "W"],
                 leads: true, choose: playGuided)
        }
        ForEach(HowToPlayText.tutorials) { tutorial in
            let commander = tutorial.id == "commander"
            book(id: tutorial.id, title: tutorial.title, subtitle: tutorial.subtitle, art: commander ? "The Ur-Dragon" : "Teferi, Temporal Archmage",
                 colors: commander ? ["W", "U", "B", "R", "G"] : ["U"]) { choose(tutorial) }
        }
    }

    /// A tutorial as a picture. What it teaches is VoiceOver's (the judge, 2026-10-22: no descriptions).
    private func book(id: String, title: String, subtitle: String = "", art: String, colors: [String], leads: Bool = false,
                      scale: CGFloat = 1.06, focus: CGFloat = 0.3, choose: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button(action: choose) {
            if LookSkin.look != .today {
                // A planeswalker's picture ends higher on its card: from the top, so that no door shows the words under it.
                LookDoor(title: title, wide: true) { ArenaArt(name: art, colors: colors, variant: .inspection, focus: focus).scaleEffect(art.hasPrefix("Teferi") ? 1.17 : scale, anchor: art.hasPrefix("Teferi") ? .top : .center) }
                    .frame(maxWidth: .infinity, maxHeight: wide ? .infinity : nil).frame(height: wide ? nil : leads ? 262 : 200).contentShape(Rectangle())
            } else {
            ZStack(alignment: .bottomLeading) {
                ArenaArt(name: art, colors: colors, variant: .inspection, focus: focus).scaleEffect(scale)
                LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: ArenaGlass.ground.opacity(0.95), location: 0.98)], startPoint: .top, endPoint: .bottom)
                Text(title).font(ArenaMenuStyle.title(leads && !wide ? 27 : 23)).foregroundStyle(ArenaMenuStyle.text)
                    .multilineTextAlignment(.leading).lineLimit(3).minimumScaleFactor(0.8)
                    .shadow(color: ArenaMenuStyle.shade, radius: 4).padding(16)
            }
            .frame(maxWidth: .infinity, maxHeight: wide ? .infinity : nil)
            .frame(height: wide ? nil : leads ? 262 : 200)
            .clipShape(shape).contentShape(shape)
            }
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityLabel(subtitle.isEmpty ? title : "\(title). \(subtitle)")
        .accessibilityIdentifier("howToPlay.tutorial.\(id)")
    }
}

// MARK: - Book

/// One tutorial: its title, swipeable pages, a dot a page, and Next (Done on the last) with Back beside it. The identifiers
/// match the previous walkthrough's, so its UI tests hold.
private struct HowToPlayBook: View {
    let tutorial: HowToPlayTutorial
    /// Returns to the chooser; nil when the book opened by itself.
    let backToChooser: (() -> Void)?
    let close: () -> Void
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var index = 0

    private var pages: [HowToPlayPage] { tutorial.pages }
    private var isLast: Bool { index == pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            header
            TabView(selection: $index) {
                ForEach(Array(pages.enumerated()), id: \.element.id) { offset, page in
                    HowToPlayPageView(tutorialID: tutorial.id, page: page, wide: verticalSizeClass == .compact)
                        .tag(offset)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            // At least a page's picture and words; it fills the rest of the panel when the panel is taller.
            .frame(minHeight: verticalSizeClass == .compact ? 214 : 460, maxHeight: .infinity)
            footer
        }
        .onChange(of: index) { _, _ in GameAudio.shared.play(.pageFlip) }
    }

    /// Back to the tutorials, the title in large type, and Skip, laid out as `ArenaPanelHeader` is.
    private var header: some View {
        HStack(spacing: 8) {
            if let backToChooser { PlayBackButton(identifier: "howToPlay.chooser", action: backToChooser).accessibilityLabel(HowToPlayText.title) }
            Text(tutorial.title)
                .font(ArenaMenuStyle.title(verticalSizeClass == .compact ? 25 : 30))
                .foregroundStyle(ArenaMenuStyle.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Button(action: close) {
                Text(HowToPlayText.skip).font(ArenaMenuStyle.font(16, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
                    .padding(.horizontal, 10).frame(minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(BrandPressStyle())
            .opacity(isLast ? 0 : 1)
            .disabled(isLast)
            .accessibilityHidden(isLast)
            .accessibilityIdentifier("howToPlay.skip")
        }
        .padding(.leading, backToChooser == nil ? 20 : 10)
        .padding(.trailing, 10)
        .padding(.top, 6)
    }

    /// The dots, then Back and the page's one main button. Sideways the dots sit between the two, so the whole page fits
    /// under the top bar.
    private var footer: some View {
        let wide = verticalSizeClass == .compact
        return VStack(spacing: 12) {
            if !wide { progress }
            HStack(spacing: 12) {
                backButton
                if wide { Spacer(minLength: 0); progress.fixedSize(); Spacer(minLength: 0) }
                forwardButton.frame(maxWidth: wide ? 260 : .infinity)
            }
            .frame(height: wide ? 46 : 56)
        }
        .frame(maxWidth: wide ? .infinity : 560)
        .padding(.horizontal, 20)
        .padding(.top, wide ? 2 : 6)
        .padding(.bottom, 14)
    }

    private var backButton: some View {
        Button { go(-1) } label: { Text(HowToPlayText.back) }
            .buttonStyle(ArenaPlayButtonStyle(cancel: true, fontSize: 17))
            .frame(width: 112)
            .disabled(index == 0)
            .accessibilityIdentifier("howToPlay.back")
    }

    @ViewBuilder private var forwardButton: some View {
        if isLast {
            Button(action: close) { Text(HowToPlayText.done) }
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 21))
                .accessibilityIdentifier("howToPlay.done")
        } else {
            Button { go(1) } label: { Text(HowToPlayText.next) }
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 21))
                .accessibilityIdentifier("howToPlay.next")
        }
    }

    /// A dot a page, the current one long and lit; VoiceOver hears "Page 3 of 12" and can swipe up or down.
    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(pages.indices, id: \.self) { page in
                Capsule().fill(page == index ? ArenaMenuStyle.emberWord : ArenaMenuStyle.veil(0.22)).frame(width: page == index ? 20 : 6, height: 6)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: index)
        .frame(minHeight: 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HowToPlayText.progress(page: index + 1, of: pages.count))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: go(1)
            case .decrement: go(-1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("howToPlay.progress")
    }

    private func go(_ step: Int) {
        let next = min(pages.count - 1, max(0, index + step))
        guard next != index else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { index = next }
    }
}

/// One page: the scene, large, then its title and a few words on the page itself. When the words fit, the picture grows into
/// the page's height, so a tall panel is never half empty; when they don't, the page scrolls, so nothing clips.
private struct HowToPlayPageView: View {
    let tutorialID: String
    let page: HowToPlayPage
    let wide: Bool

    var body: some View {
        ViewThatFits(in: .vertical) {
            layout(scene: HowToPlayScene(key: "\(tutorialID)/\(page.id)")
                .frame(maxWidth: wide ? 360 : 440)
                .frame(minHeight: wide ? 170 : 220, maxHeight: wide ? .infinity : 420))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("howToPlay.page.\(page.id)")
            ScrollView {
                layout(scene: HowToPlayScene(key: "\(tutorialID)/\(page.id)")
                    .frame(maxWidth: wide ? 360 : 440)
                    .frame(height: 220))
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("howToPlay.page.\(page.id)")
        }
    }

    private func layout<Picture: View>(scene: Picture) -> some View {
        let stack = wide ? AnyLayout(HStackLayout(alignment: .center, spacing: 26))
            : AnyLayout(VStackLayout(alignment: .center, spacing: 18))
        return stack {
            scene
            VStack(alignment: wide ? .leading : .center, spacing: 10) {
                Text(page.title)
                    .font(ArenaMenuStyle.title(28))
                    .foregroundStyle(ArenaMenuStyle.text)
                    .accessibilityAddTraits(.isHeader)
                Text(page.body)
                    .font(ArenaMenuStyle.font(16, .regular))
                    .lineSpacing(3)
                    .foregroundStyle(ArenaMenuStyle.text.opacity(0.82))
            }
            .multilineTextAlignment(wide ? .leading : .center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 480, alignment: wide ? .leading : .center)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, wide ? 6 : 10)
    }
}

// MARK: - Scenes

/// Seconds since the scene appeared, looping scenes on one clock. With Reduce Motion the clock
/// holds at one second, a representative still.
private struct HowToPlayClock<Content: View>: View {
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var start = Date()
    @ViewBuilder let content: (Double) -> Content

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            content(reduceMotion ? 1 : timeline.date.timeIntervalSince(start))
        }
    }
}

/// The page's picture, standing on the page in a soft light and drawn to fill its room. Decorative: the words say the same,
/// so VoiceOver skips it, and its type stays fixed so it never outgrows its room.
private struct HowToPlayScene: View {
    let key: String
    /// The scene's own size, so a small room shows all of it and a large one a little more than that.
    @State private var natural = CGSize.zero

    var body: some View {
        GeometryReader { proxy in
            let fit = natural.width > 0 && natural.height > 0 ? min(1.25, proxy.size.width / natural.width, proxy.size.height / natural.height) : 1
            drawing.fixedSize()
                .onGeometryChange(for: CGSize.self) { $0.size } action: { natural = $0 }
                .scaleEffect(fit)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .background {
                    EllipticalGradient(colors: [Color(red: 1, green: 0.62, blue: 0.3).opacity(0.13), .clear], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                }
        }
        .environment(\.dynamicTypeSize, .large)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var drawing: some View {
        switch key {
        case "table/welcome": HowToPlayWelcomeScene()
        case "table/decks": HowToPlayDecksScene()
        case "table/start": HowToPlayStartScene()
        case "table/board": HowToPlayTableScene()
        case "table/casting": HowToPlayCastScene()
        case "table/glow": HowToPlayGlowScene()
        case "table/priority": HowToPlayPriorityScene()
        case "table/combat": HowToPlayCombatScene(keywords: false)
        case "table/piles": HowToPlayPileScene()
        case "table/reading": HowToPlayReadingScene()
        case "table/resume": HowToPlayResumeScene()
        case "table/friends": HowToPlayFriendsScene()
        case "commander/format": HowToPlayFormatScene()
        case "commander/commander": HowToPlayCommanderScene()
        case "commander/colors": HowToPlayColorsScene()
        case "commander/turn": HowToPlayTurnScene()
        case "commander/mana": HowToPlayManaScene()
        case "commander/stack": HowToPlayStackScene()
        case "commander/combat": HowToPlayCombatScene(keywords: true)
        case "commander/permanents": HowToPlayPermanentsScene()
        case "commander/winning": HowToPlayWinningScene()
        default: EmptyView()
        }
    }
}

// MARK: Pieces

/// The cards the lessons show, by name: their art is the real card's.
private extension ShowcaseFacts {
    static let emmara = ShowcaseFacts(name: "Emmara, Soul of the Accord", cost: "{G}{W}", colors: ["G", "W"], stats: "2/2")
    static let angel = ShowcaseFacts(name: "Serra Angel", cost: "{3}{W}{W}", colors: ["W"], stats: "4/4")
    static let hydra = ShowcaseFacts(name: "Kalonian Hydra", cost: "{3}{G}{G}", colors: ["G"], stats: "4/4")
    static let strix = ShowcaseFacts(name: "Baleful Strix", cost: "{U}{B}", colors: ["U", "B"], stats: "1/1")
    static let elves = ShowcaseFacts(name: "Llanowar Elves", cost: "{G}", colors: ["G"], stats: "1/1")
    static let soldiers = ShowcaseFacts(name: "Raise the Alarm", colors: ["W"])
    static let signet = ShowcaseFacts(name: "Arcane Signet", cost: "{2}")
    static let spider = ShowcaseFacts(name: "Giant Spider", cost: "{3}{G}", colors: ["G"], stats: "2/4")
    static let study = ShowcaseFacts(name: "Rhystic Study", cost: "{2}{U}", colors: ["U"])
    static let growth = ShowcaseFacts(name: "Giant Growth", cost: "{G}", colors: ["G"])
    static let bolt = ShowcaseFacts(name: "Lightning Bolt", cost: "{R}", colors: ["R"])
    static let counter = ShowcaseFacts(name: "Counterspell", cost: "{U}{U}", colors: ["U"])
    static let forest = ShowcaseFacts(name: "Forest", colors: ["G"])
    static let plains = ShowcaseFacts(name: "Plains", colors: ["W"])
}

/// A card as the table draws it (`ShowcaseFace`), so a lesson shows the real thing.
private struct HowToPlayCard: View {
    let facts: ShowcaseFacts
    var width: CGFloat = 96
    /// Its light: green when you can play it, red for a target or an attacker.
    var glow: Color = .clear

    var body: some View {
        ShowcaseFace(facts: facts, width: width, style: width >= 58 ? .compact : .art) { ArenaArt(name: facts.name, colors: facts.colors, focus: 0.3) }
            .shadow(color: glow, radius: 7).shadow(color: glow, radius: 14)
            .shadow(color: .black.opacity(0.5), radius: 5, y: 3)
    }
}

/// A player at the table: their commander's art, round, with their life under it.
private struct HowToPlayPlayer: View {
    var commander = "Lyra Dawnbringer"
    var life: Int? = 40
    var size: CGFloat = 60

    var body: some View {
        ArenaArt(name: commander, focus: 0.15).frame(width: size, height: size).clipShape(Circle())
            .overlay(alignment: .bottom) { if let life { ArenaCountBadge(count: life, size: size * 0.42).offset(y: size * 0.2) } }
            .shadow(color: .black.opacity(0.5), radius: 5, y: 3)
    }
}

/// A button as a label: the lit pill, or the dark glass one.
struct HowToPlayPlaque: View {
    let text: String
    var icon: String? = nil
    var primary = true

    var body: some View {
        ArenaButtonFace(label: HStack(spacing: 5) {
                            if let icon { Image(sign: icon).font(.system(size: 11, weight: .bold)) }
                            Text(text)
                        },
                        kind: primary ? .primary : .secondary, font: ArenaMenuStyle.title(15), fills: false, inset: 9, glow: 0.5)
            .allowsHitTesting(false)
    }
}

/// A word beside a scene's piece, gold when it names what is lit.
private struct HowToPlayWord: View {
    let text: String
    var lit = false

    init(_ text: String, lit: Bool = false) { self.text = text; self.lit = lit }

    var body: some View {
        Text(text).font(ArenaMenuStyle.font(16, .semibold)).foregroundStyle(lit ? ArenaMenuStyle.gold : ArenaMenuStyle.text)
            .shadow(color: ArenaMenuStyle.shade.opacity(0.6), radius: 2)
    }
}

/// A finger's touch: a pale ring that swells and fades.
private struct HowToPlayTouch: View {
    let phase: Double

    var body: some View {
        let p = max(0, min(1, phase))
        Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 2.5)
            .frame(width: 24 + 34 * p, height: 24 + 34 * p)
            .opacity(1 - p)
    }
}

/// The table in a lesson: the chosen look's own, or the Arena board's surface.
private struct HowToPlayTable: View {
    var body: some View {
        if LookSkin.look != .today {
            // Drawn at a phone's size, as on the board, and shrunk whole.
            GeometryReader { proxy in
                let phone = CGSize(width: 393, height: 852), scale = max(proxy.size.width / phone.width, proxy.size.height / phone.height)
                LookTable(model: LookTableModel(yours: .green, theirs: .white, yourTurn: true, seam: phone.height / 2))
                    .environment(\.look, LookSkin.look)
                    .frame(width: phone.width, height: phone.height).scaleEffect(scale)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
        } else {
            Group {
                if let table = UIImage(named: "tavern-arena-portrait") {
                    Image(uiImage: table).resizable().scaledToFill()
                } else {
                    LinearGradient(colors: [Color(red: 0.22, green: 0.16, blue: 0.11), Color(red: 0.10, green: 0.07, blue: 0.05)],
                                   startPoint: .top, endPoint: .bottom)
                }
            }
            .overlay(Color.black.opacity(0.15))
        }
    }
}

private func loop(_ t: Double, _ period: Double) -> Double { t.truncatingRemainder(dividingBy: period) }
private func breath(_ t: Double, _ speed: Double = 2.4) -> Double { 0.5 + 0.5 * sin(t * speed) }
private let playGreen = Color(red: 0.3, green: 0.95, blue: 0.45)
private let targetRed = Color(red: 1, green: 0.2, blue: 0.14)

// MARK: Table scenes

private struct HowToPlayWelcomeScene: View {
    var body: some View {
        HowToPlayClock { t in
            ZStack {
                RadialGradient(colors: [ArenaMenuStyle.ember.opacity(0.34), .clear], center: .center, startRadius: 0, endRadius: 140)
                    .frame(width: 280, height: 280).opacity(0.6 + 0.4 * breath(t, 1.6))
                if let mark = UIImage(named: "LaunchMark") {
                    Image(uiImage: mark).resizable().scaledToFit().frame(width: 170, height: 170)
                } else {
                    BrandMark(size: 150)
                }
            }
        }
    }
}

private struct HowToPlayDecksScene: View {
    var body: some View {
        HStack(spacing: 24) {
            HowToPlayCard(facts: .emmara, width: 150)
            VStack(alignment: .leading, spacing: 4) {
                Text("Token Triumph").font(ArenaMenuStyle.title(23)).foregroundStyle(ArenaMenuStyle.text)
                HowToPlayWord("Playing", lit: true)
                HowToPlayPlaque(text: DeckStudioPlayText.play, icon: "play.fill").padding(.top, 14)
            }
        }
    }
}

private struct HowToPlayStartScene: View {
    private let hand: [ShowcaseFacts] = [.forest, .angel, .signet]

    var body: some View {
        HowToPlayClock { t in
            let roll = loop(t, 3.2)
            VStack(spacing: 26) {
                HStack(spacing: 44) {
                    HowToPlayD20(size: 104)
                        .rotationEffect(.degrees(roll < 1 ? sin(roll * 18) * 14 * (1 - roll) : 0))
                    fan
                }
                HStack(spacing: 12) {
                    HowToPlayPlaque(text: "Mulligan", primary: false)
                    HowToPlayPlaque(text: "Keep")
                }
            }
        }
    }

    private var fan: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { card in
                HowToPlayCard(facts: hand[card], width: 84)
                    .rotationEffect(.degrees(Double(card - 1) * 12), anchor: .bottom)
                    .offset(x: CGFloat(card - 1) * 32)
            }
        }
        .frame(width: 170, height: 136)
    }
}

/// The table in miniature, a pale ring pointing out each part in turn.
private struct HowToPlayTableScene: View {
    private let callouts = ["Opponent", "The table", "Your hand", "Turn and step", "The button"]
    private static let rings: [CGRect] = [CGRect(x: 68, y: 6, width: 54, height: 50), CGRect(x: 14, y: 58, width: 162, height: 136),
                                          CGRect(x: 44, y: 236, width: 102, height: 50), CGRect(x: 8, y: 108, width: 70, height: 36),
                                          CGRect(x: 108, y: 104, width: 78, height: 44)]

    var body: some View {
        HowToPlayClock { t in
            let step = Int(loop(t, Double(callouts.count) * 1.5) / 1.5)
            HStack(spacing: 22) {
                table.overlay(alignment: .topLeading) { ring(step) }
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(callouts.enumerated()), id: \.offset) { offset, label in
                        Text(label).font(ArenaMenuStyle.title(18, .semibold)).foregroundStyle(offset == step ? ArenaMenuStyle.bright : ArenaMenuStyle.dim)
                    }
                }
            }
        }
    }

    private var table: some View {
        VStack(spacing: 6) {
            HowToPlayPlayer(life: 40, size: 36).padding(.bottom, 10)
            HStack(spacing: 6) { ForEach([ShowcaseFacts.angel, .strix, .study], id: \.name) { HowToPlayCard(facts: $0, width: 29) } }
            HStack {
                HowToPlayWord("Turn 3")
                Spacer()
                HowToPlayPlaque(text: "Next").scaleEffect(0.82, anchor: .trailing)
            }
            .frame(height: 38)
            HStack(spacing: 6) { ForEach([ShowcaseFacts.hydra, .elves, .signet, .forest], id: \.name) { HowToPlayCard(facts: $0, width: 29) } }
            HowToPlayPlayer(commander: "Emmara, Soul of the Accord", life: 37, size: 36).padding(.top, 4)
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(width: 190, height: 290)
        .overlay(alignment: .bottom) { hand.offset(y: 8) }
        .background { HowToPlayTable() }
        .clipShape(LookPicture(radius: 16))
    }

    private var hand: some View {
        ZStack {
            ForEach(Array([ShowcaseFacts.plains, .growth, .counter, .forest].enumerated()), id: \.offset) { card, facts in
                HowToPlayCard(facts: facts, width: 30)
                    .rotationEffect(.degrees(Double(card) * 8 - 12), anchor: .bottom)
                    .offset(x: CGFloat(card) * 13 - 20)
            }
        }
    }

    private func ring(_ step: Int) -> some View {
        let frame = Self.rings[min(step, Self.rings.count - 1)]
        return RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(Color.white.opacity(0.9), lineWidth: 2)
            .shadow(color: ArenaMenuStyle.ember, radius: 6)
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY)
            .animation(.easeInOut(duration: 0.35), value: step)
    }
}

/// A hand card rises to the centre, hangs in its light while its cost is paid, then goes.
private struct HowToPlayCastScene: View {
    var body: some View {
        HowToPlayClock { t in
            let p = loop(t, 3.4)
            let lift = 1 - pow(1 - min(1, p / 0.7), 3)
            let fade = p > 2.8 ? max(0, 1 - (p - 2.8) / 0.6) : 1
            let glow = p > 0.6 ? min(1, (p - 0.6) / 0.4) * fade : 0
            HStack(spacing: 30) {
                HowToPlayCard(facts: .angel, width: 140, glow: Color(red: 1, green: 0.95, blue: 0.78).opacity(0.7 * glow))
                    .scaleEffect(0.55 + 0.45 * lift)
                    .offset(y: 70 - 70 * lift)
                    .opacity(fade)
                    .frame(width: 150, height: 216)
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        HowToPlayWord("Pay cost")
                        HStack(spacing: 7) {
                            TavernManaGemFace(symbol: "W", count: 1, diameter: 30)
                            TavernManaGemFace(symbol: "W", count: 0, diameter: 30)
                            TavernGenericGem(value: 3)
                        }
                    }
                    HStack(spacing: 14) {
                        HowToPlayCard(facts: .plains, width: 50)
                            .rotationEffect(.degrees(p > 1.2 ? 90 : 0))
                            .animation(.easeOut(duration: 0.3), value: p > 1.2)
                            .frame(width: 70, height: 70)
                        HowToPlayWord("Tap a land")
                    }
                }
            }
        }
    }
}

private struct HowToPlayGlowScene: View {
    var body: some View {
        HowToPlayClock { t in
            let strength = 0.65 + 0.35 * breath(t)
            HStack(alignment: .bottom, spacing: 26) {
                piece("Play") { HowToPlayCard(facts: .elves, width: 94, glow: playGreen.opacity(strength)) }
                piece("Target") { HowToPlayCard(facts: .strix, width: 94, glow: targetRed.opacity(strength)) }
                piece("Tapped") {
                    HowToPlayCard(facts: .signet, width: 70).saturation(0.3).brightness(-0.12).rotationEffect(.degrees(90)).frame(width: 98, height: 132)
                }
            }
        }
    }

    private func piece<Card: View>(_ word: String, @ViewBuilder _ card: () -> Card) -> some View {
        VStack(spacing: 14) { card(); HowToPlayWord(word) }
    }
}

/// A tap on the button moves the turn on; the spell it lets through waits beside it.
private struct HowToPlayPriorityScene: View {
    var body: some View {
        HowToPlayClock { t in
            let p = loop(t, 3)
            HStack(spacing: 40) {
                VStack(spacing: 22) {
                    HowToPlayPlaque(text: "Next").scaleEffect(1.5 * (p > 0.5 && p < 0.75 ? 0.94 : 1)).frame(width: 130, height: 70)
                        .overlay { if p < 0.6 { HowToPlayTouch(phase: p / 0.6) } }
                    HStack(spacing: 8) {
                        Image(sign: "forward.fill").font(.system(size: 17, weight: .bold)).foregroundStyle(ArenaMenuStyle.gold)
                        HowToPlayWord("Skip")
                    }
                }
                HowToPlayCard(facts: .counter, width: 120)
            }
        }
    }
}

/// An attacker lunges in its red light; a blocker steps into its way. The format's lesson names flying and reach.
private struct HowToPlayCombatScene: View {
    let keywords: Bool

    var body: some View {
        HowToPlayClock { t in
            let p = loop(t, 3)
            let lunge = p < 1 ? 0.0 : p < 1.5 ? (p - 1) / 0.5 : p < 2.4 ? 1 : max(0, 1 - (p - 2.4) / 0.6)
            VStack(spacing: 28) {
                HStack(spacing: 52) {
                    VStack(spacing: 12) {
                        if keywords { HowToPlayWord("Flying") }
                        HowToPlayCard(facts: .angel, width: 104, glow: targetRed.opacity(0.8 * lunge)).offset(x: 14 * lunge)
                    }
                    VStack(spacing: 12) {
                        if keywords { HowToPlayWord("Reach") }
                        HowToPlayCard(facts: keywords ? .spider : .hydra, width: 104).offset(x: -14 * lunge)
                    }
                }
                HStack(spacing: 12) {
                    HowToPlayPlaque(text: HowToPlayText.back, primary: false)
                    HowToPlayPlaque(text: keywords ? "Done Blocking" : "Done Attacking")
                }
            }
        }
    }
}

private struct HowToPlayPileScene: View {
    var body: some View {
        HowToPlayClock { t in
            let p = loop(t, 2.6)
            let spread = p < 1.2 ? 0.0 : min(1, (p - 1.2) / 0.5)
            VStack(spacing: 26) {
                ZStack {
                    ForEach(0..<4, id: \.self) { card in
                        HowToPlayCard(facts: .soldiers, width: 88)
                            .offset(x: (CGFloat(card) - 1.5) * (7 + 53 * spread), y: (CGFloat(card) - 1.5) * -5 * (1 - spread))
                    }
                    ArenaCountBadge(count: 9, size: 32).offset(x: 42, y: 58).opacity(1 - spread)
                    if p < 1.2 { HowToPlayTouch(phase: p / 1.2) }
                }
                .frame(width: 280, height: 140)
                HStack(spacing: 30) {
                    HowToPlayWord("Tap for the next", lit: spread == 0)
                    HowToPlayWord("Hold to spread", lit: spread > 0)
                }
            }
        }
    }
}

private struct HowToPlayReadingScene: View {
    var body: some View {
        HowToPlayClock { t in
            let p = loop(t, 2.4)
            HStack(spacing: 34) {
                ZStack {
                    HowToPlayCard(facts: .study, width: 130)
                        .scaleEffect(p > 1 ? 1.12 : 1)
                        .animation(.easeOut(duration: 0.25), value: p > 1)
                    if p < 1 { HowToPlayTouch(phase: p) }
                }
                VStack(alignment: .leading, spacing: 13) {
                    Text("Game log").font(ArenaMenuStyle.title(20)).foregroundStyle(ArenaMenuStyle.text)
                    ForEach([132, 96, 118, 80], id: \.self) { width in
                        HStack(spacing: 8) {
                            Circle().fill(ArenaMenuStyle.gold).frame(width: 6, height: 6)
                            Capsule().fill(ArenaMenuStyle.text.opacity(0.28)).frame(width: CGFloat(width), height: 7)
                        }
                    }
                }
            }
        }
    }
}

private struct HowToPlayResumeScene: View {
    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 14) {
                Image(sign: "clock").font(.system(size: 42, weight: .semibold)).foregroundStyle(ArenaMenuStyle.gold)
                Text("10 min").font(ArenaMenuStyle.title(46)).foregroundStyle(ArenaMenuStyle.text)
            }
            Text(GameResumeText.promptTitle).font(ArenaMenuStyle.title(20, .semibold)).foregroundStyle(ArenaMenuStyle.text)
            HStack(spacing: 12) {
                HowToPlayPlaque(text: GameResumeText.abandon, primary: false)
                HowToPlayPlaque(text: GameResumeText.resume, icon: "play.fill")
            }
        }
    }
}

private struct HowToPlayFriendsScene: View {
    var body: some View {
        HStack(spacing: 22) {
            HowToPlayPlayer(commander: "Emmara, Soul of the Accord", life: nil, size: 88)
            VStack(spacing: 6) {
                HowToPlayWord("Table code")
                Text("K7Q2MX").font(ArenaMenuStyle.title(34)).foregroundStyle(ArenaMenuStyle.gold)
                    .overlay(alignment: .bottom) { Capsule().fill(ArenaMenuStyle.emberWord).frame(height: 2).offset(y: 5) }
            }
            HowToPlayPlayer(life: nil, size: 88)
        }
    }
}

// MARK: Commander scenes

private struct HowToPlayFormatScene: View {
    var body: some View {
        HStack(spacing: 34) {
            ZStack {
                HowToPlayTable().frame(width: 130, height: 130).clipShape(Circle())
                HowToPlayPlayer(life: nil, size: 54).offset(y: -72)
                HowToPlayPlayer(commander: "Vito, Thorn of the Dusk Rose", life: nil, size: 54).offset(x: 72)
                HowToPlayPlayer(commander: "Emmara, Soul of the Accord", life: nil, size: 54).offset(y: 72)
                HowToPlayPlayer(commander: "Kalonian Hydra", life: nil, size: 54).offset(x: -72)
            }
            .frame(width: 200, height: 200)
            VStack(alignment: .leading, spacing: 14) {
                HowToPlayFigure(value: "100", note: "cards, one of each")
                HowToPlayFigure(value: "40", note: "life each")
                HowToPlayFigure(value: "1", note: "legendary leader")
            }
        }
    }
}

/// A number that matters, large, over what it counts.
private struct HowToPlayFigure: View {
    let value: String
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(ArenaMenuStyle.title(30)).monospacedDigit().foregroundStyle(ArenaMenuStyle.text)
            Text(note).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim)
        }
    }
}

/// The commander rises from the command zone; each recast adds two to its cost.
private struct HowToPlayCommanderScene: View {
    var body: some View {
        HowToPlayClock { t in
            let p = loop(t, 4)
            let rise = min(1, p / 0.8)
            let lift = 1 - pow(1 - rise, 3)
            let casts = min(2, Int(p / 1.5))
            HStack(spacing: 36) {
                ZStack(alignment: .bottom) {
                    HowToPlayPlayer(commander: "Emmara, Soul of the Accord", life: nil, size: 70)
                        .shadow(color: ArenaMenuStyle.gold.opacity(p < 0.5 ? 0.9 : 0.25), radius: 14)
                    HowToPlayCard(facts: .emmara, width: 108)
                        .scaleEffect(0.4 + 0.6 * lift, anchor: .bottom)
                        .offset(y: -82 * lift)
                        .opacity(min(1, rise * 3))
                }
                .frame(width: 120, height: 236, alignment: .bottom)
                VStack(alignment: .leading, spacing: 14) {
                    HowToPlayWord("Command zone")
                    HStack(spacing: 8) {
                        TavernManaGemFace(symbol: "G", count: 1, diameter: 32)
                        TavernManaGemFace(symbol: "W", count: 1, diameter: 32)
                        ForEach(0..<casts, id: \.self) { _ in
                            Text("+2").font(ArenaMenuStyle.title(22)).foregroundStyle(ArenaMenuStyle.gold).transition(.scale.combined(with: .opacity))
                        }
                    }
                    .frame(width: 150, alignment: .leading)
                    .animation(.spring(response: 0.3), value: casts)
                    Text("the commander tax").font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim)
                }
            }
        }
    }
}

private struct HowToPlayColorsScene: View {
    var body: some View {
        HStack(spacing: 34) {
            HowToPlayCard(facts: .emmara, width: 140)
            VStack(alignment: .leading, spacing: 12) {
                ForEach([["G", "W"], ["U", "B", "R"]], id: \.self) { row in
                    let lit = row.contains("G")
                    HStack(spacing: 10) {
                        ForEach(row, id: \.self) { TavernManaGemFace(symbol: $0, count: lit ? 1 : 0, diameter: lit ? 44 : 34) }
                    }
                    .opacity(lit ? 1 : 0.35)
                }
                HowToPlayWord("Green and white only")
            }
        }
    }
}

private struct HowToPlayTurnScene: View {
    private let steps = ["Untap", "Draw", "Main 1", "Combat", "Main 2", "End"]

    var body: some View {
        HowToPlayClock { t in
            let current = Int(loop(t, Double(steps.count) * 1.1) / 1.1)
            VStack(spacing: 22) {
                ForEach([0, 3], id: \.self) { first in
                    HStack(spacing: 14) { ForEach(first..<first + 3, id: \.self) { step(steps[$0], on: $0 == current) } }
                }
                HStack(spacing: 12) {
                    HowToPlayPlayer(commander: "Emmara, Soul of the Accord", life: nil, size: 44)
                    Image(sign: "arrow.right").font(.system(size: 16, weight: .bold)).foregroundStyle(ArenaMenuStyle.gold)
                    HowToPlayPlayer(life: nil, size: 44)
                }
                .padding(.top, 8)
            }
            .animation(.easeOut(duration: 0.25), value: current)
        }
    }

    private func step(_ name: String, on: Bool) -> some View {
        Text(name).font(ArenaMenuStyle.title(24)).foregroundStyle(on ? ArenaMenuStyle.bright : ArenaMenuStyle.dim)
            .padding(.bottom, 7)
            .overlay(alignment: .bottom) { Capsule().fill(on ? ArenaMenuStyle.emberWord : .clear).frame(height: 3).shadow(color: on ? ArenaMenuStyle.ember : .clear, radius: 5) }
            .frame(width: 98)
    }
}

/// Three lands tap one after another and the rail's gems light up.
private struct HowToPlayManaScene: View {
    var body: some View {
        HowToPlayClock { t in
            let p = loop(t, 3.6)
            let tapped = min(3, Int(p / 0.7))
            VStack(spacing: 24) {
                HStack(spacing: 18) {
                    ForEach(0..<3, id: \.self) { index in
                        HowToPlayCard(facts: index == 2 ? .plains : .forest, width: 72)
                            .rotationEffect(.degrees(index < tapped ? 90 : 0))
                            .animation(.easeOut(duration: 0.3), value: tapped)
                            .frame(width: 102, height: 102)
                    }
                }
                HStack(spacing: 12) {
                    TavernManaGemFace(symbol: "G", count: min(2, tapped), diameter: 38)
                    TavernManaGemFace(symbol: "W", count: tapped > 2 ? 1 : 0, diameter: 38)
                    HowToPlayWord("A three-mana spell", lit: tapped > 2)
                }
            }
        }
    }
}

/// Spells pile onto the stack and the last one in resolves first.
private struct HowToPlayStackScene: View {
    private let spells: [ShowcaseFacts] = [.growth, .bolt, .counter]

    var body: some View {
        HowToPlayClock { t in
            let p = loop(t, 4.2)
            let shown = min(3, Int(p / 0.8) + 1)
            let resolving = p > 2.8 ? max(0, 1 - (p - 2.8) / 0.6) : 1
            HStack(spacing: 34) {
                ZStack(alignment: .topLeading) {
                    ForEach(0..<shown, id: \.self) { index in
                        HowToPlayCard(facts: spells[index], width: 116)
                            .offset(x: CGFloat(index) * 34, y: CGFloat(index) * 30)
                            .opacity(index == 2 ? resolving : 1)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .animation(.easeOut(duration: 0.3), value: shown)
                .frame(width: 184, height: 224, alignment: .topLeading)
                VStack(alignment: .leading, spacing: 12) {
                    HowToPlayWord("Last in", lit: p <= 2.8)
                    Image(sign: "arrow.down").font(.system(size: 15, weight: .bold)).foregroundStyle(ArenaMenuStyle.gold)
                    HowToPlayWord("First out", lit: p > 2.8)
                }
            }
        }
    }
}

private struct HowToPlayPermanentsScene: View {
    var body: some View {
        VStack(spacing: 22) {
            HStack(alignment: .top, spacing: 14) {
                piece(.elves, "Creature")
                piece(.signet, "Artifact")
                piece(.study, "Enchantment")
                piece(.forest, "Land")
            }
            HStack(spacing: 9) {
                Image(sign: "hourglass").font(.system(size: 15, weight: .bold)).foregroundStyle(ArenaMenuStyle.gold)
                HowToPlayWord("Creatures wait a turn to attack")
            }
        }
    }

    private func piece(_ facts: ShowcaseFacts, _ kind: String) -> some View {
        VStack(spacing: 10) {
            HowToPlayCard(facts: facts, width: 78)
            Text(kind).font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1).fixedSize()
        }
    }
}

private struct HowToPlayWinningScene: View {
    var body: some View {
        HowToPlayClock { t in
            let p = loop(t, 3)
            let life = max(0, 40 - Int(p / 2.2 * 40))
            HStack(spacing: 44) {
                HowToPlayPlayer(commander: "Vito, Thorn of the Dusk Rose", life: life, size: 124)
                    .opacity(life == 0 ? 0.45 : 1)
                    .saturation(life == 0 ? 0.2 : 1)
                VStack(alignment: .leading, spacing: 12) {
                    HowToPlayFigure(value: "0", note: "life")
                    HowToPlayFigure(value: "10", note: "poison counters")
                    HowToPlayFigure(value: "21", note: "from one commander")
                }
            }
        }
    }
}

/// A D20 seen face-on in brass: a hexagon with the center face and its edges.
struct HowToPlayD20: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            HowToPlayD20Shape(facets: false).fill(ArenaMenuStyle.metal)
            HowToPlayD20Shape(facets: true).stroke(Color(red: 0.35, green: 0.2, blue: 0.06).opacity(0.6), lineWidth: 1.5)
            Text("20").font(ArenaMenuStyle.title(size * 0.24)).foregroundStyle(Color(red: 0.3, green: 0.16, blue: 0.05))
                .offset(y: size * 0.04)
        }
        .frame(width: size, height: size)
        .shadow(color: ArenaMenuStyle.gold.opacity(0.35), radius: 12)
    }
}

/// Outline: a pointy-top hexagon. Facets: the inner triangle and the edges out to the corners.
struct HowToPlayD20Shape: Shape {
    let facets: Bool

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        func point(_ degrees: Double, _ scale: Double) -> CGPoint {
            let angle = degrees * .pi / 180
            return CGPoint(x: center.x + CGFloat(cos(angle) * scale) * radius, y: center.y + CGFloat(sin(angle) * scale) * radius)
        }
        let outer = [-90.0, -30, 30, 90, 150, 210].map { point($0, 1) }
        var path = Path()
        if !facets {
            path.addLines(outer)
            path.closeSubpath()
            return path
        }
        let inner = [-90.0, 30, 150].map { point($0, 0.55) }
        path.addLines(inner)
        path.closeSubpath()
        // Each inner corner meets its own outer corner and the two beside it.
        for (corner, outerIndex) in zip(inner, [0, 2, 4]) {
            for offset in [-1, 0, 1] {
                path.move(to: corner)
                path.addLine(to: outer[(outerIndex + offset + 6) % 6])
            }
        }
        return path
    }
}

#if DEBUG
#Preview("How to play") {
    HowToPlayView()
}
#endif
