import SwiftUI

/// The phase, written on the seam by one brush stroke that runs on under the buttons to the edge of the table. It writes itself
/// when the phase changes and is a still picture the rest of the time.
///
/// It is drawn past its own frame on both sides: the frame is where the word stands, the stroke crosses the whole screen. Put it
/// under the buttons and don't clip it.
struct InkPhase: View {
    let model: LookPhaseModel
    @Environment(\.inkTint) private var deck
    @Environment(\.magicReduceMotion) private var reduceMotion
    /// What stands on the table while the next word is still to be written.
    @State private var written: Word?
    @State private var writing = false
    /// How far the brush has come, in points of the drawing.
    @State private var pen: CGFloat = InkPhase.length
    @State private var wet = 1.0

    /// The drawing's own size: a screen 390 wide, with the word's frame at 10...116.
    static let length: CGFloat = 390, frame: CGFloat = 106, start: CGFloat = 10
    private var scale: CGFloat { model.width / Self.frame }

    struct Word: Equatable {
        let title: String
        let yours: Bool
    }

    private var word: Word { Word(title: model.title, yours: model.yours) }

    var body: some View {
        let shown = written ?? word
        Color.clear
            .frame(width: model.width, height: 44 * scale)
            .overlay {
                ZStack {
                    if !shown.title.isEmpty {
                        if writing { line(shown).mask(alignment: .leading) { wipe } } else { line(shown) }
                    }
                }
                .opacity(wet)
                .frame(width: Self.length, height: 64)
                .rotationEffect(InkStyle.tilt)
                // A little lower than painted and raised, so the feet of the letters stay inside the frame too.
                .scaleEffect(x: scale, y: scale * 0.92)
                .offset(x: (Self.length / 2 - Self.start - Self.frame / 2) * scale, y: -8 * scale)
            }
            .overlay(alignment: .bottomTrailing) { turn.opacity(wet) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: word) { await write(word) }
    }

    /// Under the stroke's start, where the word has ended, on its own cut of ink. It keeps clear of the frame's foot, where an
    /// attacker that steps forward reaches in. Its right end reaches the edge of the first button.
    private var turn: some View {
        Text(String(localized: "Turn \(model.turn)")).font(InkStyle.font(.label, 13.5 * scale)).foregroundStyle(Color(hex: InkStyle.bone))
            .lineLimit(1).fixedSize()
            .padding(.leading, 6 * scale).padding(.trailing, 7 * scale).frame(height: 15 * scale)
            .background(InkSlab(cut: 4, rise: 0).fill(Color(hex: InkStyle.ink)))
            .rotationEffect(InkStyle.tilt)
            .offset(x: 9 * scale, y: -5 * scale)
    }

    private func line(_ word: Word) -> some View {
        let color = word.yours ? InkStyle.accent(deck) : InkStyle.coldInk
        return Group {
            if let picture = Self.painted(word.title) {
                ink(picture.name, color: color)
            } else {
                let end = Self.end(of: word.title)
                ZStack(alignment: .leading) {
                    ink("ink-phase-line", color: color).frame(width: Self.length - end + 6).offset(x: end - 6)
                    InkOutlined(text: word.title, size: Self.typeSize(word.title), color: color, edge: 3).modifier(InkSkew(degrees: -10)).offset(x: 7, y: -3)
                }
                .frame(width: Self.length, height: 64, alignment: .leading)
            }
        }
    }

    private func ink(_ name: String, color: UInt32) -> some View {
        Image(name + "-edge").resizable().foregroundStyle(Color(hex: InkStyle.ink))
            .overlay(Image(name).resizable().foregroundStyle(Color(hex: color)))
    }

    /// The brush's soft front edge, leaning with the letters. Everything left of it is written.
    private var wipe: some View {
        HStack(spacing: 0) {
            Rectangle().frame(width: 800)
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 18)
        }
        .frame(height: 90)
        .modifier(InkSkew(degrees: -20))
        .offset(x: pen - 800)
    }

    // MARK: Words

    /// The words that exist as brush writing, English only, and where each one ends.
    static func painted(_ title: String, english: Bool = InkPhase.english) -> (name: String, end: CGFloat)? {
        guard english else { return nil }
        switch title {
        case String(localized: "Main phase"), String(localized: "Main phase 2"): return ("ink-phase-main", 121)
        case String(localized: "Combat"): return ("ink-phase-attack", 106)
        case String(localized: "Blockers"): return ("ink-phase-block", 102)
        case String(localized: "End step"): return ("ink-phase-end", 92)
        default: return nil
        }
    }

    static let english = Bundle.main.preferredLocalizations.first?.hasPrefix("en") ?? true

    private static func typeSize(_ title: String) -> CGFloat { min(27, 98 / max(InkStyle.unit(title, .display), 0.01)) }
    private static func end(of title: String) -> CGFloat {
        painted(title)?.end ?? 13 + InkStyle.unit(title, .display) * typeSize(title)
    }

    // MARK: Writing

    /// The old line dries out, then the stroke comes in, writes the word in one go and runs out to the edge: 620 ms. A phase that
    /// changes again before that starts over with the newest word.
    @MainActor private func write(_ next: Word) async {
        guard let old = written, old != next else {
            written = next
            settle()
            return
        }
        withAnimation(.easeOut(duration: 0.09)) { wet = 0 }
        guard await pause(90) else { return }
        guard !reduceMotion, !next.title.isEmpty else {
            written = next
            writing = false
            withAnimation(.easeOut(duration: 0.06)) { wet = 1 }
            return
        }
        written = next
        writing = true
        pen = 0
        wet = 1
        // One frame with nothing written, or the first stroke has no start to grow from.
        guard await pause(16) else { return }
        withAnimation(.linear(duration: 0.06)) { pen = 8 }
        guard await pause(60) else { return }
        withAnimation(.linear(duration: 0.33)) { pen = Self.end(of: next.title) }
        guard await pause(330) else { return }
        withAnimation(.easeOut(duration: 0.2)) { pen = Self.length + 40 }
        guard await pause(200) else { return }
        settle()
    }

    private func settle() {
        writing = false
        pen = Self.length
        wet = 1
    }

    private func pause(_ milliseconds: Int) async -> Bool {
        try? await Task.sleep(for: .milliseconds(milliseconds))
        return !Task.isCancelled
    }
}
