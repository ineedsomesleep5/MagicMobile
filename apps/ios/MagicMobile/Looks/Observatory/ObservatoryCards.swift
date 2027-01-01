import SwiftUI

// An ability where a card would stand, the back of a card, a picture that opens a page, a person, a deck's big name, in this world
// (LookCards.swift).

/// An ability is a plate of the instrument under a dome: its source in a small lens at the crown, ringed in its colour, and under it, as
/// large as it goes, what it does.
struct ObservatoryAbilityCard: View {
    let model: LookAbilityModel

    var body: some View {
        let w = model.size.width, h = model.size.height, bezel = max(2, w * 0.022), lens = min(w * 0.44, h * 0.32)
        let dome = ObservatoryDomeShape(rise: 0.17, corner: w * 0.08)
        ZStack {
            dome.fill(ObservatoryMetal.groove).shadow(color: ObservatoryStyle.shade.opacity(0.8), radius: w * 0.05, y: w * 0.025)
            dome.inset(by: bezel * 0.5).fill(ObservatoryMetal.lacquer)
            dome.inset(by: bezel).fill(RadialGradient(colors: [model.tint.opacity(0.5), model.tint.opacity(0)], center: UnitPoint(x: 0.5, y: 0.16), startRadius: 0, endRadius: w * 0.72))
            dome.inset(by: bezel * 0.5).stroke(ObservatoryMetal.rim, lineWidth: bezel)
            dome.inset(by: bezel * 1.5).stroke(model.tint, lineWidth: bezel * 0.7)
            VStack(spacing: 0) {
                if lensed { crown(lens).padding(.top, h * 0.045) } else { Color.clear.frame(height: h * 0.075) }
                if !model.name.isEmpty {
                    Text(model.name).font(ObservatoryStyle.font(.title, size: max(11, w * 0.088))).foregroundStyle(ObservatoryStyle.lit)
                        .lineLimit(w < 130 ? 1 : 2).minimumScaleFactor(0.6).multilineTextAlignment(.center).padding(.top, lensed ? h * 0.02 : 0)
                }
                Spacer(minLength: h * 0.01)
                LookAbilityWords(model: model, scale: model.text.count < 64 ? 0.112 : 0.094, color: ObservatoryStyle.title).multilineTextAlignment(.center).lineSpacing(-1)
                    .shadow(color: ObservatoryStyle.shade.opacity(0.9), radius: 1.5, y: 0.5)
                Spacer(minLength: h * 0.01)
                if model.loyalty != nil { Color.clear.frame(height: w * 0.1) }
            }
            .padding(.horizontal, w * 0.07).padding(.bottom, h * 0.035)
        }
        .frame(width: w, height: h)
        .overlay(alignment: .bottom) { if let loyalty = model.loyalty { shield(loyalty).offset(y: w * 0.07) } }
    }

    private var lensed: Bool { model.source != nil || model.icon != nil }

