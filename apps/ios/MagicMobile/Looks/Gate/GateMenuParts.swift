import SwiftUI
import UIKit

// MARK: Buttons

/// A keystone: gold for the one thing to do, pale stone for the other choice, red for what is lost, blue for a friend's.
struct GateMenuButton: View {
    let model: LookMenuButtonModel
    let label: AnyView
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.brandAmbientMotion) private var ambient

    private var bowed: Bool { model.play && model.kind == .primary }
    private var depth: CGFloat { bowed ? 5 : 3.5 }
    private var sunk: CGFloat { !model.enabled ? depth : model.pressed && !reduceMotion ? depth - 1 : 0 }

    var body: some View {
        Group {
            if model.kind == .quiet { quiet } else { stone }
        }
        .brightness(model.pressed ? -0.05 : 0)
        .animation(reduceMotion ? nil : .easeOut(duration: model.pressed ? 0.06 : 0.16), value: model.pressed)
    }

    private var words: some View {
        label.font(model.font).lineLimit(1).minimumScaleFactor(0.6)
    }

    private var stone: some View {
        words
            .foregroundStyle(!model.enabled ? GateStyle.offInk : model.kind == .danger || model.kind == .cool ? .white : GateStyle.ink)
            .padding(.horizontal, model.pad + 3)
            .padding(.vertical, model.fills ? 0 : model.inset)
            .offset(y: sunk)
            .padding(.bottom, depth)
            .frame(maxWidth: model.fills ? .infinity : nil, maxHeight: model.fills ? .infinity : nil)
            .background { block.padding(.vertical, model.fills ? model.inset : 0).allowsHitTesting(false) }
    }

    @ViewBuilder private var block: some View {
        let kind: GateBlockKind = switch model.kind {
        case .primary: .gold
        case .danger: .danger
        case .cool: .blue
        case .secondary, .quiet: .stone
        }
        if bowed {
            GateBlock(outline: GateBowedKeystone(), kind: kind, depth: depth, sunk: sunk, enabled: model.enabled)
                .overlay { if model.enabled, !reduceMotion, ambient { ShineSweep().opacity(0.6).clipShape(GateBowedKeystone()).padding(.bottom, depth) } }
        } else {
            GateBlock(outline: GateKeystone(), kind: kind, depth: depth, sunk: sunk, enabled: model.enabled)
        }
    }

    private var quiet: some View {
        words
            .foregroundStyle(!model.enabled ? ArenaMenuStyle.dim : model.pressed ? ArenaMenuStyle.gold : ArenaMenuStyle.text)
            .overlay(alignment: .bottom) { Rectangle().fill(model.pressed ? GateStyle.gold : Color(hex: 0xA99A83)).frame(height: 1.5).offset(y: 4) }
            .padding(.horizontal, model.pad).padding(.vertical, model.fills ? 0 : model.inset)
            .frame(maxWidth: model.fills ? .infinity : nil, maxHeight: model.fills ? .infinity : nil)
    }
}

/// The Gate's own drawings of the app's symbols, lines like those cut in stone; any other symbol shows in outline.
struct GateIcon: View {
    let symbol: String
    var size: CGFloat = 24

    private static let own = ["person.2.fill": "friends", "gearshape.fill": "settings", "chevron.left": "back", "xmark": "close", "magnifyingglass": "search", "plus": "plus",
                              "house.fill": "home", "rectangle.stack.fill": "decks", "person.3.fill": "tables", "trophy.fill": "ranked", "person.fill": "profile",
                              "bolt.fill": "quick", "draft": "draft", "swap": "swap", "checkmark": "check"]

    var body: some View {
        if let name = Self.own[symbol] {
            Image("gate-icon-" + name).resizable().frame(width: size, height: size)
        } else {
            Image(sign: LookGlyph.line(symbol)).font(.system(size: size * 0.76, weight: .semibold)).frame(width: size, height: size)
        }
    }
}

/// A round stone, pale enough to stand on any art.
struct GateIconFace: View {
    let symbol: String
    let lit: Bool

    var body: some View {
        GateIcon(symbol: symbol, size: 21)
            .foregroundStyle(GateStyle.ink)
            .frame(width: 38, height: 38)
            .background {
                Circle().fill(lit ? AnyShapeStyle(GateStyle.openLight) : AnyShapeStyle(Color(hex: 0xF7F0E6)))
                    .overlay(Circle().strokeBorder(lit ? GateStyle.goldLine : GateStyle.stoneSide, lineWidth: 1))
                    .shadow(color: GateStyle.shadow.opacity(0.4), radius: 2, y: 1.5)
            }
            .frame(width: 40, height: 40)
    }
}

