import SwiftUI

// Tavern's pieces inside a game and behind what opens over a page (LookGame.swift): a panel is a tooled hide with a rolled rim,
// stitched, brass on its corners; an answer is an oak slat; a tab is a leather tongue; a few words lie on a strap.

/// Real leather in any colour: one picture of pale hide, dyed as it is drawn.
struct InnHide: View {
    let color: Color

    var body: some View { Image("inn-hide").resizable(resizingMode: .tile).colorMultiply(color).accessibilityHidden(true) }
}

private extension InnStyle {
    static let seam = StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [4, 3.4])
    static let thread = Color(hex: 0xE9C48A)
    static let rolled = LinearGradient(stops: [.init(color: Color(hex: 0xA86A42), location: 0), .init(color: Color(hex: 0x6B3A22), location: 0.3), .init(color: Color(hex: 0x3A1B0F), location: 1)],
                                       startPoint: .top, endPoint: .bottom)
}

struct InnPanel: View {
    let kind: LookPanel.Kind

    static func outline(_ kind: LookPanel.Kind) -> AnyShape { AnyShape(shape(kind)) }

    private static func shape(_ kind: LookPanel.Kind) -> RoundedRectangle { RoundedRectangle(cornerRadius: kind == .table ? 16 : kind == .menu ? 12 : 9, style: .continuous) }

