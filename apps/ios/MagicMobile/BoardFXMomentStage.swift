import SwiftUI

// How the shared stage draws the moments (BoardFXMoments): the cards that go from pile to pile, mana, the turn, and the words
// that name what can't be seen. Like everything on the stage a pure function of time, the same for every look.

extension BoardFXStage {
    // MARK: Cards

    func flying(_ moment: BoardFXMoment, _ item: Running) -> [Flying] {
        switch moment {
        case let .moved(player, cards, from, to, _):
            guard let start = anchors.spot(player, from), let end = anchors.spot(player, to) else { return [] }
            let hiddenStart = from == .library || from == .hand && player != anchors.viewerID
            let hiddenEnd = to == .library || to == .hand && player != anchors.viewerID
            return cards.enumerated().compactMap { index, id in
                let p = (item.t - Double(index) * BoardFXMoment.flightGap) / BoardFXMoment.flight
                guard p >= 0, p < 1, let card = subjects[id] else { return nil }
                let t = p * p * (3 - 2 * p), base = CGSize(width: 63, height: 88)
                let scale = (start.size.width + (end.size.width - start.size.width) * t) / base.width
                var pose = BoardFXPose(scale: scale * (1 + 0.28 * sin(.pi * t)), turn: (index % 2 == 0 ? 9 : -7) * sin(.pi * t))
                var face = BoardFXFlyingCard.Face.card
                if hiddenStart != hiddenEnd {
                    let turn = BoardFXTurnOver(hiddenStart ? p * 1.7 : 1.5 - p * 1.7)
                    if turn.showsBack { face = .back }
                    pose.flip = turn.angle
                } else if hiddenStart { face = .back }
                // Into a hand or home to a portrait it goes in; on a pile it lies.
                if to == .hand || to == .command { pose.opacity = min(1, (1 - p) * 5) }
                return Flying(id: "\(item.id)-\(index)", card: card, face: face, size: base, center: BoardFXFlight.arc(start.center, end.center, lift: 26, t: t), pose: pose,
                              lift: 0.3 + 0.5 * sin(.pi * t))
            }
        case let .countered(id, _, _):
            // Struck, and cut in two where it stood.
            guard let card = subjects[id], item.t >= 0 else { return [] }
            let t = item.t, strike = 0.1, p = (t - strike) / 0.62
            guard p < 1 else { return [] }
            let size = anchors.stackSize, jolt = t < strike ? 1 + 0.07 * sin(.pi * t / strike) : 1, apart = p > 0 ? BoardFXPainter.easeOut(p) : 0
            return [-1, 1].map { side in
                let way = Double(side)
                return Flying(id: "\(item.id)-\(side)", card: card, face: .card, size: size,
                              center: CGPoint(x: anchors.stackPoint.x + size.width * 0.3 * way * apart, y: anchors.stackPoint.y + size.height * (0.1 * way * apart + 0.3 * max(0, p) * max(0, p))),
                              pose: BoardFXPose(scale: jolt - 0.1 * apart, turn: 15 * way * apart, opacity: p < 0.35 ? 1 : 1 - (p - 0.35) / 0.65), lift: 0.5, cut: side)
            }
        case let .attached(id, _, _, true):
            guard item.t >= 0, item.t < BoardFXMoment.clasp, let card = subjects[id], let to = rect(id) else { return [] }
            let from = pullOrigins[item.id] ?? to, p = item.t / BoardFXMoment.clasp, t = p * p * (3 - 2 * p)
            return [Flying(id: "\(item.id)", card: card, face: .permanent, size: to.size, center: BoardFXFlight.arc(middle(from), middle(to), lift: 30, t: t),
                           pose: BoardFXPose(scale: 1 + 0.22 * sin(.pi * t), turn: -10 * sin(.pi * t)), lift: 0.8 * sin(.pi * t))]
        case let .shuffled(player):
            // Two halves drawn apart and pushed together, twice.
            guard let p = item.progress, let pile = anchors.spot(player, .library), let card = Self.hidden else { return [] }
            return (0..<6).map { index in
                let side: Double = index % 2 == 0 ? -1 : 1, open = abs(sin(2 * .pi * p))
                return Flying(id: "\(item.id)-\(index)", card: card, face: .back, size: pile.size,
                              center: CGPoint(x: pile.center.x + pile.size.width * 0.62 * side * open, y: pile.center.y - CGFloat(index) * 1.6 - pile.size.height * 0.1 * open),
                              pose: BoardFXPose(turn: 7 * side * open, opacity: min(1, p * 12, (1 - p) * 8)), lift: 0.2)
            }
        default: return []
        }
    }

