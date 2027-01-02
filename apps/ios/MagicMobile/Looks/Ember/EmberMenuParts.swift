import SwiftUI
import UIKit

/// What stands behind a page: a town at night under the moon, or the two sides of a duel where a game begins.
struct EmberGround: View {
    let page: LookPage

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                Color(hex: EmberStyle.ink)
                EmberNight(size: proxy.size, tall: 1.04)
                switch page {
                case .home: shade([0.4, 0, 0, 0.9, 1], [0, 0.2, 0.5, 0.7, 1])
                case .play, .room: shade([0.7, 0.7, 0.86, 1], [0, 0.4, 0.55, 1])
                case .ranked: shade([0.53, 0, 0.4, 0.94, 1], [0, 0.24, 0.46, 0.6, 1])
                case .draft: shade([0.55, 0.1, 0.5, 0.9], [0, 0.3, 0.6, 1])
                default: shade([0.74, 0.66, 0.8, 0.9], [0, 0.3, 0.6, 1])
                }
            }
        }
    }

    private func shade(_ dark: [Double], _ places: [CGFloat]) -> some View {
        LinearGradient(stops: dark.indices.map { .init(color: Color(hex: EmberStyle.ink, opacity: dark[$0]), location: places[$0]) }, startPoint: .top, endPoint: .bottom)
    }
}

/// One of the two paintings (9 by 16) filling its page, `tall` times as high as it must be.
struct EmberNight: View {
    let size: CGSize
    var tall: CGFloat = 1
    var picture = "ember-night"
    /// Which part of the painting shows: 0 its head, 1 its foot.
    var band: CGFloat = 0

    var body: some View {
        let high = max(size.height, size.width * 16 / 9) * tall, wide = high * 9 / 16
        Image(picture).resizable().frame(width: wide, height: high).offset(x: (size.width - wide) / 2, y: (size.height - high) * band)
            .frame(width: size.width, height: size.height, alignment: .topLeading).clipped()
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Letters the system sets over a picture, with a dark edge: four small shadows, still.
private struct EmberEdge: ViewModifier {
    var width: CGFloat = 1.1
    func body(content: Content) -> some View {
        let ink = Color(hex: EmberStyle.ink)
        content.shadow(color: ink, radius: 0.4, x: width, y: width * 0.4).shadow(color: ink, radius: 0.4, x: -width, y: width * 0.4).shadow(color: ink, radius: 0.5, y: -width * 0.8).shadow(color: ink, radius: 0.6, y: width * 1.5)
    }
}
extension View { func emberEdge(_ width: CGFloat = 1.1) -> some View { modifier(EmberEdge(width: width)) } }

// MARK: Buttons

/// The yellow slab for the one main action, which fills its place; a small one among a list's rows is the cyan plate. Everything else is a
/// dark plate: magenta's edge, red to delete, cyan for a friend's; the quiet one is words over a line.
struct EmberMenuButton: View {
    let model: LookMenuButtonModel
    let label: AnyView
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.emberStill) private var still

    private var slab: Bool { model.kind == .primary && model.fills }
    /// The slab is the page's one large button: a lower one (a table's "Join") is a cyan plate.
    static let least: CGFloat = 46

    var body: some View {
        let face = face
            .offset(x: model.pressed && !reduceMotion ? (slab ? 4 : 1) : 0, y: model.pressed && !reduceMotion ? (slab ? 5 : 1.5) : 0)
            .background { GeometryReader { ground($0.size) }.padding(.vertical, model.fills ? model.inset : 0).allowsHitTesting(false) }
            .animation(reduceMotion ? nil : model.pressed ? EmberStyle.press : EmberStyle.release, value: model.pressed)
        if model.play, !still { face.emberFly(x: 450, at: 0.66) } else { face }
    }

    @ViewBuilder private var face: some View {
        let text = label.font(model.font).textCase(.uppercase).foregroundStyle(words).lineLimit(1).minimumScaleFactor(0.6)
        if slab {
            EmberSlabWords(pad: model.pad) { text; EmberArrow().fill(words).accessibilityHidden(true) }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            text.padding(.horizontal, model.pad).padding(.vertical, model.fills ? 0 : model.inset)
                .frame(maxWidth: model.fills ? .infinity : nil, maxHeight: model.fills ? .infinity : nil)
        }
    }

    private var words: Color {
        switch model.kind {
        case .primary: Color(hex: EmberStyle.ink, opacity: model.enabled ? 1 : 0.7)
        case .danger: Color(hex: model.enabled ? 0xFFE4EA : 0xA88C98)
        case .cool: Color(hex: model.enabled ? EmberStyle.frost : 0x7E9AA4)
        case .secondary: Color(hex: model.enabled ? EmberStyle.paper : 0x9488AC)
        case .quiet: Color(hex: model.enabled ? EmberStyle.cyan : 0x7E9AA4)
        }
    }

    @ViewBuilder private func ground(_ size: CGSize) -> some View {
        let slant = min(14, size.height * 0.2)
        switch model.kind {
        case .primary:
            if slab, size.height >= Self.least { EmberSlab(size: CGSize(width: size.width - EmberSlabWords.shadow.width, height: size.height - EmberSlabWords.shadow.height), pressed: model.pressed, enabled: model.enabled, sweeps: model.play) }
            else { EmberPlate(slant: slant, edge: EmberStyle.edge(true), fill: Color(hex: model.enabled ? EmberStyle.cyan : 0x4A7A88)).brightness(model.pressed ? -0.12 : 0) }
        case .secondary: EmberPlate(slant: slant, edge: Color(hex: model.enabled ? EmberStyle.magenta : 0x7A3058)).brightness(model.pressed ? 0.1 : 0)
        case .danger: EmberPlate(slant: slant, edge: Color(hex: 0xFF5A6A), fill: Color(hex: 0x7A0F2A)).opacity(model.enabled ? 1 : 0.6).brightness(model.pressed ? -0.08 : 0)
        case .cool: EmberPlate(slant: slant, edge: EmberStyle.edge(true)).opacity(model.enabled ? 1 : 0.6).brightness(model.pressed ? 0.1 : 0)
        case .quiet:
            EmberPlateShape(slant: 2).fill(Color(hex: EmberStyle.magenta)).frame(height: 2.5).padding(.horizontal, model.pad).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, min(6, size.height * 0.12)).opacity(model.enabled ? 1 : 0.35)
        }
    }
}