    private func crown(_ lens: CGFloat) -> some View {
        ZStack {
            Circle().fill(Color(hex: 0x060B26))
            if let source = model.source {
                TavernArtCrop(card: source, zoneName: "Stack", tagReserve: 0).frame(width: lens * 1.28, height: lens).frame(width: lens, height: lens).clipShape(Circle())
            } else if let icon = model.icon { sign(icon, lens * 0.56) }
            Circle().fill(LinearGradient(stops: [.init(color: .white.opacity(0.3), location: 0), .init(color: .white.opacity(0), location: 0.36)], startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().stroke(ObservatoryMetal.groove, lineWidth: lens * 0.1)
            Circle().stroke(ObservatoryMetal.rim, lineWidth: lens * 0.065)
        }
        .frame(width: lens, height: lens)
        .overlay(alignment: .bottomTrailing) {
            if model.source != nil, let icon = model.icon {
                sign(icon, lens * 0.24).frame(width: lens * 0.4, height: lens * 0.4)
                    .background(Circle().fill(ObservatoryMetal.lacquer).overlay(Circle().inset(by: 0.7).stroke(ObservatoryStyle.brassBright, lineWidth: 1.2))).offset(x: lens * 0.06, y: lens * 0.04)
            }
        }
    }

    private func sign(_ icon: UIImage, _ side: CGFloat) -> some View {
        Image(uiImage: icon).resizable().renderingMode(.template).scaledToFit().foregroundStyle(ObservatoryStyle.title).frame(width: side, height: side)
    }

    private func shield(_ loyalty: String) -> some View {
        let w = model.size.width
        return Text(loyalty).font(ObservatoryStyle.font(.number, size: max(13, w * 0.12))).foregroundStyle(ObservatoryStyle.title)
            .padding(.horizontal, w * 0.06).frame(minWidth: w * 0.28, minHeight: w * 0.19)
            .background(Capsule(style: .circular).fill(ObservatoryMetal.lacquer).overlay(Capsule(style: .circular).inset(by: 1).stroke(ObservatoryMetal.rim, lineWidth: max(1.6, w * 0.014)))
                .shadow(color: ObservatoryStyle.shade.opacity(0.8), radius: 3, y: 2))
    }
}

/// A plate under a round dome.
struct ObservatoryDomeShape: InsettableShape {
    /// How high the dome stands, of the width.
    let rise: CGFloat
    let corner: CGFloat
    var amount: CGFloat = 0

    func inset(by amount: CGFloat) -> ObservatoryDomeShape { var shape = self; shape.amount += amount; return shape }

    func path(in rect: CGRect) -> Path {
        let box = rect.insetBy(dx: amount, dy: amount), radius = max(0, min(corner - amount, box.width / 2)), high = min(box.width * rise, box.height * 0.5)
        return Path { path in
            path.move(to: CGPoint(x: box.minX, y: box.minY + high + radius))
            path.addQuadCurve(to: CGPoint(x: box.minX + radius * 0.8, y: box.minY + high * 0.86), control: CGPoint(x: box.minX, y: box.minY + high * 1.1))
            path.addCurve(to: CGPoint(x: box.maxX - radius * 0.8, y: box.minY + high * 0.86), control1: CGPoint(x: box.minX + box.width * 0.3, y: box.minY - high * 0.29), control2: CGPoint(x: box.maxX - box.width * 0.3, y: box.minY - high * 0.29))
            path.addQuadCurve(to: CGPoint(x: box.maxX, y: box.minY + high + radius), control: CGPoint(x: box.maxX, y: box.minY + high * 1.1))
            path.addLine(to: CGPoint(x: box.maxX, y: box.maxY - radius))
            path.addArc(center: CGPoint(x: box.maxX - radius, y: box.maxY - radius), radius: radius, startAngle: .zero, endAngle: .degrees(90), clockwise: false)
            path.addLine(to: CGPoint(x: box.minX + radius, y: box.maxY))
            path.addArc(center: CGPoint(x: box.minX + radius, y: box.maxY - radius), radius: radius, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
            path.closeSubpath()
        }
    }
}

// MARK: The back of a card

/// A ringed sun on night-blue lacquer, edged in brass: two planets pass on its orbit. MagicMobile's M is cast in the sun. It reads from 24
/// points up; the finer lines come with size.
struct ObservatoryCardBack: View {
    /// Takes a frame that isn't quite a card's (a pile's slot), instead of standing in it.
    var fills = false

    var body: some View {
        if fills { drawing } else { drawing.aspectRatio(63 / 88, contentMode: .fit) }
    }

    private var drawing: some View {
        Canvas { context, size in
            let w = size.width, h = size.height, middle = CGPoint(x: w / 2, y: h / 2), fine = w > 48
            let card = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: w * 0.07)
            func round(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2)) }
            func brass(_ box: CGRect) -> GraphicsContext.Shading {
                .linearGradient(Gradient(colors: [Color(hex: 0xFFE9B8), Color(hex: 0xC99A52), Color(hex: 0x7D5826), Color(hex: 0xE2B76E)]), startPoint: box.origin, endPoint: CGPoint(x: box.maxX, y: box.maxY))
            }
            let all = CGRect(origin: .zero, size: size)
            context.fill(card, with: brass(all))
            let edge = w * 0.05, field = CGRect(x: edge, y: edge, width: w - 2 * edge, height: h - 2 * edge), plate = Path(roundedRect: field, cornerRadius: w * 0.04)
            context.fill(plate, with: .radialGradient(Gradient(colors: [Color(hex: 0x3A5CB8), Color(hex: 0x182C6E), Color(hex: 0x0A1440)]), center: middle, startRadius: 0, endRadius: h * 0.56))
            context.stroke(plate, with: .color(Color(hex: 0x060A20)), lineWidth: max(0.6, w * 0.012))
            context.clip(to: plate)
            if fine {
                // The chart behind: rings and a compass of fine rays.
                for radius in [0.42, 0.56, 0.7] { context.stroke(round(w * radius), with: .color(Color(hex: 0xE9C98C, opacity: 0.3)), lineWidth: w * 0.006) }
                var rays = Path()
                for step in 0..<48 {
                    let turn = CGFloat(step) / 48 * 2 * .pi, far: CGFloat = step % 12 == 0 ? 0.68 : step % 6 == 0 ? 0.55 : 0.455
                    rays.move(to: CGPoint(x: middle.x + cos(turn) * w * 0.42, y: middle.y + sin(turn) * w * 0.42)); rays.addLine(to: CGPoint(x: middle.x + cos(turn) * w * far, y: middle.y + sin(turn) * w * far))
                }
                context.stroke(rays, with: .color(Color(hex: 0xE9C98C, opacity: 0.45)), lineWidth: w * 0.006)
                for (x, y) in [(0.17, 0.12), (0.83, 0.12), (0.17, 0.88), (0.83, 0.88)] as [(CGFloat, CGFloat)] { context.fill(star(CGPoint(x: w * x, y: h * y), w * 0.055), with: .color(Color(hex: 0xFFE3A3))) }
            }
            context.fill(round(w * 0.46), with: .radialGradient(Gradient(colors: [Color(hex: 0xFFD98A, opacity: 0.6), Color(hex: 0xFFD98A, opacity: 0)]), center: middle, startRadius: w * 0.18, endRadius: w * 0.46))
            // The orbit goes behind the sun, and its near side before it.
            orbit(context, w: w, middle: middle, near: false)
            let sun = round(w * 0.235)
            context.fill(round(w * 0.255), with: .color(Color(hex: 0x2A1906)))
            context.fill(sun, with: .radialGradient(Gradient(colors: [Color(hex: 0xFFF6DC), Color(hex: 0xF6CB77), Color(hex: 0xB97A2C), Color(hex: 0x6E4214)]), center: CGPoint(x: middle.x - w * 0.08, y: middle.y - w * 0.09), startRadius: 0, endRadius: w * 0.36))
            if fine {
                let mark = CGRect(x: middle.x - w * 0.19, y: middle.y - w * 0.235, width: w * 0.38, height: w * 0.38)
                context.fill(BrandMarkPaths.monogram(in: mark), with: .color(Color(hex: 0x14225A)))
            }
            orbit(context, w: w, middle: middle, near: true)
        }
    }