    // MARK: Mana

    struct Mote: Identifiable {
        let id: String
        let color: String
        let size: CGFloat
        let center: CGPoint
        let opacity: Double
    }

    /// Each land's mana goes its own way to where it is used.
    func motes(_ running: [Running]) -> [Mote] {
        running.flatMap { item -> [Mote] in
            guard case let .moment(.mana(player, sources, toStack)) = item.fx.event, item.fx.usesMotion, anchors.piles[player] != nil else { return [] }
            let to = toStack ? anchors.stackPoint : anchors.mana[player] ?? anchors.playerPoint(player)
            return sources.enumerated().compactMap { index, source in
                let p = (item.t - Double(index) * 0.018) / 0.32
                guard p >= 0, p < 1, let from = rect(source.card).map(middle) else { return nil }
                let t = p * p * (1.7 - 0.7 * p)
                return Mote(id: "\(item.id)-\(index)", color: source.color, size: 17 * (p < 0.25 ? 0.5 + 2.6 * p : 1.15 - 0.45 * (p - 0.25)),
                            center: BoardFXFlight.arc(from, to, lift: 18, t: t), opacity: min(1, (1 - p) * 8))
            }
        }
    }

    // MARK: Light

    func bursts(_ moment: BoardFXMoment, _ item: Running) -> [Burst] {
        switch moment {
        case let .countered(_, _, tint):
            return impact("\(item.id)-hit", at: anchors.stackPoint, force: .hit, height: 100, light: tint.color, angle: -.pi / 4, t: item.t - 0.06, seed: item.id)
        case let .knockedOut(player, last):
            guard anchors.piles[player] != nil else { return [] }
            return impact("\(item.id)-hit", at: anchors.playerPoint(player), force: .crushing, height: last ? 130 : 100, light: BoardFXPainter.attackRed, angle: player == anchors.viewerID ? .pi / 2 : -.pi / 2,
                          t: item.t, seed: item.id)
        case let .moved(player, _, from, .command, _):
            guard let start = anchors.spot(player, from) else { return [] }
            let to = anchors.playerPoint(player)
            return bolt("\(item.id)-home", from: start.center, to: to, light: BoardFXPainter.gold, t: item.t, travel: BoardFXMoment.flight, gentle: true, weight: 3, seed: item.id,
                        yours: player == anchors.viewerID)
        default: return []
        }
    }

