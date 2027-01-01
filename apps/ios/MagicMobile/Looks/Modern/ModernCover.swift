import SwiftUI
import UIKit

/// One line of very large letters: its size, where its baseline stands, and where each letter is.
struct ModernLine: Equatable {
    static let face = ModernStyle.Face.serif(.heavy), tracking: CGFloat = -0.045
    /// What is left of it: ModernInk measures its letters already drawn together by 0.03.
    private static let extra: CGFloat = -0.015
    let text: String
    var size: CGFloat
    var baseline: CGFloat = 0

    var width: CGFloat { ModernInk.width(text, face: Self.face, size: size) + Self.extra * size * CGFloat(text.count) }
    /// Letters that hang under the line.
    var tails: Bool { text.contains { "gjpqyQ,ß".contains($0) } }

    func letters(from left: CGFloat) -> [CGRect] {
        text.indices.compactMap { index in
            let before = text[..<index], letter = text[index]
            guard letter.isLetter else { return nil }
            let from = before.isEmpty ? 0 : ModernInk.width(String(before), face: Self.face, size: size)
            let tall = (letter.isUppercase || "bdfhklt".contains(letter) ? 0.69 : 0.48) * size
            return CGRect(x: left + from + Self.extra * size * CGFloat(before.count), y: baseline - tall, width: ModernInk.width(String(letter), face: Self.face, size: size) + Self.extra * size, height: tall)
        }
    }

    /// Drawn with its left edge and its baseline where they belong, whatever the font's own line.
    @MainActor func view(from left: CGFloat, fill: LinearGradient) -> some View {
        let font = ModernStyle.uiFont(Self.face, size: size)
        return Text(text).font(Font(font as CTFont)).tracking(Self.tracking * size).lineLimit(1).fixedSize().foregroundStyle(fill)
            .offset(x: left, y: baseline - font.ascender)
    }
}

/// A deck's name as a masthead: up to three lines, each as wide as the page, so short words stand taller than long ones.
struct ModernMasthead: Equatable {
    var lines: [ModernLine]
    let height: CGFloat

    init(_ name: String, room: CGFloat, tallest: CGFloat, most: CGFloat = 128) {
        let words = name.split(separator: " ").map(String.init)
        guard !words.isEmpty else { (lines, height) = ([], 0); return }
        var best: (lines: [ModernLine], height: CGFloat, score: CGFloat)?
        func consider(_ parts: [String]) {
            var lines = parts.map { part in
                // Measured twice: the serif draws its small letters a little wider than its large ones.
                let size = min(most, 100 * room / max(1, ModernLine(text: part, size: 100).width))
                return ModernLine(text: part, size: min(size, size * room / max(1, ModernLine(text: part, size: size).width)))
            }
            var height = Self.stack(&lines)
            if height > tallest {
                let shrink = tallest / height
                for index in lines.indices { lines[index].size *= shrink }
                height = Self.stack(&lines)
            }
            // The most ink on the page, but never a small word blown up beside tiny ones.
            let sizes = lines.map(\.size), low = sizes.min() ?? 1, high = sizes.max() ?? 1
            let score = lines.reduce(0) { $0 + $1.width * $1.size } * (high > low * 2.1 ? 0.7 : 1)
            if best.map({ score > $0.score }) ?? true { best = (lines, height, score) }
        }
        consider([name])
        for first in 1..<max(1, words.count) {
            consider([words[..<first].joined(separator: " "), words[first...].joined(separator: " ")])
            for second in (first + 1)..<max(first + 1, words.count) {
                consider([words[..<first].joined(separator: " "), words[first..<second].joined(separator: " "), words[second...].joined(separator: " ")])
            }
        }
        lines = best?.lines ?? []
        height = best?.height ?? 0
    }

    /// Sets the baselines from the block's top and gives its height, to the last baseline.
    private static func stack(_ lines: inout [ModernLine]) -> CGFloat {
        var foot: CGFloat = 0
        for index in lines.indices {
            let line = lines[index]
            if index > 0 { foot += lines[index - 1].size * (lines[index - 1].tails ? 0.2 : 0.05) + 5 }
            foot += line.size * 0.7
            lines[index].baseline = foot
        }
        return foot
    }
}

/// A deck as a magazine's cover: its name across the page as large as it goes, its commander standing in front of it.
struct ModernCover: View {
    let deck: LookDeckTileModel
    /// A picture shipped with the app, for a page without a deck.
    var shipped: String? = nil
    let width: CGFloat
    /// Under the page's top edge, and what lies over that edge (the clock and the page's head), where the art runs on.
    let height: CGFloat, above: CGFloat
    /// Room at the top for the page's own words, before the name begins.
    var head: CGFloat = 0
    /// The lines at the foot stand on this height.
    var foot: CGFloat = 0

    private var tint: LookTint { LookTint(colors: Set(deck.colors)) }
    private var whole: CGFloat { above + height }
    private var ground: Color { ModernStyle.ground }

    var body: some View { ModernArtLoader(name: deck.commander, art: deck.art, shipped: shipped) { drawn($0) } }

    private struct Plan { var name: ModernMasthead, art: CGRect, front: Bool }

