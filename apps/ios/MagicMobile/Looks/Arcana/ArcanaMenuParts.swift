import SwiftUI
import UIKit

// MARK: Behind every page

/// Ivory paper, lighter in the middle. On an upright Home the lilies climb along both sides; on every other page they grow from its foot and
/// thin out on the way up, so that lists stand on calm paper.
struct ArcanaGround: View {
    let page: LookPage

    var body: some View {
        ZStack(alignment: .top) {
            Color(hex: ArcanaStyle.paper)
            switch page {
            case .home:
                GeometryReader { proxy in
                    if proxy.size.width > proxy.size.height { lilies(proxy.size) } else { ArcanaGarden(width: proxy.size.width).offset(y: -22 * proxy.size.width / 390) }
                }
            case .decks, .play, .tables, .ranked, .profile, .draft, .room, .settings:
                RadialGradient(colors: [Color(hex: 0xFFFDF8), Color(hex: 0xFFFDF8, opacity: 0)], center: UnitPoint(x: 0.5, y: 0.36), startRadius: 0, endRadius: 420)
                GeometryReader { proxy in lilies(proxy.size) }
            case .sheet, .choice:
                Color.clear
            }
        }
    }

    private func lilies(_ size: CGSize) -> some View {
        let width = min(size.width, size.height), tall = width * 651 / 390
        // A page with the foot bar hides the lowest hundred points.
        let low: CGFloat = [.settings, .draft, .play, .room].contains(page) ? 0 : 76
        // These have lilies of their own at the top, and a long list below.
        let headed = page == .profile || page == .decks
        let garden = ArcanaGarden(width: width)
            .mask { LinearGradient(stops: [.init(color: .clear, location: headed ? 0.46 : 0.1), .init(color: .black.opacity(0.35), location: headed ? 0.62 : 0.5), .init(color: .black, location: 0.86)], startPoint: .top, endPoint: .bottom) }
        return Group {
            if size.width > width + 1 {
                // On its side the lilies keep to both edges: whole, they would end in the middle of the page.
                HStack(spacing: 0) {
                    garden.frame(width: width / 2, alignment: .leading).clipped()
                    Spacer(minLength: 0)
                    garden.frame(width: width / 2, alignment: .trailing).clipped()
                }
            } else { garden }
        }
        .frame(width: size.width).offset(y: size.height - tall - low).opacity(headed ? 0.42 : 0.55)
    }
}

/// The lilies along both sides of the paper, a little wider than the screen.
struct ArcanaGarden: View {
    let width: CGFloat

    var body: some View {
        Image("arcana-garden").resizable().interpolation(.high).frame(width: width * 434 / 390, height: width * 651 / 390).offset(x: -width * 22 / 390)
            .frame(width: width, alignment: .leading)
    }
}

// MARK: Buttons

struct ArcanaMenuButton: View {
    let model: LookMenuButtonModel
    let label: AnyView
    @Environment(\.displayScale) private var scale
    @Environment(\.magicReduceMotion) private var reduceMotion

    private var down: Bool { model.pressed && model.enabled }

