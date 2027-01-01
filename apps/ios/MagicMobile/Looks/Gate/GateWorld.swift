import SwiftUI
import UIKit

// Settings' head, a table to join, the top of a deck's page and a card in a list, in this world (LookWorlds.swift).

// MARK: The head of a page over another

/// The same arch, sky and lintel as the menu's pages; in a game, or over a question that floats, the lintel alone.
struct GatePanelHead: View {
    let model: LookPanelHeadModel
    @Environment(\.arenaPanelFloats) private var floats

    var body: some View {
        HStack(spacing: 6) {
            LookPanelHeadButton(role: .back, model: model) { GateIconFace(symbol: "chevron.left", lit: false) }
            GateTitle(text: model.title, size: 31).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            LookPanelHeadButton(role: .close, model: model) { GateIconFace(symbol: "xmark", lit: false) }
        }
        .padding(.leading, model.back == nil ? 20 : 10).padding(.trailing, 10)
        .frame(height: 62)
        .background { if !LookSkin.night, !floats { GateSky() } }
        .overlay(alignment: .bottom) { if LookSkin.night || floats { GateLintel().offset(y: 5) } }
        // The lintel hangs over what scrolls below it.
        .padding(.bottom, 6).zIndex(1)
    }
}

// MARK: A table to join

/// A table is a colonnade with one doorway for every chair. The host's is the wide one, with the commander they bring; whoever has
/// taken a chair has their sign in the door, the light behind it; through a free one you look out on the sky.
struct GateTableTile: View {
    let model: LookTableTileModel

    private static let arches: CGFloat = 104, names: CGFloat = 24, words: CGFloat = 58

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                let slim = min(82, proxy.size.width / (CGFloat(max(1, model.seats.count)) + 0.9)), host = proxy.size.width - slim * CGFloat(max(0, model.seats.count - 1))
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(model.seats.enumerated()), id: \.offset) { seat, name in
                        VStack(spacing: 0) {
                            door(seat: seat, name: name, width: seat == 0 ? host : slim)
                            Text(name ?? "").font(GateStyle.font(seat == 0 ? .number : .text, size: 15)).lineLimit(1).minimumScaleFactor(12.5 / 15)
                                .padding(.horizontal, 4).frame(width: seat == 0 ? host : slim, height: Self.names, alignment: .bottom)
                        }
                    }
                }
            }
            .frame(height: Self.arches + Self.names)
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.title).font(GateStyle.font(.title, size: 23)).lineLimit(1).minimumScaleFactor(0.7)
                    let line = (model.mood + model.leftOut).joined(separator: " · ")
                    if !line.isEmpty { Text(line).font(GateStyle.font(.text, size: 14)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1).minimumScaleFactor(13 / 14) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                model.join
            }
            .padding(.horizontal, 14).frame(height: Self.words)
        }
        .foregroundStyle(GateStyle.ink)
        .background(alignment: .bottom) { GateLedge().frame(height: Self.names + Self.words) }
        .overlay(alignment: .topTrailing) {
            if let waited = model.waited {
                Text(waited).font(GateStyle.font(.label, size: 13)).monospacedDigit().foregroundStyle(GateStyle.ink)
                    .padding(.horizontal, 7).padding(.vertical, 2.5)
                    .background(GateKeystone(lean: 3).fill(Color(hex: 0xFFF8EA)).overlay(GateKeystone(lean: 3).stroke(GateStyle.stoneSide, lineWidth: 1)))
                    .padding(.trailing, 10).offset(y: -5)
            }
        }
        .background(Rectangle().fill(GateStyle.shadow.opacity(0.4)).offset(y: 5).blur(radius: 7))
    }

    private func door(seat: Int, name: String?, width: CGFloat) -> some View {
        let high = Self.arches, host = seat == 0
        return ZStack(alignment: .topLeading) {
            inside(seat: seat, name: name)
                .frame(width: width * 0.86, height: high * 0.86).clipped()
                .offset(x: width * 0.07, y: high * 0.12)
            Image(host ? "gate-wide" : "gate-bay").resizable().interpolation(.high).frame(width: width, height: high)
        }
        .frame(width: width, height: high)
    }

    @ViewBuilder private func inside(seat: Int, name: String?) -> some View {
        if seat == 0, let commander = model.commander {
            GateWindow(name: commander, focus: 0.2)
        } else if seat == 0, model.draft {
            light.overlay { packs }
        } else if let name {
            light.overlay { GateSeat(initial: name.prefix(1).uppercased(), seat: seat, size: 48).shadow(color: GateStyle.shadow.opacity(0.5), radius: 4, y: 3).padding(.top, 14) }
        } else {
            LinearGradient(stops: [.init(color: Color(hex: 0x5E9BEA), location: 0), .init(color: Color(hex: 0xB6D2F5), location: 0.6), .init(color: Color(hex: 0xFFEBD3), location: 1)], startPoint: .top, endPoint: .bottom)
        }
    }

    private var light: some View {
        RadialGradient(colors: [.white, Color(hex: 0xFFEFB8), Color(hex: 0xF6C565)], center: UnitPoint(x: 0.5, y: 0.45), startRadius: 0, endRadius: 80)
    }

    /// A draft's boosters, as flat pictures: a list must not run a 3D scene in every row.
    private var packs: some View {
        HStack(spacing: -12) {
            ForEach(Array(PackFan.sample.enumerated()), id: \.element.id) { at, item in
                PackFace(look: item.look, title: item.title).frame(width: 40, height: 40 * CGFloat(PackPouch.height / PackPouch.width))
                    .rotationEffect(.degrees(Double(at - 1) * 10), anchor: .bottom).offset(y: at == 1 ? 4 : 8).zIndex(at == 1 ? 1 : 0)
                    .shadow(color: GateStyle.shadow.opacity(0.45), radius: 3, y: 2)
            }
        }
        .padding(.top, 10)
    }
}