    func drawUnder(_ moment: BoardFXMoment, _ item: Running, size: CGSize, in context: inout GraphicsContext) {
        let motion = item.fx.usesMotion
        switch moment {
        case let .turn(player):
            guard let p = item.progress else { return }
            let yours = player == anchors.viewerID, color = yours ? surface.yours : surface.theirs
            if anchors.piles[player] != nil || yours { ring(around: anchors.playerPoint(player), color: color, p: motion ? (p - 0.3) / 0.7 : p, grows: motion, in: &context) }
            guard motion else { return }
            // The light goes over the table to whose turn it is.
            let t = p * p * (3 - 2 * p), tall = size.height * 0.2
            let from = yours ? -0.02 : 1.02, y = size.height * (from + (yours ? 1 : -1) * 0.84 * t)
            let band = CGRect(x: 0, y: y - tall / 2, width: size.width, height: tall)
            var layer = context
            layer.opacity = sin(.pi * min(1, p * 1.02)) * (surface.brightTable ? 0.42 : 0.36)
            if !surface.brightTable { layer.blendMode = .plusLighter }
            // Its front is the sharper edge.
            let edge = yours ? 0.78 : 0.22
            layer.fill(Path(band), with: .linearGradient(Gradient(stops: [.init(color: color.opacity(0), location: 0), .init(color: color, location: edge), .init(color: color.opacity(0), location: 1)]),
                                                         startPoint: CGPoint(x: 0, y: band.minY), endPoint: CGPoint(x: 0, y: band.maxY)))
        case let .untapped(player, cards):
            // A light runs along each row with them, seen where a look's cards hardly turn.
            guard motion else { return }
            var rows: [Int: [CGFloat]] = [:]
            for id in cards {
                guard let card = rect(id) else { continue }
                // A pile stands for several: one light.
                let row = Int((card.midY / 24).rounded())
                guard rows[row]?.contains(where: { abs($0 - card.midX) < 4 }) != true else { continue }
                let p = (item.t - BoardFXWave.delay(rows[row]?.count ?? 0)) / BoardFXWave.turn
                rows[row, default: []].append(card.midX)
                guard p >= 0, p < 1 else { continue }
                edge(subject(id), card, color: (player == anchors.viewerID ? surface.yours : surface.theirs).opacity(0.7), progress: p, in: &context)
            }
        case let .mana(_, sources, _):
            guard motion, item.t < 0.3 else { return }
            for (index, source) in sources.enumerated() {
                guard let land = rect(source.card) else { continue }
                edge(subject(source.card), land, color: BoardFXMoteView.light(source.color), progress: min(1, max(0, (item.t - Double(index) * 0.018) / 0.25)), in: &context)
            }
        case let .moved(player, _, _, to, _):
            guard let end = anchors.spot(player, to), to != .hand else { return }
            // What it lands on answers.
            let t = item.t - (motion ? BoardFXMoment.flight * 0.85 : 0), p = t / 0.22
            guard p >= 0, p < 1 else { return }
            if to == .command { ring(around: end.center, color: BoardFXPainter.gold, p: p, grows: motion, in: &context); return }
            let frame = CGRect(x: end.center.x - end.size.width / 2, y: end.center.y - end.size.height / 2, width: end.size.width, height: end.size.height)
            edge(nil, frame, color: to == .exile ? BoardFXPainter.exileCyan : .white, progress: p, in: &context)
        case let .attached(_, host, tint, flies):
            guard let host = rect(host) else { return }
            let t = item.t - (flies && motion ? BoardFXMoment.clasp : 0), p = t / (flies ? 0.17 : 0.45)
            guard p >= 0, p < 1 else { return }
            clasp(subject(host: moment), host, color: tint.color, p: motion ? p : 1, fade: motion ? 1 - p * p : 1 - p, in: &context)
        case let .knockedOut(player, last):
            guard item.t >= 0, anchors.piles[player] != nil else { return }
            let whole = item.fx.duration + item.fx.aftermath, p = item.t / whole, seat = anchors.playerPoint(player)
            let fade = BoardFXPainter.window(p, fadeIn: 0.08, fadeOut: 0.65)
            // The table goes dark around them.
            var layer = context
            layer.opacity = fade * (last ? 0.62 : 0.4)
            layer.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(Gradient(colors: [ArenaDim.color.opacity(0.1), ArenaDim.color]), center: seat, startRadius: 40, endRadius: size.height * (last ? 0.5 : 0.75)))
            // In the looks the table is quiet before the portrait breaks.
            let t = item.t - (last && surface.strength > 0 ? BoardFXShow.quiet : 0)
            if motion, t > 0 { cracks(from: seat, reach: last ? 150 : 96, t: t, fade: fade, seed: item.id, in: &context) }
        default: return
        }
    }

    private func subject(host moment: BoardFXMoment) -> ZoneCard? { if case let .attached(_, host, _, _) = moment { return subjects[host] }; return nil }

    /// A ring around a portrait.
    private func ring(around point: CGPoint, color: Color, p: Double, grows: Bool, in context: inout GraphicsContext) {
        guard p >= 0, p < 1 else { return }
        let radius = 30 + (grows ? 26 * BoardFXPainter.easeOut(p) : 4), path = surface.portraitOutline(CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
        var layer = context
        layer.opacity = 1 - p
        layer.stroke(path, with: .color(.black.opacity(surface.brightTable ? 0.55 : 0.35)), lineWidth: 7 * (1 - p) + 2)
        layer.stroke(path, with: .color(color), lineWidth: 4.5 * (1 - p) + 1)
    }

    /// A band of the attachment's colour closes around its host.
    private func clasp(_ card: ZoneCard?, _ rect: CGRect, color: Color, p: Double, fade: Double, in context: inout GraphicsContext) {
        let out = rect.width * 0.34 * (1 - BoardFXPainter.easeOut(p * 1.6)), path = surface.outline(card, rect.insetBy(dx: -out, dy: -out))
        var layer = context
        layer.opacity = max(0, fade)
        layer.stroke(path, with: .color(.black.opacity(0.6)), lineWidth: 7)
        layer.stroke(path, with: .color(color), lineWidth: 3.5)
        if !surface.brightTable {
            layer.blendMode = .plusLighter
            layer.addFilter(.blur(radius: 6))
            layer.stroke(path, with: .color(color), lineWidth: 9)
        }
    }

    /// Cracks run out from a beaten player's portrait and stay until it is over.
    private func cracks(from point: CGPoint, reach: CGFloat, t: TimeInterval, fade: Double, seed: Int, in context: inout GraphicsContext) {
        let run = BoardFXPainter.easeOut(t / 0.18)
        for index in 0..<9 {
            let way = (Double(index) + 0.7 * BoardFXPainter.noise(seed, index, 1)) / 9 * 2 * .pi, far = reach * CGFloat(0.55 + 0.45 * BoardFXPainter.noise(seed, index, 2)) * run
            var line = Path(), angle = way
            var at = CGPoint(x: point.x + cos(way) * 24, y: point.y + sin(way) * 24)
            line.move(to: at)
            for step in 0..<5 {
                angle = way + (BoardFXPainter.noise(seed, index * 7 + step, 3) - 0.5) * 1.1
                at = CGPoint(x: at.x + cos(angle) * far / 5, y: at.y + sin(angle) * far / 5)
                line.addLine(to: at)
            }
            var layer = context
            layer.opacity = fade
            layer.stroke(line, with: .color(.black.opacity(0.9)), style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .miter))
            layer.stroke(line, with: .color(Color(red: 1, green: 0.62, blue: 0.45)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .miter))
        }
    }

    // MARK: Words

    func drawNumbers(_ moment: BoardFXMoment, _ item: Running, size: CGSize, in context: inout GraphicsContext) {
        let motion = item.fx.usesMotion, length = item.fx.duration + item.fx.aftermath
        guard item.t >= 0, item.t < length else { return }
        if case let .moved(player, _, _, to, count) = moment {
            guard count > 1, to != .hand, let end = anchors.spot(player, to) else { return }
            number("+\(count)", at: CGPoint(x: end.center.x, y: end.center.y), size: 22, color: .white, t: item.t - (motion ? BoardFXMoment.flight * 0.85 : 0), length: 0.5, motion: motion, in: &context)
        } else if LookSkin.look == .today, let notice = notice(moment, item, size: size) {
            plate(notice.text, at: notice.place, color: notice.color, size: notice.size, t: notice.t, length: notice.length, motion: notice.motion, in: size, context: &context)
        }
    }

    /// A few words that name what can't be seen: in a new look on the look's own plate (BoardFXNotice).
    struct Notice: Identifiable {
        let id: Int
        let text: String
        let place: CGPoint
        let color: Color
        let size: CGFloat
        let t: TimeInterval
        let length: TimeInterval
        let motion: Bool
    }

    func notices(_ running: [Running], size: CGSize) -> [Notice] {
        guard LookSkin.look != .today else { return [] }
        return running.compactMap { item in
            let found: Notice? = switch item.fx.event {
            case let .moment(moment): notice(moment, item, size: size)
            case .firstStrikeBeat where Self.saysFirstStrike:
                Notice(id: item.id, text: String(localized: "First strike"), place: anchors.stackPoint, color: .white, size: 17, t: item.t, length: item.fx.duration, motion: item.fx.usesMotion)
            default: nil
            }
            return found.flatMap { $0.t >= 0 && $0.t < $0.length ? $0 : nil }
        }
    }

    /// Today's look and Ember draw "First strike" in their own way (`BoardFXPainter.banner`).
    static var saysFirstStrike: Bool { LookSkin.look != .today && LookSkin.look != .ember }

    private func notice(_ moment: BoardFXMoment, _ item: Running, size: CGSize) -> Notice? {
        let motion = item.fx.usesMotion, length = item.fx.duration + item.fx.aftermath
        func says(_ text: String, at place: CGPoint, color: Color, size: CGFloat, after wait: TimeInterval = 0) -> Notice {
            Notice(id: item.id, text: text, place: place, color: color, size: size, t: item.t - (motion ? wait : 0), length: length - wait, motion: motion)
        }
        switch moment {
        case .countered:
            return says(String(localized: "Countered"), at: anchors.stackPoint, color: Color(red: 0.7, green: 0.9, blue: 1), size: 19, after: 0.08)
        case let .commanderDamage(player, commander, _, total):
            guard anchors.piles[player] != nil else { return nil }
            let name = commander.split(separator: ",").first.map(String.init) ?? ""
            return says(name.isEmpty ? "\(total)/21" : "\(name)  \(total)/21", at: wordsPlace(player, size: size), color: total >= 21 ? Self.red : BoardFXPainter.gold, size: 15)
        case let .poisoned(player, _, total):
            guard anchors.piles[player] != nil else { return nil }
            return says(String(localized: "Poison \(total)/10"), at: wordsPlace(player, size: size), color: Self.venom, size: 15)
        case let .knockedOut(player, _):
            guard anchors.piles[player] != nil else { return nil }
            let yours = player == anchors.viewerID
            return says(yours ? String(localized: "You’re out") : String(localized: "\(anchors.label(player) ?? "") is out"), at: wordsPlace(player, size: size), color: .white, size: 21, after: 0.16)
        default: return nil
        }
    }

    /// On the board's side of a portrait, beyond the life number.
    private func wordsPlace(_ player: String, size: CGSize) -> CGPoint {
        let seat = anchors.playerPoint(player)
        return CGPoint(x: seat.x, y: seat.y + (seat.y < size.height / 2 ? 74 : -84))
    }

    /// Words on their own dark ground, so they read on any table. Inside the screen whatever they say.
    private func plate(_ text: String, at point: CGPoint, color: Color, size: CGFloat, t: TimeInterval, length: TimeInterval, motion: Bool, in screen: CGSize, context: inout GraphicsContext) {
        guard t >= 0, t < length else { return }
        let words = context.resolve(Text(text).font(ArenaMenuStyle.font(size, .bold)).foregroundStyle(color)), measured = words.measure(in: CGSize(width: screen.width - 40, height: 60))
        let box = CGSize(width: measured.width + size * 1.3, height: measured.height + size * 0.5), leaving = max(0, (t / length - 0.75) / 0.25)
        let x = min(max(point.x, box.width / 2 + 8), screen.width - box.width / 2 - 8)
        let slam = motion ? 1 + 0.5 * pow(max(0, 1 - t / 0.09), 2) : 1
        var layer = context
        layer.opacity = (1 - leaving) * (motion ? min(1, t / 0.04) : 1)
        layer.translateBy(x: x, y: point.y)
        layer.scaleBy(x: slam, y: slam)
        let frame = CGRect(x: -box.width / 2, y: -box.height / 2, width: box.width, height: box.height), shape = Path(roundedRect: frame, cornerRadius: box.height * 0.28)
        layer.fill(shape, with: .color(Color(red: 0.04, green: 0.04, blue: 0.07).opacity(0.9)))
        layer.stroke(shape, with: .color(color.opacity(0.75)), lineWidth: 1.2)
        layer.draw(words, at: .zero)
    }
}

