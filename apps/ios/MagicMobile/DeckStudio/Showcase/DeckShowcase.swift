import SwiftUI

/// A deck as its commander's art (Caleb, 2026-12-30: "I do like these decks better"): a wide banner with the deck's name,
/// its colours and its bracket on the art. The chosen one stands taller in a warm glow.
struct DeckBanner: View {
    let name: String
    let commander: String?
    let colors: [String]
    let bracket: CommanderBracket
    /// Its record ("12 wins, 5 losses"), or the commander when the deck has another name.
    var detail: String? = nil
    /// "Playing", "Needs fixes", "New".
    var tag: String? = nil
    var chosen = false
    var art: CardArtSelection = .active

    var body: some View {
        Group {
            if LookSkin.look == .today {
                today
            } else {
                LookDeckTile(model: LookDeckTileModel(name: name, commander: commander, colors: colors, detail: detail, tag: tag, bracket: bracket, chosen: chosen, art: art))
            }
        }
        .frame(height: chosen ? 190 : 126)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(commander.map { "\(name), \($0)" } ?? name)
        .accessibilityValue([tag, bracket.name, detail].compactMap(\.self).joined(separator: ", "))
    }

    private var today: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return ZStack(alignment: .bottomLeading) {
            ArenaArt(name: commander ?? "", colors: colors, variant: .inspection, focus: chosen ? 0.12 : 0.22, art: art)
                .saturation(chosen ? 1 : 0.85)
            LinearGradient(stops: [.init(color: .black.opacity(chosen ? 0.1 : 0.3), location: 0), .init(color: .black.opacity(0.12), location: 0.4),
                                   .init(color: Color(red: 0.04, green: 0.045, blue: 0.06).opacity(0.92), location: 1)], startPoint: .top, endPoint: .bottom)
            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(name).font(ArenaMenuStyle.title(chosen ? 25 : 21)).foregroundStyle(ArenaMenuStyle.text)
                        .lineLimit(chosen ? 2 : 1).minimumScaleFactor(0.75).multilineTextAlignment(.leading)
                    if let detail {
                        Text(detail).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.text.opacity(0.85)).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 5) {
                    Text("\(bracket.rawValue) \(bracket.name)").font(ArenaMenuStyle.font(14)).foregroundStyle(SwellStyle.bracket(Double(bracket.rawValue)))
                }
                .fixedSize()
            }
            .shadow(color: .black.opacity(0.9), radius: 3, y: 1)
            .padding(.horizontal, 14).padding(.bottom, 12)
        }
        .overlay(alignment: .top) {
            HStack {
                if let tag { Text(tag).font(ArenaMenuStyle.font(13, .bold)).foregroundStyle(ArenaMenuStyle.gold) }
                Spacer(minLength: 0)
                ArenaPips(colors: colors, size: 20)
            }
            .shadow(color: .black, radius: 3, y: 1)
            .padding(12)
        }
        .frame(height: chosen ? 190 : 126)
        .clipShape(shape)
        .overlay(shape.strokeBorder(chosen ? ArenaMenuStyle.gold.opacity(0.45) : .white.opacity(0.07), lineWidth: 1))
        .shadow(color: chosen ? ArenaMenuStyle.gold.opacity(0.28) : .black.opacity(0.4), radius: chosen ? 14 : 5, y: chosen ? 0 : 3)
    }
}

/// How far the deck page has scrolled. Only the art behind it listens, so a scroll never redraws the page.
final class DeckHeroScroll: ObservableObject {
    @Published private(set) var offset: CGFloat = 0
    /// The title has left the page, so the chapters stand at its top.
    @Published private(set) var pastTitle = false
    /// The heading last scrolled past, shown under the chapters until the next one takes its place.
    @Published private(set) var section: (title: String, count: Int)?
    /// The title's height, kept while the lazy page has let the title itself go.
    var titleHeight: CGFloat = 270
    private var passed: Set<String> = []

    /// `top` is the page's own top edge, above the screen by however far it has scrolled.
    func moved(_ top: CGFloat) {
        offset = -top
        if pastTitle != (offset > titleHeight + 8) { pastTitle.toggle() }
    }
    private var parts: [(title: String, count: Int)] = []
    func heading(_ title: String, above: Bool) {
        if above { passed.insert(title) } else { passed.remove(title) }
        settle()
    }
    /// The deck's parts as they are now: a filter or an edit changes them without a scroll.
    func holds(_ parts: [(title: String, count: Int)]) {
        self.parts = parts
        passed.formIntersection(parts.map(\.title))
        settle()
    }
    private func settle() {
        let now = parts.last { passed.contains($0.title) }
        if now?.title != section?.title || now?.count != section?.count { section = now }
    }
    func forgetHeadings() { passed = []; section = nil }
}

