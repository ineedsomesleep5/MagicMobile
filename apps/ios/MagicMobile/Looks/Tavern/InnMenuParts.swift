import SwiftUI
import UIKit

/// What stands behind a page: the inn's oak wall under a carved beam, its planks in low light for a draft, one dark hide for sheets. Upright,
/// Home paints its own room.
struct InnGround: View {
    let page: LookPage
    @Environment(\.verticalSizeClass) private var tall

    var body: some View {
        GeometryReader { proxy in
            // A phone on its side, a page's narrow half included.
            let w = proxy.size.width, wide = w > proxy.size.height, onSide = tall == .compact || wide
            ZStack(alignment: .top) {
                InnStyle.night
                switch page {
                case .home where !onSide: Color.clear
                case .draft:
                    // The counter's planks in low light, so cards and packs are the brightest things on it.
                    wall(CGSize(width: proxy.size.width, height: proxy.size.height + 120)).overlay(InnStyle.night.opacity(0.42)).offset(y: -120)
                case .sheet, .choice:
                    // One dark hide, its upper edge catching the light.
                    InnHide(color: Color(hex: 0x57301F)).overlay { LinearGradient(colors: [InnStyle.night.opacity(0.1), InnStyle.night.opacity(0.62)], startPoint: .top, endPoint: .bottom) }
                // On its side these are planks alone: the beam would stand behind the menu's bar or cross the page's first row.
                case .home, .decks, .tables, .ranked, .profile: wall(proxy.size, lift: onSide ? w * 0.15 : 0)
                // There the beam's own rail stands behind the strip under the page's name (`InnPanelHead`), never as a second one under it.
                case .settings where tall == .compact && wide: wall(proxy.size, lift: max(0, w * 49 / 390 - 62))
                default: wall(proxy.size)
                }
            }
        }
    }

    /// The beam hides behind the status bar; a phone without a notch has less room for it.
    private func wall(_ size: CGSize, lift more: CGFloat = 0) -> some View {
        let lift = more > 0 ? more : size.height < 740 ? 28 : 0
        return Image("inn-wall").resizable()
            .frame(width: size.width, height: max(size.width * 844 / 390, size.height + lift))
            .offset(y: -lift)
            .frame(width: size.width, height: size.height, alignment: .top).clipped()
    }
}

// MARK: Buttons

