import SwiftUI
import UIKit

// An ability where a card would stand, the back of a card, a picture that opens a page, a person, a deck's big name, in this world
// (LookCards.swift).

// MARK: An ability

/// A stone tablet with an arched head: whose ability it is looks out of a window at the top, and what it does is cut into the pale
/// stone below, dark and large. Nothing else on the table is a pale tablet, so it is never taken for a card.
struct GateAbilityCard: View {
    let model: LookAbilityModel

    private var width: CGFloat { model.size.width }
    private var words: String { PromptDisplayText.clean(model.text) }
    /// What it does is the largest thing here, so a short text is set larger.
    private var scale: CGFloat { switch words.count { case ..<32: 0.135; case ..<60: 0.115; case ..<95: 0.098; default: 0.082 } }
    /// A long text takes room from the picture.
    private var window: CGFloat { model.size.height * (words.count > 190 ? 0.17 : words.count > 90 ? 0.24 : 0.32) }

    var body: some View {
        let bow = width * 0.13, rim = max(3, width * 0.035), tablet = GateNiche(bow: bow), face = tablet.inset(by: rim)
        ZStack(alignment: .top) {
            tablet.fill(LinearGradient(colors: [Color(hex: 0xFFFAF0), Color(hex: 0xC9B798)], startPoint: .top, endPoint: .bottom))
            face.fill(LinearGradient(colors: [Color(hex: 0xFBF3E6), Color(hex: 0xEADCC7)], startPoint: .top, endPoint: .bottom))
            Image("gate-stone").resizable().opacity(0.55).clipShape(face)
            VStack(spacing: 0) {
                head.frame(height: window)
                VStack(alignment: .leading, spacing: width * 0.025) {
                    Text(model.name).font(GateStyle.font(.title, size: max(11, width * 0.088))).foregroundStyle(GateStyle.goldLine).lineLimit(1).minimumScaleFactor(0.65)
                    LookAbilityWords(model: model, scale: scale, color: GateStyle.ink)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .padding(.horizontal, width * 0.045).padding(.top, width * 0.035)
                .padding(.bottom, model.loyalty == nil ? width * 0.03 : width * 0.19)
            }
            .padding(rim).clipShape(face)
            face.stroke(GateStyle.stoneSide, lineWidth: 1)
            tablet.strokeBorder(GateStyle.stoneLine, lineWidth: 1)
        }
        .overlay(alignment: .bottom) { if let loyalty = model.loyalty { cost(loyalty) } }
        .frame(width: width, height: model.size.height)
        .background(tablet.fill(.black.opacity(0.5)).offset(y: width * 0.03).blur(radius: width * 0.04))
    }

    /// The source in its window, its frame's colour as the light on the sill; without one, the carved sun.
    private var head: some View {
        ZStack(alignment: .bottom) {
            if let source = model.source {
                TavernArtCrop(card: source, zoneName: "Stack", tagReserve: 0).frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
            } else {
                LinearGradient(colors: [Color(hex: 0xFFFDF2), Color(hex: 0xFFD884)], startPoint: .top, endPoint: .bottom)
                GateSunRays().fill(Color(hex: 0xC98F2E, opacity: 0.55))
                if let icon = model.icon {
                    Image(uiImage: icon).renderingMode(.template).resizable().scaledToFit().foregroundStyle(GateStyle.ink).padding(.vertical, window * 0.2)
                }
            }
            Rectangle().fill(model.tint).frame(height: max(2.5, width * 0.022)).overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.6)).frame(height: 0.8) }
            Rectangle().fill(GateStyle.stoneLine.opacity(0.7)).frame(height: 0.8)
        }
    }

    private func cost(_ loyalty: String) -> some View {
        Text(loyalty).font(GateStyle.font(.number, size: width * 0.13)).monospacedDigit().foregroundStyle(.white)
            .frame(width: width * 0.4, height: width * 0.19)
            .background(GatePlate().fill(LinearGradient(colors: [Color(hex: 0x2A4A8A), GateStyle.navy], startPoint: .top, endPoint: .bottom)))
            .overlay(GatePlate().stroke(GateStyle.gold, lineWidth: max(1.2, width * 0.012)))
            .offset(y: width * 0.035)
    }
}

/// Half a sun on the lower edge, its rays cut wide enough for a small tablet.
struct GateSunRays: Shape {
    func path(in rect: CGRect) -> Path {
        let middle = CGPoint(x: rect.midX, y: rect.maxY), far = rect.width, near = rect.height * 0.5
        return Path { path in
            for ray in 0..<9 {
                let at = Double.pi * (Double(ray) + 0.5) / 9 + .pi, half = Double.pi / 9 * 0.27
                func point(_ angle: Double, _ radius: CGFloat) -> CGPoint { CGPoint(x: middle.x + cos(angle) * radius, y: middle.y + sin(angle) * radius) }
                path.move(to: point(at - half * 0.7, near))
                path.addLine(to: point(at - half, far)); path.addLine(to: point(at + half, far)); path.addLine(to: point(at + half * 0.7, near))
                path.closeSubpath()
            }
            path.addEllipse(in: CGRect(x: middle.x - near * 0.8, y: middle.y - near * 0.8, width: near * 1.6, height: near * 1.6))
        }
        .intersection(Path(rect))
    }
}

