import SwiftUI

// An ability where a card would stand, the back of a card, a picture that opens a page, a person, a deck's big name, in this world
// (LookCards.swift).

// MARK: An ability

/// Black words on white paper, torn out of the page: no printed card looks like it and nothing else on the table is white. A strip of
/// its source's art is cut across the top; the words have all the rest.
struct InkAbilityCard: View {
    let model: LookAbilityModel
    @Environment(\.inkTint) private var tint

    private static let edge = InkRip(foot: 6, right: 5, rise: 3, seed: 52)

    var body: some View {
        let w = model.size.width, h = model.size.height, ink = Color(hex: InkStyle.ink), top = model.source == nil ? h * 0.15 : h * (w < 130 ? 0.23 : 0.3), drop = w * 0.07
        ZStack(alignment: .topLeading) {
            Self.edge.fill(ink).offset(x: w * 0.03, y: w * 0.035)
            Self.edge.fill(Color(hex: InkStyle.bone))
            ZStack(alignment: .topLeading) {
                Group {
                    if let source = model.source {
                        TavernArtCrop(card: source, zoneName: "Stack", tagReserve: 0).frame(width: w, height: top + drop).clipped()
                    } else {
                        Color(hex: InkStyle.accent(tint)).frame(width: w, height: top + drop)
                        Image("ink-halftone").resizable().foregroundStyle(ink.opacity(0.3)).frame(width: w, height: w / 3)
                    }
                }
                .clipShape(InkQuad(corners: [.zero, CGPoint(x: w, y: 0), CGPoint(x: w, y: top - drop), CGPoint(x: 0, y: top + drop)]))
                InkQuad(corners: [CGPoint(x: 0, y: top + drop - 1), CGPoint(x: w, y: top - drop - 1), CGPoint(x: w, y: top - drop + w * 0.03), CGPoint(x: 0, y: top + drop + w * 0.03)]).fill(ink)
            }
            .clipShape(Self.edge)
            VStack(alignment: .leading, spacing: 0) {
                // The name lies on the cut, climbing with it.
                Text(model.source == nil ? model.kind : model.name).font(InkStyle.font(.label, max(12, w * 0.1))).foregroundStyle(Color(hex: InkStyle.accent(tint)))
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.horizontal, w * 0.045).padding(.vertical, 1).background(InkSlab(cut: 4, rise: 0).fill(ink))
                    .modifier(InkClimb(slope: 0.14))
                    .frame(maxWidth: w * 0.88, alignment: .leading)
                LookAbilityWords(model: model, scale: 0.1, color: ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.leading, w * 0.035).padding(.top, w * 0.05)
            }
            .padding(.leading, w * 0.045).padding(.trailing, w * 0.07).padding(.top, top + drop - max(12, w * 0.1) * 0.95)
            .padding(.bottom, model.loyalty == nil ? w * 0.05 : w * 0.24)
            if let icon = model.icon {
                Image(uiImage: icon).renderingMode(.template).resizable().scaledToFit().foregroundStyle(Color(hex: InkStyle.bone))
                    .frame(width: w * 0.13, height: w * 0.13).padding(w * 0.03).background(InkSlab(cut: 4, rise: 1).fill(ink))
                    .frame(width: w, alignment: .trailing).offset(x: -w * 0.05, y: w * 0.05)
            }
            if let loyalty = model.loyalty {
                Text(loyalty).font(InkStyle.font(.display, max(15, w * 0.17))).foregroundStyle(ink).lineLimit(1)
                    .padding(.horizontal, w * 0.06).frame(height: w * 0.25).background(InkSlab(cut: 6, rise: 2).fill(Color(hex: InkStyle.accent(tint))))
                    .background(InkSlab(cut: 6, rise: 2).fill(ink).offset(x: 3, y: 3))
                    .frame(width: w, height: h, alignment: .bottomTrailing).offset(x: -w * 0.05, y: w * 0.02)
            }
        }
        .frame(width: w, height: h)
    }
}

// MARK: The back of a card

