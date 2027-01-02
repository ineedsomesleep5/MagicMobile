import SwiftUI

// What a look draws inside a game and behind every small thing that opens over a page (docs/THEMES.md): panels, the rows on them, the
// tabs at the table's edge, the plate under a few words, chips, the wait, and the colours of the board's lights. The app's own
// pieces (ArenaGlassPanel, ArenaGlassRow, ArenaStackTab, TavernMenu, ...) ask here whenever a look is on, so no page needs to know.
// Each look keeps its own in `<Look>/<Prefix>Game.swift`. Today's look never comes here.

private extension View {
    /// What is drawn takes no touch, its place does: all of a row answers, and not only the strokes of its words. Touches that fell through a
    /// player's panel reached the dimmed table, which closed it (Caleb, 2027-01-01: the commander's pop-up would not open).
    func takesTouches(_ on: Bool = true) -> some View {
        allowsHitTesting(false).background { if on { Color.clear.contentShape(Rectangle()) } }
    }
}

// MARK: Panels

/// What stands behind a panel: a question over the dimmed table, a list that opens from a button, a dialog.
struct LookPanel: View {
    /// table: large, over the dimmed board (log, zones, game menu). menu: a few rows by a button, or a dialog. slip: a few lines
    /// beside a card.
    enum Kind: Hashable { case table, menu, slip }
    var kind: Kind = .menu

    var body: some View {
        Group {
            switch LookSkin.look {
            case .ink: InkSheet(kind: kind)
            case .arcana: ArcanaPanel(kind: kind)
            case .tavern: InnPanel(kind: kind)
            case .observatory: ObservatoryPanel(kind: kind)
            case .ember: EmberPanel(kind: kind)
            case .gate: GatePanel(kind: kind)
            default: ModernPanel(kind: kind)
            }
        }
        .accessibilityHidden(true).takesTouches(kind != .slip)
    }

    /// The panel's outline, which cuts what scrolls inside it.
    static func outline(_ kind: Kind) -> AnyShape {
        switch LookSkin.look {
        case .ink: InkSheet.outline(kind)
        case .arcana: ArcanaPanel.outline(kind)
        case .tavern: InnPanel.outline(kind)
        case .observatory: ObservatoryPanel.outline(kind)
        case .ember: EmberPanel.outline(kind)
        case .gate: GatePanel.outline(kind)
        default: ModernPanel.outline(kind)
        }
    }
}

/// What stands behind one answer or one line of a list on a panel.
struct LookRow: View {
    enum State: Hashable { case plain, chosen, danger }
    var state: State = .plain

    var body: some View {
        Group {
            switch LookSkin.look {
            case .ink: InkRow(state: state)
            case .arcana: ArcanaRow(state: state)
            case .tavern: InnRow(state: state)
            case .observatory: ObservatoryRow(state: state)
            case .ember: EmberRow(state: state)
            case .gate: GateRow(state: state)
            default: ModernRow(state: state)
            }
        }
        .accessibilityHidden(true).takesTouches()
    }
}

// MARK: Small pieces over the table

/// What stands behind a tab at a card's or the table's right edge: the stack's count, the eye that tucks the stack away.
struct LookTabFace: View {
    var body: some View {
        Group {
            switch LookSkin.look {
            case .ink: InkTabFace()
            case .arcana: ArcanaTabFace()
            case .tavern: InnTabFace()
            case .observatory: ObservatoryTabFace()
            case .ember: EmberTabFace()
            case .gate: GateTabFace()
            default: ModernTabFace()
            }
        }
        .accessibilityHidden(true).takesTouches()
    }
}

