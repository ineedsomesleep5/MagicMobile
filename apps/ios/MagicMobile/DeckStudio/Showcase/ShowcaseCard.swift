import Combine
import SwiftUI

/// What a showcase face says, from the card catalogue or from a card in a game.
struct ShowcaseFacts: Equatable {
    let name: String
    var cost: String? = nil
    var typeLine: String? = nil
    var rules: String? = nil
    var colors: [String] = []
    var stats: String? = nil
    var artist: String? = nil

    var label: String {
        [name, typeLine, stats, rules.map { ShowcaseText.lines($0).joined(separator: " ").replacingOccurrences(of: "{this}", with: ShowcaseText.short(name)) }].compactMap(\.self).joined(separator: ", ")
    }
}

/// The showcase card look (Caleb, 2026-12-29: "all cards by default should have this look"): the art runs to the edges and
/// sinks into ink of the card's colour, with live text on top. Every card in the menus and in an Arena game is this face;
/// the printed card shows only in the card's own page and where the player made their own picture for it.
struct ShowcaseFace<Art: View>: View {
    enum Style {
        /// Name, type, rules and stats.
        case full
        /// Name, cost and stats only: a strip of cards, a combo's pieces.
        case compact
        /// The art and the name: a pile on the table, too small for more (Caleb, 2026-12-30: "you have no idea what card it is
        /// unless you know the art").
        case named
        /// The art alone, beside its name in a list or too small to read.
        case art

        static func fitting(_ width: CGFloat) -> Style { width >= 78 ? .full : width >= 58 ? .compact : width >= 25 ? .named : .art }
    }
    let facts: ShowcaseFacts
    let width: CGFloat
    var height: CGFloat? = nil
    var style = Style.full
    /// The cost down the left side, the edge a fanned hand always shows (Caleb, 2026-12-30), instead of across the top.
    var sideCost = false
    @ViewBuilder let art: () -> Art