// MARK: Words

struct GateTitle: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Text(text).font(GateStyle.font(.title, size: size * 1.04)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.5)
    }
}

/// The chosen word stands in a lit gate.
struct GateWord: View {
    let title: String
    let on: Bool
    let size: CGFloat

    var body: some View {
        ZStack {
            // Holds the room of the heavier letters, so nothing moves when the choice does.
            word(.number).hidden()
            word(on ? .number : .text).foregroundStyle(on ? GateStyle.ink : ArenaMenuStyle.dim)
        }
        .padding(.top, 8).padding(.bottom, 6)
        .background { gate.padding(.horizontal, -8).opacity(on ? 1 : 0) }
    }

    private func word(_ face: GateStyle.Face) -> some View {
        Text(title).font(GateStyle.font(face, size: size)).monospacedDigit().lineLimit(1).minimumScaleFactor(min(1, 13 / size))
    }

    private var gate: some View {
        let arch = UnevenRoundedRectangle(topLeadingRadius: 13, bottomLeadingRadius: 1, bottomTrailingRadius: 1, topTrailingRadius: 13, style: .continuous)
        return arch.fill(GateStyle.openLight)
            .overlay(arch.strokeBorder(Color(hex: 0x8A5410), lineWidth: 1))
            .background { arch.fill(GateStyle.stoneFace).padding(-2.5).overlay(arch.stroke(GateStyle.stoneSide, lineWidth: 1).padding(-2.5)) }
    }
}

// MARK: Controls

struct GateSwitch: View {
    let isOn: Bool
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        Capsule().fill(isOn ? AnyShapeStyle(LinearGradient(colors: [GateStyle.gold, Color(hex: 0xFFE79A)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color(hex: 0x7F725D)))
            .overlay(Capsule().strokeBorder(isOn ? Color(hex: 0x7D5A20) : LookSkin.night ? Color(hex: 0xC9BA9F) : GateStyle.stoneLine, lineWidth: 1))
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle().fill(LinearGradient(colors: [.white, Color(hex: 0xE2D5BF)], startPoint: .top, endPoint: .bottom))
                    .overlay(Circle().strokeBorder(Color(hex: 0x6B5A42), lineWidth: 1)).padding(3)
            }
            .frame(width: 50, height: 30)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isOn)
    }
}

/// Light in a groove; the knob is the gate's two doors.
struct GateSlider: View {
    let fraction: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let middle = 8 + max(proxy.size.width - 16, 1) * min(1, max(0, fraction))
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0x8F816B)).frame(height: 8)
                Capsule().fill(LinearGradient(colors: [.white, Color(hex: 0xFFD05E)], startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule().strokeBorder(Color(hex: 0x8A5410), lineWidth: 0.75)).frame(width: max(8, middle), height: 8)
                HStack(spacing: 0) { Image("gate-leaf-left").resizable(); Image("gate-leaf-right").resizable() }
                    .frame(width: 26, height: 26).clipShape(Circle())
                    .overlay(Circle().strokeBorder(GateStyle.stoneLine, lineWidth: 1))
                    .shadow(color: GateStyle.stoneLine.opacity(0.7), radius: 1.5, y: 1.5)
                    .offset(x: middle - 13)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 32)
    }
}

struct GateBar: View {
    let share: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(LookSkin.night ? ArenaMenuStyle.text.opacity(0.22) : GateStyle.stoneSide.opacity(0.45))
                .overlay(Capsule().strokeBorder(GateStyle.stoneSide.opacity(0.8), lineWidth: 0.5))
                .overlay(alignment: .leading) { Capsule().fill(tint).frame(width: share > 0 ? max(6, proxy.size.width * min(1, share)) : 0) }
        }
        .frame(height: 6)
    }
}

// MARK: Decks

