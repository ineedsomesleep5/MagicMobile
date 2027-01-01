import SwiftUI

extension LookSkin {
    /// Ink on every page: black, bone and one flat bright colour. Nothing shines, so its metals and its fire are flat too.
    static let ink: LookSkin = {
        let bone = Color(hex: InkStyle.bone), black = Color(hex: InkStyle.ink), bright = Color(hex: InkStyle.accent(.many))
        func flat(_ color: Color) -> LinearGradient { LinearGradient(colors: [color, color], startPoint: .top, endPoint: .bottom) }
        var skin = LookSkin()
        skin.text = bone
        skin.dimming = 0.74
        skin.gold = bright
        skin.ember = bright
        skin.seam = bright
        skin.win = bright
        skin.loss = Color(hex: 0xB3AC9F)
        skin.metal = flat(bright)
        skin.pewter = flat(Color(hex: 0xA39D92))
        skin.goldFill = flat(bright)
        skin.onGold = black
        skin.orange = flat(bright)
        skin.orangeRim = bright
        skin.ground = black
        skin.glassTop = Color(hex: 0x1B1A20)
        skin.glassBottom = Color(hex: 0x131217)
        skin.hairline = flat(bone.opacity(0.2))
        // Narrow letters look smaller than the sizes the pages ask for.
        skin.title = { size, _ in InkStyle.font(.display, size * 1.08) }
        skin.label = { size, weight in InkStyle.font([.bold, .heavy, .black].contains(weight) ? .label : .text, max(13, size * 1.08)) }
        return skin
    }()
}

/// The page names that exist as brush writing, English only. Every other title is type.
enum InkTitles {
    static func painted(_ title: String, english: Bool = InkPhase.english) -> String? {
        guard english else { return nil }
        switch title {
        case "Decks": return "ink-title-decks"
        case "Ranked": return "ink-title-ranked"
        case "Profile": return "ink-title-profile"
        case "Options": return "ink-title-options"
        case "Settings": return "ink-title-settings"
        case "Friends": return "ink-title-friends"
        case "Tables": return "ink-title-tables"
        case "Gameplay": return "ink-title-gameplay"
        case "Look": return "ink-title-look"
        case "Board": return "ink-title-board"
        case "Audio": return "ink-title-audio"
        case "Display & Artwork": return "ink-title-display"
        case "Performance", "Game Performance": return "ink-title-performance"
        case "Support": return "ink-title-support"
        case "About": return "ink-title-about"
        case "Send feedback": return "ink-title-feedback"
        case "How to play": return "ink-title-play-how"
        case "Phase Stops": return "ink-title-stops"
        case "Sound Lab": return "ink-title-sound"
        case "What's new": return "ink-title-new"
        case "Downloads": return "ink-title-downloads"
        case "Victory", "VICTORY": return "ink-title-victory"
        case "Defeat", "DEFEAT": return "ink-title-defeat"
        case "Draw", "DRAW": return "ink-title-draw"
        default: return nil
        }
    }
}

/// Large capitals, broken into the lines that let them be largest.
struct InkShout: View {
    struct Fit: Equatable {
        var lines: [String]
        var size: CGFloat
        var line: CGFloat
        var height: CGFloat { line * CGFloat(lines.count) }
    }

    let fit: Fit
    var color: UInt32 = InkStyle.bone
    var edge: CGFloat = 4.5
    /// The hard shadow, right and down.
    var drop: CGFloat = 0
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        VStack(alignment: alignment, spacing: 0) {
            ForEach(Array(fit.lines.enumerated()), id: \.offset) { _, line in
                ZStack {
                    if drop > 0 { word(line, InkStyle.ink).offset(x: drop, y: drop * 1.2) }
                    word(line, color)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func word(_ line: String, _ color: UInt32) -> some View {
        Image(uiImage: InkSprite.outlined(line, face: .display, size: fit.size, color: color, edge: edge))
            // Capitals stand in the middle of their line, whatever the font leaves above and below them.
            .offset(y: Self.lift * fit.size)
            .frame(height: fit.line)
    }

    private static let font = InkStyle.uiFont(.display, 100)
    private static let cap = font.capHeight / 100
    private static let lift = ((font.ascender - font.descender) / 2 - font.ascender + font.capHeight / 2) / 100

    /// The largest letters that keep `text` within `width` and `height`; `tall` is the most a capital may measure.
    static func fit(_ text: String, width: CGFloat, height: CGFloat, tall: CGFloat, edge: CGFloat = 4.5, most: Int = 3) -> Fit {
        let words = text.uppercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return Fit(lines: [], size: 1, line: 0) }
        var best = Fit(lines: [words.joined(separator: " ")], size: 0, line: 0)
        for count in 1...min(most, words.count) {
            let lines = broken(words, into: count)
            let wide = lines.map { InkStyle.unit($0, .display) }.max() ?? 1
            let room = height / CGFloat(count) - 2 * edge - 1
            let size = min((width - 2 * edge) / max(wide, 0.01), room / cap, tall / cap)
            // More lines only when they make the letters clearly larger.
            if size > best.size * 1.08 { best = Fit(lines: lines, size: size, line: size * cap + 2 * edge + 1) }
        }
        return best
    }

    /// `words` in `count` lines, the widest as narrow as it can be.
    private static func broken(_ words: [String], into count: Int) -> [String] {
        guard count > 1, words.count >= count else { return [words.joined(separator: " ")] }
        var best: (width: CGFloat, lines: [String])?
        for first in 1...(words.count - count + 1) {
            let head = words[..<first].joined(separator: " ")
            let lines = [head] + broken(Array(words[first...]), into: count - 1)
            let width = lines.map { InkStyle.unit($0, .display) }.max() ?? 0
            if best.map({ width < $0.width }) ?? true { best = (width, lines) }
        }
        return best?.lines ?? [words.joined(separator: " ")]
    }
}

/// Everything that runs across a page climbs to the right by the same measure. Upright lines stay upright.
struct InkClimb: GeometryEffect {
    static let slope: CGFloat = 0.14
    var slope = InkClimb.slope

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(a: 1, b: -slope, c: 0, d: 1, tx: 0, ty: slope * size.width / 2))
    }
}

/// A picture that stays straight inside something that climbs, still covering all of it.
struct InkUpright<Picture: View>: View {
    @ViewBuilder let picture: () -> Picture

    var body: some View {
        GeometryReader { proxy in
            let more = proxy.size.width * InkClimb.slope
            picture()
                .frame(width: proxy.size.width, height: proxy.size.height + more)
                .modifier(InkClimb(slope: -InkClimb.slope))
                .offset(y: -more / 2)
        }
    }
}
