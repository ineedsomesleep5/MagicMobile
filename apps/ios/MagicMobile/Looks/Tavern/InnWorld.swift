import SwiftUI

// Settings' head, a table to join, the top of a deck's page and a card in a list, in this world (LookWorlds.swift).

// MARK: The head of a page over another

/// The title stands on the oak wall under the carved beam; a brass strip nailed along its foot keeps it from the page below.
struct InnPanelHead: View {
    let model: LookPanelHeadModel

    var body: some View {
        HStack(spacing: 6) {
            LookPanelHeadButton(role: .back, model: model) { InnIconFace(symbol: "chevron.left", lit: false) }
            Text(model.title).font(InnStyle.font(.title, 30)).foregroundStyle(Color(hex: 0xFFEFD2)).lineLimit(1).minimumScaleFactor(0.55).innOnWood().accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            LookPanelHeadButton(role: .close, model: model) { InnIconFace(symbol: "xmark", lit: false) }
        }
        .padding(.leading, model.back == nil ? 20 : 8).padding(.trailing, 8).padding(.top, 8).frame(height: 62)
        .padding(.bottom, 12)
        .background(alignment: .bottom) { InnStrip().shadow(color: .black.opacity(0.75), radius: 6, y: 6) }
    }
}

/// A brass strip with nails, as on the counter's edge.
struct InnStrip: View {
    var body: some View { Image("inn-strip").resizable().frame(height: 11).allowsHitTesting(false).accessibilityHidden(true) }
}

// MARK: A table to join

/// The table from above: the host's commander burnt into its top, a mug before everyone who sits there, an empty stool for you.
struct InnTableTile: View {
    let model: LookTableTileModel

    var body: some View {
        HStack(spacing: 12) {
            table.frame(width: 172, height: 172)
            VStack(alignment: .leading, spacing: 3) {
                Text(model.title).font(InnStyle.font(.title, 20)).foregroundStyle(Color(hex: 0xFFEFD2)).lineLimit(2).minimumScaleFactor(0.7).lineSpacing(-2)
                Text(model.host).font(InnStyle.label(16, .heavy)).foregroundStyle(InnStyle.picked).lineLimit(1).minimumScaleFactor(0.8)
                // Lines break between two things, not inside one.
                let words = (model.mood + model.leftOut).map { $0.count > 22 ? $0 : $0.replacingOccurrences(of: " ", with: "\u{00A0}") }
                if !words.isEmpty { Text(words.joined(separator: " · ")).font(InnStyle.label(14, .semibold)).lineLimit(3).minimumScaleFactor(0.93).fixedSize(horizontal: false, vertical: true) }
                Spacer(minLength: 4)
                HStack(spacing: 8) {
                    model.join
                    if let waited = model.waited { Text(waited).font(InnStyle.label(14, .semibold)).opacity(0.85).lineLimit(1).fixedSize() }
                }
            }
            .innOnWood().frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
        }
        .foregroundStyle(InnStyle.ink).frame(height: 178)
        .overlay(alignment: .bottom) { InnRule().offset(y: 7) }
    }