/// Words on a new look's own plate. Ink and the Tavern stamp it down, the quieter looks let it rise.
struct BoardFXNotice: View {
    let notice: BoardFXStage.Notice

    var body: some View {
        let leaving = max(0, (notice.t / notice.length - 0.75) / 0.25), stamps = [.slam, .neon, .drop].contains(LookSkin.look.manner)
        let come = notice.motion ? min(1, notice.t / (stamps ? 0.09 : 0.22)) : 1, left = pow(1 - come, 2)
        BoardFXInside(place: notice.place) {
            Text(notice.text).font(ArenaMenuStyle.title(notice.size)).foregroundStyle(notice.color).lineLimit(1).minimumScaleFactor(0.6)
                .padding(.horizontal, notice.size * 0.95).padding(.vertical, notice.size * 0.4)
                .background { LookPlate() }
                .scaleEffect(stamps ? 1 + 0.5 * left : 1).offset(y: stamps ? 0 : 10 * left)
                .opacity((1 - leaving) * (notice.motion ? stamps ? min(1, notice.t / 0.04) : come : 1))
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Around a place, and inside the screen whatever it says.
private struct BoardFXInside: Layout {
    let place: CGPoint

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: bounds.width - 32, height: nil))
            let x = min(max(place.x, size.width / 2 + 12), bounds.width - size.width / 2 - 12)
            view.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + place.y), anchor: .center, proposal: ProposedViewSize(size))
        }
    }
}