/// A deck is a picture set in the wall, its rim gold and ticked when it is the one you play.
struct GateDeckTile: View {
    let model: LookDeckTileModel

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, wide = size.width > 200, rim: CGFloat = wide ? 4 : 3
            let niche = GateNiche(bow: min(size.height * 0.14, size.width * 0.13)), window = niche.inset(by: rim)
            ZStack {
                niche.fill(model.chosen ? LinearGradient(colors: [Color(hex: 0xFFF3CC), GateStyle.gold], startPoint: .top, endPoint: .bottom)
                                        : LinearGradient(colors: [Color(hex: 0xFBF3E3), Color(hex: 0xCDBCA0)], startPoint: .top, endPoint: .bottom))
                    .background { ModernHalo(corner: 8, blur: model.chosen ? 9 : 6, spread: model.chosen ? 2 : 0, color: model.chosen ? Color(hex: 0xFFE9A0) : GateStyle.shadow.opacity(0.4)).offset(y: model.chosen ? 0 : 2).padding(.top, niche.bow * 0.75) }
                ArenaArt(name: model.commander ?? "", colors: model.colors, variant: wide ? .inspection : .board, focus: wide && !model.chosen ? 0.22 : 0.15, art: model.art)
                    .overlay { shade(from: size.height > 150 ? 0.3 : wide ? 0.14 : 0.2) }
                    .clipShape(window)
                    .overlay(window.strokeBorder(Color(hex: GateStyle.outline, opacity: 0.6), lineWidth: 1))
                niche.strokeBorder(model.chosen ? Color(hex: 0x8A5410) : Color(hex: 0x7D6A50), lineWidth: 1)
            }
            .overlay(alignment: .bottom) { if wide { wideWords.padding(.horizontal, 16).padding(.bottom, 13) } else { small(size.width, rim: rim) } }
            .overlay(alignment: .topLeading) {
                if let tag = model.tag {
                    Text(tag).font(GateStyle.font(.label, size: wide ? 14 : 13)).foregroundStyle(Color(hex: 0xFFE08A)).lineLimit(1).minimumScaleFactor(wide ? 13 / 14 : 1)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(GateStyle.navy.opacity(0.92)))
                        .padding(.leading, rim + (wide ? 9 : 4)).padding(.top, niche.bow * 0.7 + rim + 1).padding(.trailing, model.chosen ? 30 : 4)
                }
            }
            .overlay(alignment: .topTrailing) { if model.chosen { GateTick(size: wide ? 30 : 25).offset(x: 3, y: niche.bow * 0.35) } }
        }
    }

    /// White words over a white card or a black one.
    private func shade(from top: Double) -> some View {
        let night = Color(hex: GateStyle.outline)
        return LinearGradient(stops: [.init(color: night.opacity(0), location: top), .init(color: night.opacity(0.72), location: top + 0.3), .init(color: night.opacity(0.92), location: 1)], startPoint: .top, endPoint: .bottom)
    }

    private func small(_ width: CGFloat, rim: CGFloat) -> some View {
        let size = max(13, width * 0.125)
        return VStack(alignment: .leading, spacing: width * 0.04) {
            Text(model.name).font(GateStyle.font(.title, size: size)).foregroundStyle(.white)
                .lineLimit(2).minimumScaleFactor(min(1, 13 / size)).multilineTextAlignment(.leading).shadow(color: .black.opacity(0.8), radius: 2, y: 1)
            ArenaPips(colors: model.colors, size: max(14, width * 0.12))
        }
        .padding(rim + width * 0.05).frame(width: width, alignment: .leading)
    }

    private var wideWords: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(model.name).font(GateStyle.font(.title, size: model.chosen ? 26 : 21)).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                if let detail = model.detail { Text(detail).font(GateStyle.font(.text, size: 14)).foregroundStyle(Color(hex: 0xE4EAF6)).lineLimit(1).minimumScaleFactor(13 / 14) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 6) {
                ArenaPips(colors: model.colors, size: 18)
                if let bracket = model.bracket { Text("\(bracket.rawValue) \(bracket.name)").font(GateStyle.font(.label, size: 14)).lineLimit(1) }
            }
            .fixedSize()
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.85), radius: 3, y: 1)
    }
}

/// The mark of what is chosen: a small gold keystone.
struct GateTick: View {
    let size: CGFloat

    var body: some View {
        GateIcon(symbol: "checkmark", size: size * 0.6).foregroundStyle(GateStyle.ink)
            .frame(width: size, height: size * 0.94)
            .background(GateKeystone(lean: 3).fill(GateStyle.gold).overlay(GateKeystone(lean: 3).stroke(GateStyle.goldLine, lineWidth: 1.2)).shadow(color: .black.opacity(0.5), radius: 2, y: 1.5))
            .accessibilityHidden(true)
    }
}

// MARK: The head and the foot of a page

