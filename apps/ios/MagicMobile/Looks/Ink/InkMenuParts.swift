import SwiftUI

// Ink's parts for every page: what you choose is a brush stroke, everything else a blade cut.

/// The dark a page stands on. Home paints its own field over it, since only Home knows your deck.
struct InkGround: View {
    let page: LookPage

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                Color(hex: InkStyle.ink)
                if [.ranked, .profile].contains(page), size.height > size.width {
                    Image("ink-burst").resizable().foregroundStyle(Color(hex: 0x1D1C22))
                        .frame(width: size.width * 1.15, height: size.width * 1.73)
                        .position(x: size.width * 0.58, y: size.height * 0.4)
                }
                // Settings and every page like it: the same stroke, lower and fainter, and dots along the foot. Words lie on all of it.
                if page == .settings, size.height > size.width {
                    Image("ink-burst").resizable().foregroundStyle(Color(hex: 0x17161B))
                        .frame(width: size.width * 1.3, height: size.width * 1.95)
                        .position(x: size.width * 0.6, y: size.height * 0.66)
                    Image("ink-halftone").resizable().foregroundStyle(Color(hex: 0x1F1D25))
                        .frame(width: size.width, height: size.width / 3)
                        .position(x: size.width / 2, y: size.height - size.width / 6)
                }
            }
        }
    }
}

// MARK: Buttons

struct InkMenuButton: View {
    let model: LookMenuButtonModel
    let label: AnyView
    @Environment(\.inkTint) private var tint
    @Environment(\.magicReduceMotion) private var reduceMotion

    private var accent: UInt32 { InkStyle.accent(tint) }
    private var large: Bool { model.play && model.kind == .primary }

    var body: some View {
        label
            .font(large ? InkStyle.font(.display, 33) : model.font)
            .foregroundStyle(Color(hex: word))
            .lineLimit(1).minimumScaleFactor(large ? 0.45 : model.fills ? 0.6 : 0.75)
            .padding(.horizontal, model.pad)
            // The stroke runs dry at its right end: the word stands on its solid part.
            .padding(.trailing, model.kind == .primary && model.fills ? 30 : 0)
            .padding(.vertical, model.fills ? 0 : model.inset)
            .frame(maxWidth: model.fills ? .infinity : nil, maxHeight: model.fills ? .infinity : nil)
            .background { ground.padding(.vertical, model.fills ? model.inset : 0) }
            .opacity(model.enabled || model.kind == .primary ? 1 : 0.45)
            .brightness(model.pressed ? -0.1 : 0)
            .offset(x: model.pressed && !reduceMotion ? 2 : 0, y: model.pressed && !reduceMotion ? 3 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: model.pressed)
    }

    private var word: UInt32 {
        switch model.kind {
        case .primary: InkStyle.ink
        case .secondary, .quiet: InkStyle.bone
        case .danger: InkStyle.destroy
        case .cool: InkStyle.coldInk
        }
    }

    @ViewBuilder private var ground: some View {
        switch model.kind {
        case .primary: stroke
        case .secondary: slab(InkStyle.bone)
        case .danger: slab(InkStyle.destroy)
        case .cool: slab(InkStyle.cold)
        case .quiet: Color.clear
        }
    }

    /// A long button is the brush itself, running out dry past its right end; a short one is a single dab.
    private var stroke: some View {
        GeometryReader { proxy in
            let size = proxy.size, color = Color(hex: model.enabled ? accent : InkStyle.drained(accent))
            if model.fills {
                let spill = min(size.width * 0.24, 44)
                Image("ink-button-main").resizable().foregroundStyle(color)
                    .frame(width: size.width + spill, height: size.height * 1.5)
                    // The longer the stroke, the less it leans: the ends of every one stand about as far apart.
                    .rotationEffect(.degrees(-min(3, 360 / max(size.width, 1))))
                    .position(x: (size.width + spill) / 2 - 5, y: size.height * 0.42)
            } else {
                Image("ink-mark-dab").resizable().foregroundStyle(color)
                    .frame(width: size.width + 16, height: size.height + 6)
                    .position(x: size.width / 2, y: size.height / 2)
            }
        }
    }

    private func slab(_ edge: UInt32) -> some View {
        GeometryReader { proxy in
            let shape = InkSlab(cut: min(8, proxy.size.height * 0.18), rise: 2)
            shape.fill(Color(hex: edge)).overlay(shape.inset(by: 2).fill(Color(hex: InkStyle.ink)))
        }
    }
}

