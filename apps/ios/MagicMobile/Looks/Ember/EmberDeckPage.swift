import SwiftUI

// A deck's own page in Ember, where the app asks for more than a line of a list: how full it is, its curve as lit bars, its cards as plates.

/// "86 of 100".
struct EmberCount: View {
    let count: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            EmberInk(text: "\(count)", size: 42, fill: .plain(0xFFE2A8), edge: 0.11)
            Text(String(localized: "of 100")).font(EmberStyle.font(.label, 17, .heavy)).foregroundStyle(Color(hex: 0xE9C9A6)).emberEdge(0.8).fixedSize()
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(CardCountText.label(count))
    }
}

/// The main deck by mana value, 0 to 7 and more, each bar with the fire in it. A touch shows only those cards.
struct EmberCurve: View {
    let bins: [Int]
    @Binding var chosen: Set<Int>

    var body: some View {
        let most = max(1, bins.max() ?? 1)
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(bins.indices, id: \.self) { bin in
                let on = chosen.isEmpty || chosen.contains(bin)
                Button { GameAudio.shared.play(.uiTap); chosen = chosen == [bin] ? [] : [bin] } label: {
                    VStack(spacing: 9) {
                        Bar().fill(EmberStyle.blend([0xFFC247, 0xE2400F], from: UnitPoint(x: 0.5, y: 0), to: .bottom))
                            .overlay { Bar().stroke(Color(hex: EmberStyle.ink), style: StrokeStyle(lineWidth: 2.6, lineJoin: .round)) }
                            .frame(height: 11 + 58 * CGFloat(bins[bin]) / CGFloat(most)).opacity(on ? 1 : 0.35)
                        EmberInk(text: bin == 7 ? "7+" : "\(bin)", size: 15, fill: .plain(on ? 0xFFE9C4 : 0xA89080), edge: 0.12)
                    }
                    .frame(maxWidth: .infinity, minHeight: 92, alignment: .bottom).contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle())
                .accessibilityLabel(bin == 7 ? String(localized: "Mana value 7 or more") : String(localized: "Mana value \(bin)")).accessibilityValue(CardCountText.label(bins[bin]))
                .accessibilityAddTraits(chosen.contains(bin) ? .isSelected : [])
            }
        }
    }

    /// Its head comes to a point, like a flame's.
    private struct Bar: Shape {
        func path(in rect: CGRect) -> Path {
            Path { $0.addLines([CGPoint(x: rect.minX, y: rect.minY + 6), CGPoint(x: rect.midX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY + 6), CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)]); $0.closeSubpath() }
        }
    }
}

/// A card of the deck as a small plate: only a creature steps out of it, its cost stands once, in the foot.
struct EmberCardPlate: View {
    struct Card { let name: String, colors: [String], cost: String?, creature: Bool, legendary: Bool }
    let card: Card
    let quantity: Int
    let noted: Bool
    let chosen: Bool?
    let art: CardArtSelection

    static let columns = [GridItem(.adaptive(minimum: 78, maximum: 112), spacing: 6, alignment: .bottom)]

    var body: some View {
        let symbols = HandManaCost.symbols(card.cost ?? "").filter { $0 != "//" }
        Color.clear.aspectRatio(0.72, contentMode: .fit)
            .overlay(alignment: .bottom) {
                GeometryReader { proxy in
                    let width = min(proxy.size.width * 0.96, proxy.size.height * 0.74)
                    plate(width, symbols).frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
                }
            }
            .contentShape(Rectangle())
    }

    private func plate(_ width: CGFloat, _ symbols: [String]) -> some View {
        EmberPageTile(name: card.name, commander: card.name, colors: card.colors, width: width, art: art, gold: chosen == true, bare: symbols.isEmpty, cuts: card.creature, card: true, legendary: card.legendary, count: quantity) {
            HStack(spacing: 1.5) { ForEach(Array(symbols.prefix(6).enumerated()), id: \.offset) { ManaSymbolView(symbol: $0.element, size: min(15, width * 0.72 / CGFloat(max(symbols.count, 1)) - 1.5)) } }
        }
        .overlay(alignment: .topTrailing) {
            if let chosen { EmberCoin(fill: chosen ? [0xFF8A4A, 0xB52F0A] : [0x3A2640, 0x1D1124]).frame(width: 27, height: 27).overlay { if chosen { EmberIcon(symbol: "checkmark", size: 13) } }.offset(x: 3, y: -2) }
            else if noted { EmberIcon(symbol: "exclamationmark.triangle.fill", size: 19, color: 0xFFB45A).offset(x: 2, y: 0) }
        }
    }
}