/// A part of the deck's own heading. Past the pinned chapters the part is named there, so here it steps aside.
struct DeckPartTitle: View {
    let title: String
    let count: Int
    let scroll: DeckHeroScroll
    @State private var above = false

    var body: some View {
        SectionTitle(title: title, count: count).opacity(above && LookSkin.look != .today ? 0 : 1).padding(.top, 14).padding(.bottom, 4)
            .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).minY < (LookSkin.look == .today ? 64 : 44) } action: { [scroll] now in
                above = now
                scroll.heading(title, above: now)
            }
    }
}

/// The deck page's chapters again, at the top of the page once their own place has scrolled away, with the part of the deck
/// you are in under them: it changes as you scroll from the creatures into the artifacts (Caleb, 2026-12-30).
struct DeckPinnedChapters<Strip: View>: View {
    @ObservedObject var scroll: DeckHeroScroll
    var showsSection = true
    @ViewBuilder let strip: () -> Strip
    var body: some View {
        if scroll.pastTitle {
            VStack(spacing: 0) {
                strip()
                if showsSection, let section = scroll.section {
                    SectionTitle(title: section.title, count: section.count).padding(.horizontal, 10).padding(.top, 6).padding(.bottom, 8)
                        .id(section.title).transition(.opacity)
                }
            }
            .padding(.horizontal, 6)
            .background {
                if LookSkin.look == .today { ArenaGlass.ground.opacity(0.97).padding(.top, -160).ignoresSafeArea() } else { PinnedGround() }
            }
            .animation(.easeOut(duration: 0.16), value: section(scroll))
        }
    }
    private func section(_ scroll: DeckHeroScroll) -> String { scroll.section?.title ?? "" }
}

/// Behind what stays at the top while a page scrolls under it: the page's ground, fading out at its foot.
struct PinnedGround: View {
    /// Solid behind the words, and only its last stretch lets the page through: names passing under never show between the letters.
    var body: some View {
        LinearGradient(stops: [.init(color: ArenaGlass.ground, location: 0), .init(color: ArenaGlass.ground, location: 0.9), .init(color: ArenaGlass.ground.opacity(0), location: 1)],
                       startPoint: .top, endPoint: .bottom).padding(.top, -160).padding(.bottom, -18).ignoresSafeArea()
    }
}

/// The commander's art behind the top of the deck page. It moves up with the page and dims as the cards come up to it.
struct DeckHeroArt: View {
    let commander: String
    let colors: [String]
    var art: CardArtSelection = .active
    @ObservedObject var scroll: DeckHeroScroll
    static var ground: Color { ArenaGlass.ground }
    static let height: CGFloat = 400

    var body: some View {
        let gone = min(1, max(0, scroll.offset / 220))
        if LookSkin.look != .today {
            GeometryReader { proxy in
                LookDeckHero(model: LookDeckHeroModel(commander: commander, colors: colors, art: art), size: CGSize(width: proxy.size.width, height: Self.height))
                    .frame(width: proxy.size.width, height: Self.height)
                    .offset(y: -max(0, scroll.offset) * 0.4).opacity(1 - gone * 0.82)
            }
            .background(PageGround(page: .decks)).clipped().accessibilityHidden(true)
        } else {
        ArenaArt(name: commander, colors: colors, variant: .inspection, focus: 0.1, art: art)
            .frame(height: Self.height)
            .overlay {
                LinearGradient(stops: [.init(color: ArenaMenuStyle.shade.opacity(0.45), location: 0), .init(color: ArenaMenuStyle.shade.opacity(0.1), location: 0.3),
                                       .init(color: Self.ground.opacity(0.4), location: 0.5), .init(color: Self.ground, location: 0.8)],
                               startPoint: .top, endPoint: .bottom)
            }
            .offset(y: -max(0, scroll.offset) * 0.4)
            .opacity(1 - gone * 0.82)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Self.ground)
            .clipped()
            .accessibilityHidden(true)
        }
    }
}

/// A round button over art: dark glass, a thin pale line.
struct GlassRoundButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View { GlassRound(pressed: configuration.isPressed) { configuration.label }.opacity(isEnabled ? 1 : 0.4) }
}
struct GlassRound<Label: View>: View {
    var pressed = false
    @ViewBuilder let label: () -> Label
    var body: some View {
        label().labelStyle(.iconOnly).font(ArenaMenuStyle.label(17, .semibold)).foregroundStyle(ArenaMenuStyle.text)
            .frame(width: 44, height: 44)
            .background {
                if LookSkin.look == .today {
                    Circle().fill(Color(red: 0.05, green: 0.06, blue: 0.08).opacity(pressed ? 0.95 : 0.6)).overlay(Circle().strokeBorder(ArenaMenuStyle.veil(0.2), lineWidth: 1))
                } else { LookWell(round: true, pressed: pressed) }
            }
            .contentShape(Circle())
    }
}