/// Ember for the call to action, stitched leather for the other choice, red hide to delete, blue-green to befriend; quiet ones are
/// words over a thread of ember.
struct InnMenuButton: View {
    let model: LookMenuButtonModel
    let label: AnyView
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        label
            .font(model.font)
            .foregroundStyle(words)
            .shadow(color: model.kind == .primary && model.enabled ? Color(hex: 0x601400, opacity: 0.9) : Color(hex: InnStyle.shade), radius: 0.75, y: 1.25)
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, model.pad).padding(.vertical, model.fills ? 0 : model.inset)
            .frame(maxWidth: model.fills ? .infinity : nil, maxHeight: model.fills ? .infinity : nil)
            .background { GeometryReader { ground($0.size.height) }.padding(.vertical, model.fills ? model.inset : 0).allowsHitTesting(false) }
            .offset(y: model.pressed && !reduceMotion ? 2 : 0)
            .animation(reduceMotion ? nil : model.pressed ? InnStyle.press : InnStyle.release, value: model.pressed)
    }

    private var words: Color {
        guard model.enabled else { return Color(hex: model.kind == .primary ? 0xD9BFA4 : 0xBBA283) }
        return switch model.kind {
        case .primary: Color(hex: 0xFFF7E4)
        case .danger: Color(hex: 0xFFE9DC)
        case .cool: Color(hex: 0xE4F2EC)
        case .secondary: Color(hex: 0xFFF1D6)
        case .quiet: InnStyle.title
        }
    }

    @ViewBuilder private func ground(_ height: CGFloat) -> some View {
        ZStack {
            switch model.kind {
            case .primary: ember(height)
            case .secondary: hide([0x6A4128, 0x47281A, 0x2E170E], rim: InnStyle.brass, height)
            case .danger: hide([0xB23A34, 0x84201F, 0x561011], rim: InnStyle.brass, height)
            case .cool:
                hide([0x2A8088, 0x15565F, 0x0A3E48], rim: LinearGradient(colors: [Color(hex: 0xE4F2EC), Color(hex: 0x7E8A80)], startPoint: .top, endPoint: .bottom), height)
            case .quiet:
                Capsule().fill(InnStyle.emberLine.opacity(model.enabled ? 1 : 0.35)).frame(height: 2.5).padding(.horizontal, model.pad)
                    .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, min(6, height * 0.12))
            }
            if model.pressed, model.kind != .quiet { InnPlaque().fill(.black.opacity(0.18)) }
        }
    }

    private func ember(_ height: CGFloat) -> some View {
        let on = model.enabled
        return ZStack {
            if on, !model.pressed, height > 40 {
                InnLight(outline: .land(corner: 9), size: CGSize(width: 200, height: 60), kind: .glow(blur: 18), color: Color(hex: 0xFF681C, opacity: 0.42), stretch: true)
            }
            InnPlaque().stroke(Color(hex: 0x2A0C04), style: StrokeStyle(lineWidth: height > 40 ? 5 : 3.5, lineJoin: .round))
                .shadow(color: .black.opacity(model.pressed ? 0.3 : 0.55), radius: model.pressed ? 1.5 : 4, y: model.pressed ? 1 : 4)
            InnPlaque().fill(on ? InnStyle.fire(large: height >= 56) : InnStyle.fireOff)
            if on {
                InnPlaque().fill(EllipticalGradient(stops: [.init(color: Color(hex: height >= 56 ? 0xFFC04E : 0xF08A2C), location: 0), .init(color: Color(hex: 0xFF8A28, opacity: height >= 56 ? 0.6 : 0.3), location: 0.45),
                                                            .init(color: Color(hex: 0xFF8A28, opacity: 0), location: 1)],
                                                    center: UnitPoint(x: 0.5, y: 1.1), startRadiusFraction: 0, endRadiusFraction: 0.62))
            }
            InnPlaque().stroke(LinearGradient(stops: [.init(color: Color(hex: 0xFFE2A8, opacity: on ? 1 : 0.3), location: 0), .init(color: Color(hex: 0xFFB060, opacity: 0.25), location: 0.3),
                                                      .init(color: Color(hex: 0x7A1A00, opacity: 0.7), location: 1)], startPoint: .top, endPoint: .bottom), lineWidth: 1.75)
                .padding(1.5)
        }
    }

    private func hide(_ colors: [UInt32], rim: LinearGradient, _ height: CGFloat) -> some View {
        let on = model.enabled, large = height > 40
        return ZStack {
            InnPlaque().stroke(InnStyle.outline, style: StrokeStyle(lineWidth: large ? 5 : 3.5, lineJoin: .round))
                .shadow(color: .black.opacity(model.pressed ? 0.3 : 0.5), radius: model.pressed ? 1.5 : 3.5, y: model.pressed ? 1 : 3)
            InnPlaque().fill(LinearGradient(colors: colors.map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom))
            if !on { InnPlaque().fill(.black.opacity(0.4)) }
            InnPlaque().stroke(rim, lineWidth: large ? 2 : 1.5).opacity(on ? 1 : 0.4)
            if large {
                InnPlaque().stroke(Color(hex: 0xF0CD8C, opacity: on ? 0.5 : 0.2), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [3.4, 2.8])).padding(4.5)
            }
        }
    }
}

/// The look's own line icons for the app's symbols; any other symbol shows in outline.
struct InnIcon: View {
    let symbol: String
    var size: CGFloat = 25