struct InkIconFace: View {
    let symbol: String
    let lit: Bool
    @Environment(\.inkTint) private var tint

    var body: some View {
        InkGlyph(symbol: symbol, size: 18)
            .foregroundStyle(Color(hex: lit ? InkStyle.ink : InkStyle.bone))
            .frame(width: 40, height: 40)
            // On the page it is only a sign; over art its cut of ink shows.
            .background {
                InkSlab(cut: 6, rise: 2).fill(Color(hex: lit ? InkStyle.accent(tint) : InkStyle.ink))
                    // A thin edge of paper parts it from a dark table.
                    .background(InkSlab(cut: 6, rise: 2).fill(Color(hex: InkStyle.bone)).padding(-1.5))
            }
    }
}

// MARK: Words

/// A page's title: brush writing where it is painted, else type leaning the same way.
struct InkTitle: View {
    let text: String
    let size: CGFloat
    @Environment(\.inkTint) private var tint

    var body: some View {
        InkTitleFace(text: text, size: size).foregroundStyle(Color(hex: InkStyle.accent(tint)))
    }
}

/// The title in whatever colour stands around it.
struct InkTitleFace: View {
    let text: String
    let size: CGFloat

    var body: some View {
        if let name = InkTitles.painted(text) {
            Image(name).resizable().scaledToFit().frame(height: size * 1.4)
                .accessibilityElement().accessibilityLabel(text)
        } else {
            Text(text).font(InkStyle.font(.display, size * 1.08)).lineLimit(1).minimumScaleFactor(0.55).modifier(InkSkew())
        }
    }
}

struct InkWord: View {
    let title: String
    let on: Bool
    let size: CGFloat
    @Environment(\.inkTint) private var tint

    var body: some View {
        Text(title).font(InkStyle.font(.label, size * 1.12))
            .foregroundStyle(Color(hex: on ? InkStyle.ink : InkStyle.bone))
            .lineLimit(1).minimumScaleFactor(0.75)
            .padding(.vertical, 5)
            .background {
                if on {
                    Image("ink-mark-dab").resizable().foregroundStyle(Color(hex: InkStyle.accent(tint)))
                        .padding(.leading, -12).padding(.trailing, -19).padding(.vertical, -3)
                }
            }
    }
}

// MARK: Controls

struct InkSwitch: View {
    let isOn: Bool
    @Environment(\.inkTint) private var tint
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        InkSlab(cut: 7, rise: 0).fill(Color(hex: isOn ? InkStyle.accent(tint) : 0x4B4853))
            .frame(width: 50, height: 25)
            .overlay {
                InkSlab(cut: 8, rise: 0).fill(Color(hex: InkStyle.bone))
                    .background(InkSlab(cut: 8, rise: 0).fill(Color(hex: InkStyle.ink)).padding(.horizontal, -2))
                    .frame(width: 21, height: 30)
                    .offset(x: isOn ? 13 : -13)
            }
            .frame(width: 50, height: 30)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isOn)
    }
}

/// The brush runs from the left up to a blot of bone.
struct InkSlider: View {
    let fraction: CGFloat
    @Environment(\.inkTint) private var tint

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, at = 8 + max(size.width - 16, 1) * min(max(fraction, 0), 1), middle = size.height / 2
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color(hex: 0x4B4853)).frame(width: size.width, height: 3).position(x: size.width / 2, y: middle)
                // The whole stroke is always there and is uncovered as far as the knob, so it doesn't stretch under the finger.
                Image("ink-button-main").resizable().foregroundStyle(Color(hex: InkStyle.accent(tint)))
                    .frame(width: size.width * 1.3, height: 26)
                    .position(x: size.width * 0.65, y: middle - 4)
                    .mask(alignment: .leading) { Rectangle().frame(width: at) }
                Image("ink-mark-blot").resizable().foregroundStyle(Color(hex: InkStyle.bone))
                    .frame(width: 29, height: 27)
                    .position(x: at, y: middle)
            }
        }
    }
}

struct InkBar: View {
    let share: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, part = CGFloat(min(max(share, 0), 1))
            ZStack(alignment: .leading) {
                Rectangle().fill(Color(hex: 0x4B4853)).frame(height: 2)
                if part > 0 { InkSlab(cut: 3, rise: 0).fill(tint).frame(width: max(8, size.width * part)) }
            }
            .frame(height: size.height)
        }
    }
}

// MARK: Decks

struct InkDeckTile: View {
    let model: LookDeckTileModel
    @Environment(\.inkTint) private var tint