/// What stands behind a few words over the table: what just happened, what somebody says, a small button's word.
struct LookPlate: View {
    var body: some View {
        Group {
            switch LookSkin.look {
            case .ink: InkPlate()
            case .arcana: ArcanaPlate()
            case .tavern: InnPlate()
            case .observatory: ObservatoryPlate()
            case .ember: EmberPlateFace()
            case .gate: GatePlateFace()
            default: ModernPlate()
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// What stands behind a word that narrows a list, and behind a place that opens a list of choices.
struct LookChip: View {
    var on = false

    var body: some View {
        Group {
            switch LookSkin.look {
            case .ink: InkChip(on: on)
            case .arcana: ArcanaChip(on: on)
            case .tavern: InnChip(on: on)
            case .observatory: ObservatoryChip(on: on)
            case .ember: EmberChip(on: on)
            case .gate: GateChip(on: on)
            default: ModernChip(on: on)
            }
        }
        .accessibilityHidden(true).takesTouches()
    }

    /// The words on it.
    static func words(on: Bool) -> Color { on ? LookSkin.current.onGold : ArenaMenuStyle.text.opacity(0.9) }
}

extension View {
    /// The ground of a small word or number: the look's chip, or what Classic has always had there.
    func lookChip(on: Bool = false, @ViewBuilder classic: () -> some View) -> some View {
        background { if LookSkin.look == .today { classic() } else { LookChip(on: on) } }
    }
}

/// A choice of two or three words in a row, each as the look writes a chosen and an open one. Where Classic has a soft pill with a
/// lighter thumb.
struct LookWordRow<Value: Hashable>: View {
    let label: String
    let options: [(value: Value, title: String, identifier: String)]
    @Binding var selection: Value
    var size: CGFloat = 17
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            ForEach(options, id: \.value) { option in
                let on = option.value == selection
                Button {
                    guard !on else { return }
                    GameAudio.shared.play(.uiTap)
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { selection = option.value }
                } label: {
                    LookWord(title: option.title, on: on, size: size).frame(maxWidth: .infinity, minHeight: 46).contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle())
                .accessibilityElement(children: .ignore).accessibilityLabel(option.title)
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier(option.identifier)
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel(label)
    }
}

// MARK: The wait

/// The wait, in the look's own sign, turned by the system's animator: no view is drawn again while it turns.
struct LookSpinner: View {
    var size: CGFloat = 26
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var turning = false

    var body: some View {
        Group {
            switch LookSkin.look {
            case .ink: InkSpinnerSign()
            case .arcana: ArcanaSpinnerSign()
            case .tavern: InnSpinnerSign()
            case .observatory: ObservatorySpinnerSign()
            case .ember: EmberSpinnerSign()
            case .gate: GateSpinnerSign()
            default: ModernSpinnerSign()
            }
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(turning ? 360 : 0))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 1.6).repeatForever(autoreverses: false)) { turning = true }
        }
        .accessibilityLabel(String(localized: "Loading"))
    }
}

/// Every `ProgressView` under it: the look's wait, or its bar where the share is known.
struct LookProgressStyle: ProgressViewStyle {
    /// Kept so that another look is another style, and what waits is drawn again.
    var look = LookSkin.look

    func makeBody(configuration: Configuration) -> some View {
        if look == .today {
            ProgressView(configuration)
        } else if let share = configuration.fractionCompleted {
            VStack(alignment: .leading, spacing: 6) {
                configuration.label
                LookBar(share: share, tint: ArenaMenuStyle.gold).frame(height: 10)
            }
        } else {
            HStack(spacing: 10) {
                LookSpinner(size: 22)
                configuration.label
            }
        }
    }
}

extension View {
    /// The look's wait and bars for everything inside; today's look keeps the system's. One kind of view in every look: this stands round
    /// the whole game, and an `if` here made a new board of it when a player left or chose Classic in the middle of a game.
    func lookProgress() -> some View { progressViewStyle(LookProgressStyle()) }
}

// MARK: The board's lights

/// The colours of the lights round the cards, the arc from the stack and the mark on a target. What each means is the same in every
/// look; the motion is shared (docs/MOTION.md). They must be told apart at arm's length on this look's table.
struct LookSignals {
    /// A card you can cast; a land you can play (green in every look); an ability you can use; what can pay.
    let playable: Color, land: Color, ability: Color, payable: Color
    let target: Color, selected: Color, attacking: Color, blocking: Color, source: Color
    /// The arc and the mark of your spell, and of theirs.
    let mine: Color, theirs: Color