    private static let own = ["person.2.fill": "inn-friends", "gearshape.fill": "inn-sliders", "chevron.left": "inn-back", "xmark": "inn-close", "magnifyingglass": "inn-search",
                              "plus": "inn-plus", "house.fill": "inn-home", "rectangle.stack.fill": "inn-decks", "person.3.fill": "inn-tables", "trophy.fill": "inn-ranked",
                              "person.fill": "inn-profile"]

    var body: some View {
        if let name = Self.own[symbol] {
            Image(name).resizable().frame(width: size, height: size)
        } else {
            Image(sign: LookGlyph.line(symbol)).font(.system(size: size * 0.8, weight: .medium))
        }
    }
}

struct InnIconFace: View {
    let symbol: String
    let lit: Bool

    var body: some View {
        InnIcon(symbol: symbol).foregroundStyle(lit ? InnStyle.notice : InnStyle.ink).innOnWood()
            .frame(width: 40, height: 40)
            .background { RadialGradient(colors: [InnStyle.night.opacity(0.6), InnStyle.night.opacity(0)], center: .center, startRadius: 6, endRadius: 23).frame(width: 46, height: 46) }
    }
}

// MARK: Words

struct InnTitle: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Text(text).font(InnStyle.font(.title, size)).foregroundStyle(Color(hex: 0xFFEFD2)).innOnWood()
            .lineLimit(1).minimumScaleFactor(0.5)
    }
}

struct InnWord: View {
    let title: String
    let on: Bool
    let size: CGFloat

    var body: some View {
        // Never cut: smaller where the room is short, then narrower.
        ViewThatFits(in: .horizontal) {
            word(InnStyle.label(size, .heavy))
            word(InnStyle.label(min(size, 13), .heavy))
            word(InnStyle.label(min(size, 13), .heavy).width(.condensed))
        }
            .foregroundStyle(on ? InnStyle.picked : Color(hex: 0xE3D0AE)).innOnWood()
            .padding(.vertical, 6)
            .overlay(alignment: .bottom) { Capsule().fill(InnStyle.emberLine).frame(height: 2.5).scaleEffect(x: on ? 1 : 0.4).opacity(on ? 1 : 0) }
    }

    private func word(_ font: Font) -> some View { Text(title).font(font).monospacedDigit().lineLimit(1).fixedSize() }
}

// MARK: Controls

/// A brass knob.
private struct InnKnob: View {
    var on = true

    var body: some View {
        Circle().fill(on ? InnStyle.brass : LinearGradient(colors: [Color(hex: 0xA38B74), Color(hex: 0x6B5443)], startPoint: .top, endPoint: .bottom))
            .overlay(Circle().strokeBorder(Color(hex: 0xFFF3D0, opacity: on ? 0.7 : 0.25), lineWidth: 0.75))
            .background(Circle().fill(InnStyle.outline).padding(-1.25))
    }
}

struct InnSwitch: View {
    let isOn: Bool
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        Capsule().fill(isOn ? InnStyle.fire(large: false) : LinearGradient(colors: [Color(hex: 0x0C0503), Color(hex: 0x24110A)], startPoint: .top, endPoint: .bottom))
            .overlay(Capsule().strokeBorder(Color(hex: isOn ? 0xE9B352 : 0xA8713A), lineWidth: 1.5))
            .overlay(alignment: isOn ? .trailing : .leading) { InnKnob(on: isOn).frame(width: 22, height: 22).padding(4) }
            .frame(width: 50, height: 30)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isOn)
    }
}

struct InnSlider: View {
    let fraction: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let middle = 8 + max(proxy.size.width - 16, 1) * min(1, max(0, fraction))
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0x0C0503)).overlay(Capsule().strokeBorder(Color(hex: 0xA8713A), lineWidth: 1)).frame(height: 8)
                Capsule().fill(LinearGradient(colors: [Color(hex: 0xFFB04E), Color(hex: 0xE8641A)], startPoint: .top, endPoint: .bottom)).frame(width: max(0, middle - 1), height: 5).padding(.leading, 1.5)
                InnKnob().frame(width: 25, height: 25).shadow(color: .black.opacity(0.6), radius: 2, y: 2).offset(x: middle - 12.5)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 32)
    }
}