    private func star(_ at: CGPoint, _ size: CGFloat) -> Path {
        Path { path in
            for step in 0..<8 {
                let turn = CGFloat(step) * .pi / 4, far = step % 2 == 0 ? size : size * 0.26, point = CGPoint(x: at.x + cos(turn) * far, y: at.y + sin(turn) * far)
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
        }
    }

    private func orbit(_ context: GraphicsContext, w: CGFloat, middle: CGPoint, near: Bool) {
        var turned = context
        turned.translateBy(x: middle.x, y: middle.y); turned.rotate(by: .degrees(-32))
        let wide = w * 0.4, high = w * 0.185
        var half = Path()
        for step in 0...32 {
            let turn = (near ? 0 : CGFloat.pi) + CGFloat(step) / 32 * .pi, point = CGPoint(x: cos(turn) * wide, y: sin(turn) * high)
            if step == 0 { half.move(to: point) } else { half.addLine(to: point) }
        }
        turned.stroke(half, with: .color(Color(hex: 0x1C1206)), lineWidth: w * 0.07)
        turned.stroke(half, with: .color(Color(hex: near ? 0xFFE3A3 : 0xB98742)), lineWidth: w * 0.042)
        guard near else { return }
        for side in [-1, 1] as [CGFloat] {
            let at = CGPoint(x: side * wide, y: 0), box = CGRect(x: at.x - w * 0.07, y: -w * 0.07, width: w * 0.14, height: w * 0.14)
            turned.fill(Path(ellipseIn: box.insetBy(dx: -w * 0.014, dy: -w * 0.014)), with: .color(Color(hex: 0x1C1206)))
            turned.fill(Path(ellipseIn: box), with: .radialGradient(Gradient(colors: [.white, Color(hex: 0xBFD6FF), Color(hex: 0x4A68B8)]), center: CGPoint(x: at.x - w * 0.02, y: -w * 0.03), startRadius: 0, endRadius: w * 0.11))
        }
    }
}

// MARK: A picture that opens a page

/// A window in the dome: the picture behind glass in a brass frame with an arched top, its name at the sill.
struct ObservatoryDoor: View {
    let title: String
    let wide: Bool
    let art: AnyView

