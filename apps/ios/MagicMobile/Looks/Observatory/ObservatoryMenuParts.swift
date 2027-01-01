import SwiftUI
import UIKit

// MARK: The traveller and its wire

/// The glass planet that marks where you are: on a choice, a slider, the open page. Gold with a soft light, dark when off.
struct ObservatoryTraveller: View {
    let size: CGFloat
    var on = true

    var body: some View {
        Image(on ? "observatory-planet-gold" : "observatory-planet-off").resizable().interpolation(.high)
            .frame(width: size, height: size)
            .background {
                if on {
                    RadialGradient(stops: [.init(color: ObservatoryStyle.glow.opacity(0.75), location: 0.3), .init(color: ObservatoryStyle.glow.opacity(0.2), location: 0.65), .init(color: ObservatoryStyle.glow.opacity(0), location: 1)],
                                   center: .center, startRadius: 0, endRadius: size * 0.95)
                        .frame(width: size * 1.9, height: size * 1.9)
                }
            }
            .accessibilityHidden(true)
    }
}

/// A brass wire that rises a little in its middle, lit as far as the traveller has come. It fills its frame.
struct ObservatoryWire: View {
    let share: CGFloat
    let traveller: CGFloat
    var rise: CGFloat = 0
    /// How far the wire's ends stay from the frame's.
    var inset: CGFloat = 8
    var tint = ObservatoryStyle.wireLit

    var body: some View {
        GeometryReader { proxy in
            let share = min(1, max(0, share.isFinite ? share : 0)), line = Line(rise: rise, inset: inset)
            let x = inset + max(0, proxy.size.width - 2 * inset) * share, y = proxy.size.height / 2 + rise / 2 - 4 * rise * share * (1 - share)
            ZStack(alignment: .topLeading) {
                line.stroke(ObservatoryStyle.casing, style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
                line.stroke(ObservatoryStyle.wire, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                line.trim(from: 0, to: share).stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round)).opacity(share > 0 ? 1 : 0)
                ObservatoryTraveller(size: traveller).position(x: x, y: y)
            }
        }
        .accessibilityHidden(true)
    }

    private struct Line: Shape {
        let rise: CGFloat, inset: CGFloat

        func path(in rect: CGRect) -> Path {
            let base = rect.midY + rise / 2
            return Path { path in
                path.move(to: CGPoint(x: rect.minX + inset, y: base))
                path.addQuadCurve(to: CGPoint(x: rect.maxX - inset, y: base), control: CGPoint(x: rect.midX, y: base - 2 * rise))
            }
        }
    }
}

// MARK: Buttons