    var body: some View {
        label
            .font(model.font)
            .foregroundStyle(words)
            // Pressed into the wax: one sharp edge, no blur.
            .shadow(color: main ? Color(hex: 0x8E1E0E) : .clear, radius: 0, y: 1)
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, model.pad).padding(.vertical, model.fills ? 0 : model.inset)
            .frame(maxWidth: model.fills ? .infinity : nil, maxHeight: model.fills ? .infinity : nil)
            .background { face.padding(.vertical, model.fills ? model.inset : 0).allowsHitTesting(false) }
            .scaleEffect(down && !reduceMotion ? 0.98 : 1).offset(y: down && !reduceMotion ? 1.5 : 0)
            .animation(reduceMotion ? nil : down ? ArcanaStyle.press : ArcanaStyle.release, value: down)
    }

    private var main: Bool { model.kind == .primary && model.enabled }

    private var words: Color {
        guard model.enabled else { return ArenaMenuStyle.text.opacity(0.5) }
        return switch model.kind {
        case .primary: Color(hex: ArcanaStyle.ivory)
        case .danger: ArenaMenuStyle.loss
        case .cool: Color(hex: ArcanaStyle.cloth)
        // Its own ink, also where another look's page shows it (LookReveal).
        case .secondary: LookSkin.night ? ArenaMenuStyle.text : ArcanaStyle.inkColor
        case .quiet: ArenaMenuStyle.text
        }
    }

    @ViewBuilder private var face: some View {
        switch model.kind {
        case .primary where model.enabled: painted { ArcanaArt.mainButton($0, down ? .pressed : .normal, paper: !LookSkin.night, scale: scale) }
        case .cool where model.enabled: silk
        // Over a dimmed table the other choice is the board's own second button.
        case .secondary where LookSkin.night: silk
        case .primary, .cool: line(ArenaMenuStyle.text.opacity(0.2), fill: Color(hex: LookSkin.night ? 0x1A2456 : 0xEFE6D6))
        case .secondary: line(ArcanaStyle.inkColor.opacity(model.enabled ? 1 : 0.35), fill: Color(hex: down ? 0xEFE4CF : 0xFFFDF8))
        case .danger: line(ArenaMenuStyle.loss.opacity(model.enabled ? 1 : 0.3), fill: Color(hex: LookSkin.night ? 0x2A1638 : down ? 0xF3DCCF : 0xFFFDF8))
        case .quiet: Color.clear
        }
    }

    private var silk: some View { painted { ArcanaArt.silkButton($0, !model.enabled ? .off : down ? .pressed : .normal, lit: false, paper: !LookSkin.night, scale: scale) } }

    private func line(_ color: Color, fill: Color) -> some View { Capsule(style: .circular).fill(fill).overlay(Capsule(style: .circular).strokeBorder(color, lineWidth: 1.25)) }

    private func painted(_ picture: @escaping (CGSize) -> UIImage) -> some View {
        GeometryReader { proxy in
            let size = CGSize(width: proxy.size.width.rounded(), height: (proxy.size.height * 2).rounded() / 2)
            if size.width > 8, size.height > 8 { Image(uiImage: picture(size)).padding(-ArcanaArt.buttonEdge).frame(width: proxy.size.width, height: proxy.size.height) }
        }
    }
}

/// Arcana's own drawings of the app's symbols; any other symbol shows in outline.
struct ArcanaIcon: View {
    let symbol: String
    var size: CGFloat = 24

    private static let own = ["person.2.fill": "friends", "gearshape.fill": "sliders", "chevron.left": "back", "xmark": "close", "magnifyingglass": "search", "plus": "plus", "checkmark": "check",
                              "house.fill": "home", "rectangle.stack.fill": "decks", "person.3.fill": "tables", "trophy.fill": "ranked", "person.fill": "profile", "swap": "swap"]

    var body: some View {
        if let name = Self.own[symbol] {
            Image("arcana-" + name).renderingMode(.template).resizable().frame(width: size, height: size)
        } else {
            Image(sign: LookGlyph.line(symbol)).font(.system(size: size * 0.76, weight: .medium))
        }
    }
}

/// An icon in ink; lit, it stands on a full moon. A breath of paper behind it can't be seen on a page and keeps it readable on art.
struct ArcanaIconFace: View {
    let symbol: String
    let lit: Bool
    @Environment(\.displayScale) private var scale

    var body: some View {
        ArcanaIcon(symbol: symbol)
            .foregroundStyle(lit ? ArcanaStyle.inkColor : ArenaMenuStyle.text)
            .frame(width: 40, height: 40)
            .background {
                if lit { Image(uiImage: ArcanaArt.disc(36, scale: scale)) } else {
                    RadialGradient(colors: [ArenaGlass.ground.opacity(0.8), ArenaGlass.ground.opacity(0)], center: .center, startRadius: 9, endRadius: 22).frame(width: 44, height: 44)
                }
            }
    }
}

// MARK: Words

struct ArcanaTitle: View {
    let text: String
    let size: CGFloat

    var body: some View {
        ArcanaStyle.words(text, .title, size).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.5).accessibilityLabel(text)
    }
}

/// A chosen word turns coral (gold at night) over a thread with a star on it; a chosen number is printed white on ink.
struct ArcanaWord: View {
    let title: String
    let on: Bool
    let size: CGFloat