extension DeckMakeup {
    var color: Color {
        switch self {
        case .plan: ArenaMenuStyle.gold
        case .lands: Color(red: 0.66, green: 0.56, blue: 0.38)
        case .ramp: Color(red: 0.49, green: 0.82, blue: 0.55)
        case .draw: Color(red: 0.48, green: 0.68, blue: 0.96)
        case .removal: Color(red: 0.95, green: 0.51, blue: 0.42)
        case .protection: Color(red: 0.76, green: 0.62, blue: 0.95)
        }
    }
}

/// What the deck is made of: one bar in the kinds' colours, and a chip for each that shows only its cards.
struct DeckMakeupBar: View {
    let kinds: [(kind: DeckMakeup, count: Int)]
    @Binding var shown: DeckMakeup?

    var body: some View {
        let total = CGFloat(max(1, kinds.reduce(0) { $0 + $1.count }))
        VStack(alignment: .leading, spacing: 13) {
            GeometryReader { proxy in
                HStack(spacing: 2) {
                    ForEach(kinds, id: \.kind) { item in
                        Rectangle().fill(item.kind.color).opacity(shown == nil || shown == item.kind ? 1 : 0.3)
                            .frame(width: max(3, (proxy.size.width - CGFloat(kinds.count - 1) * 2) * CGFloat(item.count) / total))
                    }
                }
            }
            .frame(height: 8).clipShape(Capsule()).accessibilityHidden(true)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(kinds, id: \.kind) { item in
                        let on = shown == item.kind
                        Button { GameAudio.shared.play(.uiTap); shown = on ? nil : item.kind } label: {
                            HStack(spacing: 8) {
                                Circle().fill(item.kind.color).frame(width: 9, height: 9)
                                Text(LocalizedStringKey(item.kind.rawValue)).font(ArenaMenuStyle.font(15))
                                Text("\(item.count)").font(ArenaMenuStyle.font(15, .bold)).monospacedDigit()
                            }
                            .foregroundStyle(LookSkin.look == .today ? ArenaMenuStyle.text : LookChip.words(on: on))
                            .padding(.horizontal, 14).frame(height: 40)
                            .background {
                                if LookSkin.look == .today {
                                    Capsule().fill(on ? AnyShapeStyle(item.kind.color.opacity(0.28)) : AnyShapeStyle(Color(red: 0.09, green: 0.106, blue: 0.141)))
                                } else { LookChip(on: on) }
                            }
                            .frame(minHeight: 44).contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(item.kind.rawValue), \(item.count) cards").accessibilityAddTraits(on ? [.isSelected] : [])
                        .accessibilityIdentifier("deckStudio.makeup.\(item.kind.rawValue.lowercased())")
                    }
                }
            }
            .scrollIndicators(.hidden).scrollClipDisabled()
        }
    }
}

/// A card as one line of a list: its art fading in from the right behind its name and cost.
struct ShowcaseRow<Trailing: View>: View {
    let name: String
    let card: NativeDeckMetadataCatalogue.Card?
    var quantity = 1
    var note: String? = nil
    var art: CardArtSelection = .active
    @ViewBuilder let trailing: () -> Trailing

    @ViewBuilder var body: some View {
        if LookSkin.look == .today { today } else {
            LookCardRow(model: LookCardRowModel(name: name, quantity: quantity, note: note, colors: card?.colorIdentity ?? [], cost: card?.manaCost, art: art, trailing: AnyView(trailing())))
        }
    }

    private var today: some View {
        let ink = ShowcaseInk(card?.colors ?? card?.colorIdentity ?? []), shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return HStack(spacing: 8) {
            if quantity > 1 { Text("\(quantity)").font(ArenaMenuStyle.title(17)).monospacedDigit().foregroundStyle(ArenaMenuStyle.gold) }
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(ArenaMenuStyle.title(16)).lineLimit(1).minimumScaleFactor(0.75)
                if let note { Text(note).font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(DeckStudioPalette.warning).lineLimit(1) }
            }
            Spacer(minLength: 6)
            ShowcaseCost(cost: card?.manaCost, size: 17)
            trailing()
        }
        .shadow(color: ArenaMenuStyle.shade, radius: 2.5, y: 1)
        .foregroundStyle(ArenaMenuStyle.text)
        .padding(.leading, 14).padding(.trailing, 8).frame(minHeight: 58)
        .background(alignment: .trailing) {
            ArenaArt(name: name, colors: card?.colorIdentity ?? [], focus: 0.32, art: art).frame(width: 220)
                .overlay(LinearGradient(colors: [ink.ground, ink.ground.opacity(0.45), ink.ground.opacity(0.4)], startPoint: .leading, endPoint: .trailing))
        }
        .background(ink.ground)
        .clipShape(shape)
        .overlay(shape.strokeBorder(ink.accent.opacity(0.25), lineWidth: 1))
        .contentShape(shape)
    }
}