    private var table: some View {
        let count = max(1, model.seats.count), stool: CGFloat = count > 5 ? 32 : 40, top: CGFloat = 112
        return ZStack {
            Circle().fill(RadialGradient(colors: [Color(hex: 0xFF9A3C, opacity: 0.34), .clear], center: .center, startRadius: 30, endRadius: 92))
            ForEach(Array(model.seats.enumerated()), id: \.offset) { seat, name in
                let angle = Self.angle(seat, of: count)
                InnSeat(initial: name.map { $0.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?" }, seat: seat, size: stool)
                    .offset(x: cos(angle) * (top / 2 + stool * 0.3), y: sin(angle) * (top / 2 + stool * 0.3))
            }
            InnCaseView(kind: .table, commander: model.commander, colors: [], width: top)
                .background { Circle().fill(.black.opacity(0.75)).offset(x: 2, y: 6).blur(radius: 6) }
            ForEach(Array(model.seats.enumerated()), id: \.offset) { seat, name in
                if name != nil {
                    let angle = Self.angle(seat, of: count) + 0.42
                    Image("inn-mug-top").resizable().scaledToFit().frame(width: 27).shadow(color: .black.opacity(0.7), radius: 2, x: 1, y: 2)
                        .rotationEffect(.radians(angle + 0.9)).offset(x: cos(angle) * top * 0.35, y: sin(angle) * top * 0.35)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private static func angle(_ seat: Int, of count: Int) -> CGFloat { (-CGFloat.pi / 2) + (count == 2 ? .pi / 2 : count == 4 ? .pi / 4 : 0) + CGFloat(seat) * 2 * .pi / CGFloat(count) }
}

// MARK: A deck's own page

/// The front of the deck's box as close as it goes: the whole hide, the commander cut into it, its seams running down both sides.
struct InnDeckHero: View {
    let model: LookDeckHeroModel
    let size: CGSize

    var body: some View {
        InnCaseView(kind: .cover, commander: model.commander, colors: model.colors, art: model.art, width: max(size.width, size.height / InnCase.Kind.cover.tall))
            .frame(width: size.width, height: size.height, alignment: .top).clipped()
            .overlay {
                HStack { seam; Spacer(minLength: 0); seam }.padding(.horizontal, 9)
            }
            .overlay {
                LinearGradient(stops: [.init(color: InnStyle.night.opacity(0.5), location: 0), .init(color: .clear, location: 0.2), .init(color: .clear, location: 0.42), .init(color: InnStyle.night.opacity(0.78), location: 0.72)],
                               startPoint: .top, endPoint: .bottom)
            }
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.72), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
    }

    private var seam: some View {
        Line().stroke(Color(hex: 0xE9C48A, opacity: 0.75), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [7, 6]))
            .background { Line().stroke(.black.opacity(0.6), style: StrokeStyle(lineWidth: 5)).blur(radius: 1.5) }
            .frame(width: 2)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path { Path { $0.move(to: CGPoint(x: rect.midX, y: rect.minY)); $0.addLine(to: CGPoint(x: rect.midX, y: rect.maxY)) } }
    }
}

// MARK: A card in a list

/// One board of oak for every card, its picture painted straight onto the wood.
struct InnCardRow: View {
    let model: LookCardRowModel

    var body: some View {
        HStack(spacing: 8) {
            if model.quantity > 1 {
                Text("\(model.quantity)").font(InnStyle.font(.title, 15)).monospacedDigit().foregroundStyle(Color(hex: 0x3A160A)).minimumScaleFactor(0.7).lineLimit(1).padding(.horizontal, 3)
                    .frame(width: 27, height: 27).background { Circle().fill(InnStyle.brass).overlay(Circle().strokeBorder(Color(hex: 0x4A260C), lineWidth: 1)) }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(model.name).font(InnStyle.font(.title, 16.5)).foregroundStyle(Color(hex: 0xFFEFD2)).lineLimit(2).minimumScaleFactor(0.75).lineSpacing(-3)
                if let note = model.note { Text(note).font(InnStyle.label(13, .heavy)).foregroundStyle(Color(hex: 0xFFB84E)).lineLimit(1).minimumScaleFactor(0.9) }
            }
            .innOnWood()
            Spacer(minLength: 4)
            ShowcaseCost(cost: model.cost, size: 17)
            model.trailing
        }
        .padding(.leading, 92).padding(.trailing, 8).frame(minHeight: 58).frame(maxWidth: .infinity)
        .background(alignment: .leading) {
            ArenaArt(name: model.name, colors: model.colors, focus: 0.32, art: model.art).frame(width: 112)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.5), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
        }
        .background { InnPlank(dark: 0.34) }
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        .contentShape(Rectangle())
    }
}