    /// The name first, then the art under it, moved up until the head stands in front of the last line. Each letter must still read.
    private func plan(_ current: ModernArt?) -> Plan {
        var name = ModernMasthead(deck.name, room: width - 38, tallest: (height - head) * 0.4)
        for index in name.lines.indices { name.lines[index].baseline += above + head + 13 }
        let last = name.lines.last ?? ModernLine(text: "", size: 0, baseline: above + head), cap = last.size * 0.69
        let size = current?.art.size ?? CGSize(width: 4, height: 3), ratio = size.height > 0 ? size.width / size.height : 1.37, crown = current?.figure?.mask == nil ? 0.05 : current?.figure?.crown ?? 0.05
        func place(_ overlap: CGFloat) -> CGRect {
            let top = last.baseline - cap * overlap
            let tall = max(width / ratio, (whole - 30 - top) / (1 - crown)), wide = tall * ratio
            return CGRect(x: min(0, max(width - wide, width / 2 - wide * (current?.figure?.focus ?? 0.5))), y: top - crown * tall, width: wide, height: tall)
        }
        // Behind the letters a head would be covered by them: unless the figure can stand in front, its picture begins under the name.
        let under = Plan(name: name, art: place(last.size > 0 ? -((last.tails ? 0.24 : 0.04) * last.size + 2) / cap : 0), front: false)
        guard last.size > 0, let mask = current?.figure?.mask else { return under }
        let letters = name.lines.flatMap { $0.letters(from: 14) }
        for overlap in [0.62, 0.54, 0.46, 0.38, 0.3, 0.2] as [CGFloat] {
            let art = place(overlap)
            if (HeroFigure.hides(mask, letters: letters, art: art).max() ?? 1) < 0.36 { return Plan(name: name, art: art, front: true) }
        }
        return under
    }

    private func drawn(_ current: ModernArt?) -> some View {
        let plan = plan(current), fill = ModernStyle.accentFill(ModernStyle.accent(tint))
        func at(_ y: CGFloat) -> CGFloat { min(1, max(0, y / whole)) }
        // On a low cover the shade of the name runs into that of the foot.
        let footTop = whole - foot - 120
        let lastLine = plan.name.lines.last?.baseline ?? above, tail = plan.name.lines.last.map { $0.tails ? $0.size * 0.26 : 6 } ?? 0, shade = min(0.6, max(0.25, 0.7 * (current?.figure?.brightness ?? 0.6)))
        return ZStack(alignment: .topLeading) {
            ground
            if let current, let figure = current.figure {
                // The art's own colours, soft, behind the name.
                Image(uiImage: figure.haze).resizable().interpolation(.high).opacity(0.62)
                picture(figure.art, at: plan.art)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: at(plan.art.minY)), .init(color: .black, location: at(plan.art.minY + (plan.front ? 70 : 34)))], startPoint: .top, endPoint: .bottom))
                    .transition(.opacity).id(ObjectIdentifier(current.art))
            } else {
                ArenaColorGlass(colors: deck.colors)
            }
            LinearGradient(stops: [.init(color: ground.opacity(above > 0 ? 0.72 : 1), location: 0), .init(color: ground.opacity(shade), location: at(above + head)), .init(color: ground.opacity(shade), location: at(min(lastLine, footTop - 20))),
                                   .init(color: ground.opacity(0), location: at(min(lastLine + 44, footTop))), .init(color: ground.opacity(0), location: at(footTop)),
                                   .init(color: ground.opacity(0.84), location: at(whole - foot - 34)), .init(color: ground, location: 1)], startPoint: .top, endPoint: .bottom)
            ForEach(Array(plan.name.lines.enumerated()), id: \.offset) { _, line in line.view(from: 14, fill: fill) }
            if plan.front, let figure = current?.figure?.figure {
                picture(figure, at: plan.art)
                    .shadow(color: .black.opacity(0.65), radius: 7, y: 4)
                    .mask(LinearGradient(stops: [.init(color: .black, location: at(lastLine + tail)), .init(color: .clear, location: at(lastLine + tail + 54))], startPoint: .top, endPoint: .bottom))
                    .transition(.opacity)
            }
        }
        .frame(width: width, height: whole, alignment: .topLeading)
        .clipped()
        .padding(.top, -above)
        .accessibilityHidden(true)
    }

    private func picture(_ image: UIImage, at rect: CGRect) -> some View {
        Image(uiImage: image).resizable().interpolation(.high).frame(width: rect.width, height: rect.height).offset(x: rect.minX, y: rect.minY)
            .frame(width: width, height: whole, alignment: .topLeading)
    }
}

/// What a cover says at its foot: colours, bracket, record.
struct ModernCoverLines: View {
    let deck: LookDeckTileModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 9) {
                ArenaPips(colors: deck.colors, size: deck.colors.count > 4 ? 17 : 19)
                if let tag = deck.tag { Text(tag).foregroundStyle(ArenaMenuStyle.gold) }
            }
            if let bracket = deck.bracket { Text(bracket.title) }
            if let detail = deck.detail { Text(detail).foregroundStyle(Color(hex: 0xD8D2C6)) }
        }
        .font(.system(size: 15, weight: .semibold)).foregroundStyle(ModernStyle.ink)
        .lineLimit(1).minimumScaleFactor(13 / 15)
        .shadow(color: .black.opacity(0.9), radius: 3, y: 1)
    }
}