    var body: some View {
        let shape = ObservatoryPlateShape(corner: 20, bow: wide ? 16 : 11)
        // The picture fills the window and may not widen it.
        Color.clear.overlay { art }
            .overlay {
                LinearGradient(stops: [.init(color: Color(hex: 0x070D2E, opacity: 0), location: 0.34), .init(color: Color(hex: 0x070D2E, opacity: 0.72), location: 0.68), .init(color: Color(hex: 0x070D2E, opacity: 0.96), location: 1)], startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                Text(title).font(ObservatoryStyle.titleFont(wide ? 27 : 20)).foregroundStyle(ObservatoryStyle.title).multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.7)
                    .shadow(color: ObservatoryStyle.shade, radius: 3, y: 1).padding(.horizontal, wide ? 18 : 14).padding(.bottom, wide ? 14 : 11)
            }
            .clipShape(shape)
            .overlay {
                shape.inset(by: 4.2).stroke(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0)], startPoint: .topLeading, endPoint: .center), lineWidth: 1)
                shape.inset(by: 3.2).stroke(ObservatoryMetal.groove.opacity(0.85), lineWidth: 1.4)
                shape.inset(by: 1.4).stroke(ObservatoryMetal.rim, lineWidth: 2.8)
            }
            .shadow(color: ObservatoryStyle.shade.opacity(0.7), radius: 7, y: 4)
    }
}

// MARK: A person

/// A planet in a brass ring with a player's initial; an empty chair is an orbit nothing stands on yet.
struct ObservatorySeat: View {
    let initial: String?
    let seat: Int
    let size: CGFloat
    private static let worlds: [(UInt32, UInt32, UInt32)] = [(0xFFE9B4, 0xB9853A, 0x4E3110), (0xE4F0FF, 0x6C8FD6, 0x1E3272), (0xE0CCFF, 0x7A55C8, 0x2D1766), (0xFFC9BE, 0xBD4440, 0x521019)]

    var body: some View {
        if let initial {
            let world = Self.worlds[((seat % 4) + 4) % 4]
            ZStack {
                Circle().fill(ObservatoryMetal.groove)
                Circle().fill(ObservatoryMetal.rim).padding(0.8)
                Circle().fill(RadialGradient(stops: [.init(color: Color(hex: world.0), location: 0), .init(color: Color(hex: world.1), location: 0.42), .init(color: Color(hex: world.2), location: 1)],
                                             center: UnitPoint(x: 0.32, y: 0.22), startRadius: 0, endRadius: size * 0.8)).padding(0.8 + max(1.4, size * 0.05))
                Ellipse().fill(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0)], startPoint: .top, endPoint: .bottom)).frame(width: size * 0.5, height: size * 0.24).offset(y: -size * 0.27)
                ObservatoryInk(initial, size: size * 0.48, outline: max(1, size * 0.03))
            }
            .frame(width: size, height: size)
        } else {
            Circle().fill(Color(hex: 0x0B1642).opacity(0.8)).padding(size * 0.1)
                .overlay(Circle().inset(by: size * 0.05).stroke(ObservatoryStyle.brass.opacity(0.9), style: StrokeStyle(lineWidth: 1.4, dash: [size * 0.1, size * 0.08])))
                .frame(width: size, height: size)
        }
    }
}

// MARK: The deck's name on its page

/// One line as large as it goes; a long name takes two.
struct ObservatoryDeckName: View {
    let text: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach([50, 45, 40, 36] as [CGFloat], id: \.self) { Text(text).font(ObservatoryStyle.titleFont($0)).lineLimit(1).fixedSize() }
            Text(text).font(ObservatoryStyle.titleFont(34)).lineLimit(2).minimumScaleFactor(0.55).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(ObservatoryStyle.title)
        .shadow(color: ObservatoryStyle.shade.opacity(0.95), radius: 5, y: 1)
    }
}
