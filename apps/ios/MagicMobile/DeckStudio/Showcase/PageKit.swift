import SwiftUI

/// A part of a deck page: its heading in large type and its content, on the page itself with no box.
struct PageSection<Content: View>: View {
    let title: String
    var count: Int? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(title: title, count: count)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SectionTitle: View {
    let title: String
    var count: Int? = nil

    var body: some View {
        Group {
            if LookSkin.look == .today {
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Text(LocalizedStringKey(title)).font(ArenaMenuStyle.title(21)).foregroundStyle(ArenaMenuStyle.text)
                    if let count { Text("\(count)").font(ArenaMenuStyle.font(14)).monospacedDigit().foregroundStyle(ArenaMenuStyle.dim) }
                    Spacer(minLength: 0)
                }
            } else {
                LookHead(title: String(localized: String.LocalizationValue(title)), count: count)
            }
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

/// A number that matters, large, over what it counts.
struct BigNumber: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(ArenaMenuStyle.title(29)).monospacedDigit().foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.6)
            Text(LocalizedStringKey(label)).font(ArenaMenuStyle.label(13, .medium)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A count as a line of text over a thin bar, measured against the longest in its list.
struct ShareRow<Mark: View>: View {
    let label: String
    let count: Int
    let most: Int
    var color = ArenaMenuStyle.gold
    var note: String? = nil
    var open: Bool? = nil
    @ViewBuilder var mark: Mark

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                mark
                Text(LocalizedStringKey(label)).font(ArenaMenuStyle.label(16, .medium)).foregroundStyle(ArenaMenuStyle.text)
                if let note { Text(note).font(ArenaMenuStyle.label(13)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1) }
                Spacer(minLength: 8)
                Text("\(count)").font(ArenaMenuStyle.title(17)).monospacedDigit().foregroundStyle(ArenaMenuStyle.text)
                if let open {
                    Image(sign: "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(ArenaMenuStyle.dim).rotationEffect(.degrees(open ? 180 : 0))
                }
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(ArenaMenuStyle.veil(0.07))
                    Capsule().fill(color).frame(width: count == 0 ? 0 : max(5, proxy.size.width * CGFloat(count) / CGFloat(max(1, most))))
                }
            }
            .frame(height: 5).accessibilityHidden(true)
        }
        .frame(minHeight: 44).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
extension ShareRow where Mark == EmptyView {
    init(label: String, count: Int, most: Int, color: Color = ArenaMenuStyle.gold, note: String? = nil, open: Bool? = nil) {
        self.init(label: label, count: count, most: most, color: color, note: note, open: open) { EmptyView() }
    }
}

/// Cards side by side to swipe through; a tap reads one.
struct CardStrip: View {
    let cards: [(name: String, quantity: Int)]
    let metadata: NativeDeckMetadataCatalogue?
    var width: CGFloat = 132
    let inspect: (String) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 10) {
                ForEach(cards, id: \.name) { card in
                    Button { inspect(card.name) } label: {
                        ShowcaseCard(name: card.name, card: metadata?.card(named: card.name), width: width)
                            .overlay(alignment: .topLeading) {
                                if card.quantity > 1 {
                                    Text("×\(card.quantity)").font(ArenaMenuStyle.title(15)).foregroundStyle(LookSkin.look == .today ? ArenaMenuStyle.onArt : LookChip.words(on: true))
                                        .padding(.horizontal, 9).frame(height: 26).lookChip(on: true) { Capsule().fill(.black.opacity(0.8)) }.padding(6)
                                }
                            }
                    }
                    .buttonStyle(.plain).accessibilityLabel("Inspect \(card.name)")
                }
            }
        }
        .scrollIndicators(.hidden).scrollClipDisabled()
        .frame(height: width * ShowcaseCard.aspect)
    }
}

/// A combo as its cards, what it does, and one press for the card that's missing. Every combo's cards are one size and its
/// words and buttons sit under them in the same places, so a row of two- and three-card combos lines up and none runs into
/// the next (Caleb, 2026-12-30).
struct ComboTile: View {
    let combo: DeckCombo
    var missing: String? = nil
    let metadata: NativeDeckMetadataCatalogue?
    /// Said under the result ("Moves your deck to High-Power").
    var note: String? = nil
    var add: (() -> Void)? = nil
    let inspect: (String) -> Void

    static let card: CGFloat = 104
    private static let plus: CGFloat = 26
    /// As wide as its cards, and never too narrow for its words.
    static func width(_ cards: Int) -> CGFloat { let shown = CGFloat(min(3, max(1, cards))); return max(234, shown * card + (shown - 1) * plus) }