    var body: some View {
        let shape = Self.shape(kind), rim: CGFloat = kind == .table ? 6 : kind == .menu ? 5 : 3.5
        InnHide(color: Color(hex: 0x6A3A25)).clipShape(shape)
            .overlay {
                // Firelight from the upper left, worn dark towards the foot.
                shape.fill(LinearGradient(stops: [.init(color: Color(hex: 0xFFB870, opacity: 0.1), location: 0), .init(color: InnStyle.night.opacity(0.22), location: 0.4), .init(color: InnStyle.night.opacity(0.55), location: 1)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay { shape.inset(by: rim + 3.5).stroke(Color.black.opacity(0.45), style: InnStyle.seam).offset(y: 1) }
            .overlay { shape.inset(by: rim + 3.5).stroke(InnStyle.thread.opacity(0.62), style: InnStyle.seam) }
            .overlay { shape.strokeBorder(InnStyle.rolled, lineWidth: rim) }
            .overlay { shape.inset(by: rim).stroke(Color.black.opacity(0.55), lineWidth: 1) }
            .overlay { shape.strokeBorder(InnStyle.outline, lineWidth: 1.25) }
            .overlay { if kind != .slip { corners(kind == .table ? 27 : 21) } }
            .background { shape.fill(.black.opacity(0.6)).offset(y: 7).blur(radius: 11) }
    }

    /// The caps reach over the rim, clear of what stands on the panel.
    private func corners(_ size: CGFloat) -> some View {
        let cap = Image("inn-corner").resizable().frame(width: size, height: size).shadow(color: .black.opacity(0.6), radius: 1.5, y: 1.5)
        return VStack {
            HStack { cap; Spacer(minLength: 0); cap.scaleEffect(x: -1) }
            Spacer(minLength: 0)
            HStack { cap.scaleEffect(y: -1); Spacer(minLength: 0); cap.scaleEffect(x: -1, y: -1) }
        }
        .padding(-4)
    }

    static let signals = LookSignals(
        playable: Color(hex: 0xFFC24A), land: Color(hex: 0x6BFF7A), ability: Color(hex: 0xC9A2FF), payable: Color(hex: 0xFF8F2E),
        target: Color(hex: 0xFFF8E2), selected: Color(hex: 0x5CF2DA), attacking: Color(hex: 0xFF3E24), blocking: Color(hex: 0x6CB8FF),
        source: Color(hex: 0xFFE28C), mine: Color(hex: 0xFFE7B4), theirs: Color(hex: 0xFF614A))
}

/// A brass nail.
struct InnNail: View {
    var size: CGFloat = 5

    var body: some View {
        Circle().fill(RadialGradient(colors: [Color(hex: 0xFFF0C0), Color(hex: 0xC98B3A), Color(hex: 0x6E3F14)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.75))
            .frame(width: size, height: size).shadow(color: .black.opacity(0.8), radius: 1, y: 1)
    }
}

/// One oak slat nailed to the panel. The chosen one is a strap dyed amber in a brass rim, a dangerous one is oxblood.
struct InnRow: View {
    let state: LookRow.State

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        Group {
            switch state {
            case .plain:
                Image("inn-oak").resizable().clipShape(shape)
                    .overlay(shape.fill(InnStyle.night.opacity(0.3)))
                    .overlay(shape.strokeBorder(LinearGradient(colors: [Color(hex: 0xD99555, opacity: 0.6), .black.opacity(0.65)], startPoint: .top, endPoint: .bottom), lineWidth: 1.25))
            case .chosen:
                InnHide(color: Color(hex: 0xB06A24)).clipShape(shape)
                    .overlay(shape.fill(LinearGradient(colors: [.clear, Color(hex: 0x3A1606, opacity: 0.55)], startPoint: .top, endPoint: .bottom)))
                    .overlay(shape.inset(by: 4.5).stroke(InnStyle.thread.opacity(0.7), style: InnStyle.seam))
                    .overlay(shape.strokeBorder(InnStyle.brass, lineWidth: 2))
            case .danger:
                InnHide(color: Color(hex: 0x9A1F18)).clipShape(shape)
                    .overlay(shape.fill(LinearGradient(colors: [.clear, Color(hex: 0x2A0303, opacity: 0.5)], startPoint: .top, endPoint: .bottom)))
                    .overlay(shape.inset(by: 4.5).stroke(Color(hex: 0xFFB9A4, opacity: 0.5), style: InnStyle.seam))
                    .overlay(shape.strokeBorder(LinearGradient(colors: [Color(hex: 0xE0685A), Color(hex: 0x4A0A08)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
            }
        }
        .overlay { if state == .plain { HStack { InnNail(); Spacer(minLength: 0); InnNail() }.padding(.horizontal, 4) } }
        .background { shape.fill(.black.opacity(0.5)).offset(y: 2.5) }
    }
}

/// A leather tongue at the table's edge.
struct InnTabFace: View {
    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 11, bottomLeadingRadius: 11, style: .continuous)
        InnHide(color: Color(hex: 0x7A4329)).clipShape(shape)
            .overlay(shape.fill(LinearGradient(colors: [.clear, InnStyle.night.opacity(0.5)], startPoint: .top, endPoint: .bottom)))
            .overlay(shape.inset(by: 4).stroke(InnStyle.thread.opacity(0.55), style: InnStyle.seam).padding(.trailing, -8))
            .overlay(shape.strokeBorder(InnStyle.brass, lineWidth: 1.75).padding(.trailing, -4))
            .clipShape(shape)
            .background { shape.fill(.black.opacity(0.6)).offset(x: -1, y: 3).blur(radius: 3) }
    }
}

/// A strap under a few words, its two edges stitched.
struct InnPlate: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        InnHide(color: Color(hex: 0x5A3120)).clipShape(shape)
            .overlay(shape.fill(LinearGradient(colors: [InnStyle.night.opacity(0.1), InnStyle.night.opacity(0.5)], startPoint: .top, endPoint: .bottom)))
            .overlay(shape.inset(by: 4).stroke(InnStyle.thread.opacity(0.42), style: InnStyle.seam))
            .overlay(shape.strokeBorder(InnStyle.rolled, lineWidth: 2))
            .overlay(shape.strokeBorder(InnStyle.outline, lineWidth: 0.75))
            .background { shape.fill(.black.opacity(0.55)).offset(y: 3).blur(radius: 4) }
    }
}

/// A leather tag; the one that counts is stamped from brass.
struct InnChip: View {
    let on: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        Group {
            if on {
                shape.fill(InnStyle.brass)
                    .overlay(shape.inset(by: 3).stroke(Color(hex: 0x6E3F14, opacity: 0.55), lineWidth: 1))
                    .overlay(shape.inset(by: 4).stroke(Color(hex: 0xFFF3CF, opacity: 0.5), lineWidth: 0.75))
                    .overlay(shape.strokeBorder(Color(hex: 0x4A260C), lineWidth: 1.25))
            } else {
                InnHide(color: Color(hex: 0x6F3E27)).clipShape(shape)
                    .overlay(shape.fill(LinearGradient(colors: [.clear, InnStyle.night.opacity(0.45)], startPoint: .top, endPoint: .bottom)))
                    .overlay(shape.inset(by: 3.5).stroke(InnStyle.thread.opacity(0.5), style: InnStyle.seam))
                    .overlay(shape.strokeBorder(InnStyle.outline, lineWidth: 1.25))
            }
        }
        .background { shape.fill(.black.opacity(0.5)).offset(y: 2) }
    }
}

/// A round tool beside a field or over a page: a stitched leather boss in a brass ring.
struct InnBoss: View {
    var pressed = false

    var body: some View {
        InnHide(color: Color(hex: 0x7A4329)).clipShape(Circle())
            .overlay(Circle().fill(RadialGradient(colors: [Color(hex: 0xFFB870, opacity: 0.16), InnStyle.night.opacity(pressed ? 0.7 : 0.5)], center: UnitPoint(x: 0.35, y: 0.25), startRadius: 2, endRadius: 40)))
            .overlay(Circle().inset(by: 4.5).stroke(InnStyle.thread.opacity(0.5), style: InnStyle.seam))
            .overlay(Circle().strokeBorder(InnStyle.brass, lineWidth: 2))
            .overlay(Circle().strokeBorder(InnStyle.outline, lineWidth: 0.75))
            .background { Circle().fill(.black.opacity(0.55)).offset(y: pressed ? 1 : 2.5).blur(radius: 2) }
    }
}

/// The wait: a cart wheel rolling, oak spokes in a brass tyre.
struct InnSpinnerSign: View {
    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height), line = max(2, side * 0.12)
            ZStack {
                ForEach(0..<4, id: \.self) { spoke in
                    Capsule().fill(LinearGradient(colors: [Color(hex: 0xE0A662), Color(hex: 0x8A5226)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(1.5, side * 0.085), height: side * 0.84).rotationEffect(.degrees(Double(spoke) * 45))
                }
                // One bright arc on the tyre, so its turning shows.
                Circle().inset(by: line / 2).stroke(AngularGradient(colors: [Color(hex: 0xFFF0C0), Color(hex: 0xD59A42), Color(hex: 0x7A4818), Color(hex: 0x7A4818), Color(hex: 0xD59A42), Color(hex: 0xFFF0C0)], center: .center), lineWidth: line)
                InnNail(size: side * 0.27)
            }
            .frame(width: side, height: side).position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
    }
}