struct ObservatoryMenuButton: View {
    let model: LookMenuButtonModel
    let label: AnyView
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.brandAmbientMotion) private var ambient

    private var main: Bool { model.kind == .primary }
    /// Round ends drawn as circles, and lines as plain strokes inside: a border on a capsule can leave an upright line at each end.
    private var pill: Capsule { Capsule(style: .circular) }

    var body: some View {
        label
            .font(model.font)
            .foregroundStyle(words)
            .shadow(color: main ? .clear : ObservatoryStyle.shade.opacity(0.85), radius: 1, y: 1)
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, model.pad).padding(.vertical, model.fills ? 0 : model.inset)
            .frame(maxWidth: model.fills ? .infinity : nil, maxHeight: model.fills ? .infinity : nil)
            .background { ground.padding(.vertical, model.fills ? model.inset : 0) }
            .scaleEffect(model.pressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : model.pressed ? ObservatoryStyle.press : ObservatoryStyle.release, value: model.pressed)
    }

    private var words: Color {
        switch model.kind {
        case .primary: Color(hex: model.enabled ? 0x131A45 : 0x0D1436)
        case .quiet: model.enabled ? ObservatoryStyle.brassBright : Color(hex: 0xA3AED3)
        case .secondary, .danger, .cool: model.enabled ? .white : Color(hex: 0xA3AED3)
        }
    }

    @ViewBuilder private var ground: some View {
        switch model.kind {
        case .primary:
            ZStack {
                pill.fill(!model.enabled ? ObservatoryStyle.lampOff : model.pressed ? ObservatoryStyle.lampPressed : ObservatoryStyle.lamp)
                    .shadow(color: ObservatoryStyle.glow.opacity(model.play && model.enabled && !model.pressed ? 0.34 : 0), radius: 17)
                    .shadow(color: Color(hex: 0x020412, opacity: model.enabled && !model.pressed ? 0.7 : 0.35), radius: model.fills ? 7 : 4, y: model.fills ? 5 : 3)
                if model.play, model.enabled, !reduceMotion, ambient { ShineSweep().opacity(0.6).clipShape(pill) }
                // White along the top, amber along the foot.
                pill.inset(by: 0.6).stroke(LinearGradient(stops: [.init(color: .white.opacity(model.enabled && !model.pressed ? 0.95 : 0.15), location: 0), .init(color: .white.opacity(0), location: 0.35),
                                                                  .init(color: Color(hex: 0xA05A0A, opacity: 0), location: 0.65), .init(color: Color(hex: 0xA05A0A, opacity: 0.4), location: 1)],
                                                          startPoint: .top, endPoint: .bottom), lineWidth: 1.2)
            }
            .allowsHitTesting(false)
        case .secondary: glass([0x3A5AA8, 0x263F85, 0x1A2D69], line: 0xB8975A)
        case .danger: glass([0xB73446, 0x8A1D31, 0x651226], line: 0xE9A08F)
        case .cool: glass([0x5C82D8, 0x3A5BB4, 0x27428C], line: 0xA9CCFF)
        case .quiet: Color.clear
        }
    }

    private func glass(_ colors: [UInt32], line: UInt32) -> some View {
        let fill = LinearGradient(stops: [.init(color: Color(hex: colors[0]), location: 0), .init(color: Color(hex: colors[1]), location: 0.55), .init(color: Color(hex: colors[2]), location: 1)],
                                  startPoint: .top, endPoint: .bottom)
        return ZStack {
            pill.fill(model.enabled ? AnyShapeStyle(fill) : AnyShapeStyle(Color(hex: 0x18265A)))
                .shadow(color: Color(hex: 0x020412, opacity: model.enabled && !model.pressed ? 0.6 : 0), radius: 5, y: 4)
            if model.pressed { pill.fill(Color(hex: 0x020412, opacity: 0.28)) }
            pill.inset(by: 0.5).stroke(Color(hex: model.enabled ? line : 0x6D6048), lineWidth: 1)
            pill.inset(by: 1.5).stroke(Color(hex: ObservatoryStyle.night), lineWidth: 1)
            pill.inset(by: 2.5).stroke(LinearGradient(colors: [.white.opacity(model.enabled ? 0.3 : 0.08), .white.opacity(0)], startPoint: .top, endPoint: .center), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}

/// A thin line icon.
struct ObservatoryIcon: View {
    let symbol: String
    var size: CGFloat = 25

    /// Observatory's own drawings of the app's symbols; any other symbol shows in outline.
    private static let own = ["person.2.fill": "friends", "gearshape.fill": "settings-menu", "chevron.left": "back", "xmark": "close", "magnifyingglass": "search", "plus": "plus",
                              "house.fill": "home", "rectangle.stack.fill": "decks", "person.3.fill": "play", "trophy.fill": "ranked", "person.fill": "profile", "checkmark": "check"]

    var body: some View {
        if let name = Self.own[symbol] {
            Image("observatory-" + name).resizable().frame(width: size, height: size)
        } else {
            let line = symbol.replacingOccurrences(of: ".fill", with: "")
            Image(systemName: UIImage(systemName: line) == nil ? symbol : line).font(.system(size: size * 0.78, weight: .regular))
        }
    }
}

struct ObservatoryIconFace: View {
    let symbol: String
    let lit: Bool

    var body: some View {
        ObservatoryIcon(symbol: symbol)
            .foregroundStyle(lit ? ObservatoryStyle.lit : ObservatoryStyle.title)
            .frame(width: 40, height: 40)
            // It may stand on art or on the dome's brass.
            .background { RadialGradient(colors: [ObservatoryStyle.page.opacity(0.7), ObservatoryStyle.page.opacity(0)], center: .center, startRadius: 8, endRadius: 24).frame(width: 48, height: 48) }
    }
}

// MARK: Words

struct ObservatoryTitle: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Text(text).font(ObservatoryStyle.titleFont(size * 1.04)).foregroundStyle(ObservatoryStyle.title)
            .lineLimit(1).minimumScaleFactor(0.5)
            .shadow(color: ObservatoryStyle.shade.opacity(0.9), radius: 3, y: 1)
    }
}