/// Home's head stands in the open sky. Every other page brings the arch, the sky under it and the lintel its content passes below.
struct GateHeader: View {
    let model: LookHeaderModel

    var body: some View {
        HStack(spacing: 2) {
            if model.home {
                LookHeaderButton(role: .profile, model: model) {
                    HStack(spacing: 9) {
                        GateIcon(symbol: "person.fill", size: 21).foregroundStyle(GateStyle.ink).frame(width: 36, height: 36)
                            .background(Circle().fill(.white.opacity(0.85))).overlay(Circle().strokeBorder(GateStyle.ink.opacity(0.35), lineWidth: 1))
                        // Your rank stands beside Play; here it is only spoken.
                        Text(model.name).font(GateStyle.font(.label, size: 19)).lineLimit(1).minimumScaleFactor(0.75)
                            .accessibilityLabel([model.name, model.rankTitle ?? model.rank?.title].compactMap { $0 }.joined(separator: ", "))
                    }
                }
            } else {
                GateTitle(text: model.title, size: 30).accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            LookHeaderButton(role: .friends, model: model) {
                HStack(spacing: 4) {
                    icon("person.2.fill", lit: model.lit == "menu.friends")
                        .overlay(alignment: .topTrailing) {
                            if model.unread { Circle().fill(Color(hex: 0xBB2C1C)).overlay(Circle().strokeBorder(.white, lineWidth: 1.5)).frame(width: 12, height: 12).offset(x: -2, y: 3) }
                        }
                    if model.friendsOnline > 0 { Text("\(model.friendsOnline)").font(GateStyle.font(.number, size: 17)).monospacedDigit().padding(.trailing, 6) }
                }
            }
            LookHeaderButton(role: .settings, model: model) { icon("gearshape.fill", lit: model.lit == "menu.settings") }
        }
        .foregroundStyle(ArenaMenuStyle.text)
        .padding(.leading, model.home ? 14 : 20).padding(.trailing, 10)
        .frame(height: ArenaMenuStyle.barHeight)
        .background { if !model.home, !LookSkin.night { GateSky() } }
    }

    private func icon(_ symbol: String, lit: Bool) -> some View {
        GateIcon(symbol: symbol, size: 25).foregroundStyle(lit ? GateStyle.ink : ArenaMenuStyle.text).frame(width: 40, height: 40)
            .background { if lit { Circle().fill(GateStyle.openLight).overlay(Circle().strokeBorder(GateStyle.goldLine, lineWidth: 1)) } }
    }
}

/// The arch, the sky under it and the lintel, behind the head of a page.
struct GateSky: View {
    var body: some View {
        Image("gate-head").resizable()
            // The words stand in a thin mist.
            .overlay { LinearGradient(stops: [.init(color: .white.opacity(0), location: 0.3), .init(color: .white.opacity(0.42), location: 0.66), .init(color: .white.opacity(0), location: 0.9)], startPoint: .top, endPoint: .bottom) }
            .padding(.bottom, -9)
            .ignoresSafeArea(edges: [.top, .horizontal])
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct GateTabBar: View {
    let selected: ArenaMenuTab?
    let select: (ArenaMenuTab) -> Void
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(LookTabBar.tabs) { tab in
                let on = tab == selected
                LookTab(tab: tab, lit: on, select: select) {
                    HStack(spacing: 7) {
                        GateIcon(symbol: tab.symbol, size: on ? 28 : 25)
                        if on { Text(tab.title).font(GateStyle.font(.number, size: 16)).lineLimit(1) }
                    }
                    .fixedSize()
                    .foregroundStyle(on ? GateStyle.footOpen : GateStyle.footInk)
                    .frame(maxWidth: .infinity)
                }
                .layoutPriority(on ? 1 : 0)
                .frame(maxWidth: on ? 150 : .infinity)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: ArenaBottomBar.height)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: selected)
        // On Home the steps run down into the dark behind it. It keeps its stone until the doors have opened on them.
        .background {
            Image("gate-foot").resizable().background(GateStyle.foot)
                .padding(.top, -8).ignoresSafeArea(edges: [.bottom, .horizontal]).allowsHitTesting(false)
                .opacity(selected == .home ? 0 : 1)
                .animation(reduceMotion ? nil : selected == .home ? .easeOut(duration: 0.14).delay(LookManner.stone.page * 0.6) : .easeOut(duration: 0.1), value: selected)
        }
    }
}