    /// A look writes nothing smaller than 13 points: under this width a full card's words ran out over its head and its foot, so it shows
    /// its art, cost, name and stats (Caleb, 2027-01-01).
    private var drawn: Style { style == .full && LookSkin.look != .today && width < 124 ? .compact : style }
    private var tall: CGFloat { height ?? width * ShowcaseCard.aspect }
    private var unit: CGFloat { width / (drawn == .full ? 171 : 104) }
    private var ink: ShowcaseInk { ShowcaseInk(facts.colors) }
    /// Below this size live text can't be read, so a small card shows fewer words instead of smaller ones.
    private func type(_ size: CGFloat, least: CGFloat) -> CGFloat { max(size * unit, least) }
    private func fitted(_ name: String, _ size: CGFloat, _ room: CGFloat) -> CGFloat { CGFloat(ShowcaseText.size(name, Double(size), width: Double(room))) }
    private var rules: [String] {
        let legendary = facts.typeLine?.contains("Legendary") == true
        return ShowcaseText.lines(facts.rules ?? "").map { ShowcaseText.named($0, facts.name, legendary: legendary) }
    }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: drawn == .art || drawn == .named ? width * 0.1 : (drawn == .full ? 11 : 8) * unit, style: .continuous) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ink.ground
            art().frame(width: width, height: tall * (drawn == .full ? 0.56 : drawn == .compact ? 0.82 : 1))
            if drawn == .named {
                LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: ink.ground.opacity(0.95), location: 0.72)], startPoint: .top, endPoint: .bottom)
                Text(ShowcaseText.short(facts.name)).font(ArenaMenuStyle.title(fitted(ShowcaseText.short(facts.name), max(6.5, width * 0.19), width - 3))).lineSpacing(-1).lineLimit(3).minimumScaleFactor(0.7)
                    .multilineTextAlignment(.center).foregroundStyle(ArenaMenuStyle.onArt).shadow(color: .black, radius: 1)
                    .padding(.horizontal, 1.5).padding(.bottom, 3)
                    .frame(width: width, height: tall, alignment: .bottom)
            } else if drawn != .art {
                LinearGradient(stops: drawn == .full
                               ? [.init(color: .black.opacity(0.4), location: 0), .init(color: .clear, location: 0.16), .init(color: .clear, location: 0.28), .init(color: ink.ground, location: 0.55)]
                               : [.init(color: .clear, location: 0.4), .init(color: ink.ground, location: 0.8)], startPoint: .top, endPoint: .bottom)
            }
            switch drawn {
            case .full: full
            case .compact: compact
            case .named, .art: EmptyView()
            }
        }
        .frame(width: width, height: tall, alignment: .top)
        .clipShape(shape)
        .overlay(shape.strokeBorder(drawn == .full ? ink.accent.opacity(0.45) : .white.opacity(0.28), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(facts.label)
    }

    private var full: some View {
        ZStack(alignment: .topLeading) {
            if sideCost { costColumn(type(19, least: 13)) }
            else { HStack { Spacer(minLength: 0); ShowcaseCost(cost: facts.cost, size: min(type(17, least: 11), (width - 16 * unit) / CGFloat(max(1, ShowcaseText.symbols(facts.cost).count)) * 0.88)) }.padding(8 * unit) }
            VStack(alignment: .leading, spacing: 3 * unit) {
                Text(facts.name).font(ArenaMenuStyle.title(fitted(facts.name, type(15.5, least: 10.5), width - 2 * max(5, 10 * unit)))).lineSpacing(-2).lineLimit(2).minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(ArenaMenuStyle.onArt).shadow(color: ink.ground, radius: 3)
                Text(ShowcaseInk.type(facts.typeLine)).font(LookSkin.look == .today ? Font.system(size: min(15, type(10.5, least: 8)), weight: .semibold) : ArenaMenuStyle.label(min(15, type(10.5, least: 8)), .semibold)).foregroundStyle(ink.accent).lineLimit(1)
                ShowcaseRules(lines: rules, size: min(15, type(11, least: 8)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if facts.stats != nil || (facts.artist != nil && width >= 130) {
                    HStack(alignment: .lastTextBaseline, spacing: 6 * unit) {
                        if let artist = facts.artist, width >= 130 {
                            Text("Art: \(artist)").font(ArenaMenuStyle.font(9 * unit, .medium)).foregroundStyle(ArenaMenuStyle.onArt.opacity(LookSkin.current.dimming)).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        if let stats = facts.stats { Text(stats).font(ArenaMenuStyle.title(type(17, least: 12))).foregroundStyle(ArenaMenuStyle.onArt).fixedSize() }
                    }
                }
            }
            .padding(.horizontal, max(5, 10 * unit)).padding(.bottom, max(4, 8 * unit))
            .padding(.top, tall * 0.43)
        }
    }

    /// The cost down the left side, always whole and always above the name: from five symbols it stands in two columns, and
    /// a ten-symbol cost (Progenitus) shrinks to fit (Caleb, 2026-12-30: "cards that have a crap ton of mana pips").
    private func costColumn(_ size: CGFloat) -> some View {
        let symbols = ShowcaseText.symbols(facts.cost), columns = symbols.count > 4 ? 2 : 1, rows = (symbols.count + columns - 1) / columns
        let edge = max(3, 6 * unit), room = tall * (drawn == .full ? 0.42 : 0.6) - edge
        let fitted = min(size, room / CGFloat(max(1, rows)) - 1.5)
        return HStack(alignment: .top, spacing: 1.5) {
            ForEach(0..<columns, id: \.self) { column in
                VStack(spacing: 1.5) {
                    ForEach(Array(symbols.dropFirst(column * rows).prefix(rows).enumerated()), id: \.offset) { ManaSymbolView(symbol: $1, size: fitted) }
                }
            }
        }
        .shadow(color: .black.opacity(0.8), radius: 1.5, y: 1)
        .padding(edge)
    }

    private var compact: some View {
        ZStack(alignment: .topLeading) {
            costColumn(18 * unit)
            let name = ShowcaseText.short(facts.name), size = fitted(name, type(13.5, least: 9), width - 16 * unit - 1)
            NameRoundStats(space: size * 0.24) {
                ForEach(Array(name.split(separator: " ").enumerated()), id: \.offset) { Text($1).font(ArenaMenuStyle.title(size)).lineLimit(1).shadow(color: ink.ground, radius: 2) }
                if let stats = facts.stats { Text(stats).font(ArenaMenuStyle.title(type(15, least: 10))).fixedSize().layoutValue(key: NameRoundStats.Stats.self, value: true) }
            }
            .foregroundStyle(ArenaMenuStyle.onArt)
            .padding(.horizontal, 8 * unit).padding(.bottom, 8 * unit)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

/// A small card's name, a word at a time over the whole width, with the stats at the end of its last line: a long name keeps its words
/// whole. Stats that don't fit there stand on a line of their own.
private struct NameRoundStats: Layout {
    struct Stats: LayoutValueKey { static let defaultValue = false }
    let space: CGFloat

    private func lines(_ views: Subviews, _ width: CGFloat) -> (words: [[Int]], stats: Int?, apart: Bool) {
        var lines = [[Int]](), used = CGFloat.zero, stats: Int?
        for (index, view) in views.enumerated() {
            if view[Stats.self] { stats = index; continue }
            let wide = view.sizeThatFits(.unspecified).width
            if lines.isEmpty || used + space + wide > width { lines.append([index]); used = wide } else { lines[lines.count - 1].append(index); used += space + wide }
        }
        return (lines, stats, stats.map { used + 2 * space + views[$0].sizeThatFits(.unspecified).width > width } ?? false)
    }
    private func step(_ views: Subviews, _ line: [Int]) -> CGFloat { (line.first.map { views[$0].sizeThatFits(.unspecified).height } ?? 0) * 0.94 }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 80, plan = lines(subviews, width)
        return CGSize(width: width, height: plan.words.reduce(0) { $0 + step(subviews, $1) } + (plan.apart ? plan.stats.map { subviews[$0].sizeThatFits(.unspecified).height * 0.9 } ?? 0 : 0))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let plan = lines(subviews, bounds.width)
        var y = bounds.minY
        for line in plan.words {
            var x = bounds.minX
            for index in line {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height))
                x += size.width + space
            }
            y += step(subviews, line)
        }
        guard let stats = plan.stats else { return }
        // On the last line both stand on one baseline.
        let size = subviews[stats].sizeThatFits(.unspecified), base = { (index: Int) in subviews[index].dimensions(in: .unspecified)[VerticalAlignment.firstTextBaseline] }
        let top = plan.apart ? bounds.maxY - size.height : plan.words.last?.first.map { y - step(subviews, plan.words[plan.words.count - 1]) + base($0) - base(stats) } ?? bounds.minY
        subviews[stats].place(at: CGPoint(x: bounds.maxX - size.width, y: top), proposal: .unspecified)
    }
}

/// A catalogue card as the showcase face. The player's chosen printing keeps its own art; its artist isn't known here, so
/// the credit is on the card's page, with the printed card. The player's own picture shows as they made it.
struct ShowcaseCard: View {
    typealias Style = ShowcaseFace<ArenaArt>.Style
    let name: String
    let card: NativeDeckMetadataCatalogue.Card?
    var width: CGFloat = 150
    var style = Style.full
    /// A deck's row passes the printing it chose; elsewhere the player's choice for the name shows.
    var art: CardArtSelection = .active
    @StateObject private var faces = CardFacesModel.shared

    static let aspect: CGFloat = 1.4

    var body: some View {
        if CustomCardArt.shared.revision(forName: name) != nil {
            NativeCardArtworkView(name: name, variant: width > 200 ? .inspection : .board, contentMode: .fill, art: art) { _, _ in showcase }
                .frame(width: width, height: width * Self.aspect)
                .clipShape(RoundedRectangle(cornerRadius: width * 0.06, style: .continuous))
                .accessibilityElement(children: .ignore).accessibilityLabel(facts.label)
        } else { showcase }
    }

    private var showcase: some View {
        ShowcaseFace(facts: facts, width: width, style: style) {
            ArenaArt(name: name, colors: card?.colorIdentity ?? [], variant: width > 200 ? .inspection : .board, focus: 0.3, art: art)
        }
        .task { await faces.load() }
    }

    private var facts: ShowcaseFacts {
        ShowcaseFacts(name: name, cost: card?.manaCost, typeLine: card?.typeLine, rules: card?.oracleText,
                      colors: card?.colors ?? card?.colorIdentity ?? [], stats: faces.faces?.stats(name),
                      artist: chosen ? nil : faces.faces?.artist(name))
    }
    private var chosen: Bool {
        switch art {
        case .active: CardArtChoices.shared.selection(forName: name) != nil
        case .exact(let printing): printing != nil
        case .exactBack: true
        }
    }
}

/// Game cards already drawn, as pictures. A showcase face is a stack of art, gradients, text and mana symbols: drawn live, a
/// hand of them is worked out again every time the hand moves or its glow breathes (Caleb's phone, 2026-12-30: slow frames went
/// from 1 to 8 in a hundred when the battlefield and hand took this look). Drawn once, it moves like the printed card did.
@MainActor
final class ArenaFaceCache {
    static let shared = ArenaFaceCache()
    /// A card's name when its picture changed, or nil for every card.
    let changed = PassthroughSubject<String?, Never>()
    private let images = NSCache<NSString, UIImage>()
    private var revisions: [String: Int] = [:], everything = 0
    private var watching: [AnyCancellable] = []
    private var last: Task<Void, Never>?

    private init() {
        images.totalCostLimit = 40 * 1024 * 1024
        let center = NotificationCenter.default
        for name in [CardArtChoices.didChange, CustomCardArt.didChange, NativeAssetDownloads.didFinish] {
            center.publisher(for: name).receive(on: RunLoop.main).sink { [weak self] _ in self?.forget(nil) }.store(in: &watching)
        }
        center.publisher(for: UIApplication.didReceiveMemoryWarningNotification).sink { [weak self] _ in self?.images.removeAllObjects() }.store(in: &watching)
    }

    func revision(_ name: String) -> Int { everything + (revisions[name] ?? 0) }
    func image(_ key: String) -> UIImage? { images.object(forKey: key as NSString) }

    private func forget(_ name: String?) {
        if let name { revisions[name, default: 0] += 1 } else { everything += 1; images.removeAllObjects() }
        changed.send(name)
    }

    /// Draws one card a frame, so a new hand never costs a slow one.
    func draw(_ key: String, scale: CGFloat, _ face: @escaping () -> some View) async -> UIImage? {
        if let known = image(key) { return known }
        let before = last
        let turn = Task { @MainActor in
            await before?.value
            guard image(key) == nil else { return }
            let renderer = ImageRenderer(content: face())
            renderer.scale = scale
            if let drawn = renderer.uiImage { images.setObject(drawn, forKey: key as NSString, cost: drawn.cgImage.map { $0.bytesPerRow * $0.height } ?? 0) }
            try? await Task.sleep(for: .milliseconds(12))
        }
        last = turn
        await turn.value
        return image(key)
    }
}

/// A card in a game as the showcase face, with its live power and toughness. It draws live until its art is here, then once
/// more into a picture that stands in for it (ArenaFaceCache).
struct ArenaCardFace: View, Equatable {
    let card: ZoneCard
    let width: CGFloat
    let height: CGFloat
    var variant: CardImageCacheVariant = .board
    var sideCost = false
    @Environment(\.displayScale) private var scale
    @State private var drawn: (key: String, image: UIImage)?
    /// The settled picture and the card it is of: a pile's top card changes under the same view.
    @State private var art: (name: String, image: UIImage)?

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.card == b.card && a.width == b.width && a.height == b.height && a.variant == b.variant && a.sideCost == b.sideCost
    }

    /// Large faces are read one at a time and hold still; a token's look isn't told by its name.
    private var keeps: Bool { width <= 200 && card.card.isToken != true }

    var body: some View {
        let face = card.card, colors = Self.colors(card)
        if face.isToken != true, CustomCardArt.shared.revision(forName: face.name) != nil {
            NativeCardArtworkView(card: card, variant: variant) { _, _ in ArenaColorGlass(colors: colors) }
        } else {
            let facts = ShowcaseFacts(name: face.name, cost: face.manaCost, typeLine: face.typeLine, rules: face.oracleText, colors: colors, stats: stats)
            let key = keeps ? key(facts) : ""
            Group {
                if keeps, let image = drawn?.key == key ? drawn?.image : ArenaFaceCache.shared.image(key) {
                    Image(uiImage: image).resizable().frame(width: width, height: height)
                        .accessibilityElement(children: .ignore).accessibilityLabel(facts.label)
                } else {
                    ShowcaseFace(facts: facts, width: width, height: height, style: .fitting(width), sideCost: sideCost) {
                        ArtWindow(focus: 0.3) {
                            NativeCardArtworkView(card: card, variant: variant, contentMode: .fill, artOnly: true, settled: keeps ? { art = (face.name, $0) } : nil) { _, _ in ArenaColorGlass(colors: colors) }
                        }
                    }
                    .task(id: "\(key)|\(art?.name ?? "")") {
                        guard keeps, art?.name == face.name, let art = art?.image else { return }
                        let (width, height, sideCost) = (width, height, sideCost)
                        if let image = await ArenaFaceCache.shared.draw(key, scale: scale, {
                            ShowcaseFace(facts: facts, width: width, height: height, style: .fitting(width), sideCost: sideCost) {
                                ArtWindow { FocusedArt(head: ArtFocus.head(art), band: 0.3) { Image(uiImage: art).resizable().aspectRatio(contentMode: .fill) } }
                            }
                        }), !Task.isCancelled { drawn = (key, image) }
                    }
                }
            }
            .onReceive(ArenaFaceCache.shared.changed) { name in
                if name == nil || name == face.name { drawn = nil; art = nil }
            }
        }
    }

    /// Everything that decides the picture.
    private func key(_ facts: ShowcaseFacts) -> String {
        [facts.name, facts.cost ?? "", facts.typeLine ?? "", facts.rules ?? "", facts.colors.joined(), facts.stats ?? "",
         "\(Int(width * 10))x\(Int(height * 10))", LookSkin.look.rawValue, sideCost ? "s" : "", variant == .inspection ? "i" : "b", "\(ArenaFaceCache.shared.revision(facts.name))"].joined(separator: "\u{1F}")
    }

    private var stats: String? {
        guard card.showsPowerToughness, let power = card.displayPower, let toughness = card.displayToughness else { return nil }
        return "\(power)/\(toughness)"
    }

    /// A card's colours from its cost, a token's from the engine, a land's from the basic types it names.
    static func colors(_ card: ZoneCard) -> [String] {
        let order = ["W", "U", "B", "R", "G"], cost = card.card.manaCost?.uppercased() ?? ""
        let paid = order.filter(cost.contains)
        if !paid.isEmpty { return paid }
        let words = ["white": "W", "blue": "U", "black": "B", "red": "R", "green": "G"]
        let named = Set((card.card.tokenColors ?? []).map { words[$0.lowercased()] ?? $0.uppercased() })
        if !named.isEmpty { return order.filter(named.contains) }
        return zip(["Plains", "Island", "Swamp", "Mountain", "Forest"], order).filter { card.card.typeLine.contains($0.0) }.map(\.1)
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

    init(_ colors: [String]) {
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
    static func type(_ typeLine: String?) -> String {
        let line = frontFace(typeLine ?? "")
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
        .font(ArenaMenuStyle.label(size)).lineSpacing(size * 0.12)
        .foregroundStyle(ArenaMenuStyle.onArt.opacity(0.94)).truncationMode(.tail).multilineTextAlignment(.leading)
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