/// A choice is a station: the traveller stands under the word that is chosen, a small dot under each of the others.
struct ObservatoryWord: View {
    let title: String
    let on: Bool
    let size: CGFloat

    var body: some View {
        Text(title).font(ObservatoryStyle.titleFont(size)).monospacedDigit()
            .foregroundStyle(on ? ObservatoryStyle.lit : ObservatoryStyle.rest)
            .lineLimit(1).minimumScaleFactor(min(1, 13 / size))
            .padding(.vertical, 6)
            .overlay(alignment: .bottom) {
                ZStack {
                    Circle().fill(Color(hex: 0x101B48)).overlay(Circle().inset(by: 0.6).stroke(ObservatoryStyle.wire, lineWidth: 1.2)).frame(width: 6, height: 6).opacity(on ? 0 : 0.8)
                    ObservatoryTraveller(size: 12).opacity(on ? 1 : 0)
                }
                .frame(width: 12, height: 12).offset(y: 6)
            }
    }
}

// MARK: Controls

struct ObservatorySwitch: View {
    let isOn: Bool
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        let track = Capsule(style: .circular)
        return ZStack {
            track.fill(LinearGradient(colors: isOn ? [Color(hex: 0x7A5A24), Color(hex: 0xC79A50)] : [Color(hex: 0x0A1336), Color(hex: 0x111C4A)], startPoint: .leading, endPoint: .trailing))
            track.inset(by: 0.6).stroke(isOn ? Color(hex: 0xFFE3A3) : Color(hex: 0x8D9ACB), lineWidth: 1.2)
        }
        .frame(width: 50, height: 28)
        .overlay(alignment: isOn ? .trailing : .leading) { ObservatoryTraveller(size: 26, on: isOn).padding(.horizontal, 1) }
        .frame(width: 50, height: 30)
        .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.8), value: isOn)
    }
}

struct ObservatorySlider: View {
    let fraction: CGFloat

    var body: some View { ObservatoryWire(share: fraction, traveller: 26, rise: 5).frame(height: 32) }
}

struct ObservatoryBar: View {
    let share: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let share = min(1, max(0, share.isFinite ? share : 0))
            Capsule(style: .circular).fill(ObservatoryStyle.casing).overlay(Capsule(style: .circular).inset(by: 1.5).fill(ObservatoryStyle.wire.opacity(0.75)))
                .overlay(alignment: .leading) { Capsule(style: .circular).fill(tint).frame(width: share > 0 ? max(6, proxy.size.width * share) : 0) }
        }
        .frame(height: 6)
    }
}

// MARK: Decks