/// One mana on its way: the symbol where the colour is known, else plain light. Dark-edged, for a bright table.
struct BoardFXMoteView: View {
    let color: String
    let size: CGFloat

    static func light(_ color: String) -> Color {
        switch color {
        case "W": BoardFXTint.white.color
        case "U": BoardFXTint.blue.color
        case "B": BoardFXTint.black.color
        case "R": BoardFXTint.red.color
        case "G": BoardFXTint.green.color
        default: BoardFXTint.colorless.color
        }
    }

    var body: some View {
        ZStack {
            Circle().fill(.black.opacity(0.75)).frame(width: size + 3, height: size + 3)
            if color.isEmpty { Circle().fill(RadialGradient(colors: [.white, Self.light(color)], center: .center, startRadius: 0, endRadius: size * 0.5)).frame(width: size * 0.8, height: size * 0.8) }
            else { ManaSymbolView(symbol: color, size: size) }
        }
        .background { Circle().fill(Self.light(color).opacity(0.55)).frame(width: size * 1.9, height: size * 1.9).blur(radius: 5) }
    }
}

/// A card that was cut in two shows the half on `side`; any other card is left as it is.
struct BoardFXHalf: ViewModifier {
    let side: Int

    @ViewBuilder func body(content: Content) -> some View {
        if side == 0 { content } else { content.mask { BoardFXCut(side: side) } }
    }
}