// MARK: Words

struct EmberTitle: View {
    let text: String
    let size: CGFloat
    var body: some View {
        EmberLine(text: text, size: size * 1.18, edge: 0.1).padding(.vertical, size * 0.16).rotationEffect(.degrees(-2), anchor: .leading)
    }
}

/// One word of a choice: a dark plate, all cyan once chosen.
struct EmberWord: View {
    let title: String
    let on: Bool
    let size: CGFloat

    var body: some View {
        EmberLine(text: title, size: max(size * 1.1, 17), fill: .plain(on ? EmberStyle.ink : EmberStyle.paper), edge: 0, align: .center)
            .padding(.horizontal, 12).frame(height: 32).background { EmberPlate(slant: 7, on: on) }.padding(.vertical, 3)
    }
}

// MARK: Controls

struct EmberSwitch: View {
    let isOn: Bool
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        EmberPlate(slant: 7, edge: isOn ? EmberStyle.edge(true) : Color(hex: 0x7A6AA0), fill: Color(hex: isOn ? 0x0E4A62 : EmberStyle.night))
            .overlay(alignment: isOn ? .trailing : .leading) {
                EmberPlateShape(slant: 5).fill(Color(hex: isOn ? EmberStyle.cyan : 0x9A8CBC)).frame(width: 24, height: 20).padding(.horizontal, 5)
            }
            .frame(width: 54, height: 30)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isOn)
    }
}

struct EmberSlider: View {
    let fraction: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let middle = 9 + max(proxy.size.width - 18, 1) * min(1, max(0, fraction))
            ZStack(alignment: .leading) {
                EmberPlateShape(slant: 3).fill(Color(hex: 0x2B1B4A)).frame(height: 11)
                EmberPlateShape(slant: 3).fill(EmberStyle.blend(EmberStyle.bar)).frame(width: max(8, middle), height: 11)
                EmberPlateShape(slant: 6).fill(.white).frame(width: 19, height: 27).background { EmberPlateShape(slant: 6).stroke(Color(hex: EmberStyle.ink), lineWidth: 5) }.offset(x: middle - 9.5)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 32)
    }
}

struct EmberBar: View {
    let share: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            EmberPlateShape(slant: 3.5).fill(Color(hex: 0x2B1B4A))
                .overlay(alignment: .leading) { EmberPlateShape(slant: 3.5).fill(EmberStyle.blend(EmberStyle.bar)).frame(width: share > 0 ? max(9, proxy.size.width * min(1, share)) : 0) }
        }
        .frame(height: 10)
    }
}

// MARK: Decks

/// A deck is a slanted picture wherever it stands: its commander's art, its name on the foot, its colours at the head.
struct EmberDeckTile: View {
    let model: LookDeckTileModel

    var body: some View {
        GeometryReader { proxy in EmberDeckPanel(model: model, size: CGSize(width: proxy.size.width - 6, height: proxy.size.height - 7)) }
    }
}

struct EmberDeckPanel: View {
    let model: LookDeckTileModel
    let size: CGSize