    private var accent: Color { Color(hex: InkStyle.accent(tint)) }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, small = size.width < 220
            let shape = InkSlab(cut: small ? 6 : 10, rise: small ? 2 : 3)
            ZStack(alignment: .bottomLeading) {
                Color(hex: InkStyle.ink)
                ArenaArt(name: model.commander ?? "", colors: model.colors, variant: small ? .board : .inspection, focus: small ? 0.15 : model.chosen ? 0.12 : 0.2, art: model.art)
                // Dark enough under the words for the whitest art.
                LinearGradient(stops: [.init(color: Color(hex: InkStyle.ink, opacity: 0), location: small ? 0.12 : 0.2), .init(color: Color(hex: InkStyle.ink, opacity: 0.8), location: small ? 0.5 : 0.62),
                                       .init(color: Color(hex: 0x1B1A20, opacity: 0.97), location: 1)], startPoint: .top, endPoint: .bottom)
                if small { short(size) } else { long(size) }
            }
            .frame(width: size.width, height: size.height)
            .clipShape(shape)
            .overlay { if model.chosen { shape.strokeBorder(accent, lineWidth: small ? 3 : 4) } }
            .overlay(alignment: .topLeading) { if let tag = model.tag { tagged(tag).padding(.leading, small ? 7 : 14).padding(.top, small ? 5 : 10) } }
            .overlay(alignment: .topTrailing) {
                if model.chosen {
                    let tick: CGFloat = small ? 30 : 62
                    Image("ink-mark-tick").resizable().foregroundStyle(accent).frame(width: tick, height: tick * 1.04)
                        .background { Image("ink-mark-tick").resizable().foregroundStyle(Color(hex: InkStyle.ink)).offset(x: 2, y: 3) }
                        .offset(x: small ? 3 : 2, y: small ? -4 : -7)
                }
            }
        }
    }

    private func short(_ size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(model.name).font(InkStyle.font(.display, max(16, size.width * 0.15))).foregroundStyle(Color(hex: InkStyle.bone))
                .lineLimit(2).minimumScaleFactor(0.82).multilineTextAlignment(.leading)
            ArenaPips(colors: model.colors, size: max(13, size.width * 0.12))
        }
        .padding(.leading, size.width * 0.08).padding(.trailing, size.width * 0.1).padding(.bottom, size.width * 0.075)
    }

    private func long(_ size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(model.name).font(InkStyle.font(.display, model.chosen ? 32 : 27)).foregroundStyle(Color(hex: InkStyle.bone))
                .lineLimit(1).minimumScaleFactor(0.55)
            HStack(spacing: 10) {
                if let detail = model.detail {
                    Text(detail).foregroundStyle(Color(hex: 0xCFC8BA)).lineLimit(1).minimumScaleFactor(0.78)
                }
                if let bracket = model.bracket {
                    Text(bracket.name).foregroundStyle(accent).lineLimit(1).minimumScaleFactor(0.78).layoutPriority(1)
                }
                Spacer(minLength: 4)
                ArenaPips(colors: model.colors, size: 19).fixedSize()
            }
            .font(InkStyle.font(.label, 17))
        }
        .padding(.leading, 18).padding(.trailing, 24).padding(.bottom, model.chosen ? 14 : 10)
    }

    private func tagged(_ tag: String) -> some View {
        Text(tag).font(InkStyle.font(.label, 14)).foregroundStyle(accent).lineLimit(1)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(InkSlab(cut: 4, rise: 0).fill(Color(hex: InkStyle.ink)))
    }
}

// MARK: The head and the foot of a page

/// The black over the clock, its torn lower edge and the halftone below it. White status letters stand on it on any field.
struct InkCap: View {
    /// The status bar's height.
    let above: CGFloat
    let width: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            Image("ink-halftone").resizable().foregroundStyle(Color(hex: InkStyle.ink, opacity: 0.28))
                .frame(width: width, height: width / 3).scaleEffect(y: -1)
                .mask { LinearGradient(stops: [.init(color: .black, location: 0.2), .init(color: .clear, location: 0.62)], startPoint: .top, endPoint: .bottom) }
                .offset(y: above - 24)
            Image("ink-sheet-edge").resizable().foregroundStyle(Color(hex: InkStyle.ink))
                .frame(width: width, height: above + 4).scaleEffect(y: -1)
        }
        .frame(width: width, height: above + 80, alignment: .top)
        .clipped()
    }
}