    static var current: LookSignals {
        switch LookSkin.look {
        case .ink: InkSheet.signals
        case .arcana: ArcanaPanel.signals
        case .tavern: InnPanel.signals
        case .observatory: ObservatoryPanel.signals
        case .ember: EmberPanel.signals
        case .gate: GatePanel.signals
        default: ModernPanel.signals
        }
    }
}

// MARK: Over everything

/// A list or a dialog over the whole screen without the system's pop-over, its arrow or its alert: the page dims, the panel stands by
/// the button that opened it (or in the middle), and a tap beside it closes it.
struct LookFloat<Panel: View>: ViewModifier {
    @Binding var isPresented: Bool
    /// The button, in the screen's points. Nil: the middle.
    var anchor: CGRect?
    var width: CGFloat = 290
    var onDismiss: (() -> Void)?
    @ViewBuilder let panel: () -> Panel

    func body(content: Content) -> some View {
        content.background {
            Color.clear
                .fullScreenCover(isPresented: $isPresented, onDismiss: onDismiss) {
                    LookFloatScreen(isPresented: $isPresented, anchor: anchor, width: width, panel: panel)
                        .presentationBackground(.clear)
                }
                .transaction(value: isPresented) { $0.disablesAnimations = true }
        }
    }
}

private struct LookFloatScreen<Panel: View>: View {
    @Binding var isPresented: Bool
    let anchor: CGRect?
    let width: CGFloat
    @ViewBuilder let panel: () -> Panel
    @Environment(\.magicReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        GeometryReader { proxy in
            let screen = proxy.frame(in: .global), safe = proxy.safeAreaInsets
            ZStack(alignment: .topLeading) {
                ArenaDim.color.opacity(shown ? 0.58 : 0).ignoresSafeArea().contentShape(Rectangle())
                    .onTapGesture { isPresented = false }.accessibilityHidden(true)
                placed(in: screen, safe: safe)
            }
        }
        .onAppear { withAnimation(reduceMotion ? nil : LookSkin.look.manner.panel.spring) { shown = true } }
        .accessibilityAction(.escape) { isPresented = false }
    }

    private func placed(in screen: CGRect, safe: EdgeInsets) -> some View {
        let wide = min(width, screen.width - 24)
        let below = anchor.map { $0.midY < screen.midY } ?? true
        let room = anchor.map { below ? screen.maxY - $0.maxY - 16 : $0.minY - screen.minY - 16 } ?? screen.height - 24
        let x = anchor.map { min(max($0.midX - wide / 2, screen.minX + 12), screen.maxX - 12 - wide) - screen.minX } ?? (screen.width - wide) / 2
        return VStack(spacing: 0) {
            if let anchor, below { Color.clear.frame(height: max(0, anchor.maxY + 8 - screen.minY)) } else { Spacer(minLength: 0) }
            panel()
                .frame(width: wide)
                .frame(maxHeight: max(160, room))
                .fixedSize(horizontal: false, vertical: true)
                .clipShape(LookPanel.outline(.menu))
                .background(LookPanel(kind: .menu))
                .lookPanelPose(shown, anchor: anchor == nil ? .center : below ? .top : .bottom, reduceMotion: reduceMotion)
                .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
            if let anchor, !below { Color.clear.frame(height: max(0, screen.maxY - anchor.minY + 8)) } else { Spacer(minLength: 0) }
        }
        .frame(width: wide, height: screen.height)
        .offset(x: x)
    }
}

extension View {
    func lookFloat<Panel: View>(isPresented: Binding<Bool>, anchor: CGRect? = nil, width: CGFloat = 290, onDismiss: (() -> Void)? = nil,
                                @ViewBuilder panel: @escaping () -> Panel) -> some View {
        modifier(LookFloat(isPresented: isPresented, anchor: anchor, width: width, onDismiss: onDismiss, panel: panel))
    }
}

// MARK: A card before its print has come

/// Stands where a printed card will: its name and type where the print has them, its words below, so nothing jumps when the print
/// arrives. It shows the cost only where no column beside the card does.
struct LookPrintStandIn: View {
    let card: ZoneCard
    let width: CGFloat
    let height: CGFloat
    var showsCost = true

