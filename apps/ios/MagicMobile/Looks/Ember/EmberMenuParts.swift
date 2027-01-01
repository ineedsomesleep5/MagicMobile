import SwiftUI
import UIKit

/// What stands behind a page: the hall with its fire, the duelling circle where a game begins, and the night table under everything else.
struct EmberGround: View {
    let page: LookPage

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                Color(hex: 0x0E0812)
                switch page {
                case .home: Color.clear
                case .play, .room:
                    // The floor of the circle alone: its seam belongs to the stage at the page's head (`EmberStage`).
                    EmberRoom(size: proxy.size, picture: "ember-pit")
                    shade([1, 1, 0.5, 0.35, 0.85], [0, 0.56, 0.7, 0.84, 1])
                case .ranked, .draft:
                    EmberRoom(size: proxy.size, picture: "ember-pit")
                    shade([0.5, 0, 0.1, page == .ranked ? 0.9 : 0.72, 0.94], [0, 0.2, 0.42, 0.66, 1])
                default:
                    EmberRoom(size: proxy.size)
                    shade(page == .sheet || page == .choice || page == .settings ? [0.66, 0.5, 0.62, 0.84] : [0.58, 0.28, 0.34, 0.8], [0, 0.18, 0.75, 1])
                }
            }
        }
    }

    private func shade(_ dark: [Double], _ places: [CGFloat]) -> some View {
        LinearGradient(stops: dark.indices.map { .init(color: Color(hex: 0x0A0610, opacity: dark[$0]), location: places[$0]) }, startPoint: .top, endPoint: .bottom)
    }
}

/// Letters the system sets on a button or over a picture, with a dark edge: four small shadows, still.
private struct EmberEdge: ViewModifier {
    var width: CGFloat = 1.1
    func body(content: Content) -> some View {
        let ink = Color(hex: EmberStyle.ink)
        content.shadow(color: ink, radius: 0.4, x: width, y: width * 0.4).shadow(color: ink, radius: 0.4, x: -width, y: width * 0.4).shadow(color: ink, radius: 0.5, y: -width * 0.8).shadow(color: ink, radius: 0.6, y: width * 1.5)
    }
}
extension View { func emberEdge(_ width: CGFloat = 1.1) -> some View { modifier(EmberEdge(width: width)) } }

// MARK: Buttons

/// Orange for the one main action, dark brass for the other, red to delete, teal to befriend; the quiet one is words over a spark.
struct EmberMenuButton: View {
    let model: LookMenuButtonModel
    let label: AnyView
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.brandAmbientMotion) private var ambient

    var body: some View {
        label
            .font(model.font)
            .foregroundStyle(words)
            .emberEdge(model.play ? 2 : 1.2)
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, model.pad).padding(.vertical, model.fills ? 0 : model.inset)
            .frame(maxWidth: model.fills ? .infinity : nil, maxHeight: model.fills ? .infinity : nil)
            .background { GeometryReader { ground($0.size) }.padding(.vertical, model.fills ? model.inset : 0).allowsHitTesting(false) }
            .offset(y: model.pressed && !reduceMotion ? 2 : 0)
            .animation(reduceMotion ? nil : model.pressed ? EmberStyle.press : EmberStyle.release, value: model.pressed)
    }

    private var words: Color {
        guard model.enabled else { return Color(hex: 0xBFA79A) }
        return switch model.kind {
        case .primary: Color(hex: 0xFFF8E6)
        case .danger: Color(hex: 0xFFE4DC)
        case .cool: Color(hex: 0xE2F8FF)
        case .secondary: EmberStyle.text
        case .quiet: Color(hex: 0xFFD79A)
        }
    }

    @ViewBuilder private func ground(_ size: CGSize) -> some View {
        let cut = min(16, size.height * 0.24), foot: CGFloat = model.pressed ? 1 : size.height > 40 ? 4 : 2.5, rim = min(5.5, max(2.5, size.height * 0.07))
        ZStack {
            switch model.kind {
            case .primary:
                if model.enabled, size.height > 40, !model.pressed {
                    EmberGlow(outline: .plate(cut: cut), size: CGSize(width: size.width.rounded(), height: size.height.rounded()), kind: .glow(blur: model.play ? 24 : 15, spread: 2), color: Color(hex: 0xFF6A1E, opacity: 0.6)).offset(y: 3)
                }
                EmberPlate(cut: cut, rim: rim, fill: model.enabled ? EmberStyle.orangeFill : EmberStyle.blend([0x5E3C30, 0x3E241C, 0x28140E]), gloss: model.enabled ? 0.17 : 0, foot: foot)
                if model.play, model.enabled, !reduceMotion, ambient { ShineSweep().opacity(0.45).clipShape(EmberPlateShape(cut: cut, inset: rim)) }
            case .secondary: EmberPlate(cut: cut, rim: rim * 0.8, fill: EmberStyle.quietFill, gloss: 0.1, foot: foot).opacity(model.enabled ? 1 : 0.6)
            case .danger: EmberPlate(cut: cut, rim: rim * 0.8, fill: EmberStyle.blend([0xB83228, 0x84171A, 0x4A0A0E]), gloss: 0.1, foot: foot).opacity(model.enabled ? 1 : 0.6)
            case .cool: EmberPlate(cut: cut, rim: rim * 0.8, metal: EmberStyle.blend([0xE6F4F4, 0x8FB2B8, 0x2F4E58]), fill: EmberStyle.blend([0x2A8FA0, 0x125C6C, 0x08353F]), gloss: 0.12, foot: foot).opacity(model.enabled ? 1 : 0.6)
            case .quiet:
                EmberSpark().frame(height: 3).padding(.horizontal, model.pad).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, min(6, size.height * 0.12)).opacity(model.enabled ? 1 : 0.35)
            }
            if model.pressed, model.kind != .quiet { EmberPlateShape(cut: cut).fill(.black.opacity(0.18)) }
        }
        .frame(width: size.width, height: size.height)
    }
}

