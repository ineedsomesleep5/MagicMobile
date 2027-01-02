import SwiftUI

/// What a deck box shows: its name, commander and colours, and a line about it for VoiceOver (its bracket).
struct ArenaDeckBoxModel: Identifiable, Equatable {
    /// The deck's selection id ("precon:…", "included:…", "local:…").
    let id: String
    let name: String
    let commander: String?
    let colors: [String]
    let subtitle: String
    /// A word on the box's corner ("PLAYING", "FIX").
    var tag: String? = nil
    /// What a table's terms ask about (TableBrowser.swift).
    var bracket: Int? = nil
    var isPrecon = false

    var tableDeck: TableDeck { TableDeck(bracket: bracket, isPrecon: isPrecon) }
}

/// A deck where several stand in a grid (the Play panel, a table's seats): its commander's art to the edges with its name
/// and colours on it, the same look as the Decks page's banners (Caleb, 2026-12-30, in place of the deck boxes).
struct ArenaDeckTile: View {
    let deck: ArenaDeckBoxModel
    var selected = false
    var width: CGFloat = 120
    @Environment(\.magicReduceMotion) private var reduceMotion

    static func height(_ width: CGFloat) -> CGFloat { (width * 1.08).rounded() }

    var body: some View {
        Group {
            if LookSkin.look == .today { today } else { LookDeckTile(model: LookDeckTileModel(name: deck.name, commander: deck.commander, colors: deck.colors, tag: deck.tag, chosen: selected)) }
        }
        .frame(width: width, height: Self.height(width))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: selected)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(deck.commander.map { "\(deck.name), \($0)" } ?? deck.name)
        .accessibilityValue(deck.subtitle)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var today: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.11, style: .continuous)
        return ZStack(alignment: .bottomLeading) {
            ArenaArt(name: deck.commander ?? "", colors: deck.colors, focus: 0.15)
            LinearGradient(stops: [.init(color: .black.opacity(0.25), location: 0), .init(color: .clear, location: 0.35),
                                   .init(color: Color(red: 0.04, green: 0.045, blue: 0.06).opacity(0.95), location: 0.95)], startPoint: .top, endPoint: .bottom)
            Text(deck.name).font(ArenaMenuStyle.title(max(11, width * 0.118))).foregroundStyle(ArenaMenuStyle.text)
                .lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.leading)
                .shadow(color: .black, radius: 2, y: 1)
                .padding(width * 0.075)
        }
        .overlay(alignment: .top) {
            HStack(alignment: .top) {
                if let tag = deck.tag { Text(tag).font(ArenaMenuStyle.font(max(8, width * 0.075), .bold)).foregroundStyle(ArenaMenuStyle.gold) }
                Spacer(minLength: 0)
                ArenaPips(colors: deck.colors, size: max(11, width * 0.115))
            }
            .shadow(color: .black, radius: 2, y: 1)
            .padding(width * 0.06)
        }
        .frame(width: width, height: Self.height(width))
        .clipShape(shape)
        .overlay(shape.strokeBorder(selected ? ArenaMenuStyle.gold : .white.opacity(0.08), lineWidth: selected ? 2 : 1))
        .shadow(color: selected ? ArenaMenuStyle.gold.opacity(0.4) : .black.opacity(0.45), radius: selected ? 10 : 4, y: selected ? 0 : 3)
    }
}

/// The first tile of a grid of decks: a new one.
struct ArenaNewDeckTile: View {
    var width: CGFloat = 120

    var body: some View {
        Group {
            if LookSkin.look == .today {
                Image(sign: "plus").font(.system(size: width * 0.26, weight: .semibold)).foregroundStyle(ArenaMenuStyle.gold)
                    .frame(width: width, height: ArenaDeckTile.height(width))
                    .background(RoundedRectangle(cornerRadius: width * 0.11, style: .continuous).fill(ArenaMenuStyle.veil(0.06)))
            } else {
                // An empty place beside the decks, with the look's round button in it.
                Image(sign: "plus").font(.system(size: width * 0.2, weight: .semibold)).foregroundStyle(ArenaMenuStyle.gold)
                    .frame(width: width * 0.5, height: width * 0.5).background { LookWell(round: true) }
                    .frame(width: width * 0.72, height: ArenaDeckTile.height(width)).contentShape(Rectangle())
            }
        }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "New deck"))
    }
}

/// A deck's colours as mana symbols, W U B R G order; colourless when it has none, an empty place while they aren't known.
struct ArenaPips: View {
    let colors: [String]
    var size: CGFloat = 15

    var body: some View {
        HStack(spacing: 2) {
            let shown = ["W", "U", "B", "R", "G"].filter(colors.contains)
            if colors == DeckStudioDeckColors.unknown {
                Color.clear.frame(width: size, height: size)
            } else if shown.isEmpty {
                ManaSymbolView(symbol: "C", size: size)
            } else {
                ForEach(shown, id: \.self) { ManaSymbolView(symbol: $0, size: size) }
            }
        }
        // Arena's pips are saturated; Scryfall's symbols are pale.
        .saturation(1.9)
        .shadow(color: .black.opacity(LookSkin.current.light ? 0.3 : 0.8), radius: 1.5, y: 1)
        .accessibilityHidden(true)
    }
}