    var body: some View {
        let tint = ArenaCardColor.frame(for: card), unit = width / 100
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 2 * unit) {
                Text(card.card.name).font(.system(size: max(7, 7.4 * unit), weight: .bold, design: .serif)).lineLimit(1).minimumScaleFactor(0.55)
                Spacer(minLength: 0)
                if showsCost {
                    ForEach(Array(HandManaCost.symbols(card.card.manaCost ?? "").prefix(7).enumerated()), id: \.offset) { _, symbol in
                        ManaSymbolView(symbol: symbol, size: 6.4 * unit)
                    }
                }
            }
            .frame(height: 11 * unit)
            RoundedRectangle(cornerRadius: 1.5 * unit).fill(tint.opacity(0.34)).frame(height: 54 * unit)
            Text(card.card.typeLine).font(.system(size: max(6, 5.6 * unit), weight: .semibold, design: .serif)).lineLimit(1).minimumScaleFactor(0.6)
                .frame(height: 9 * unit)
            Text(card.card.oracleText ?? "").font(.system(size: max(5, 4.8 * unit), design: .serif)).lineLimit(8).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).opacity(0.86)
            if let power = card.displayPower, let toughness = card.displayToughness, card.showsPowerToughness {
                Text("\(power)/\(toughness)").font(.system(size: max(7, 7.4 * unit), weight: .bold, design: .serif)).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .foregroundStyle(Color(red: 0.96, green: 0.94, blue: 0.90))
        .padding(.horizontal, 7 * unit).padding(.top, 5 * unit).padding(.bottom, 6 * unit)
        .frame(width: width, height: height)
        .background {
            let shape = RoundedRectangle(cornerRadius: 5.5 * unit, style: .continuous)
            shape.fill(Color(red: 0.07, green: 0.07, blue: 0.08)).overlay(shape.strokeBorder(tint.opacity(0.75), lineWidth: max(1, 2.4 * unit)))
        }
    }
}

// MARK: The board's effects

extension BoardFXSurface {
    /// The same motion with a look's own cards, portraits and outline (docs/MOTION.md). `commanders`: their names, so one in flight keeps
    /// its gold.
    @MainActor static func look(_ look: AppLook, commanders: Set<String> = []) -> BoardFXSurface {
        var surface = today()
        surface.permanent = { card, size in
            let commander = card.tokenCopySourceName == nil && commanders.contains(card.card.name)
            return AnyView(LookPermanent(model: LookPermanentModel(card: card, zoneName: "Effect", size: size, tapped: card.tapped == true && card.isAttacking != true,
                                                                   commander: commander)).environment(\.look, look))
        }
        surface.portrait = { player, diameter in
            AnyView(LookPortrait(model: LookPortraitModel(player: player, name: player.displayName ?? "", diameter: diameter, viewer: false))
                .frame(width: diameter, height: diameter).environment(\.look, look))
        }
        // Every look's card is one upright shape; Ink's is cut, Ember's is its plate, the others' corners are round.
        surface.outline = { _, rect in look == .ink ? InkSlab().path(in: rect) : look == .ember ? EmberTile.outline(rect) : Path(roundedRect: rect, cornerRadius: rect.width * (look == .modern ? 0.04 : 0.07)) }
        surface.brightTable = look == .gate
        surface.yours = LookSignals.current.mine
        surface.theirs = LookSignals.current.theirs
        surface.strength = 1
        let skin = LookSkin.current
        surface.shade = skin.light ? skin.text : skin.ground
        surface.flare = skin.light ? skin.ground : skin.gold
        surface.title = { skin.title($0, .bold) }
        // Ember's flash is yellow: only its own dark-rimmed letters read on that. As high as a line of type, so the words under it keep clear.
        if look == .ember { surface.name = { AnyView(EmberLine(text: EmberStyle.loud($0), size: $1, fill: .gold, align: .center).padding(.vertical, $1 * 0.24)) } }
        return surface
    }
}

/// A field on a board panel: the system's rounded one with today's look, the look's own well otherwise.
struct LookFieldIf: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if LookSkin.look == .today { content.textFieldStyle(.roundedBorder) } else { content.modifier(TavernFieldChrome(tavern: true)).environment(\.arenaBoard, true) }
    }
}