    var body: some View {
        let pieces = Array(combo.cards.prefix(3)), width = Self.card
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                ForEach(Array(pieces.enumerated()), id: \.offset) { index, name in
                    if index > 0 {
                        Image(sign: "plus").font(.system(size: 13, weight: .bold)).foregroundStyle(ArenaMenuStyle.gold)
                            .frame(width: Self.plus).accessibilityHidden(true)
                    }
                    Button { inspect(name) } label: {
                        ShowcaseCard(name: name, card: metadata?.card(named: name), width: width, style: .compact)
                            .overlay(RoundedRectangle(cornerRadius: width / 13, style: .continuous).strokeBorder(name == missing ? ArenaMenuStyle.gold : .clear, lineWidth: 2.5))
                            .overlay(alignment: .topTrailing) {
                                if index == 2, combo.cards.count > 3 {
                                    Text("+\(combo.cards.count - 3)").font(ArenaMenuStyle.title(15)).foregroundStyle(LookSkin.look == .today ? ArenaMenuStyle.onArt : LookChip.words(on: true))
                                        .padding(.horizontal, 8).frame(height: 26).lookChip(on: true) { Capsule().fill(.black.opacity(0.8)) }.padding(5)
                                        .accessibilityLabel("and \(combo.cards.count - 3) more")
                                }
                            }
                    }
                    .buttonStyle(.plain).accessibilityLabel("Inspect \(name)")
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(combo.results.prefix(2).joined(separator: ", ")).font(ArenaMenuStyle.title(16)).foregroundStyle(ArenaMenuStyle.text)
                    .lineLimit(2, reservesSpace: true)
                Text(note ?? " ").font(ArenaMenuStyle.label(13, .medium)).foregroundStyle(SwellStyle.bracket(4)).lineLimit(1).minimumScaleFactor(0.8)
                    .accessibilityHidden(note == nil)
            }
            HStack(spacing: 14) {
                if let missing, let add {
                    Button("Add") { GameAudio.shared.play(.uiTap); add() }
                        .buttonStyle(ArenaButtonStyle(kind: .primary, compact: true)).accessibilityLabel("Add \(missing) to deck")
                }
                if let link = combo.link {
                    Link(destination: link) { Text("How it works").font(ArenaMenuStyle.font(14)).foregroundStyle(ArenaMenuStyle.gold).frame(minHeight: 44).contentShape(Rectangle()) }
                        .accessibilityLabel("How it works, on Commander Spellbook")
                }
                Spacer(minLength: 0)
            }
        }
        .frame(width: Self.width(combo.cards.count), alignment: .leading)
    }
}

/// A plan's cards at reading size, over the page blurred (Caleb, 2026-12-30: "if you were to click on it and hold, it would
/// show the 3 cards more so you can actually read into them").
struct PlanPeek: View {
    let title: String
    let names: [String]
    let metadata: NativeDeckMetadataCatalogue?
    let chosen: Bool
    let choose: () -> Void
    let inspect: (String) -> Void
    let close: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let width = min(300, proxy.size.width * 0.76, (proxy.size.height - 230) / ShowcaseCard.aspect)
            VStack(spacing: 22) {
                Text(title).font(ArenaMenuStyle.title(27)).foregroundStyle(ArenaMenuStyle.text).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                ScrollView(.horizontal) {
                    HStack(spacing: 14) {
                        ForEach(names, id: \.self) { name in
                            Button { inspect(name) } label: { ShowcaseCard(name: name, card: metadata?.card(named: name), width: width) }
                                .buttonStyle(.plain).shadow(color: .black.opacity(0.6), radius: 14, y: 8)
                        }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(.horizontal, (proxy.size.width - width) / 2, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden).scrollClipDisabled()
                .frame(height: width * ShowcaseCard.aspect)
                HStack(spacing: 10) {
                    Button("Close", action: close).buttonStyle(ArenaButtonStyle(kind: .secondary, fontSize: 16, fullWidth: true))
                    Button(chosen ? "Stop building around it" : "Build around it") { choose(); close() }
                        .buttonStyle(ArenaButtonStyle(kind: chosen ? .secondary : .primary, fontSize: 16, fullWidth: true))
                }
                .frame(maxWidth: 420).padding(.horizontal, 20)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle()).onTapGesture(perform: close)
        }
        .accessibilityAddTraits(.isModal).accessibilityAction(.escape, close)
    }
}