/// A short line of the seam's light.
struct EmberSpark: View {
    var body: some View {
        Capsule().fill(LinearGradient(colors: [Color(hex: 0xFF8A1E, opacity: 0.2), Color(hex: 0xFF9A2E), Color(hex: 0xFF4FA0), Color(hex: 0x3FC4FF), Color(hex: 0x3FC4FF, opacity: 0.2)], startPoint: .leading, endPoint: .trailing))
            .background(Capsule().fill(Color(hex: EmberStyle.ink)).padding(-1.2))
    }
}

// MARK: Words

struct EmberTitle: View {
    let text: String
    let size: CGFloat
    var body: some View { EmberLine(text: text, size: size * 1.06, fill: .plain(EmberStyle.paper), edge: 0.1).padding(.vertical, size * 0.16) }
}

struct EmberWord: View {
    let title: String
    let on: Bool
    let size: CGFloat

    var body: some View {
        EmberLine(text: title, size: max(size, 15), fill: .plain(on ? EmberStyle.paper : 0xC9AE94), edge: 0.1, align: .center)
            .padding(.top, 10).padding(.bottom, 11)
            .overlay(alignment: .bottom) { EmberSpark().frame(height: 3).scaleEffect(x: on ? 1 : 0.3).opacity(on ? 1 : 0) }
    }
}

// MARK: Controls

struct EmberSwitch: View {
    let isOn: Bool
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        Capsule().fill(isOn ? EmberStyle.orangeFill : EmberStyle.blend([0x0C060F, 0x241628]))
            .overlay(Capsule().strokeBorder(isOn ? EmberStyle.brassFill : EmberStyle.blend([0x8B93AE, 0x4B5068]), lineWidth: 2))
            .background(Capsule().fill(Color(hex: EmberStyle.ink)).padding(-1.2))
            .overlay(alignment: isOn ? .trailing : .leading) { knob.padding(4) }
            .frame(width: 50, height: 30)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isOn)
    }
    private var knob: some View {
        Circle().fill(isOn ? EmberStyle.brassFill : EmberStyle.blend([0xC9D2EC, 0x6A7090])).background(Circle().fill(Color(hex: EmberStyle.ink)).padding(-1.2)).frame(width: 22, height: 22)
    }
}

struct EmberSlider: View {
    let fraction: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let middle = 8 + max(proxy.size.width - 16, 1) * min(1, max(0, fraction))
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0x0C060F)).overlay(Capsule().strokeBorder(Color(hex: 0x6A7090), lineWidth: 1)).frame(height: 9)
                Capsule().fill(EmberStyle.orangeFill).frame(width: max(5, middle - 1), height: 6).padding(.leading, 1.5)
                Circle().fill(EmberStyle.brassFill).overlay(Circle().fill(Color(hex: 0x351B10)).padding(6)).background(Circle().fill(Color(hex: EmberStyle.ink)).padding(-1.4)).frame(width: 25, height: 25).offset(x: middle - 12.5)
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
            Capsule().fill(Color(hex: 0x0C060F)).overlay(Capsule().strokeBorder(Color(hex: 0x6A7090, opacity: 0.8), lineWidth: 1))
                .overlay(alignment: .leading) { Capsule().fill(LinearGradient(colors: [tint, Color(hex: 0xF0610F)], startPoint: .top, endPoint: .bottom)).padding(1.5).frame(width: share > 0 ? max(8, proxy.size.width * min(1, share)) : 0) }
        }
        .frame(height: 8)
    }
}

// MARK: Decks

/// A deck is a plate wherever it stands: its commander steps out of it, its name on the ribbon, its colours in the foot.
struct EmberDeckTile: View {
    let model: LookDeckTileModel

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, width = min(size.width * 0.95, size.height * 0.94 / 1.25)
            EmberDeckPlate(model: model, width: width)
                .frame(width: size.width, height: size.height, alignment: .bottom)
        }
    }
}

struct EmberDeckPlate: View {
    let model: LookDeckTileModel
    let width: CGFloat

