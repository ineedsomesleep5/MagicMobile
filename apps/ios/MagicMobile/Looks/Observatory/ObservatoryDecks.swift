import CoreImage
import SwiftUI
import UIKit

/// Your decks in Observatory: each is a small world in glass. The open one hangs in the great lens, its neighbours on the brass orbit
/// at both sides, and a swipe turns the orbit. Under the instrument lies the star chart, where the other worlds follow their wires.
struct ObservatoryDecksPage: View {
    let model: LookDecksModel
    let size: CGSize
    @Environment(\.magicReduceMotion) private var reduceMotion
    /// Where the orbit is sent, and where it stands: the world that is really in the lens, measured. It runs ahead of the open deck
    /// while the orbit turns, and the words under the lens always name it.
    @State private var at: String?
    @State private var middle: Int?

    private struct Row: Identifiable { let index: Int; let decks: [LookDeck]; var id: String { decks[0].id } }
    private var library: Bool { model.place == .library }

    var body: some View {
        let plan = ObservatoryRingPlan(size: size), decks = model.groups.flatMap(\.decks), open = decks.first(where: \.open)
        let shown = middle.flatMap { decks.indices.contains($0) ? decks[$0] : nil } ?? open ?? decks.first
        VStack(spacing: 0) {
            if !library {
                HStack(spacing: 8) {
                    ObservatoryTitle(text: model.title, size: 28).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    model.newDeck
                    model.close
                }
                .padding(.leading, 20).padding(.trailing, 10).frame(height: 50)
            }
            ScrollViewReader { reader in
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        instrument(plan, decks: decks, shown: shown).id("ring")
                        if library { controls(shown) }
                        chart
                    }
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
                // Worlds sink away at both ends of the page instead of being cut.
                .mask { VStack(spacing: 0) { fade(.top, .bottom).frame(height: 22); Color.black; fade(.bottom, .top).frame(height: 24) } }
                .background(alignment: .bottom) { engraving }
                .onChange(of: open?.id) { old, new in
                    // A world taken from the chart rises into the lens, so the lens comes into view.
                    withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.9)) { reader.scrollTo("ring", anchor: .top) }
                    guard at != new else { return }
                    let far = abs((decks.firstIndex { $0.id == old } ?? 0) - (decks.firstIndex { $0.id == new } ?? 0)) > 4
                    withAnimation(reduceMotion || far ? nil : ObservatoryStyle.travel) { at = new }
                }
            }
        }
        .onAppear { if at == nil { at = (open ?? decks.first)?.id } }
    }

    private func fade(_ from: UnitPoint, _ to: UnitPoint) -> LinearGradient { LinearGradient(colors: [.clear, .black], startPoint: from, endPoint: to) }

    // MARK: The instrument

    private func instrument(_ plan: ObservatoryRingPlan, decks: [LookDeck], shown: LookDeck?) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                Image("observatory-orbit").resizable().frame(width: plan.orbit.width, height: plan.orbit.height).position(x: plan.orbit.midX, y: plan.orbit.midY)
                Circle().fill(Color(hex: 0x02040F)).frame(width: plan.glass, height: plan.glass).position(plan.lens)
                orbit(plan, decks: decks)
                lens(plan)
                // The orbit's near side passes in front of the lens.
                Image("observatory-orbit").resizable().frame(width: plan.orbit.width, height: plan.orbit.height)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0.62), .init(color: .black, location: 0.7)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: ObservatoryStyle.shade.opacity(0.8), radius: 5, y: 4)
                    .position(x: plan.orbit.midX, y: plan.orbit.midY).allowsHitTesting(false).accessibilityHidden(true)
                if shown != nil { model.tools.background { ObservatorySockets() }.position(x: size.width / 2, y: plan.band) }
            }
            .frame(width: size.width, height: plan.height)
            if let shown { words(shown.tile) }
        }
    }

    /// Every deck on the orbit. The one in the middle stands in the lens; to both sides they shrink to worlds on the brass.
    private func orbit(_ plan: ObservatoryRingPlan, decks: [LookDeck]) -> some View {
        ScrollViewReader { ring in ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(decks) { deck in
                    LookDeckButton(deck: deck, model: model) { ObservatoryRingWorld(tile: deck.tile, plan: plan, open: deck.open).frame(width: plan.step, height: plan.height) }
                }
            }
            .scrollTargetLayout()
            .background {
                GeometryReader { proxy in
                    let turned = ((size.width - plan.step) / 2 - proxy.frame(in: .named(ObservatoryRingPlan.space)).minX) / plan.step
                    let place = Int(turned.rounded())
                    Color.clear.onChange(of: place, initial: true) { _, place in middle = place }
                }
            }
        }
        .scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned).scrollPosition(id: $at, anchor: .center).scrollClipDisabled()
        .contentMargins(.horizontal, (size.width - plan.step) / 2, for: .scrollContent)
        .frame(width: size.width, height: plan.height)
        .coordinateSpace(name: ObservatoryRingPlan.space)
        // The chart names every deck once; the words under the lens name the open one.
        .accessibilityHidden(true)
        .task(id: Rest(at: at, middle: middle)) {
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled, let at, let middle, decks.indices.contains(middle) else { return }
            // The orbit rests. If it stands on another world than the one it was sent to, it is set right; only then the deck opens.
            if decks[middle].id != at {
                ring.scrollTo(at, anchor: .center)
                try? await Task.sleep(for: .milliseconds(150))
                // It would not move: then what stands in the lens is the one that opens, so Play never plays another deck than you see.
                if !Task.isCancelled, let middle = self.middle, decks.indices.contains(middle), decks[middle].id != at { self.at = decks[middle].id }
                return
            }
            if !decks[middle].open { model.turn?(decks[middle]) }
        } }
    }

    private struct Rest: Hashable { let at: String?, middle: Int? }

    private func lens(_ plan: ObservatoryRingPlan) -> some View {
        ObservatoryLensRing(across: plan.across).position(plan.lens)
    }

    private func words(_ tile: LookDeckTileModel) -> some View {
        VStack(spacing: 2) {
            ViewThatFits(in: .horizontal) {
                ForEach([29, 25, 22] as [CGFloat], id: \.self) { Text(tile.name).font(ObservatoryStyle.titleFont($0)).lineLimit(1).fixedSize() }
                Text(tile.name).font(ObservatoryStyle.titleFont(19)).lineLimit(3).minimumScaleFactor(13 / 19).multilineTextAlignment(.center)
            }
            .foregroundStyle(ObservatoryStyle.title)
            HStack(spacing: 9) {
                ArenaPips(colors: tile.colors, size: 18)
                if let bracket = tile.bracket { Text(bracket.name).foregroundStyle(ObservatoryStyle.brassBright) }
                if let detail = tile.detail { Text(detail).foregroundStyle(ObservatoryStyle.mist) }
            }
            .font(ObservatoryStyle.label(15, .bold)).lineLimit(1).minimumScaleFactor(13 / 15)
        }
        .shadow(color: ObservatoryStyle.shade.opacity(0.9), radius: 3, y: 1)
        .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 20).frame(minHeight: 66)
        .accessibilityElement(children: .combine)
    }

    // MARK: The chart

    private func controls(_ shown: LookDeck?) -> some View {
        VStack(spacing: 0) {
            if shown != nil { HStack(spacing: 10) { model.edit.frame(width: 112); model.play }.frame(height: 52).padding(.horizontal, 20).padding(.top, 6) }
            if !model.filters.isEmpty { filters.padding(.top, 8) }
            if model.search != nil { HStack(spacing: 8) { model.search; model.narrow }.padding(.horizontal, 20).padding(.top, 14) }
        }
    }

    /// Whose decks: five stations on a horizon, the traveller at the chosen one.
    private var filters: some View {
        let width = size.width
        let words = ForEach(model.filters) { option in
            LookOptionButton(option: option) { ObservatoryWord(title: option.title, on: option.on, size: 16.5) }
                .visualEffect { face, proxy in face.offset(y: ObservatoryHorizon.height(proxy.frame(in: .named("stations")).midX, width: width) - 4) }
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { ForEach(model.filters.indices, id: \.self) { index in if index > 0 { Spacer(minLength: 8) }; station(model.filters[index]) } }.padding(.horizontal, 22)
            ScrollView(.horizontal) { HStack(spacing: 20) { words }.padding(.horizontal, 22) }.scrollIndicators(.hidden).scrollClipDisabled()
        }
        .frame(width: width, height: 44)
        .background(alignment: .bottom) { ObservatoryHorizon(closed: false).stroke(ObservatoryStyle.wire.opacity(0.75), lineWidth: 1).frame(height: 12).offset(y: 4.5) }
        .coordinateSpace(name: "stations")
    }

    private func station(_ option: LookOption) -> some View {
        let width = size.width
        return LookOptionButton(option: option) { ObservatoryWord(title: option.title, on: option.on, size: 16.5) }
            .visualEffect { face, proxy in face.offset(y: ObservatoryHorizon.height(proxy.frame(in: .named("stations")).midX, width: width) - 4) }
    }

    @ViewBuilder private var chart: some View {
        model.notice.padding(.horizontal, 20).padding(.top, 10)
        if library, model.groups.first?.title == nil { head(nil, first: true) }
        ForEach(model.groups) { group in
            if group.title != nil { head(group, first: library && group.id == model.groups.first?.id) }
            ForEach(rows(group.decks)) { row in
                ObservatoryOrbitRow(decks: row.decks, index: row.index, width: size.width, model: model)
            }
        }
    }

    /// Import and New deck stand at the head of the chart, where the new world will hang.
    private func head(_ group: LookDecksModel.Group?, first: Bool) -> some View {
        HStack(spacing: 8) {
            if let title = group?.title { ObservatoryHead(title: title, count: group?.decks.count) } else { Spacer(minLength: 0) }
            if first { model.importDeck; model.newDeck }
        }
        .frame(minHeight: 44).padding(.horizontal, 20).padding(.top, 8)
    }

    private func rows(_ decks: [LookDeck]) -> [Row] {
        stride(from: 0, to: decks.count, by: 3).map { Row(index: $0 / 3, decks: Array(decks[$0..<min($0 + 3, decks.count)])) }
    }

    /// The chart's own engraving lies still under the worlds.
    private var engraving: some View {
        Image("observatory-chart").resizable().frame(width: size.width, height: size.width * 1.5).opacity(0.2)
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0.12), .init(color: .black, location: 0.55)], startPoint: .top, endPoint: .bottom))
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The great lens's brass and the light on its glass. It lies over the art, which keeps its own brightness but for the very edge.
struct ObservatoryLensRing: View {
    let across: CGFloat
    static let share: CGFloat = 0.75