/// The bright field at the head of a page, its foot cut on a slant.
struct InkHeaderField: View {
    @Environment(\.inkTint) private var tint

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .top) {
                Path { path in
                    path.move(to: .zero)
                    path.addLine(to: CGPoint(x: size.width, y: 0))
                    // A little over the page's first part, so a bright field under it joins without a seam.
                    path.addLine(to: CGPoint(x: size.width, y: size.height + 6))
                    path.addLine(to: CGPoint(x: 0, y: size.height + 13))
                    path.closeSubpath()
                }
                .fill(Color(hex: InkStyle.accent(tint)))
                InkCap(above: size.height - ArenaMenuStyle.barHeight, width: size.width).frame(height: size.height, alignment: .top).clipped()
            }
        }
        .ignoresSafeArea(edges: [.top, .horizontal])
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Ink on the bright field: your name on Home, the page's painted name elsewhere, then friends and settings.
struct InkHeader: View {
    let model: LookHeaderModel
    @Environment(\.inkTint) private var tint

    var body: some View {
        HStack(spacing: 2) {
            if model.home {
                LookHeaderButton(role: .profile, model: model) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(model.name.uppercased()).font(InkStyle.font(.display, 32)).lineLimit(1).minimumScaleFactor(0.5).modifier(InkSkew())
                        if let rank = model.rank {
                            Text(model.rankTitle ?? rank.title).font(InkStyle.font(.heavy, 21)).lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
                        }
                    }
                }
            } else {
                InkTitleFace(text: model.title, size: 28).accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            LookHeaderButton(role: .friends, model: model) {
                HStack(spacing: 4) {
                    icon("person.2", lit: model.lit == "menu.friends")
                        .overlay(alignment: .topTrailing) {
                            if model.unread {
                                Circle().fill(Color(hex: InkStyle.bone)).frame(width: 9, height: 9).padding(2.5).background(Circle().fill(Color(hex: InkStyle.ink))).offset(x: 1, y: 2)
                            }
                        }
                    if model.friendsOnline > 0 { Text("\(model.friendsOnline)").font(InkStyle.font(.heavy, 23)).monospacedDigit() }
                }
                .padding(.horizontal, 4)
            }
            LookHeaderButton(role: .settings, model: model) { icon("gearshape", lit: model.lit == "menu.settings") }
        }
        .foregroundStyle(Color(hex: InkStyle.ink))
        .padding(.leading, 16).padding(.trailing, 8)
        .frame(height: ArenaMenuStyle.barHeight)
        .background { if !model.home { InkHeaderField() } }
    }

    private func icon(_ symbol: String, lit: Bool) -> some View {
        Image(sign: symbol).font(.system(size: 21, weight: .heavy))
            .foregroundStyle(Color(hex: lit ? InkStyle.accent(tint) : InkStyle.ink))
            .frame(width: 38, height: 36)
            .background { if lit { InkSlab(cut: 5, rise: 2).fill(Color(hex: InkStyle.ink)) } }
    }
}

/// A black foot under one bone line; the page you are on is a cut of bone standing up out of it.
struct InkTabBar: View {
    let selected: ArenaMenuTab?
    let select: (ArenaMenuTab) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(LookTabBar.tabs) { tab in
                let lit = tab == selected
                LookTab(tab: tab, lit: lit, select: select) {
                    VStack(spacing: 1) {
                        Image(sign: lit ? tab.symbol : tab.line).font(.system(size: 19, weight: .bold)).frame(height: 25)
                        Text(tab.title).font(InkStyle.font(.label, 17)).lineLimit(1).minimumScaleFactor(13 / 17)
                    }
                    .foregroundStyle(Color(hex: lit ? InkStyle.ink : InkStyle.bone))
                    .offset(y: lit ? -3 : 2)
                    .padding(.horizontal, 5)
                    .frame(maxWidth: .infinity).frame(height: ArenaBottomBar.height)
                    .background { if lit { InkSlab(cut: 8, rise: 4).fill(Color(hex: InkStyle.bone)).padding(.top, -9).padding(.bottom, 3).padding(.horizontal, 1) } }
                }
            }
        }
        .padding(.horizontal, 5)
        .frame(height: ArenaBottomBar.height)
        .background(alignment: .top) {
            Color(hex: InkStyle.ink).overlay(alignment: .top) { Rectangle().fill(Color(hex: InkStyle.bone)).frame(height: 3) }
                .ignoresSafeArea(edges: [.bottom, .horizontal]).allowsHitTesting(false)
        }
    }
}
