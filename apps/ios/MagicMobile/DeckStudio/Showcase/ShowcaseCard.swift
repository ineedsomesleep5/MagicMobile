import SwiftUI

/// The showcase card look (Caleb, 2026-12-29: "all cards by default should have this look"): the art runs to the edges and
/// sinks into ink of the card's colour, with live text on top. Power, toughness and the artist come from card-faces.json;
/// a card drawn from a printing the player chose shows as printed, because that artist isn't known here.
struct ShowcaseCard: View {
    enum Style {
        /// Name, type, rules and stats.
        case full
        /// Name, cost and stats only: a hand, a strip of cards, a combo's pieces.
        case compact
    }
    let name: String
    let card: NativeDeckMetadataCatalogue.Card?
    var width: CGFloat = 150
    var style = Style.full
    @StateObject private var faces = CardFacesModel.shared

    static let aspect: CGFloat = 1.4
    private var unit: CGFloat { width / (style == .full ? 171 : 104) }
    private var ink: ShowcaseInk { ShowcaseInk(card) }

    var body: some View {
        Group {
            if CardArtChoices.shared.selection(forName: name) != nil {
                NativeCardArtworkView(name: name, variant: .board, contentMode: .fill) { _, _ in showcase }
                    .frame(width: width, height: width * Self.aspect).clipShape(shape)
            } else { showcase }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private var showcase: some View {
        ZStack(alignment: .topLeading) {
            ink.ground
            ArenaArt(name: name, colors: card?.colorIdentity ?? [], focus: 0.3)
                .frame(width: width, height: width * Self.aspect * (style == .full ? 0.56 : 0.82))
            LinearGradient(stops: style == .full
                           ? [.init(color: .black.opacity(0.4), location: 0), .init(color: .clear, location: 0.16), .init(color: .clear, location: 0.28), .init(color: ink.ground, location: 0.55)]
                           : [.init(color: .clear, location: 0.4), .init(color: ink.ground, location: 0.8)], startPoint: .top, endPoint: .bottom)
            if style == .full { full } else { compact }
        }
        .frame(width: width, height: width * Self.aspect)
        .clipShape(shape)
        .overlay(shape.strokeBorder(style == .full ? ink.accent.opacity(0.45) : .white.opacity(0.28), lineWidth: 1))
        .task { await faces.load() }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: (style == .full ? 11 : 8) * unit, style: .continuous) }
    private var stats: String? { faces.faces?.stats(name) }
    private var label: String {
        [name, card?.typeLine, stats, style == .full ? card?.oracleText.map { ShowcaseText.lines($0).joined(separator: " ") } : nil].compactMap(\.self).joined(separator: ", ")
    }

    private var full: some View {
        ZStack(alignment: .topLeading) {
            HStack { Spacer(minLength: 0); ShowcaseCost(cost: card?.manaCost, size: 17 * unit) }.padding(8 * unit)
            VStack(alignment: .leading, spacing: 3 * unit) {
                Text(name).font(ArenaMenuStyle.title(15.5 * unit)).lineSpacing(-2).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(ArenaMenuStyle.text).shadow(color: ink.ground, radius: 3)
                Text(ShowcaseInk.type(card)).font(ArenaMenuStyle.font(10.5 * unit)).foregroundStyle(ink.accent).lineLimit(1)
                ShowcaseRules(lines: ShowcaseText.lines(card?.oracleText ?? ""), size: 11 * unit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                HStack(alignment: .lastTextBaseline, spacing: 6 * unit) {
                    if let artist = faces.faces?.artist(name) {
                        Text("Art: \(artist)").font(ArenaMenuStyle.font(9 * unit, .medium)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if let stats { Text(stats).font(ArenaMenuStyle.title(17 * unit)).foregroundStyle(ArenaMenuStyle.text).fixedSize() }
                }
            }
            .padding(.horizontal, 10 * unit).padding(.bottom, 8 * unit)
            .padding(.top, width * Self.aspect * 0.43)
        }
    }

    private var compact: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 2 * unit) {
                ForEach(Array(ShowcaseText.symbols(card?.manaCost).prefix(5).enumerated()), id: \.offset) { ManaSymbolView(symbol: $1, size: 18 * unit) }
            }
            .padding(6 * unit)
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(ShowcaseText.short(name)).font(ArenaMenuStyle.title(13.5 * unit)).lineLimit(3).minimumScaleFactor(0.8).shadow(color: ink.ground, radius: 2)
                Spacer(minLength: 0)
                if let stats { Text(stats).font(ArenaMenuStyle.title(15 * unit)).fixedSize() }
            }
            .foregroundStyle(ArenaMenuStyle.text)
            .padding(.horizontal, 8 * unit).padding(.bottom, 8 * unit)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

/// Power, toughness and artists, loaded once for every showcase card on screen.
@MainActor
final class CardFacesModel: ObservableObject {
    static let shared = CardFacesModel()
    @Published private(set) var faces: CardFaces?
    func load() async { if faces == nil { faces = await DeckDataStore.shared.cardFaces() } }
}

/// The dark ground a card's art sinks into and the bright tone of its type line, by colour.
struct ShowcaseInk {
    let ground: Color, accent: Color

    init(_ card: NativeDeckMetadataCatalogue.Card?) {
        let colors = card?.colors ?? card?.colorIdentity ?? []
        let (ground, accent): (UInt32, UInt32) = switch (colors.count, colors.first) {
        case (2..., _): (0x1A1610, 0xE8C274)
        case (_, "W"): (0x1B1912, 0xEFE0B0)
        case (_, "U"): (0x0D1520, 0x7FB8F0)
        case (_, "B"): (0x15111B, 0xC0A2E0)
        case (_, "R"): (0x1D100D, 0xF08A6A)
        case (_, "G"): (0x0E1A13, 0x7FD08A)
        default: (0x14171D, 0xB9C3D1)
        }
        self.ground = Color(rgb: ground); self.accent = Color(rgb: accent)
    }

    /// "Legendary Creature", or "Creature — Goblin": the short form that fits a small card.
    static func type(_ card: NativeDeckMetadataCatalogue.Card?) -> String {
        let line = frontFace(card?.typeLine ?? "")
        return line.hasPrefix("Legendary") || line.hasPrefix("Artifact Creature") ? line.components(separatedBy: " — ")[0] : line
    }
}

private extension Color {
    init(rgb: UInt32) { self.init(red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255) }
}

struct ShowcaseCost: View {
    let cost: String?
    var size: CGFloat = 17
    var body: some View {
        HStack(spacing: max(1, size / 8)) {
            ForEach(Array(ShowcaseText.symbols(cost).enumerated()), id: \.offset) { ManaSymbolView(symbol: $1, size: size) }
        }
        .accessibilityHidden(true)
    }
}

/// Rules text with its mana symbols drawn in the line; what doesn't fit ends in an ellipsis (the whole text is a tap away).
struct ShowcaseRules: View {
    let lines: [String]
    let size: CGFloat
    var body: some View {
        lines.enumerated().reduce(Text(verbatim: "")) { text, line in
            text + Text(verbatim: line.offset == 0 ? "" : "\n") + Self.text(line.element, size: size)
        }
        .font(ArenaMenuStyle.font(size, .regular)).lineSpacing(size * 0.12)
        .foregroundStyle(ArenaMenuStyle.text.opacity(0.94)).truncationMode(.tail).multilineTextAlignment(.leading)
    }

    @MainActor private static var drawn: [String: UIImage] = [:]
    @MainActor private static func symbol(_ symbol: String, _ size: CGFloat) -> UIImage? {
        let key = "\(symbol)-\(Int(size * 4))"
        if let known = drawn[key] { return known }
        let renderer = ImageRenderer(content: ManaSymbolView(symbol: symbol, size: size))
        renderer.scale = 3
        guard let image = renderer.uiImage else { return nil }
        drawn[key] = image
        return image
    }

    @MainActor static func text(_ line: String, size: CGFloat) -> Text {
        var out = Text(verbatim: "")
        for (index, part) in line.replacingOccurrences(of: "{this}", with: String(localized: "this")).components(separatedBy: "{").enumerated() {
            guard index > 0, let end = part.firstIndex(of: "}") else { out = out + Text(verbatim: part); continue }
            let name = String(part[..<end])
            if let image = symbol(name, size * 1.05) { out = out + Text(Image(uiImage: image)).baselineOffset(-size * 0.12) }
            else { out = out + Text(verbatim: "{\(name)}") }
            out = out + Text(verbatim: String(part[part.index(after: end)...]))
        }
        return out
    }
}

/// Three cards side by side with their names, as a plan's or a deck's cover.
struct ShowcaseFan: View {
    let names: [String]
    let metadata: NativeDeckMetadataCatalogue?
    var width: CGFloat = 92
    var body: some View {
        ZStack {
            ForEach(Array(names.prefix(3).enumerated()), id: \.offset) { index, name in
                let side = CGFloat([0, 1, -1][index])
                ShowcaseCard(name: name, card: metadata?.card(named: name), width: width, style: .compact)
                    .shadow(color: .black.opacity(0.5), radius: 5, y: 4)
                    .rotationEffect(.degrees(side * 6)).offset(x: side * width * 0.8, y: side == 0 ? 0 : 9)
                    .zIndex(side == 0 ? 1 : 0)
            }
        }
        .frame(width: width * 2.65, height: width * ShowcaseCard.aspect + 18)
    }
}