struct ObservatoryDeckTile: View {
    let model: LookDeckTileModel

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, large = size.width > 200, corner: CGFloat = large ? 9 : 7
            let shape = RoundedRectangle(cornerRadius: corner, style: .continuous), foot = Color(hex: 0x060C28)
            ArenaArt(name: model.commander ?? "", colors: model.colors, variant: large ? .inspection : .board, focus: large && !model.chosen ? 0.22 : 0.15, art: model.art)
                .frame(width: size.width, height: size.height)
                .overlay {
                    // On a low tile a name of two lines reaches the tag, so the shade does not let up between them.
                    let low = large && size.height < 160
                    LinearGradient(stops: [.init(color: foot.opacity(model.tag == nil ? 0 : 0.78), location: 0), .init(color: foot.opacity(low ? 0.3 : 0), location: low ? 0.24 : 0.36),
                                           .init(color: foot.opacity(0.76), location: low ? 0.42 : 0.56), .init(color: foot.opacity(0.95), location: 1)], startPoint: .top, endPoint: .bottom)
                }
                .overlay(alignment: .bottom) { if large { wide.padding(.horizontal, 14).padding(.bottom, 12) } else { small(size.width) } }
                .overlay(alignment: .topLeading) {
                    if let tag = model.tag {
                        Text(tag).font(ObservatoryStyle.label(large ? 14 : 13, .bold)).foregroundStyle(ObservatoryStyle.lit).lineLimit(1).minimumScaleFactor(0.8)
                            .shadow(color: ObservatoryStyle.shade, radius: 2, y: 1).padding(large ? 12 : size.width * 0.06).padding(.trailing, model.chosen ? 18 : 0)
                    }
                }
                .clipShape(shape)
                .overlay { if !model.chosen { shape.strokeBorder(ObservatoryStyle.brass.opacity(0.7), lineWidth: 1) } }
                .overlay {
                    if model.chosen {
                        RoundedRectangle(cornerRadius: corner + 1, style: .continuous).strokeBorder(Color(hex: 0x5D4115), lineWidth: 1).padding(-1)
                        RoundedRectangle(cornerRadius: corner + 3.5, style: .continuous).strokeBorder(Color(hex: 0xFFE09A), lineWidth: 2.5).padding(-3.5)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if model.chosen {
                        ObservatoryTraveller(size: 24)
                            .overlay { Image("observatory-check").resizable().foregroundStyle(Color(hex: 0x131A45)).frame(width: 15, height: 15) }
                            .offset(x: 6, y: -6)
                    }
                }
                .background { if model.chosen { ModernHalo(corner: corner, blur: 14, spread: 3, color: ObservatoryStyle.glow.opacity(0.5)) } }
        }
    }

    /// In a grid: the name, and its colours under it.
    private func small(_ width: CGFloat) -> some View {
        let size = max(13, width * 0.125), name = ObservatoryStyle.fitted(model.name, size: size, width: width * 0.9)
        return VStack(alignment: .leading, spacing: width * 0.045) {
            Text(name.text).font(name.font).foregroundStyle(.white)
                .lineLimit(2).minimumScaleFactor(min(1, 13 / name.size)).multilineTextAlignment(.leading).accessibilityLabel(model.name)
                .shadow(color: ObservatoryStyle.shade, radius: 2, y: 1)
            ArenaPips(colors: model.colors, size: max(14, width * 0.125))
        }
        .padding([.leading, .vertical], width * 0.07).padding(.trailing, width * 0.03).frame(width: width, alignment: .leading)
    }

    /// On the Decks page, with its record and its bracket.
    private var wide: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(model.name).font(ObservatoryStyle.titleFont(model.chosen ? 26 : 21)).foregroundStyle(ObservatoryStyle.title)
                    .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                if let detail = model.detail {
                    Text(detail).font(ObservatoryStyle.label(14, .semibold)).foregroundStyle(ObservatoryStyle.mist).lineLimit(1).minimumScaleFactor(13 / 14)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 6) {
                ArenaPips(colors: model.colors, size: 18)
                if let bracket = model.bracket { Text("\(bracket.rawValue) \(bracket.name)").font(ObservatoryStyle.label(14, .bold)).foregroundStyle(ObservatoryStyle.lit).lineLimit(1) }
            }
            .fixedSize()
        }
        .shadow(color: ObservatoryStyle.shade, radius: 3, y: 1)
    }
}

// MARK: The head and the foot of a page

struct ObservatoryHeader: View {
    let model: LookHeaderModel