/// The band of stone below a row of doors: the arcade's own, as high as its words need.
struct GateLedge: View {
    var body: some View {
        GeometryReader { proxy in
            let band = proxy.size.height, tall = band / 0.269
            Image("gate-tier").resizable().frame(width: proxy.size.width, height: tall).offset(y: band - tall)
        }
        .clipped()
        .overlay(alignment: .bottom) { Rectangle().fill(GateStyle.stoneLine.opacity(0.45)).frame(height: 1.5) }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: The deck's own page

/// The great gate again, as on the page you came from, a little nearer: your commander in it, the steps under the name.
struct GateDeckHero: View {
    let model: LookDeckHeroModel
    let size: CGSize

    var body: some View {
        let floor = size.height * 0.575, wide = max(size.width, floor / GatePainting.floor), radius = wide * GatePainting.radius, below = wide * (GatePainting.floor - GatePainting.middle.y)
        ZStack(alignment: .top) {
            GatePainting(width: size.width, wide: wide, floor: wide * GatePainting.floor)
            GateArt(name: model.commander, art: model.art) { picture in GateOpening(picture: picture, radius: radius, floor: below) }
                .frame(width: 2 * radius, height: radius + below).padding(.top, wide * (GatePainting.middle.y - GatePainting.radius))
        }
        .frame(width: size.width, height: size.height, alignment: .top).clipped()
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.72), .init(color: .clear, location: 0.95)], startPoint: .top, endPoint: .bottom))
    }
}

// MARK: A card as a line of a list

/// The card's picture in a shallow niche, its name cut into the course of stone beside it.
struct GateCardRow: View {
    let model: LookCardRowModel

    var body: some View {
        let niche = GateNiche(bow: 7)
        HStack(spacing: 11) {
            GateWindow(name: model.name, colors: model.colors, focus: 0.32, art: model.art)
                .frame(width: 78, height: 46).clipShape(niche)
                .overlay(niche.strokeBorder(Color(hex: GateStyle.outline, opacity: 0.55), lineWidth: 1))
                .padding(2.5)
                .background(niche.fill(LinearGradient(colors: [Color(hex: 0xFFFAF0), Color(hex: 0xCDBCA0)], startPoint: .top, endPoint: .bottom)).overlay(niche.strokeBorder(GateStyle.stoneSide, lineWidth: 1)))
            if model.quantity > 1 { Text("\(model.quantity)").font(GateStyle.font(.number, size: 18)).monospacedDigit().foregroundStyle(ArenaMenuStyle.gold) }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 8) {
                    Text(model.name).font(GateStyle.font(.title, size: 19)).lineLimit(model.note == nil ? 2 : 1).minimumScaleFactor(0.68).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    ShowcaseCost(cost: model.cost, size: (model.cost?.filter { $0 == "{" }.count ?? 0) > 5 ? 14 : 17).fixedSize()
                }
                if let note = model.note { Text(note).font(GateStyle.font(.label, size: 14)).foregroundStyle(LookSkin.current.loss).lineLimit(1).minimumScaleFactor(0.85) }
            }
            model.trailing
        }
        .foregroundStyle(ArenaMenuStyle.text)
        .frame(minHeight: 60)
        .overlay(alignment: .bottom) { GateRule().offset(y: 1) }
        .contentShape(Rectangle())
    }
}
