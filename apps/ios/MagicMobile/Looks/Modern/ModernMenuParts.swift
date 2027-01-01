import SwiftUI
import UIKit

/// What stands behind a page: near-black, with a breath of light where the page has a colour of its own.
struct ModernGround: View {
    let page: LookPage

    var body: some View {
        ZStack {
            ModernStyle.ground
            switch page {
            case .ranked: top(Color(hex: 0xF4C968), 0.13)
            case .draft, .room:
                LinearGradient(colors: [Color(hex: 0x7C97F0, opacity: 0.17), Color(hex: 0x7C97F0, opacity: 0.05), Color(hex: 0x78BE96, opacity: 0.09)], startPoint: .top, endPoint: .bottom)
            case .settings:
                // Nothing but type on the page: one sign, as large as the paper, hardly lighter than it.
                GeometryReader { proxy in
                    Text(verbatim: "&").font(ModernStyle.font(.serif(.bold), size: proxy.size.width * 1.5)).foregroundStyle(ModernStyle.ink.opacity(0.032)).fixedSize()
                        .position(x: proxy.size.width * 0.66, y: proxy.size.height * 0.7)
                }
                .clipped()
            case .sheet, .choice:
                // A page laid over another begins under its rule.
                GeometryReader { proxy in
                    LinearGradient(colors: [Color(hex: 0x1B2029), ModernStyle.ground], startPoint: .top, endPoint: .bottom).frame(height: 200)
                        .overlay(alignment: .top) { if proxy.frame(in: .global).minY > 1 { ModernRuleHead(heavy: 4) } }
                }
            default: Color.clear
            }
        }
    }

    private func top(_ color: Color, _ strength: Double) -> some View {
        EllipticalGradient(colors: [color.opacity(strength), color.opacity(0)], center: UnitPoint(x: 0.5, y: 0.14), startRadiusFraction: 0, endRadiusFraction: 0.62)
    }
}

// MARK: Buttons

struct ModernMenuButton: View {
    let model: LookMenuButtonModel
    let label: AnyView
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.brandAmbientMotion) private var ambient

    private var main: Bool { model.kind == .primary }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 5, style: .continuous) }

    var body: some View {
        label
            .font(model.font)
            .foregroundStyle(words)
            .shadow(color: main && model.enabled ? Color(hex: 0x5A1400, opacity: 0.8) : .black.opacity(0.5), radius: 1.5, y: 1)
            .lineLimit(1).minimumScaleFactor(0.75)
            .padding(.horizontal, model.pad).padding(.vertical, model.fills ? 0 : model.inset)
            .frame(maxWidth: model.fills ? .infinity : nil, maxHeight: model.fills ? .infinity : nil)
            .background { ground.padding(.vertical, model.fills ? model.inset : 0) }
            .scaleEffect(model.pressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : model.pressed ? ModernStyle.press : ModernStyle.release, value: model.pressed)
    }

    private var words: Color {
        guard model.enabled else { return Color(hex: main ? 0xD9B9A6 : 0x98948C) }
        return switch model.kind {
        case .primary: Color(hex: 0xFFF9F0)
        case .danger: Color(hex: 0xFF9A92)
        case .cool: Color(hex: 0xDCE4FF)
        case .secondary, .quiet: ModernStyle.ink
        }
    }

    @ViewBuilder private var ground: some View {
        ZStack {
            switch model.kind {
            case .primary where model.enabled:
                if model.fills, !model.pressed { ModernHalo(corner: 5, blur: model.play ? 22 : 15, color: Color(hex: 0xFF5414, opacity: 0.4)).offset(y: 5) }
                if let fire = ModernStyle.fire { Image(uiImage: fire).resizable().clipShape(shape) }
                if model.play, !reduceMotion, ambient { ShineSweep().opacity(0.5).clipShape(shape) }
                shape.strokeBorder(LinearGradient(colors: [Color(hex: 0xFFDCB4, opacity: 0.85), Color(hex: 0xFFDCB4, opacity: 0)], startPoint: .top, endPoint: .center), lineWidth: 0.75)
            case .primary:
                plate([0x43241A, 0x5A2A18], line: Color(hex: 0xFFA06E, opacity: 0.28))
            case .secondary:
                plate([0x262C36, 0x101319], line: ModernStyle.ink.opacity(model.enabled ? 0.34 : 0.16))
            case .danger:
                plate([0x3A1418, 0x1E0A0D], line: Color(hex: 0xFF8078, opacity: model.enabled ? 0.5 : 0.2))
            case .cool:
                plate([0x2C3A66, 0x182038], line: ModernStyle.blocker.opacity(model.enabled ? 0.55 : 0.2))
            case .quiet:
                Color.clear
            }
            if model.pressed, model.kind != .quiet { shape.fill(.black.opacity(0.18)) }
        }
        .allowsHitTesting(false)
    }

    private func plate(_ colors: [UInt32], line: Color) -> some View {
        shape.fill(LinearGradient(colors: colors.map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom)).overlay(shape.strokeBorder(line, lineWidth: 1))
    }
}