    var body: some View {
        HStack(spacing: 2) {
            if model.home {
                LookHeaderButton(role: .profile, model: model) {
                    // Your rank stands beside Play; here it is only spoken.
                    Text(model.name).font(ObservatoryStyle.titleFont(24)).foregroundStyle(ObservatoryStyle.title).lineLimit(1).minimumScaleFactor(0.6)
                        .shadow(color: ObservatoryStyle.shade.opacity(0.95), radius: 3, y: 1)
                        .accessibilityLabel([model.name, model.rankTitle ?? model.rank?.title].compactMap { $0 }.joined(separator: ", "))
                }
            } else {
                ObservatoryTitle(text: model.title, size: 31).accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            LookHeaderButton(role: .friends, model: model) {
                ObservatoryIconFace(symbol: "person.2.fill", lit: model.lit == "menu.friends")
                    .overlay(alignment: .topTrailing) {
                        if model.friendsOnline > 0 {
                            // An emerald moon: so many friends are here.
                            Text("\(model.friendsOnline)").font(ObservatoryStyle.font(.number, size: 14)).monospacedDigit().foregroundStyle(.white).shadow(color: Color(hex: 0x02200C), radius: 1, y: 0.5)
                                .padding(.horizontal, 5).frame(minWidth: 21, minHeight: 21)
                                .background {
                                    let moon = Capsule(style: .circular)
                                    moon.fill(RadialGradient(colors: [Color(hex: 0x4FD07E), Color(hex: 0x12703A), Color(hex: 0x063D1D)], center: UnitPoint(x: 0.35, y: 0.25), startRadius: 0, endRadius: 19))
                                        .overlay(moon.inset(by: 0.6).stroke(ObservatoryMetal.rim, lineWidth: 1.3))
                                        .shadow(color: Color(hex: 0x3BE07A, opacity: 0.55), radius: 4)
                                }
                                .offset(x: 5, y: -3)
                        }
                    }
                    // Something new waits: the traveller, at the icon's foot, clear of the count.
                    .overlay(alignment: .bottomTrailing) { if model.unread { ObservatoryTraveller(size: 11).offset(x: -1, y: -3) } }
            }
            LookHeaderButton(role: .settings, model: model) { ObservatoryIconFace(symbol: "gearshape.fill", lit: model.lit == "menu.settings") }
        }
        .padding(.leading, 20).padding(.trailing, 12)
        .frame(height: ArenaMenuStyle.barHeight)
        .background(alignment: .top) { if !model.home { ObservatoryDome() } }
    }
}

/// The page's own sky once more, behind the head: a page that scrolls goes up behind it, not through the title.
private struct ObservatoryDome: View {
    var body: some View {
        GeometryReader { proxy in
            Image("observatory-sky").resizable().frame(width: proxy.size.width, height: proxy.size.width * 844 / 390)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top).clipped()
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.86), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        }
        .ignoresSafeArea(edges: [.top, .horizontal]).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The pages are five stations on the horizon; the traveller stands over the open one.
struct ObservatoryTabBar: View {
    let selected: ArenaMenuTab?
    let select: (ArenaMenuTab) -> Void
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width, column = width * 0.196
            HStack(spacing: 0) {
                ForEach(LookTabBar.tabs) { tab in
                    let on = tab == selected
                    LookTab(tab: tab, lit: on, select: select) {
                        VStack(spacing: 1) {
                            ObservatoryIcon(symbol: tab.symbol, size: on ? 25 : 24)
                            if on { Text(tab.title).font(ObservatoryStyle.label(13, .bold)).lineLimit(1).minimumScaleFactor(0.8) }
                        }
                        .foregroundStyle(on ? ObservatoryStyle.lit : ObservatoryStyle.closed)
                        .padding(.top, 12)
                        .frame(width: column, height: ArenaBottomBar.height)
                    }
                }
            }
            .frame(width: width, height: ArenaBottomBar.height)
            .overlay(alignment: .topLeading) {
                if let index = selected.flatMap({ LookTabBar.tabs.firstIndex(of: $0) }) {
                    let x = width / 2 + CGFloat(index - 2) * column
                    ObservatoryTraveller(size: 14).position(x: x, y: ObservatoryHorizon.height(x, width: width)).allowsHitTesting(false)
                        .animation(reduceMotion ? nil : ObservatoryStyle.travel, value: index)
                }
            }
        }
        .frame(height: ArenaBottomBar.height)
        .background {
            ZStack {
                ObservatoryHorizon(closed: true).fill(LinearGradient(colors: [Color(hex: 0x0B1540, opacity: 0.94), ObservatoryStyle.page], startPoint: .top, endPoint: .bottom))
                ObservatoryHorizon(closed: false).stroke(ObservatoryStyle.casing, lineWidth: 3)
                ObservatoryHorizon(closed: false).stroke(ObservatoryStyle.wire, lineWidth: 1.6)
            }
            .ignoresSafeArea(edges: [.bottom, .horizontal]).allowsHitTesting(false)
        }
    }
}

/// A line that falls away to both sides, as the edge of a round table does; closed, everything under it.
struct ObservatoryHorizon: Shape {
    let closed: Bool

    static func height(_ x: CGFloat, width: CGFloat) -> CGFloat { 4 + 7.3 * pow((x / max(width, 1) - 0.5) * 2, 2) }

    func path(in rect: CGRect) -> Path {
        let edge = Self.height(0, width: rect.width), top = Self.height(rect.width / 2, width: rect.width)
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + edge))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + edge), control: CGPoint(x: rect.midX, y: rect.minY + 2 * top - edge))
            guard closed else { return }
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}
