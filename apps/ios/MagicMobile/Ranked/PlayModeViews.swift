import SwiftUI

/// The leather title bar of a full-screen lobby page: back to where you came from, the title, and
/// an optional trailing control.
struct TavernScreenHeader<Trailing: View>: View {
    let title: String
    let backTitle: String
    let back: () -> Void
    /// False on a page the top bar's tabs reach (Profile, Ranked Hall): Arena shows no back chevron there (Caleb,
    /// 2026-10-22). The Tavern header always keeps it, since it has no top bar to leave by.
    var showsBack = true
    @ViewBuilder var trailing: Trailing
    @Environment(\.arenaBoard) private var arena

    var body: some View {
        if arena { arenaHeader } else { tavernHeader }
    }

    /// Arena's page title: a back chevron (where the page has somewhere to go back to) and the title in large type on the
    /// page itself, no bar.
    private var arenaHeader: some View {
        HStack(spacing: 4) {
            if showsBack {
                Button {
                    GameAudio.shared.play(.uiBack)
                    back()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundStyle(ArenaMenuStyle.text)
                        .frame(width: 40, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(backTitle)
                .accessibilityIdentifier("lobby.back")
            }
            Text(title)
                .font(ArenaMenuStyle.font(24, .bold))
                .foregroundStyle(ArenaMenuStyle.text)
                .shadow(color: .black, radius: 2)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
        }
        .frame(minHeight: 48)
    }

    private var tavernHeader: some View {
        HStack(spacing: 8) {
            Button {
                GameAudio.shared.play(.uiBack)
                back()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(BrandTheme.brassGradient)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(backTitle)
            .accessibilityIdentifier("lobby.back")
            TavernPanelTitle(text: title)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
        }
        .modifier(TavernTitleBar())
    }
}

extension TavernScreenHeader where Trailing == EmptyView {
    init(title: String, backTitle: String, back: @escaping () -> Void, showsBack: Bool = true) {
        self.init(title: title, backTitle: backTitle, back: back, showsBack: showsBack) { EmptyView() }
    }
}

/// A parchment card on the leather, in brass trim: the lobby's sections. Glass in the Arena menus.
struct TavernParchmentCard: ViewModifier {
    @Environment(\.arenaBoard) private var arena

    func body(content: Content) -> some View {
        if arena { content.arenaCard(padding: 16) } else { parchment(content) }
    }

    private func parchment(_ content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                TavernFill(material: .parchment)
                    .overlay(LinearGradient(colors: [.clear, .black.opacity(0.12)], startPoint: .top, endPoint: .bottom))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .overlay { TavernBrassFrame(scale: 1) }
            .shadow(color: .black.opacity(0.5), radius: 8, y: 4)
            .foregroundStyle(TavernPalette.ink)
    }
}

/// A leather card in brass trim, for controls that read in parchment-coloured text. Glass in the Arena menus.
struct TavernLeatherCard: ViewModifier {
    @Environment(\.arenaBoard) private var arena

    func body(content: Content) -> some View {
        if arena { content.arenaCard(padding: 16) } else { leather(content) }
    }

    private func leather(_ content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                TavernFill(material: .leather)
                    .overlay(LinearGradient(colors: [.clear, .black.opacity(0.3)], startPoint: .top, endPoint: .bottom))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .overlay { TavernBrassFrame(scale: 1) }
            .shadow(color: .black.opacity(0.5), radius: 8, y: 4)
            .foregroundStyle(TavernPalette.parchment)
    }
}

/// The scrolling page every lobby screen uses: header pinned on top, content centred and capped.
struct TavernLobbyPage<Content: View>: View {
    let title: String
    var backTitle = String(localized: "Main menu")
    let back: () -> Void
    /// False on a page a top-bar tab reaches; ignored outside the Arena menus, which have no top bar.
    var showsBack = true
    /// A wider cap for a page laid out in columns when held sideways.
    var contentWidth: CGFloat? = nil
    /// False: the content fills the page below the title and scrolls in its own columns.
    var scrolls = true
    @ViewBuilder var content: Content
    @Environment(\.arenaBoard) private var arena
    @Environment(\.arenaMenuBackdrop) private var shellBackdrop

    var body: some View {
        VStack(spacing: 0) {
            // An empty title: the page heads itself (the profile's name is its headline, as Arena's is).
            if !title.isEmpty || (showsBack || !arena) {
                TavernScreenHeader(title: title, backTitle: backTitle, back: back, showsBack: showsBack || !arena)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }
            if scrolls {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) { content }
                        .padding(16)
                        .padding(.bottom, arena ? 20 : 0)
                        .frame(maxWidth: contentWidth ?? (arena ? 760 : 640))
                        .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                // Rows running on past the screen's foot fade out rather than being cut (the judge, 2026-10-22).
                .mask { if arena { ArenaScrollFade() } else { Color.black } }
                .accessibilityIdentifier("lobby.scroll")
            } else {
                VStack(alignment: .leading, spacing: 16) { content }
                    .padding(.horizontal, 16).padding(.top, 8)
                    .frame(maxWidth: contentWidth ?? (arena ? 760 : 640), maxHeight: .infinity, alignment: .top)
                    .frame(maxWidth: .infinity)
            }
        }
        .foregroundStyle(arena ? ArenaMenuStyle.text : TavernPalette.parchment)
        .background {
            if !arena {
                BrandBackdrop(cards: false).ignoresSafeArea()
            } else if !shellBackdrop {
                // The menu shell draws the room once; a page on its own (a sheet) brings its own.
                ArenaRoomBackdrop(dim: 0.6)
            }
        }
        .environment(\.tavernBoard, true)
        .preferredColorScheme(.dark)
    }
}

/// A deck's bracket on the dial, what that bracket allows, and what the list holds against it. The player may call the deck
/// higher than its list shows (or a Battlecruiser list Exhibition); a bracket the list is too strong for says which cards
/// stand in the way.
struct DeckBracketSheet: View {
    let deckName: String
    let report: BracketReport
    /// nil for included decks, whose bracket is fixed.
    let declared: Binding<CommanderBracket?>?
    let fixedBracket: CommanderBracket?
    var commanders: Set<String> = []
    var card: (String) -> NativeDeckMetadataCatalogue.Card? = { _ in nil }
    /// The deck builder's: takes these cards out of the deck.
    var takeOut: (([String]) -> Void)? = nil
    @State private var looking: CommanderBracket?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.arenaPanelClose) private var panelClose
    /// Closes the Arena menu panel this page is shown in, or the sheet elsewhere.
    private func closePanel() { if let panelClose { panelClose() } else { dismiss() } }

    private var effective: CommanderBracket {
        fixedBracket ?? DeckBracketPreference.effective(minimum: report.minimum, declared: declared?.wrappedValue)
    }
    private var bracket: CommanderBracket { looking ?? effective }
    private var limits: BracketLimits? { BracketRules.bundled.limits(bracket) }
    private var over: [String] {
        bracket >= report.minimum ? [] : BracketRules.bundled.cardsOver(bracket, in: report, keeping: commanders)
    }
    private var fits: Bool { DeckBracketPreference.choices(minimum: report.minimum).contains(bracket) || bracket == effective }
    private static let good = Color(red: 0.50, green: 0.88, blue: 0.55), bad = Color(red: 1, green: 0.62, blue: 0.48)

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(deckName).font(ArenaMenuStyle.title(19)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1)
                Spacer(minLength: 8)
                ArenaCloseButton { closePanel() }.accessibilityIdentifier("bracket.close")
            }
            .padding(.horizontal, 16).padding(.top, 12)
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 0) {
                        BracketDial(bracket: Binding(get: { bracket }, set: { looking = $0 }))
                        Text(bracket.blurb).font(ArenaMenuStyle.font(15, .regular)).foregroundStyle(ArenaMenuStyle.dim)
                    }
                    gameChangers
                    rules
                    footer
                }
                .padding(.vertical, 8).padding(.bottom, 12)
                .frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background { RadialGradient(colors: [SwellStyle.bracket(Double(bracket.rawValue)).opacity(0.17), .clear], center: UnitPoint(x: 0.5, y: 0.28), startRadius: 10, endRadius: 280).ignoresSafeArea() }
        .background(DeckStudioPalette.background.ignoresSafeArea())
        .foregroundStyle(ArenaMenuStyle.text)
        .environment(\.tavernBoard, true)
        .preferredColorScheme(.dark)
    }

    private var gameChangers: some View {
        let most = limits?.maxGameChangers, count = report.gameChangers.count, ok = count <= most ?? .max
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Game Changers").font(ArenaMenuStyle.title(20))
                Spacer(minLength: 0)
                if let most, most > 0 || count > 0 {
                    HStack(spacing: 6) {
                        ForEach(0..<max(most, min(count, 8)), id: \.self) { index in
                            Rectangle().fill(index < count ? (index < most ? Self.good : Self.bad) : .clear)
                                .overlay(Rectangle().strokeBorder(index < most ? Self.good : Self.bad, lineWidth: 1.5))
                                .frame(width: 8, height: 8).rotationEffect(.degrees(45))
                        }
                    }
                }
                Text(most.map { count > $0 ? String(localized: "\(count - $0) too many") : String(localized: "\(count) of \($0)") } ?? String(localized: "No limit"))
                    .font(ArenaMenuStyle.font(15)).monospacedDigit().foregroundStyle(ok ? Self.good : Self.bad)
            }
            .padding(.horizontal, 16)
            .accessibilityElement(children: .combine)
            if !report.gameChangers.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(report.gameChangers, id: \.self) { name in
                            ShowcaseCard(name: name, card: card(name), width: 96, style: .compact).opacity(over.contains(name) ? 0.5 : 1)
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private var rules: some View {
        let none = String(localized: "None"), allowed = String(localized: "Allowed")
        func most(_ value: Int?) -> String { value.map { $0 == 0 ? none : String(localized: "Up to \($0)") } ?? allowed }
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible())], spacing: 9) {
            rule("Fast mana", "bolt.fill", most(limits?.maxFastMana), held: report.fastMana.count, over: report.fastMana.count > limits?.maxFastMana ?? .max)
            rule("Two-card combos", "link", limits?.combos == true ? allowed : none, held: report.combos.count, over: limits?.combos == false && !report.combos.isEmpty)
            rule("Extra turns", "arrow.clockwise", most(limits?.maxExtraTurns), held: report.extraTurns.count, over: report.extraTurns.count > limits?.maxExtraTurns ?? .max)
            rule("Mass land denial", "mountain.2.fill", limits?.massLandDenial == true ? allowed : none, held: report.massLandDenial.count,
                 over: limits?.massLandDenial == false && !report.massLandDenial.isEmpty)
        }
        .padding(.horizontal, 16)
    }

    private func rule(_ title: LocalizedStringKey, _ symbol: String, _ value: String, held: Int, over: Bool) -> some View {
        let tone = over ? Self.bad : value == String(localized: "None") ? ArenaMenuStyle.dim : Self.good
        return HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(tone).frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(ArenaMenuStyle.font(14)).lineLimit(1).minimumScaleFactor(0.8)
                Text(held > 0 ? String(localized: "\(value) · you have \(held)") : value).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(tone).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).frame(minHeight: 60)
        .background(DeckStudioPalette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(over ? Self.bad.opacity(0.6) : ArenaMenuStyle.gold.opacity(0.2), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        VStack(spacing: 11) {
            Text(fits ? String(localized: "Your deck fits") : over.count == 1 ? String(localized: "\(over[0]) has to go") : String(localized: "\(over.count) cards have to go"))
                .font(ArenaMenuStyle.font(15)).foregroundStyle(fits ? Self.good : Self.bad).multilineTextAlignment(.center)
                .accessibilityIdentifier("bracket.fit")
            if fits, let declared {
                Button(String(localized: "Use \(bracket.name)")) {
                    declared.wrappedValue = bracket == report.minimum ? nil : bracket
                    closePanel()
                }
                .buttonStyle(ArenaButtonStyle(kind: .primary, fullWidth: true)).accessibilityIdentifier("bracket.use")
            } else if !fits, let takeOut, !over.isEmpty {
                Button(over.count == 1 ? String(localized: "Take it out") : String(localized: "Take them out")) { takeOut(over) }
                    .buttonStyle(ArenaButtonStyle(kind: .primary, fullWidth: true)).accessibilityIdentifier("bracket.takeOut")
            }
        }
        .padding(.horizontal, 16)
    }
}