    private var chosen: Color { LookSkin.night ? ArenaMenuStyle.gold : Color(hex: 0xB22D17) }

    var body: some View {
        if title.count == 1, title.first?.isNumber == true {
            Text(title).font(ArcanaStyle.font(.number, size)).foregroundStyle(on ? ArenaGlass.ground : ArenaMenuStyle.text)
                .frame(width: max(34, size * 1.75), height: max(34, size * 1.75))
                .background { if on { Circle().fill(ArenaMenuStyle.text) } else { Circle().strokeBorder(ArenaMenuStyle.text, lineWidth: 1.25) } }
        } else {
            ArcanaStyle.words(title, .word, size).foregroundStyle(on ? chosen : ArenaMenuStyle.dim).lineLimit(1).minimumScaleFactor(min(1, 13 / size))
                .accessibilityLabel(title)
                .padding(.vertical, 7)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(chosen).frame(height: 1.25).overlay { ArcanaStar().fill(chosen).frame(width: 11, height: 11) }
                        .padding(.bottom, 2).scaleEffect(x: on ? 1 : 0.3).opacity(on ? 1 : 0)
                }
        }
    }
}

// MARK: Controls

/// On, a full moon on ink; off, a dark one on paper.
struct ArcanaSwitch: View {
    let isOn: Bool
    @Environment(\.displayScale) private var scale
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        let night = LookSkin.night
        Capsule().fill(isOn ? Color(hex: night ? 0x2B3C86 : ArcanaStyle.ink) : night ? .clear : Color(hex: 0xEBE2D2))
            .overlay { Capsule().strokeBorder(isOn && night ? ArenaMenuStyle.gold : ArenaMenuStyle.text.opacity(night ? 0.7 : 1), lineWidth: 1.25) }
            .overlay(alignment: isOn ? .trailing : .leading) {
                Group {
                    if isOn { Image(uiImage: ArcanaArt.disc(22, scale: scale)) } else { Circle().fill(ArenaMenuStyle.text.opacity(night ? 0.7 : 1)).frame(width: 22, height: 22) }
                }
                .padding(4)
            }
            .frame(width: 50, height: 30)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: isOn)
    }
}

struct ArcanaSlider: View {
    let fraction: CGFloat
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { proxy in
            let middle = 8 + max(proxy.size.width - 16, 1) * min(1, max(0, fraction))
            ZStack(alignment: .leading) {
                Capsule().fill(ArenaMenuStyle.text.opacity(0.22)).frame(height: 4)
                Capsule().fill(Color(hex: 0xC79A3A)).frame(width: middle, height: 4)
                Image(uiImage: ArcanaArt.sun(38, scale: scale)).padding(-ArcanaArt.edge).frame(width: 38, height: 38).offset(x: middle - 19)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 32)
    }
}

struct ArcanaBar: View {
    let share: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(ArenaMenuStyle.text.opacity(0.16))
                .overlay(alignment: .leading) { Capsule().fill(tint).frame(width: share > 0 ? max(6, proxy.size.width * min(1, share)) : 0) }
        }
        .frame(height: 6)
    }
}

// MARK: Decks