    var body: some View {
        EmberPageTile(name: model.name, commander: model.commander, colors: model.colors, width: width, art: model.art, gold: model.chosen) {
            ArenaPips(colors: model.colors, size: max(13, width * 0.115))
        }
        .background {
            if model.chosen { EmberGlow(outline: .tile, size: CGSize(width: width.rounded(), height: (width * 1.25).rounded()), kind: .glow(blur: 26, spread: 5), color: Color(hex: 0xFFB23E, opacity: 0.85)) }
        }
        .overlay(alignment: .topTrailing) {
            if model.chosen { EmberCoin(fill: [0xFF8A4A, 0xB52F0A]).frame(width: 36, height: 36).overlay { EmberIcon(symbol: "checkmark", size: 17) }.offset(x: 4, y: width * 0.04) }
        }
        .overlay(alignment: .topLeading) {
            if let tag = model.tag {
                EmberLine(text: tag, size: 14, fill: .plain(0xFFE2A8), edge: 0.13).frame(maxWidth: width * 0.6, alignment: .leading).offset(x: width * 0.02, y: width * 0.045)
            }
        }
    }
}

// MARK: The head and the foot of a page

struct EmberHeader: View {
    let model: LookHeaderModel

    var body: some View {
        HStack(spacing: 6) {
            if model.home {
                LookHeaderButton(role: .profile, model: model) {
                    HStack(spacing: 8) {
                        if let rank = model.rank { RankEmblem(tier: rank.tier, size: 42).saturation(model.rankTitle == nil ? 1 : 0.1) }
                        VStack(alignment: .leading, spacing: 7) {
                            EmberLine(text: model.name, size: 19, edge: 0.12)
                            if let title = model.rankTitle ?? model.rank?.title { EmberLine(text: title, size: 15, face: .label, fill: .plain(0xFFD27A), edge: 0.12) }
                        }
                    }
                }
            } else {
                EmberTitle(text: model.title, size: 31).accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            LookHeaderButton(role: .friends, model: model) {
                EmberIconFace(symbol: "person.2.fill", lit: model.lit == "menu.friends", size: 41)
                    .overlay(alignment: .topTrailing) {
                        if model.friendsOnline > 0 || model.unread {
                            Text(model.friendsOnline > 0 ? "\(model.friendsOnline)" : " ").font(EmberStyle.font(.label, 14, .heavy)).foregroundStyle(.white)
                                .frame(minWidth: 19, minHeight: 19).background(Circle().fill(Color(hex: model.unread ? 0xE2480F : 0x1F9A58))).background(Circle().fill(Color(hex: EmberStyle.ink)).padding(-1.8)).offset(x: 6, y: -5)
                        }
                    }
            }
            LookHeaderButton(role: .settings, model: model) { EmberIconFace(symbol: "gearshape.fill", lit: model.lit == "menu.settings", size: 41) }
        }
        .padding(.leading, model.home ? 14 : 20).padding(.trailing, 12)
        .frame(height: ArenaMenuStyle.barHeight)
    }
}

/// The pages along the foot: one dark plate with a brass edge, the open page on a raised coin.
struct EmberTabBar: View {
    let selected: ArenaMenuTab?
    let select: (ArenaMenuTab) -> Void
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(LookTabBar.tabs) { tab in
                let on = tab == selected
                LookTab(tab: tab, lit: on, select: select) {
                    ZStack {
                        if on {
                            EmberCoin().frame(width: 54, height: 54).overlay { EmberIcon(symbol: tab.symbol, size: 27) }
                                .background { Circle().fill(RadialGradient(colors: [Color(hex: 0xFF7A2A, opacity: 0.55), Color(hex: 0xFF7A2A, opacity: 0)], center: .center, startRadius: 20, endRadius: 46)).frame(width: 92, height: 92) }
                                .offset(y: -18)
                            EmberLine(text: tab.title, size: 14, fill: .plain(0xFFE2A8), edge: 0.12, align: .center).offset(y: 18)
                        } else {
                            EmberIcon(symbol: tab.symbol, size: 24, color: 0xC9AE94)
                        }
                    }
                    .frame(maxWidth: .infinity).frame(height: ArenaBottomBar.height)
                }
            }
        }
        .padding(.horizontal, 6)
        .frame(height: ArenaBottomBar.height)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.75), value: selected)
        .background {
            let edge = Edge()
            edge.fill(EmberStyle.blend([0x2E1D33, 0x0B060D])).overlay { edge.stroke(EmberStyle.brassFill, lineWidth: 2.4) }
                .background { edge.stroke(Color(hex: EmberStyle.ink), lineWidth: 6) }
                .padding(.horizontal, -3).padding(.bottom, -60).ignoresSafeArea(edges: [.bottom, .horizontal]).allowsHitTesting(false)
        }
    }

    private struct Edge: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.addLines([CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.minY + 10), CGPoint(x: rect.minX + 20, y: rect.minY), CGPoint(x: rect.maxX - 20, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY + 10), CGPoint(x: rect.maxX, y: rect.maxY)])
                path.closeSubpath()
            }
        }
    }
}