/// A thin line icon. On art it brings its own soft shade, which cannot be seen on the page's dark.
struct ModernIcon: View {
    let symbol: String
    var size: CGFloat = 24

    /// Modern's own drawings of the app's symbols; any other symbol shows in outline.
    private static let own = ["person.2.fill": "modern-friends", "gearshape.fill": "modern-sliders", "chevron.left": "modern-back", "xmark": "modern-close", "magnifyingglass": "modern-search",
                              "plus": "modern-plus", "house.fill": "modern-home", "rectangle.stack.fill": "modern-decks", "person.3.fill": "modern-tables", "trophy.fill": "modern-ranked",
                              "person.fill": "modern-profile"]

    var body: some View {
        if let name = Self.own[symbol] {
            Image(name).renderingMode(.template).resizable().frame(width: size, height: size)
        } else {
            let line = symbol.replacingOccurrences(of: ".fill", with: "")
            Image(systemName: UIImage(systemName: line) == nil ? symbol : line).font(.system(size: size * 0.8, weight: .regular))
        }
    }
}

struct ModernIconFace: View {
    let symbol: String
    let lit: Bool

    var body: some View {
        ModernIcon(symbol: symbol)
            .foregroundStyle(lit ? ArenaMenuStyle.gold : ModernStyle.ink)
            .frame(width: 40, height: 40)
            .background { RadialGradient(colors: [ModernStyle.ground.opacity(0.72), ModernStyle.ground.opacity(0)], center: .center, startRadius: 8, endRadius: 24).frame(width: 48, height: 48) }
    }
}

// MARK: Words

struct ModernTitle: View {
    let text: String
    let size: CGFloat

    var body: some View {
        let size = size * 1.13
        Text(text).font(ModernStyle.font(.serif(.heavy), size: size)).tracking(-0.03 * size)
            .foregroundStyle(ModernStyle.accentFill(0xF2DCAE))
            .lineLimit(1).minimumScaleFactor(0.5)
    }
}

struct ModernWord: View {
    let title: String
    let on: Bool
    let size: CGFloat

    var body: some View {
        ZStack {
            // Holds the room of the heavier letters, so nothing moves when the choice does.
            word(.bold).hidden()
            word(on ? .bold : .medium).foregroundStyle(on ? ModernStyle.ink : Color(hex: 0xA9A59E))
        }
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) { Capsule().fill(Color(hex: 0xFF6A2B)).frame(height: 2).scaleEffect(x: on ? 1 : 0.4).opacity(on ? 1 : 0) }
    }

    private func word(_ weight: UIFont.Weight) -> some View {
        Text(title).font(ModernStyle.font(.serif(weight), size: size)).monospacedDigit().lineLimit(1).minimumScaleFactor(min(1, 13 / size))
    }
}