/// A deck as a small tarot card: its commander under an arch in an ink mount, its name on a panel of paper. A chosen deck's panel turns
/// coral. A wide picture keeps its art whole and carries the words on its dark foot.
struct ArcanaDeckTile: View {
    let model: LookDeckTileModel
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { proxy in
            let size = CGSize(width: proxy.size.width.rounded(), height: proxy.size.height.rounded())
            if size.width > 40, size.height > 40 {
                Group { if size.width > 200 { wide(size) } else { small(size) } }
                    .overlay(alignment: .topLeading) { tag(size.width > 200) }
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
    }

    private func art(_ size: CGSize, _ mount: ArcanaArt.DeckMount, focus: CGFloat) -> some View {
        ZStack(alignment: .top) {
            let border = ArcanaArt.deckBorder
            ArenaArt(name: model.commander ?? "", colors: model.colors, variant: size.width > 200 ? .inspection : .board, focus: focus, art: model.art)
                .frame(width: size.width - 2 * border, height: size.height - 2 * border - (mount.panel > 0 ? mount.panel - 1 : 0)).padding(.top, border)
            Image(uiImage: ArcanaArt.deckMount(mount, size: size, scale: scale)).padding(-ArcanaArt.edge)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    private func small(_ size: CGSize) -> some View {
        let type = min(17, max(13, size.width * 0.115)), room = size.width - 22
        let one = ArcanaArt.width(model.name, .word, type) <= room, panel: CGFloat = one ? type + 11 : type * 2 + 11, pip = max(14, size.width * 0.12)
        return art(size, .init(panel: panel, shade: pip + 14, strength: 0.7, chosen: model.chosen), focus: 0.15)
            .overlay(alignment: .bottom) {
                VStack(spacing: 5) {
                    ArenaPips(colors: model.colors, size: pip)
                    Text(model.name).font(ArcanaArt.width(model.name, .word, 13) > room * 1.8 ? ArcanaStyle.font(.name, 14) : ArcanaStyle.wordFont(model.name, .word, type, room: room)).lineSpacing(-2)
                        .foregroundStyle(model.chosen ? Color(hex: ArcanaStyle.ivory) : ArcanaStyle.inkColor)
                        .lineLimit(one ? 1 : 2).minimumScaleFactor(min(1, 13 / type)).multilineTextAlignment(.center)
                        .frame(width: room, height: panel)
                }
                .padding(.bottom, ArcanaArt.deckBorder)
            }
    }

    private func wide(_ size: CGSize) -> some View {
        let foot: CGFloat = model.detail == nil ? 34 : 54
        return art(size, .init(panel: model.chosen ? foot : 0, shade: model.chosen ? 0 : foot + 42, strength: 0.95, chosen: model.chosen), focus: model.chosen ? 0.12 : 0.2)
            .overlay(alignment: .bottom) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        ArcanaStyle.words(model.name, .word, model.chosen ? 22 : 20).lineLimit(1).minimumScaleFactor(0.65).accessibilityLabel(model.name)
                        if let detail = model.detail { Text(detail).font(ArcanaStyle.font(.text, 14)).lineLimit(1).minimumScaleFactor(13 / 14).opacity(0.94) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 5) {
                        ArenaPips(colors: model.colors, size: 18)
                        if let bracket = model.bracket { Text("\(bracket.rawValue) \(bracket.name)").font(ArcanaStyle.font(.text, 14)).lineLimit(1) }
                    }
                    .fixedSize()
                }
                .foregroundStyle(Color(hex: ArcanaStyle.ivory))
                .shadow(color: Color(hex: model.chosen ? 0x6E0F05 : ArcanaStyle.night, opacity: 0.9), radius: 1.5, y: 1)
                .padding(.horizontal, 14).frame(height: foot).padding(.bottom, ArcanaArt.deckBorder)
            }
    }

    @ViewBuilder private func tag(_ wide: Bool) -> some View {
        if let tag = model.tag {
            Text(tag).font(ArcanaStyle.font(.text, wide ? 14 : 13)).foregroundStyle(ArcanaStyle.inkColor).lineLimit(1).minimumScaleFactor(0.9)
                .padding(.horizontal, 8).frame(height: wide ? 24 : 20)
                .background(Capsule().fill(LookSkin.arcana.goldFill)).padding(wide ? 9 : 5)
        }
    }
}

// MARK: The head and the foot of a page

struct ArcanaHeader: View {
    let model: LookHeaderModel