    var body: some View {
        let glass = across * Self.share
        ZStack {
            Circle().fill(RadialGradient(stops: [.init(color: ObservatoryStyle.shade.opacity(0), location: 0.84), .init(color: ObservatoryStyle.shade.opacity(0.8), location: 1)],
                                         center: .center, startRadius: 0, endRadius: glass / 2)).frame(width: glass, height: glass)
            Image("observatory-ring").resizable().interpolation(.high).frame(width: across, height: across)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Dark glass in a brass rim under each of the deck's tools, so they read on the engraved band.
private struct ObservatorySockets: View {
    var body: some View {
        GeometryReader { proxy in
            // Every tool is 44 wide with 6 between.
            let count = max(1, Int(((proxy.size.width + 6) / 50).rounded()))
            HStack(spacing: count > 1 ? (proxy.size.width - 44 * CGFloat(count)) / CGFloat(count - 1) : 0) {
                ForEach(0..<count, id: \.self) { _ in
                    Circle().fill(LinearGradient(colors: [Color(hex: 0x1B2E6C), Color(hex: 0x0A1438)], startPoint: .top, endPoint: .bottom))
                        .overlay(Circle().inset(by: 0.7).stroke(ObservatoryStyle.brassBright, lineWidth: 1.4))
                        .shadow(color: ObservatoryStyle.shade.opacity(0.9), radius: 3, y: 1.5)
                        .frame(width: 42, height: 42).frame(width: 44)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Where the instrument's parts stand on a page of this size.
struct ObservatoryRingPlan: Equatable, Sendable {
    static let space = "observatory.ring"
    /// The great lens's middle, its brass from edge to edge, and its glass.
    let lens: CGPoint, across: CGFloat, glass: CGFloat
    /// The brass orbit, wider than the page, and the middle of its near side, where the deck's tools stand.
    let orbit: CGRect, band: CGFloat
    /// From one world to the next, and how large the canvas of a world on the brass is.
    let step: CGFloat, side: CGFloat = 104
    let height: CGFloat

    init(size: CGSize) {
        across = min(size.width * 0.63, max(150, size.height * 0.56 - 135))
        glass = across * ObservatoryLensRing.share
        lens = CGPoint(x: size.width / 2, y: 10 + across / 2)
        band = across + 19
        let wide = size.width * 1.1, high = wide * 618 / 2090
        orbit = CGRect(x: (size.width - wide) / 2, y: band - high * 0.864, width: wide, height: high)
        step = size.width * 0.43
        height = band + 24
    }

    /// A world `turn` steps from the middle: its glass's width and how far down it stands.
    func place(_ turn: CGFloat) -> (glass: CGFloat, y: CGFloat) {
        let away = min(1, abs(turn)), eased = away * away * (3 - 2 * away)
        return (glass + (side * ObservatoryWorldMaker.glass * 2 - glass) * eased, lens.y + (orbit.minY + orbit.height * 0.31 - lens.y) * eased)
    }
}

/// One deck on the orbit: a mounted world at the side, its art alone in the great lens.
private struct ObservatoryRingWorld: View {
    let tile: LookDeckTileModel
    let plan: ObservatoryRingPlan
    let open: Bool

    var body: some View {
        let plan = plan, middle = plan.lens.x
        ZStack {
            ObservatoryLensArt(name: tile.commander ?? "", art: tile.art, colors: tile.colors, diameter: plan.glass, finds: open)
            .visualEffect { face, proxy in
                let turn = (proxy.frame(in: .named(ObservatoryRingPlan.space)).midX - middle) / plan.step, place = plan.place(turn)
                return face.scaleEffect(place.glass / plan.glass).offset(y: place.y - plan.height / 2).opacity(1 - min(1, max(0, (abs(turn) - 0.4) / 0.4)))
            }
            ObservatoryWorld(tile: tile, side: plan.side)
                .visualEffect { face, proxy in
                    let turn = (proxy.frame(in: .named(ObservatoryRingPlan.space)).midX - middle) / plan.step, place = plan.place(turn)
                    return face.scaleEffect(place.glass / (plan.side * ObservatoryWorldMaker.glass * 2)).offset(y: place.y - plan.height / 2).opacity(min(1, max(0, (abs(turn) - 0.2) / 0.4)))
                }
        }
    }
}

/// Three worlds (one alone hangs in the middle, two to both sides) on a wire that swings high and low across the chart and runs on past both edges of the page.
private struct ObservatoryOrbitRow: View {
    let decks: [LookDeck]
    let index: Int
    let width: CGFloat
    let model: LookDecksModel

    private static let height: CGFloat = 172, swing: CGFloat = 20
    /// Worlds differ in size, as worlds do.
    private static let sides: [[CGFloat]] = [[118, 104, 112], [106, 120, 108], [112, 108, 120], [108, 118, 104]]

    private func side(_ place: Int) -> CGFloat { Self.sides[index % Self.sides.count][place] * min(1.08, width / 390) }
    private func top(_ place: Int) -> CGFloat { (place + index).isMultiple(of: 2) ? 0 : Self.swing }
    private func middle(_ place: Int) -> CGPoint { CGPoint(x: width * (CGFloat(place) + 0.5) / 3, y: top(place) + side(place) / 2) }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(0..<3, id: \.self) { column in
                let index = decks.count == 2 ? column / 2 : decks.count == 1 ? 0 : column
                if decks.count == 1 ? column == 1 : decks.count == 2 ? column != 1 : column < decks.count {
                    LookDeckButton(deck: decks[index], model: model) { face(decks[index], side(column)) }.padding(.top, top(column))
                } else {
                    Color.clear.frame(width: width / 3, height: 1)
                }
            }
        }
        .frame(width: width, alignment: .topLeading).frame(minHeight: Self.height, alignment: .topLeading)
        .background(alignment: .topLeading) {
            ZStack {
                wire(1).stroke(ObservatoryStyle.casing, lineWidth: 2.6)
                wire(1).stroke(ObservatoryStyle.wire, lineWidth: 1.2)
                wire(-1).stroke(ObservatoryStyle.wire.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [1, 5]))
            }
        }
    }

    private func face(_ deck: LookDeck, _ side: CGFloat) -> some View {
        let tile = deck.tile, column = width / 3, name = ObservatoryStyle.fitted(tile.name, size: 14.5, width: column - 8)
        return VStack(spacing: 0) {
            ObservatoryWorld(tile: tile, side: side)
                .background { if deck.open { Circle().stroke(ObservatoryStyle.lit, lineWidth: 2).padding(side * 0.035).background { Circle().fill(RadialGradient(colors: [ObservatoryStyle.glow.opacity(0.55), .clear], center: .center, startRadius: side * 0.4, endRadius: side * 0.66)).padding(-side * 0.16) } } }
                .overlay(alignment: .topTrailing) { if deck.playing { ObservatoryTraveller(size: 17).offset(x: -side * 0.08, y: side * 0.1) } }
            Text(name.text).font(name.font).foregroundStyle(deck.open ? ObservatoryStyle.lit : ObservatoryStyle.title).lineLimit(4)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if let tag = tile.tag { Text(tag).font(ObservatoryStyle.label(13, .bold)).foregroundStyle(ObservatoryStyle.brassBright).lineLimit(1) }
        }
        .padding(.horizontal, 3).padding(.bottom, 10).frame(width: column, alignment: .top)
    }

    private func wire(_ way: CGFloat) -> Path {
        let rest = 58 + Self.swing / 2
        var points = [CGPoint(x: -10, y: rest)]
        for place in 0..<3 { let at = middle(place); points.append(CGPoint(x: at.x, y: rest + (at.y - rest) * way * (way < 0 ? 2.4 : 1))) }
        points.append(CGPoint(x: width + 10, y: rest))
        return Path { path in
            path.move(to: points[0])
            for (from, to) in zip(points, points.dropFirst()) {
                let half = (from.x + to.x) / 2
                path.addCurve(to: to, control1: CGPoint(x: half, y: from.y), control2: CGPoint(x: half, y: to.y))
            }
        }
    }
}

/// A deck as a small world: its commander in a glass globe, a thin ring in its colours, its mana symbols as moons along the foot.
struct ObservatoryWorld: View {
    let tile: LookDeckTileModel
    let side: CGFloat
    @Environment(\.displayScale) private var scale
    private struct Wanted: Hashable { let art: ObjectIdentifier?; let key: NSString }
    @State private var arrived: UIImage?
    @State private var made: (key: NSString, picture: UIImage)?

    private var key: NSString {
        let name = tile.commander ?? ""
        return "\(name)|\(tile.art)|\(CustomCardArt.shared.revision(forName: name) ?? "")|\(tile.colors.joined())|\(Int(side))" as NSString
    }

    var body: some View {
        let key = key, picture = made?.key == key ? made?.picture : ObservatoryWorldMaker.kept(key)
        ZStack {
            if let picture {
                Image(uiImage: picture).resizable()
            } else {
                Circle().fill(RadialGradient(colors: [Color(uiColor: ObservatoryWorldMaker.tint(tile.colors.first)).opacity(0.5), Color(hex: 0x050A22)], center: .center, startRadius: 0, endRadius: side * 0.42))
                    .frame(width: side * 0.76, height: side * 0.76)
                Image("observatory-world").resizable()
                NativeCardArtworkView(name: tile.commander ?? "", variant: .board, contentMode: .fill, artOnly: true, art: tile.art, settled: { arrived = $0 }) { _, _ in Color.clear }
                    .frame(width: 1, height: 1).clipped().opacity(0)
            }
        }
        .frame(width: side, height: side)
        .task(id: Wanted(art: arrived.map(ObjectIdentifier.init), key: key)) {
            guard let art = arrived, picture == nil else { return }
            let done = await ObservatoryWorldMaker.make(art, colors: tile.colors, side: side, scale: scale, key: key)
            guard !Task.isCancelled else { return }
            made = (key, done)
        }
        .accessibilityHidden(true)
    }
}

/// Draws each world once, off the main thread, at the size it stands.
enum ObservatoryWorldMaker {
    /// The glass's radius and the brass's middle, as shares of the canvas.
    static let glass: CGFloat = 0.378, brass: CGFloat = 0.43

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 60
        return cache
    }()
    private actor Worker {
        func make(_ art: UIImage, colors: [String], side: CGFloat, scale: CGFloat, key: NSString) -> UIImage {
            if let kept = cache.object(forKey: key) { return kept }
            let done = autoreleasepool { draw(art, colors: colors, side: side, scale: scale) }
            cache.setObject(done, forKey: key)
            return done
        }
    }
    private static let worker = Worker()

    static func kept(_ key: NSString) -> UIImage? { cache.object(forKey: key) }
    static func make(_ art: UIImage, colors: [String], side: CGFloat, scale: CGFloat, key: NSString) async -> UIImage {
        await worker.make(art, colors: colors, side: side, scale: scale, key: key)
    }

    static func tint(_ color: String?) -> UIColor {
        let hex: UInt32 = switch color {
        case "W": 0xFFF0C4
        case "U": 0x4FA6FF
        case "B": 0xA47BEA
        case "R": 0xFF5C3E
        case "G": 0x46CC70
        default: 0xA9B2C8
        }
        return UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    static func draw(_ art: UIImage, colors: [String], side: CGFloat, scale: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat.preferred()
        format.scale = scale; format.opaque = false
        let shown = ["W", "U", "B", "R", "G"].filter(colors.contains), rings = shown.isEmpty ? ["C"] : shown
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { renderer in
            let context = renderer.cgContext, middle = CGPoint(x: side / 2, y: side / 2), radius = side * glass
            context.interpolationQuality = .high
            // The art, dark towards the glass's edge.
            context.saveGState()
            context.addEllipse(in: CGRect(x: middle.x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius)); context.clip()
            let ratio = max(0.01, art.size.width / max(1, art.size.height)), high = max(2 * radius, 2 * radius / ratio), wide = high * ratio
            art.draw(in: CGRect(x: middle.x - wide / 2, y: middle.y - radius - (high - 2 * radius) * 0.2, width: wide, height: high))
            let night = UIColor(red: 0.01, green: 0.02, blue: 0.09, alpha: 1)
            if let limb = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [night.withAlphaComponent(0).cgColor, night.withAlphaComponent(0.2).cgColor, night.withAlphaComponent(0.85).cgColor] as CFArray, locations: [0.55, 0.8, 1]) {
                context.drawRadialGradient(limb, startCenter: CGPoint(x: middle.x - radius * 0.12, y: middle.y - radius * 0.12), startRadius: 0, endCenter: middle, endRadius: radius, options: .drawsAfterEndLocation)
            }
            context.restoreGState()
            // The ring in the deck's colours, between the glass and the brass.
            let line = max(2, side * 0.024), sweep = 2 * CGFloat.pi / CGFloat(rings.count)
            context.setLineWidth(line)
            for (index, color) in rings.enumerated() {
                context.setStrokeColor(tint(color).cgColor)
                context.addArc(center: middle, radius: radius - line * 0.2, startAngle: -.pi / 2 + sweep * CGFloat(index), endAngle: -.pi / 2 + sweep * CGFloat(index + 1), clockwise: false)
                context.strokePath()
            }
            UIImage(named: "observatory-world")?.draw(in: CGRect(x: 0, y: 0, width: side, height: side))
            // The moons.
            let moon = max(14, side * 0.145), apart = (moon + 1.5) / (side * brass)
            for (index, color) in rings.enumerated() {
                let turn = CGFloat.pi / 2 - (CGFloat(index) - CGFloat(rings.count - 1) / 2) * apart
                let at = CGPoint(x: middle.x + cos(turn) * side * brass, y: middle.y + sin(turn) * side * brass)
                context.setFillColor(night.cgColor)
                context.fillEllipse(in: CGRect(x: at.x - moon / 2 - 1, y: at.y - moon / 2 - 1, width: moon + 2, height: moon + 2))
                symbol(color)?.draw(in: CGRect(x: at.x - moon / 2, y: at.y - moon / 2, width: moon, height: moon))
            }
        }
    }

    /// The pips' own colours, as rich as ArenaPips shows them.
    private static let symbols: [String: UIImage] = {
        let context = CIContext(options: [.cacheIntermediates: false])
        return Dictionary(uniqueKeysWithValues: ["W", "U", "B", "R", "G", "C"].compactMap { color in
            guard let name = CardImageURL.bundledSymbolAssetName(for: color), let plain = UIImage(named: name) else { return nil }
            let drawn = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { _ in plain.draw(in: CGRect(x: 0, y: 0, width: 24, height: 24)) }
            guard let source = CIImage(image: drawn), let rich = context.createCGImage(source.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.9]), from: source.extent) else { return (color, plain) }
            return (color, UIImage(cgImage: rich))
        })
    }()
    private static func symbol(_ color: String) -> UIImage? { symbols[color] }
}