// MARK: Controls

struct ModernSwitch: View {
    let isOn: Bool
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        Capsule().fill(isOn ? ArenaMenuStyle.gold : Color(hex: 0x262C36))
            .overlay { if !isOn { Capsule().strokeBorder(ModernStyle.ink.opacity(0.34), lineWidth: 1) } }
            .overlay(alignment: isOn ? .trailing : .leading) { Circle().fill(Color(hex: isOn ? 0x0D1015 : 0xC9C3B8)).padding(2.5) }
            .frame(width: 50, height: 30)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isOn)
    }
}

struct ModernSlider: View {
    let fraction: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let middle = 8 + max(proxy.size.width - 16, 1) * min(1, max(0, fraction))
            ZStack(alignment: .leading) {
                Capsule().fill(ModernStyle.ink.opacity(0.2)).frame(height: 4)
                Capsule().fill(ArenaMenuStyle.gold).frame(width: middle, height: 4)
                Circle().fill(ModernStyle.ink).frame(width: 26, height: 26).shadow(color: .black.opacity(0.6), radius: 3, y: 2).offset(x: middle - 13)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 32)
    }
}

struct ModernBar: View {
    let share: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(ModernStyle.ink.opacity(0.16))
                .overlay(alignment: .leading) { Capsule().fill(tint).frame(width: share > 0 ? max(6, proxy.size.width * min(1, share)) : 0) }
        }
        .frame(height: 6)
    }
}

// MARK: Decks

struct ModernDeckTile: View {
    let model: LookDeckTileModel

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
            ArenaArt(name: model.commander ?? "", colors: model.colors, variant: size.width > 200 ? .inspection : .board, focus: size.width > 200 && !model.chosen ? 0.22 : 0.15, art: model.art)
                .frame(width: size.width, height: size.height)
                .overlay {
                    LinearGradient(stops: [.init(color: ModernStyle.ground.opacity(model.tag == nil ? 0 : 0.62), location: 0), .init(color: ModernStyle.ground.opacity(0), location: 0.32),
                                           .init(color: ModernStyle.ground.opacity(0.68), location: 0.56), .init(color: ModernStyle.ground.opacity(0.94), location: 1)], startPoint: .top, endPoint: .bottom)
                }
                .overlay(alignment: .bottom) { if size.width > 200 { wide.padding(.horizontal, 14).padding(.bottom, 12) } else { small(size.width) } }
                .overlay(alignment: .topLeading) {
                    if let tag = model.tag {
                        Text(tag).font(.system(size: size.width > 200 ? 14 : 13, weight: .semibold)).foregroundStyle(ArenaMenuStyle.gold).lineLimit(1).minimumScaleFactor(0.8)
                            .shadow(color: .black, radius: 2, y: 1).padding(.horizontal, size.width > 200 ? 14 : size.width * 0.07).padding(.vertical, size.width > 200 ? 11 : size.width * 0.06)
                    }
                }
                .clipShape(shape)
                .overlay {
                    if model.chosen { RoundedRectangle(cornerRadius: 7.5, style: .continuous).strokeBorder(ArenaMenuStyle.gold, lineWidth: 2.5).padding(-2.5) }
                    else { shape.strokeBorder(Color(hex: 0xFFFAF0, opacity: 0.22), lineWidth: 0.75) }
                }
                .background { if model.chosen { ModernHalo(corner: 5, blur: 14, spread: 2, color: ArenaMenuStyle.gold.opacity(0.5)) } }
        }
    }

    /// In a grid: the name, and its colours under it.
    private func small(_ width: CGFloat) -> some View {
        let size = max(13, width * 0.125)
        return VStack(alignment: .leading, spacing: width * 0.045) {
            Text(model.name).font(ModernStyle.font(.serif(.bold), size: size)).foregroundStyle(ModernStyle.ink)
                .lineLimit(2).minimumScaleFactor(min(1, 13 / size)).multilineTextAlignment(.leading)
                .shadow(color: .black.opacity(0.8), radius: 2, y: 1)
            ArenaPips(colors: model.colors, size: max(14, width * 0.125))
        }
        .padding(width * 0.07).frame(width: width, alignment: .leading)
    }

    /// On the Decks page, with its record and its bracket.
    private var wide: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.name).font(ModernStyle.font(.serif(.bold), size: model.chosen ? 26 : 21))
                    .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                if let detail = model.detail { Text(detail).font(.system(size: 14, weight: .medium)).foregroundStyle(Color(hex: 0xD8D2C6)).lineLimit(1).minimumScaleFactor(13 / 14) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 6) {
                ArenaPips(colors: model.colors, size: 18)
                if let bracket = model.bracket { Text("\(bracket.rawValue) \(bracket.name)").font(.system(size: 14, weight: .semibold)).lineLimit(1) }
            }
            .fixedSize()
        }
        .foregroundStyle(ModernStyle.ink)
        .shadow(color: .black.opacity(0.85), radius: 3, y: 1)
    }
}