    var body: some View {
        HStack(spacing: 4) {
            if model.home {
                LookHeaderButton(role: .profile, model: model) {
                    // Your rank stands beside Play; here it is only spoken.
                    ArcanaTitle(text: model.name, size: 28).accessibilityLabel([model.name, model.rankTitle ?? model.rank?.title].compactMap { $0 }.joined(separator: ", "))
                }
            } else {
                ArcanaTitle(text: model.title, size: 30).accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            LookHeaderButton(role: .friends, model: model) {
                HStack(spacing: 1) {
                    ArcanaIconFace(symbol: "person.2.fill", lit: model.lit == "menu.friends")
                        .overlay(alignment: .topTrailing) { if model.unread { ArcanaStar().fill(Color(hex: 0xC63823)).frame(width: 15, height: 15).offset(x: -1, y: 3) } }
                    if model.friendsOnline > 0 { Text("\(model.friendsOnline)").font(ArcanaStyle.font(.number, 18)).foregroundStyle(ArenaMenuStyle.text).padding(.trailing, 4) }
                }
            }
            LookHeaderButton(role: .settings, model: model) { ArcanaIconFace(symbol: "gearshape.fill", lit: model.lit == "menu.settings") }
        }
        .padding(.leading, 20).padding(.trailing, 12)
        .frame(height: ArenaMenuStyle.barHeight)
        // What scrolls goes under the title, not through it.
        .background {
            if !model.home {
                LinearGradient(stops: [.init(color: ArenaGlass.ground, location: 0), .init(color: ArenaGlass.ground, location: 0.84), .init(color: ArenaGlass.ground.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                    .padding(.top, -120).padding(.bottom, -10).allowsHitTesting(false)
            }
        }
    }
}

/// The pages on the night at the foot, under a gold horizon. A full moon rises behind the open one.
struct ArcanaTabBar: View {
    let selected: ArenaMenuTab?
    let select: (ArenaMenuTab) -> Void
    @Environment(\.displayScale) private var scale
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(LookTabBar.tabs) { tab in
                let on = tab == selected
                LookTab(tab: tab, lit: on, select: select) {
                    VStack(spacing: 3) {
                        ArcanaIcon(symbol: tab.symbol, size: on ? 21 : 23).foregroundStyle(on ? ArcanaStyle.inkColor : Color(hex: ArcanaStyle.cloth)).frame(height: 30)
                        Text(tab.title).font(ArcanaStyle.font(.text, 14)).foregroundStyle(Color(hex: on ? ArcanaStyle.foilGlow : ArcanaStyle.cloth)).lineLimit(1).minimumScaleFactor(13 / 14)
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .background { moon }
        .padding(.horizontal, 6).padding(.top, 2)
        .frame(height: ArenaBottomBar.height)
        .background { horizon.padding(.top, -ArcanaHorizon.rise).ignoresSafeArea(edges: [.bottom, .horizontal]).allowsHitTesting(false) }
    }

    private var moon: some View {
        GeometryReader { proxy in
            if let index = LookTabBar.tabs.firstIndex(where: { $0 == selected }) {
                let step = proxy.size.width / CGFloat(LookTabBar.tabs.count)
                Image(uiImage: ArcanaArt.disc(30, scale: scale))
                    .background { RadialGradient(colors: [Color(hex: 0xFFD980, opacity: 0.5), Color(hex: 0xFFD980, opacity: 0)], center: .center, startRadius: 12, endRadius: 30).frame(width: 60, height: 60) }
                    .position(x: step * (CGFloat(index) + 0.5), y: (proxy.size.height - 47) / 2 + 15)
                    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8), value: index)
            }
        }
        .allowsHitTesting(false)
    }

    private var horizon: some View {
        ArcanaHorizon(closed: true).fill(Color(hex: ArcanaStyle.foot))
            .overlay { ArcanaHorizon(closed: false).stroke(Color(hex: ArcanaStyle.foil), lineWidth: 1.75) }
            .overlay { ArcanaHorizon(closed: false).stroke(Color(hex: ArcanaStyle.foil, opacity: 0.55), lineWidth: 0.75).offset(y: 4) }
    }
}

/// The line of the horizon, a gentle hill in the middle of the screen, and the night under it.
private struct ArcanaHorizon: Shape {
    static let rise: CGFloat = 11
    let closed: Bool

    func path(in rect: CGRect) -> Path {
        let low = rect.minY + Self.rise, top = rect.minY + 1, half = min(rect.width / 2, 220), middle = rect.midX
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: low))
            path.addLine(to: CGPoint(x: middle - half, y: low))
            path.addCurve(to: CGPoint(x: middle, y: top), control1: CGPoint(x: middle - half * 0.45, y: low), control2: CGPoint(x: middle - half * 0.42, y: top))
            path.addCurve(to: CGPoint(x: middle + half, y: low), control1: CGPoint(x: middle + half * 0.42, y: top), control2: CGPoint(x: middle + half * 0.45, y: low))
            path.addLine(to: CGPoint(x: rect.maxX, y: low))
            if closed {
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                path.closeSubpath()
            }
        }
    }
}