struct InnBar: View {
    let share: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(Color(hex: 0x0C0503, opacity: 0.85)).overlay(Capsule().strokeBorder(Color(hex: 0xA8713A, opacity: 0.7), lineWidth: 0.75))
                .overlay(alignment: .leading) { Capsule().fill(tint).padding(1).frame(width: share > 0 ? max(6, proxy.size.width * min(1, share)) : 0) }
        }
        .frame(height: 6)
    }
}

// MARK: Decks

/// A deck as a small picture in a brass rim. The chosen one's rim is broad and bright, with a tick on its corner.
struct InnDeckTile: View {
    let model: LookDeckTileModel

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, wide = size.width > 200, shape = RoundedRectangle(cornerRadius: wide ? 11 : 9, style: .continuous)
            ArenaArt(name: model.commander ?? "", colors: model.colors, variant: wide ? .inspection : .board, focus: wide && !model.chosen ? 0.22 : 0.15, art: model.art)
                .frame(width: size.width, height: size.height)
                .overlay {
                    LinearGradient(stops: [.init(color: InnStyle.night.opacity(model.tag == nil ? 0 : 0.7), location: 0), .init(color: InnStyle.night.opacity(0), location: 0.34),
                                           .init(color: InnStyle.night.opacity(0.72), location: wide ? 0.62 : 0.56), .init(color: InnStyle.night.opacity(0.95), location: 1)], startPoint: .top, endPoint: .bottom)
                }
                .overlay(alignment: .bottom) { if wide { large.padding(.horizontal, 14).padding(.bottom, 11) } else { small(size.width) } }
                .overlay(alignment: .topLeading) {
                    if let tag = model.tag {
                        Text(tag).font(InnStyle.label(wide ? 14.5 : 13, .heavy)).foregroundStyle(InnStyle.picked).lineLimit(1).minimumScaleFactor(0.8).innOnWood()
                            .padding(wide ? 12 : size.width * 0.07)
                            .padding(.trailing, model.chosen ? 14 : 0)
                    }
                }
                .clipShape(shape)
                .overlay { shape.strokeBorder(InnStyle.brass, lineWidth: model.chosen ? 3.5 : 1.5).opacity(model.chosen ? 1 : 0.6) }
                .overlay { shape.inset(by: -0.75).strokeBorder(InnStyle.outline, lineWidth: 0.75) }
                .overlay(alignment: .topTrailing) { if model.chosen { tick(wide ? 30 : 24).offset(x: wide ? 7 : 5, y: wide ? -7 : -5) } }
                .background { InnLight(outline: .land(corner: 10), size: size, kind: .glow(blur: model.chosen ? 16 : 7), color: model.chosen ? InnStyle.hearth.opacity(0.6) : .black.opacity(0.5), stretch: true).offset(y: model.chosen ? 0 : 2) }
        }
    }

    private func tick(_ size: CGFloat) -> some View {
        Circle().fill(InnStyle.brass).background(Circle().fill(InnStyle.outline).padding(-1.5))
            .overlay { Image("inn-check").resizable().foregroundStyle(Color(hex: 0x3A1608)).padding(size * 0.2) }
            .frame(width: size, height: size)
    }

    private func small(_ width: CGFloat) -> some View {
        let size = max(13, width * 0.13)
        return VStack(alignment: .leading, spacing: width * 0.04) {
            Text(model.name).font(InnStyle.label(size, .heavy)).foregroundStyle(Color(hex: 0xFFF1D6))
                .lineLimit(3).minimumScaleFactor(min(1, 13 / size)).multilineTextAlignment(.leading).innOnWood()
            ArenaPips(colors: model.colors, size: max(14, width * 0.125))
        }
        .padding(width * 0.08).frame(width: width, alignment: .leading)
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 5) {
            VStack(alignment: .leading, spacing: 1) {
                Text(model.name).font(InnStyle.font(.title, model.chosen ? 24 : 20)).foregroundStyle(Color(hex: 0xFFF1D6))
                    .lineLimit(model.chosen ? 2 : 1).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                if let detail = model.detail { Text(detail).font(InnStyle.label(14.5, .semibold)).foregroundStyle(InnStyle.second).lineLimit(1).minimumScaleFactor(13 / 14.5) }
            }
            HStack(spacing: 10) {
                ArenaPips(colors: model.colors, size: 18)
                Spacer(minLength: 0)
                if let bracket = model.bracket { Text(bracket.title).font(InnStyle.label(15, .heavy)).foregroundStyle(InnStyle.picked).lineLimit(1).minimumScaleFactor(13 / 15) }
            }
        }
        .innOnWood()
    }
}