// MARK: The head and the foot of a page

struct ModernHeader: View {
    let model: LookHeaderModel

    var body: some View {
        HStack(spacing: 2) {
            if model.home {
                LookHeaderButton(role: .profile, model: model) {
                    // Your rank stands beside Play; here it is only spoken.
                    Text(model.name).font(ModernStyle.font(.serif(.semibold), size: 19)).foregroundStyle(ModernStyle.ink).lineLimit(1).minimumScaleFactor(0.75)
                        .shadow(color: .black.opacity(0.9), radius: 3)
                        .accessibilityLabel([model.name, model.rankTitle ?? model.rank?.title].compactMap { $0 }.joined(separator: ", "))
                }
            } else {
                ModernTitle(text: model.title, size: 31).accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            LookHeaderButton(role: .friends, model: model) {
                HStack(spacing: 0) {
                    ModernIconFace(symbol: "person.2.fill", lit: model.lit == "menu.friends")
                        .overlay(alignment: .topTrailing) { if model.unread { Circle().fill(Color(hex: 0xFF6A2B)).frame(width: 9, height: 9).offset(x: -4, y: 5) } }
                    if model.friendsOnline > 0 {
                        Text("\(model.friendsOnline)").font(.system(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(ModernStyle.ink).shadow(color: .black, radius: 3).padding(.trailing, 6)
                    }
                }
            }
            LookHeaderButton(role: .settings, model: model) { ModernIconFace(symbol: "gearshape.fill", lit: model.lit == "menu.settings") }
        }
        .padding(.leading, 20).padding(.trailing, 12)
        .frame(height: ArenaMenuStyle.barHeight)
    }
}

struct ModernTabBar: View {
    let selected: ArenaMenuTab?
    let select: (ArenaMenuTab) -> Void
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(LookTabBar.tabs) { tab in
                let on = tab == selected
                LookTab(tab: tab, lit: on, select: select) {
                    HStack(spacing: 8) {
                        ModernIcon(symbol: tab.symbol, size: on ? 25 : 24)
                        if on { Text(tab.title).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(13 / 15) }
                    }
                    .foregroundStyle(on ? ModernStyle.ink : Color(hex: 0xA9A59E))
                    .frame(maxWidth: .infinity)
                }
                // The open page takes the room its word needs; the others share the rest.
                .frame(maxWidth: on ? 132 : .infinity)
                .layoutPriority(on ? 1 : 0)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: ArenaBottomBar.height)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: selected)
        .background(alignment: .bottom) {
            LinearGradient(stops: [.init(color: ModernStyle.ground.opacity(0), location: 0), .init(color: ModernStyle.ground.opacity(0.96), location: 0.3), .init(color: ModernStyle.ground, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .padding(.top, -18).ignoresSafeArea(edges: [.bottom, .horizontal]).allowsHitTesting(false)
        }
    }
}