// MARK: The back of a card

/// The gate itself, open and full of light, on deep blue stone, with MagicMobile's M in the light. A pile leaves the M out: its number
/// stands there.
struct GateCardBack: View {
    var mark = true

    var body: some View {
        GeometryReader { proxy in
            let shape = RoundedRectangle(cornerRadius: proxy.size.width * 0.06, style: .continuous)
            Image("gate-back").resizable().interpolation(.high)
                .overlay {
                    if mark {
                        Text(verbatim: "M").font(GateStyle.font(.title, size: proxy.size.width * 0.47)).foregroundStyle(GateStyle.ink)
                            .shadow(color: .white.opacity(0.8), radius: 0, y: proxy.size.width * 0.006).fixedSize()
                    }
                }
                .clipShape(shape)
                .overlay(shape.strokeBorder(Color(hex: GateStyle.outline, opacity: 0.85), lineWidth: max(0.75, proxy.size.width * 0.012)))
        }
    }
}

// MARK: A picture that opens a page

/// A doorway in the wall: you look through the arch at what waits behind it, its name cut into the step.
struct GateDoor: View {
    let title: String
    let wide: Bool
    let art: AnyView

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size, long = !wide && title.count > 19, step = min(size.height * 0.38, wide || long ? 46 : 36), high = size.height - step, low = size.width / max(1, high) > 1.3
            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    art.frame(width: size.width * 0.86, height: high * (low ? 0.8 : 0.84)).clipped()
                        .offset(x: size.width * 0.07, y: high * (low ? 0.17 : 0.12))
                    Image(low ? "gate-wide" : "gate-bay").resizable().interpolation(.high).frame(width: size.width, height: high)
                }
                .frame(width: size.width, height: high, alignment: .topLeading)
                Text(title).font(GateStyle.font(.title, size: wide ? 25 : long ? 17 : 19)).foregroundStyle(GateStyle.ink).shadow(color: .white.opacity(0.9), radius: 0, y: 1)
                    .lineLimit(long ? 2 : 1).lineSpacing(-3).multilineTextAlignment(.center).minimumScaleFactor(0.7).padding(.horizontal, 10)
                    .frame(width: size.width, height: step)
                    .background { GateLedge() }
            }
        }
        .background(Rectangle().fill(GateStyle.shadow.opacity(0.4)).offset(y: 4).blur(radius: 6))
    }
}

// MARK: A person

/// Somebody at the table, seen in a small round gate: every chair has its own stone. An empty one looks out on the sky.
struct GateSeat: View {
    let initial: String?
    let seat: Int
    let size: CGFloat

    private static let stones: [(top: UInt32, foot: UInt32)] = [(0x35558F, 0x14264A), (0xB9602F, 0x7C3413), (0x3F7D63, 0x1D4A38), (0x7A5A9C, 0x46305F)]

    var body: some View {
        let ring = max(2.5, size * 0.11), stone = Self.stones[((seat % 4) + 4) % 4]
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(hex: 0xFFF9EC), Color(hex: 0xCDBB9E)], startPoint: .top, endPoint: .bottom))
            if size >= 34 { joints(ring) }
            Circle().strokeBorder(GateStyle.stoneLine, lineWidth: 1)
            Group {
                if let initial {
                    Circle().fill(LinearGradient(colors: [Color(hex: stone.top), Color(hex: stone.foot)], startPoint: .top, endPoint: .bottom))
                        .overlay { Text(initial).font(GateStyle.font(.title, size: size * 0.46)).foregroundStyle(Color(hex: 0xFFF1CF)).minimumScaleFactor(0.6) }
                } else {
                    Circle().fill(LinearGradient(stops: [.init(color: Color(hex: 0x5E9BEA), location: 0), .init(color: Color(hex: 0xB6D2F5), location: 0.6), .init(color: Color(hex: 0xFFEBD3), location: 1)], startPoint: .top, endPoint: .bottom))
                }
            }
            .overlay(Circle().strokeBorder(GateStyle.stoneLine.opacity(0.9), lineWidth: 0.9))
            .padding(ring)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// Between the wedge stones of the ring.
    private func joints(_ ring: CGFloat) -> some View {
        ForEach(0..<10, id: \.self) { at in
            Rectangle().fill(GateStyle.stoneLine.opacity(0.45)).frame(width: 0.8, height: ring).offset(y: (ring - size) / 2).rotationEffect(.degrees(Double(at) * 36 + 18))
        }
    }
}

// MARK: The deck's name on its page

/// Cut into the steps before its gate: a dark groove, the light on its lower edge.
struct GateDeckName: View {
    let text: String

    var body: some View {
        Text(text).font(GateStyle.font(.title, size: text.count > 34 ? 33 : text.count > 22 ? 39 : 46)).foregroundStyle(ArenaMenuStyle.text)
            .shadow(color: .white.opacity(LookSkin.night ? 0 : 0.9), radius: 0, y: 1)
            .lineLimit(2).minimumScaleFactor(0.5).multilineTextAlignment(.leading)
    }
}
