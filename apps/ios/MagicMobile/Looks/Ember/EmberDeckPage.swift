import SwiftUI

// A deck's own page in Ember, where the app asks for more than a line of a list: how full it is, and its curve as lit bars.

/// "86/100".
struct EmberCount: View {
    let count: Int

    var body: some View {
        EmberLine(text: "\(count)/100", size: 50, fill: .plain(EmberStyle.yellow)).fixedSize().padding(.vertical, 4)
            .accessibilityElement(children: .ignore).accessibilityLabel(CardCountText.label(count))
    }
}

/// The main deck by mana value, 0 to 7 and more, with how many over each bar. A touch shows only those cards.
struct EmberCurve: View {
    let bins: [Int]
    @Binding var chosen: Set<Int>

    var body: some View {
        let most = max(1, bins.max() ?? 1)
        HStack(alignment: .bottom, spacing: 7) {
            ForEach(bins.indices, id: \.self) { bin in
                let on = chosen.isEmpty || chosen.contains(bin)
                Button { GameAudio.shared.play(.uiTap); chosen = chosen == [bin] ? [] : [bin] } label: {
                    VStack(spacing: 6) {
                        EmberLine(text: "\(bins[bin])", size: 18, align: .center).frame(maxWidth: .infinity)
                        EmberPlateShape(slant: 4).fill(EmberStyle.blend(EmberStyle.bar))
                            .background { EmberPlateShape(slant: 4).stroke(Color(hex: EmberStyle.ink), lineWidth: 4) }
                            .frame(height: 5 + 58 * CGFloat(bins[bin]) / CGFloat(most))
                        EmberLine(text: bin == 7 ? "7+" : "\(bin)", size: 17, fill: .plain(EmberStyle.cyan), align: .center).padding(.top, 2)
                    }
                    .opacity(on ? 1 : 0.35)
                    .frame(maxWidth: .infinity, minHeight: 104, alignment: .bottom).contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle())
                .accessibilityLabel(bin == 7 ? String(localized: "Mana value 7 or more") : String(localized: "Mana value \(bin)")).accessibilityValue(CardCountText.label(bins[bin]))
                .accessibilityAddTraits(chosen.contains(bin) ? .isSelected : [])
            }
        }
    }
}

/// A card of the deck, whole, on the hard shadow of this world: cyan when chosen.
struct EmberDeckCard<Card: View>: View {
    let quantity: Int
    let noted: Bool
    let chosen: Bool?
    @ViewBuilder let card: () -> Card

    static var columns: [GridItem] { [GridItem(.adaptive(minimum: 80, maximum: 120), spacing: 10, alignment: .top)] }

    var body: some View {
        card().clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .background {
                let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
                shape.fill(Color(hex: chosen == true ? EmberStyle.cyan : 0x5B2A8C)).offset(x: 4, y: 5)
                shape.fill(Color(hex: EmberStyle.ink)).padding(-2)
            }
            .overlay(alignment: .topTrailing) {
                if quantity > 1 { EmberTag(text: "×\(quantity)", color: EmberStyle.paper, size: 17).offset(x: 5, y: -6) }
                else if noted { EmberTag(text: "!", color: EmberStyle.gold, size: 17).offset(x: 5, y: -6) }
            }
            .overlay(alignment: .topLeading) {
                if let chosen { EmberPlate(slant: 4, on: chosen, line: 1.6).frame(width: 28, height: 25).overlay { if chosen { EmberIcon(symbol: "checkmark", size: 14, color: EmberStyle.ink, edged: false) } }.offset(x: -3, y: -5) }
            }
            .padding(.bottom, 5).contentShape(Rectangle())
    }
}