// MARK: The head and the foot of a page

struct InnHeader: View {
    let model: LookHeaderModel

    var body: some View {
        HStack(spacing: 2) {
            if model.home {
                LookHeaderButton(role: .profile, model: model) {
                    Text(model.name).font(InnStyle.font(.title, 19)).foregroundStyle(Color(hex: 0xFFEFD2)).lineLimit(1).minimumScaleFactor(0.7).innOnWood()
                        .accessibilityLabel([model.name, model.rankTitle ?? model.rank?.title].compactMap { $0 }.joined(separator: ", "))
                }
            } else {
                InnTitle(text: model.title, size: 29).accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            LookHeaderButton(role: .friends, model: model) {
                HStack(spacing: 0) {
                    InnIconFace(symbol: "person.2.fill", lit: model.lit == "menu.friends")
                        .overlay(alignment: .topTrailing) {
                            if model.unread { Circle().fill(InnStyle.notice).overlay(Circle().strokeBorder(InnStyle.outline, lineWidth: 1)).frame(width: 11, height: 11).offset(x: -5, y: 7) }
                        }
                    if model.friendsOnline > 0 {
                        Text("\(model.friendsOnline)").font(InnStyle.font(.title, 16)).foregroundStyle(Color(hex: 0x8FF0B4)).innOnWood().padding(.trailing, 6)
                    }
                }
            }
            LookHeaderButton(role: .settings, model: model) { InnIconFace(symbol: "gearshape.fill", lit: model.lit == "menu.settings") }
        }
        .padding(.leading, 18).padding(.trailing, 10)
        .frame(height: ArenaMenuStyle.barHeight)
    }
}

struct InnTabBar: View {
    let selected: ArenaMenuTab?
    let select: (ArenaMenuTab) -> Void
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(LookTabBar.tabs) { tab in
                let on = tab == selected
                LookTab(tab: tab, lit: on, select: select) {
                    HStack(spacing: 9) {
                        InnIcon(symbol: tab.symbol, size: on ? 27 : 26).foregroundStyle(on ? Color(hex: 0xFF8A3C) : Color(hex: 0xD9C4A0))
                        if on { Text(tab.title).font(InnStyle.label(17, .heavy)).foregroundStyle(Color(hex: 0xFFF1D6)).lineLimit(1).fixedSize() }
                    }
                    .padding(.horizontal, on ? 10 : 0)
                    .frame(maxWidth: on ? nil : .infinity)
                }
                // The open page takes the room its word needs; the others share the rest.
                .fixedSize(horizontal: on, vertical: false)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: ArenaBottomBar.height)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: selected)
        .background(alignment: .bottom) {
            LinearGradient(stops: [.init(color: InnStyle.night.opacity(0), location: 0), .init(color: InnStyle.night.opacity(0.94), location: 0.3), .init(color: InnStyle.night, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .padding(.top, -22).ignoresSafeArea(edges: [.bottom, .horizontal]).allowsHitTesting(false)
        }
    }
}