/// Ink's own back: black, one cut line of paper round it, and the M in one brush on a splash of paper. No bright colour: a back belongs
/// to either side of the table.
struct InkCardBack: View {
    /// On a pile the number stands on its foot, so the figure stands higher.
    var lifted = false

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height, bone = Color(hex: InkStyle.bone), card = RoundedRectangle(cornerRadius: w * 0.06)
            ZStack {
                card.fill(Color(hex: 0x131217))
                if w > 44 {
                    Image("ink-halftone").resizable().foregroundStyle(Color(hex: 0x2C2A35)).frame(width: w, height: w * 0.5).position(x: w / 2, y: h - w * 0.25)
                    Image("ink-halftone").resizable().foregroundStyle(Color(hex: 0x2C2A35)).frame(width: w, height: w * 0.5).rotationEffect(.degrees(180)).position(x: w / 2, y: w * 0.25)
                }
                InkSlab(cut: w * 0.05, rise: w * 0.02).stroke(bone, lineWidth: max(1, w * 0.032)).padding(w * 0.085)
                Image("ink-mark-blot").resizable().foregroundStyle(bone).frame(width: w * 0.8, height: w * 0.76).position(x: w * 0.53, y: h * (lifted ? 0.34 : 0.51))
                Image("ink-mark-m").resizable().scaledToFit().foregroundStyle(Color(hex: InkStyle.ink)).frame(width: w * 0.48, height: w * 0.42).position(x: w * 0.48, y: h * (lifted ? 0.325 : 0.485))
            }
            .clipShape(card)
            // The edge that parts black cards lying on each other.
            .overlay(card.strokeBorder(Color(hex: 0x4B4853), lineWidth: max(0.5, w * 0.012)))
        }
    }
}

// MARK: A picture that opens a page

/// A panel of the comic with its name across the foot, on the table's black and a print of the bright colour beside it.
struct InkDoor: View {
    let title: String
    let wide: Bool
    let art: AnyView
    @Environment(\.inkTint) private var tint

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height, slope: CGFloat = wide ? 0.05 : 0.08, lean = min(12, w * 0.05), fall = w * slope / 2
            let panel = InkQuad(corners: [CGPoint(x: lean, y: fall), CGPoint(x: w, y: 0), CGPoint(x: w - lean, y: h - fall), CGPoint(x: 0, y: h)])
            let name = InkShout.fit(title, width: w - lean - 20, height: wide ? 84 : min(70, h * 0.46), tall: wide ? 40 : 25, edge: 4, most: 2)
            ZStack(alignment: .topLeading) {
                panel.fill(Color(hex: InkStyle.accent(tint))).offset(x: -4, y: 5)
                ZStack(alignment: .bottomLeading) {
                    Color(hex: InkStyle.ink)
                    art.frame(width: w, height: h).clipped()
                    VStack(spacing: -1) {
                        Image("ink-sheet-edge").resizable().frame(width: w + 8, height: 26)
                        Rectangle().frame(width: w + 8, height: max(10, name.height * 0.42))
                    }
                    .foregroundStyle(Color(hex: InkStyle.ink)).modifier(InkClimb(slope: slope)).offset(x: -4, y: fall)
                    InkShout(fit: name, edge: 4, drop: 3).fixedSize().modifier(InkClimb(slope: slope)).padding(.leading, 8).padding(.bottom, 8)
                }
                .frame(width: w, height: h, alignment: .bottomLeading)
                .clipShape(panel)
                panel.stroke(Color(hex: InkStyle.ink), lineWidth: 3)
            }
        }
        // The print beside it takes room too.
        .padding(.leading, 4).padding(.bottom, 5)
    }
}

// MARK: A person

/// A plate cut like every other, with a letter; four papers tell four people apart. An empty chair is only its outline.
struct InkSeat: View {
    let initial: String?
    let seat: Int
    let size: CGFloat
    @Environment(\.inkTint) private var tint

    var body: some View {
        let shape = InkSlab(cut: size * 0.14, rise: size * 0.05)
        if let initial {
            shape.fill(Color(hex: paper)).overlay {
                Text(initial).font(InkStyle.font(.display, size * 0.58)).foregroundStyle(Color(hex: InkStyle.ink)).lineLimit(1).minimumScaleFactor(0.5)
            }
        } else {
            shape.strokeBorder(Color(hex: InkStyle.bone, opacity: 0.62), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
        }
    }

    private var paper: UInt32 {
        switch seat % 4 {
        case 0: InkStyle.accent(tint)
        case 1: InkStyle.bone
        case 2: InkStyle.coldInk
        default: 0xFF8A76
        }
    }
}

// MARK: The deck's name

struct InkDeckName: View {
    let text: String
    @State private var width: CGFloat = 0

    private static let slope: CGFloat = 0.07

    var body: some View {
        // Before the first layout the screen's own width is a good guess; on a wide screen the column is narrower.
        let room = width > 0 ? width : min(UIScreen.main.bounds.width, UIScreen.main.bounds.height) - 32
        let fit = InkShout.fit(text, width: room + 4, height: 108, tall: min(54, room * 0.15), edge: 5, most: 2)
        // The line climbs to the right, so its left end hangs this far under its own frame, and its right end as far over it.
        let climb = (fit.lines.map { InkStyle.unit($0, .display) }.max() ?? 0) * fit.size * Self.slope
        InkShout(fit: fit, edge: 5, drop: 4).fixedSize().modifier(InkClimb(slope: Self.slope)).offset(x: -6)
            .frame(maxWidth: .infinity, alignment: .leading).frame(height: fit.height + climb)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .accessibilityElement().accessibilityLabel(text)
    }
}