/// One half of a card cut from edge to edge: -1 the upper, 1 the lower.
private struct BoardFXCut: Shape {
    let side: Int

    func path(in rect: CGRect) -> Path {
        let high = CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.26), low = CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.74)
        return Path { path in
            path.move(to: low); path.addLine(to: high)
            if side < 0 { path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY)); path.addLine(to: CGPoint(x: rect.minX, y: rect.minY)) }
            else { path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY)); path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY)) }
            path.closeSubpath()
        }
    }
}

/// A pile that waits for the cards still on their way to it.
struct BoardFXPile<Pile: View>: View {
    let cards: [ZoneCard]
    @ViewBuilder let pile: ([ZoneCard]) -> Pile
    @Environment(\.boardFXCardMotion) private var motion
    @Environment(\.boardFXClock) private var clock

    var body: some View {
        let waiting = cards.contains { motion.landings[$0.instanceId] != nil }
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !waiting)) { timeline in
            pile(waiting ? landed(BoardFXTime.slowdown == 1 ? timeline.date : BoardFXTime.now) : cards)
        }
    }

    private func landed(_ now: Date) -> [ZoneCard] {
        cards.filter { card in
            guard let landing = motion.landings[card.instanceId] else { return true }
            guard let origin = clock.origin(for: landing.batch) else { return false }
            return now.timeIntervalSince(origin) >= landing.until
        }
    }
}