    var body: some View {
        EmberArtPanel(commander: model.commander, colors: model.colors, size: size, on: model.chosen, slant: size.width > 200 ? 14 : 11, art: model.art) {
            EmberPanelWords(title: model.name, size: size.width > 200 ? 30 : 22, room: size.width - (size.width > 200 ? 30 : 28))
                .overlay(alignment: .topLeading) { ArenaPips(colors: model.colors, size: size.width > 200 ? 22 : 15).padding(.leading, 16).padding(.top, model.tag == nil ? 8 : 19) }
                .overlay(alignment: .topTrailing) { if let tag = model.tag { EmberTag(text: tag).frame(maxWidth: size.width * 0.72, alignment: .trailing).offset(x: 4, y: -9) } }
        }
    }
}

/// "Playing", "New", a bracket: a small full plate with dark letters.
struct EmberTag: View {
    let text: String
    var color = EmberStyle.gold
    var size: CGFloat = 16

    var body: some View {
        EmberLine(text: text, size: size, fill: .plain(EmberStyle.ink), edge: 0, align: .center).padding(.horizontal, 9).frame(height: size * 1.45)
            .background { EmberPlate(slant: 5, edge: Color(hex: color), fill: Color(hex: color), line: 0.5) }
    }
}

// MARK: The head and the foot of a page

struct EmberHeader: View {
    let model: LookHeaderModel

    var body: some View {
        HStack(spacing: 8) {
            if model.home {
                LookHeaderButton(role: .profile, model: model) {
                    HStack(spacing: 7) {
                        if let rank = model.rank { RankEmblem(tier: rank.tier, size: 40).saturation(model.rankTitle == nil ? 1 : 0.1) }
                        VStack(alignment: .leading, spacing: 7) {
                            EmberLine(text: model.name, size: 21, edge: 0)
                            if let title = model.rankTitle ?? model.rank?.title { EmberLine(text: title, size: 16, face: .label, fill: .plain(EmberStyle.gold), edge: 0) }
                        }
                    }
                    .padding(.leading, model.rank == nil ? 16 : 11).padding(.trailing, 14).frame(height: 46).frame(minWidth: 120, maxWidth: 200, alignment: .leading)
                    .background { EmberPlate(slant: 8, edge: EmberStyle.edge(true)) }
                    .fixedSize(horizontal: model.name.count < 12, vertical: false)
                }
            } else {
                EmberTitle(text: model.title, size: 32).accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            LookHeaderButton(role: .friends, model: model) {
                EmberIconFace(symbol: "person.2.fill", lit: model.lit == "menu.friends", size: 44)
                    .overlay(alignment: .topTrailing) {
                        if model.friendsOnline > 0 || model.unread {
                            EmberTag(text: model.friendsOnline > 0 ? "\(model.friendsOnline)" : "!", color: model.unread ? EmberStyle.gold : EmberStyle.cyan, size: 15).offset(x: 8, y: -7)
                        }
                    }
            }
            LookHeaderButton(role: .settings, model: model) { EmberIconFace(symbol: "gearshape.fill", lit: model.lit == "menu.settings", size: 44) }
        }
        .padding(.leading, model.home ? 14 : 18).padding(.trailing, 12)
        .frame(height: ArenaMenuStyle.barHeight)
    }
}

/// The pages along the foot: ink under a slanted line of magenta and cyan, the open page a cyan plate that stands higher.
struct EmberTabBar: View {
    let selected: ArenaMenuTab?
    let select: (ArenaMenuTab) -> Void
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(LookTabBar.tabs) { tab in
                let on = tab == selected
                LookTab(tab: tab, lit: on, select: select) {
                    VStack(spacing: 7) {
                        EmberIcon(symbol: tab.symbol, size: 24, color: on ? EmberStyle.ink : EmberStyle.lilac, edged: false)
                        EmberLine(text: tab.title, size: on ? 17 : 15, face: on ? .title : .label, fill: .plain(on ? EmberStyle.ink : EmberStyle.lilac), edge: 0, align: .center)
                    }
                    .padding(.horizontal, on ? 8 : 2).padding(.top, on ? 0 : 7)
                    .frame(maxWidth: .infinity).frame(height: ArenaBottomBar.height)
                    .background { if on { EmberPlate(slant: 9, on: true, line: 1).padding(.top, -11).padding(.horizontal, 2) } }
                    .offset(y: on ? -3 : 0)
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(height: ArenaBottomBar.height)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.75), value: selected)
        .background {
            ZStack {
                Edge(drop: 0).fill(Color(hex: EmberStyle.ink))
                Edge(drop: 0, closed: false).stroke(Color(hex: EmberStyle.magenta), lineWidth: 3)
                Edge(drop: 4, closed: false).stroke(Color(hex: EmberStyle.cyan, opacity: 0.7), lineWidth: 1.2)
            }
            .padding(.top, -6).padding(.horizontal, -3).padding(.bottom, -60).ignoresSafeArea(edges: [.bottom, .horizontal]).allowsHitTesting(false)
        }
    }

    private struct Edge: Shape {
        let drop: CGFloat
        var closed = true
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.minY + 10 + drop)); path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + drop))
                if closed { path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY)); path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY)); path.closeSubpath() }
            }
        }
    }
}
