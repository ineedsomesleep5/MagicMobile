import CoreText
import SwiftUI
import UIKit

/// MagicMobile's brand, "Walnut & Ember" (chosen 2026-10-01): dark carved walnut, tooled
/// leather, parchment ink, brass edges and the ember coral of the app icon. Panels, buttons
/// and icon buttons draw with the tavern kit (Board/BoardChrome.swift) when its assets are
/// installed, and fall back to these colours alone.
enum BrandTheme {
    /// With a new look on, each is that look's own colour for the same job.
    private static var own: Bool { LookSkin.look != .today }
    static var canvas: Color { own ? ArenaGlass.ground : Color(red: 27 / 255, green: 18 / 255, blue: 11 / 255) }          // #1b120b walnut
    static var surface: Color { own ? ArenaGlass.bottom : Color(red: 43 / 255, green: 27 / 255, blue: 17 / 255) }         // #2b1b11 leather
    static var surfaceRaised: Color { own ? ArenaGlass.top : Color(red: 58 / 255, green: 36 / 255, blue: 22 / 255) }      // #3a2416
    static var border: Color { own ? ArenaMenuStyle.veil(0.3) : Color(red: 138 / 255, green: 106 / 255, blue: 60 / 255) } // #8a6a3c dim brass
    static var ink: Color { own ? ArenaMenuStyle.text : Color(red: 243 / 255, green: 230 / 255, blue: 200 / 255) }        // #f3e6c8 parchment
    static var inkSecondary: Color { own ? ArenaMenuStyle.dim : Color(red: 194 / 255, green: 171 / 255, blue: 134 / 255) }
    static var brass: Color { own ? ArenaMenuStyle.gold : Color(red: 0.88, green: 0.68, blue: 0.36) }
    static var brassGradient: LinearGradient {
        LinearGradient(colors: own ? [ArenaMenuStyle.gold, ArenaMenuStyle.gold] : [Color(red: 1, green: 0.88, blue: 0.56), Color(red: 0.80, green: 0.56, blue: 0.22)],
                       startPoint: .top, endPoint: .bottom)
    }
    static let ember = Color(red: 1, green: 128 / 255, blue: 88 / 255)                 // #ff8058
    static let emberLight = Color(red: 1, green: 157 / 255, blue: 126 / 255)           // #ff9d7e
    static let rust = Color(red: 167 / 255, green: 68 / 255, blue: 41 / 255)           // #a74429
    static let emberInk = Color(red: 34 / 255, green: 23 / 255, blue: 19 / 255)        // #221713, text on ember
    static var danger: Color { own ? LookSkin.current.loss : Color(red: 1, green: 112 / 255, blue: 100 / 255) }           // #ff7064, destructive text on dark
    // The icon's own values, measured from design/brand/icon-master-2026-09-23.png.
    static let markCoral = Color(red: 253 / 255, green: 102 / 255, blue: 72 / 255)
    static let markCream = Color(red: 248 / 255, green: 246 / 255, blue: 241 / 255)
    static let markTile = Color(red: 26 / 255, green: 27 / 255, blue: 32 / 255)

    static let emberGradient = LinearGradient(colors: [emberLight, ember, Color(red: 0.93, green: 0.42, blue: 0.27)],
                                              startPoint: .top, endPoint: .bottom)
}

// MARK: - Ambient motion

private struct BrandAmbientMotionKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// False while something covers the menu (Deck Studio, settings, a game), so the
    /// backdrop, hero card, glints and sparks stop drawing frames nobody can see.
    var brandAmbientMotion: Bool {
        get { self[BrandAmbientMotionKey.self] }
        set { self[BrandAmbientMotionKey.self] = newValue }
    }

    /// True once nobody has touched the menus for a while (ScreenActivity.menu): their motion holds its current frame, so an
    /// untouched menu stops redrawing, and the next touch carries on from there. Unlike `brandAmbientMotion` nothing resets.
    var ambientResting: Bool {
        get { self[AmbientRestingKey.self] }
        set { self[AmbientRestingKey.self] = newValue }
    }
}

private struct AmbientRestingKey: EnvironmentKey {
    static let defaultValue = false
}

// MARK: - The mark

/// The app icon's mark: cream monogram under a coral card with a four-point sparkle.
/// `glint` makes the sparkle catch the light now and then.
struct BrandMark: View {
    var size: CGFloat = 72
    var glint = true
    var tile = false
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.brandAmbientMotion) private var ambient
    @Environment(\.ambientResting) private var resting
    @State private var start = Date()

    var body: some View {
        let still = reduceMotion || !glint || !ambient || resting
        // Frames only during the glint itself (0.6 s of every 4.5 s).
        TimelineView(BurstTimelineSchedule(start: start, cycle: 4.5, active: 0.6, paused: still)) { timeline in
            let t = still ? 0 : max(0, timeline.date.timeIntervalSince(start))
            // A glint every 4.5 s: a quick swell, then settle.
            let phase = t.truncatingRemainder(dividingBy: 4.5)
            let flash = phase < 0.6 ? sin(.pi * phase / 0.6) : 0
            Canvas { context, canvasSize in
                let rect = CGRect(origin: .zero, size: canvasSize)
                if tile {
                    context.fill(Path(roundedRect: rect, cornerRadius: canvasSize.width * 0.22, style: .continuous),
                                 with: .color(BrandTheme.markTile))
                }
                let mark = tile ? rect.insetBy(dx: canvasSize.width * 0.04, dy: canvasSize.height * 0.04) : rect
                context.fill(BrandMarkPaths.cardFrame(in: mark), with: .color(BrandTheme.markCoral))
                let c = BrandMarkPaths.sparkleCenter
                let center = CGPoint(x: mark.minX + c.x * mark.width, y: mark.minY + c.y * mark.height)
                if flash > 0.01 {
                    var glow = context
                    glow.blendMode = .plusLighter
                    glow.opacity = flash * 0.9
                    let r = mark.width * 0.2
                    glow.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                              with: .radialGradient(Gradient(colors: [BrandTheme.emberLight, .clear]), center: center,
                                                    startRadius: 0, endRadius: r))
                }
                var spark = context
                let scale = 1 + 0.14 * flash
                spark.translateBy(x: center.x, y: center.y)
                spark.scaleBy(x: scale, y: scale)
                spark.rotate(by: .degrees(12 * flash))
                spark.translateBy(x: -center.x, y: -center.y)
                spark.fill(BrandMarkPaths.sparkle(in: mark), with: .color(flash > 0.5 ? BrandTheme.emberLight : BrandTheme.markCoral))
                // Walnut & Ember: the monogram is cast in brass.
                context.fill(BrandMarkPaths.monogram(in: mark),
                             with: .linearGradient(Gradient(colors: [Color(red: 1, green: 0.9, blue: 0.62), Color(red: 0.82, green: 0.58, blue: 0.24)]),
                                                   startPoint: CGPoint(x: mark.midX, y: mark.minY), endPoint: CGPoint(x: mark.midX, y: mark.maxY)))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The sparkle from the mark on its own, for dividers and accents.
struct BrandSparkle: View {
    var size: CGFloat = 10
    var color: Color = BrandTheme.ember

    var body: some View {
        Canvas { context, canvasSize in
            // Scale the traced sparkle so its own bounds fill the canvas.
            let s = BrandMarkPaths.sparkleSize, c = BrandMarkPaths.sparkleCenter
            let unit = CGRect(x: canvasSize.width / 2 - c.x * canvasSize.width / s.width,
                              y: canvasSize.height / 2 - c.y * canvasSize.height / s.height,
                              width: canvasSize.width / s.width, height: canvasSize.height / s.height)
            context.fill(BrandMarkPaths.sparkle(in: unit), with: .color(color))
        }
        .frame(width: size, height: size * BrandMarkPaths.sparkleSize.height / BrandMarkPaths.sparkleSize.width)
        .accessibilityHidden(true)
    }
}

// MARK: - Backdrop

/// Animated menu background: a warm hearth glow below, a faint fan of cards carrying the
/// sparkle (the logo's own motif) and ember sparks rising through the room. Static under
/// Reduce Motion.
struct BrandBackdrop: View {
    /// Looked up once, not on every frame of the sparks.
    private static let wall = UIImage(named: "menu-backdrop-tavern")
    var cards = true
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.brandAmbientMotion) private var ambient
    @Environment(\.ambientResting) private var resting
    @ObservedObject private var heat = DeviceHeat.shared
    @State private var start = Date()

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                BrandTheme.canvas
                // Walnut & Ember: the rendered 3D tavern room (2026-10-04), else the flat tavern wall.
                if TavernRoomBackdrop.available {
                    TavernRoomBackdrop()
                } else if let wall = Self.wall {
                    Image(uiImage: wall)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                }
                RadialGradient(colors: [BrandTheme.ember.opacity(0.22), BrandTheme.rust.opacity(0.08), .clear],
                               center: UnitPoint(x: 0.5, y: 1.08), startRadius: 0, endRadius: proxy.size.height * 0.62)
                RadialGradient(colors: [Color.white.opacity(0.06), .clear], center: UnitPoint(x: 0.5, y: -0.05),
                               startRadius: 0, endRadius: proxy.size.height * 0.5)
                if reduceMotion || !ambient {
                    Canvas { context, size in draw(&context, size, t: 0) }
                } else {
                    // The shared grid: on its own clock this falls between the room's frames and the screen updates twice as often.
                    TimelineView(AmbientTimelineSchedule(interval: heat.ambientInterval, paused: resting)) { timeline in
                        let t = timeline.date.timeIntervalSince(start)
                        Canvas { context, size in draw(&context, size, t: t) }
                    }
                }
                RadialGradient(colors: [.clear, .black.opacity(0.6)], center: .center,
                               startRadius: min(proxy.size.width, proxy.size.height) * 0.4,
                               endRadius: max(proxy.size.width, proxy.size.height) * 0.78)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize, t: Double) {
        // The tavern wall replaces the card fan; the sparks stay.
        if cards && Self.wall == nil && !TavernRoomBackdrop.available { drawFan(&context, size, t: t) }
        // Ember sparks rising from the hearth.
        for i in 0..<42 {
            let seed = Double(i) * 12.9898
            let r1 = frac(sin(seed) * 43758.5453), r2 = frac(sin(seed * 1.7) * 24634.6345), r3 = frac(sin(seed * 2.3) * 93245.1)
            let life = frac(t * (0.03 + 0.045 * r1) + r2)
            let x = size.width * r3 + sin(t * (0.35 + r1) + seed) * 20
            let y = size.height * (1.04 - life * 1.08)
            let radius = 0.7 + 1.7 * r1 * (1 - life * 0.5)
            var spark = context
            spark.blendMode = .plusLighter
            spark.opacity = sin(.pi * life) * (0.4 + 0.35 * sin(t * 2.6 + seed)) * (1 - life * 0.4)
            spark.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                       with: .color(i % 5 == 0 ? BrandTheme.emberLight : BrandTheme.ember))
        }
    }

    /// Three card outlines fanned like the logo, breathing slowly.
    private func drawFan(_ context: inout GraphicsContext, _ size: CGSize, t: Double) {
        let cardWidth = min(size.width, size.height) * 0.62
        let cardHeight = cardWidth / 0.716
        let pivot = CGPoint(x: size.width / 2, y: size.height * 0.42 + cardHeight * 0.5)
        let breathe = sin(t * 0.35) * 1.5
        for (index, angle) in [-16.0, 16.0, 0.0].enumerated() {
            var card = context
            card.translateBy(x: pivot.x, y: pivot.y)
            card.rotate(by: .degrees(angle + (angle == 0 ? 0 : (angle > 0 ? breathe : -breathe))))
            let rect = CGRect(x: -cardWidth / 2, y: -cardHeight, width: cardWidth, height: cardHeight)
            let shape = Path(roundedRect: rect, cornerRadius: cardWidth * 0.08, style: .continuous)
            card.fill(shape, with: .color(BrandTheme.canvas.opacity(index == 2 ? 0.85 : 0.6)))
            card.stroke(shape, with: .color(index == 2 ? BrandTheme.ember.opacity(0.16) : Color.white.opacity(0.05)),
                        lineWidth: 1.2)
        }
        // The sparkle glows faintly on the front card.
        let glow = 0.5 + 0.5 * sin(t * 0.7)
        let sparkleWidth = cardWidth * 0.34
        let center = CGPoint(x: pivot.x, y: pivot.y - cardHeight * 0.55)
        let s = BrandMarkPaths.sparkleSize, c = BrandMarkPaths.sparkleCenter
        let unit = CGRect(x: center.x - c.x * sparkleWidth / s.width, y: center.y - c.y * sparkleWidth / s.width,
                          width: sparkleWidth / s.width, height: sparkleWidth / s.width)
        var halo = context
        halo.blendMode = .plusLighter
        halo.opacity = 0.12 + 0.08 * glow
        halo.fill(Path(ellipseIn: CGRect(x: center.x - sparkleWidth, y: center.y - sparkleWidth,
                                         width: sparkleWidth * 2, height: sparkleWidth * 2)),
                  with: .radialGradient(Gradient(colors: [BrandTheme.ember, .clear]), center: center,
                                        startRadius: 0, endRadius: sparkleWidth))
        var spark = context
        spark.opacity = 0.1 + 0.06 * glow
        spark.fill(BrandMarkPaths.sparkle(in: unit), with: .color(BrandTheme.ember))
    }

    private func frac(_ x: Double) -> Double { x - floor(x) }
}

// MARK: - Typography and surfaces

/// The tavern's display face, Cormorant SC Bold (Caleb, 2026-10-14): titles, panel titles, the
/// deck name and brand plaques only. Everything else stays in the system serif, because
/// Cormorant's short lowercase reads small at body sizes. `size` is the old serif size; the face
/// is set 10% larger to match its cap height, with lining figures so "1v1" never reads "ivi".
enum TavernDisplayFont {
    static let postScriptName = "CormorantSC-Bold"
    static let scale: CGFloat = 1.1

    static func uiFont(_ size: CGFloat) -> UIFont {
        guard let base = UIFont(name: postScriptName, size: size * scale) else {
            let system = UIFont.systemFont(ofSize: size, weight: .heavy)
            return system.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? system
        }
        let lining: [UIFontDescriptor.FeatureKey: Int] = [.type: kNumberCaseType, .selector: kUpperCaseNumbersSelector]
        return UIFont(descriptor: base.fontDescriptor.addingAttributes([.featureSettings: [lining]]), size: base.pointSize)
    }

    static func font(_ size: CGFloat) -> Font { Font(uiFont(size)) }
}

extension View {
    /// Display type, as on the download site.
    func brandTitle(_ size: CGFloat) -> some View {
        font(TavernDisplayFont.font(size))
            .tracking(-0.3)
            .foregroundStyle(BrandTheme.ink)
            .shadow(color: .black.opacity(0.6), radius: 10, y: 4)
    }

    func brandPanel(padding: CGFloat = 18) -> some View { modifier(BrandPanel(padding: padding)) }
}

/// A thin rule with the brand sparkle at its center and an optional small label.
struct BrandDivider: View {
    var title: String? = nil

    var body: some View {
        HStack(spacing: 9) {
            line(leading: true)
            BrandSparkle(size: 9, color: BrandTheme.brass)
            if let title {
                Text(title.uppercased())
                    .font(ArenaMenuStyle.title(11, .heavy)).tracking(2.4)
                    .foregroundStyle(BrandTheme.brassGradient)
                    .fixedSize()
                BrandSparkle(size: 9, color: BrandTheme.brass)
            }
            line(leading: false)
        }
        .accessibilityHidden(title == nil)
    }

    private func line(leading: Bool) -> some View {
        Rectangle()
            .fill(LinearGradient(colors: [BrandTheme.brass.opacity(0), BrandTheme.brass.opacity(0.8)],
                                 startPoint: leading ? .leading : .trailing, endPoint: leading ? .trailing : .leading))
            .frame(height: 1)
    }
}

/// Dark gameplay surface with a hairline border and a warm edge of light along the top.
struct BrandPanel: ViewModifier {
    var padding: CGFloat = 18
    private let radius: CGFloat = 16

    @ViewBuilder
    func body(content: Content) -> some View {
        if TavernUIKit.available {
            content
                .padding(padding)
                .modifier(TavernPanelChrome(tavern: true, cornerRadius: 12))
                .shadow(color: .black.opacity(0.45), radius: 16, y: 8)
        } else {
            plain(content)
        }
    }

    private func plain(_ content: Content) -> some View {
        content
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(colors: [BrandTheme.surface.opacity(0.96), Color(red: 0.11, green: 0.115, blue: 0.13).opacity(0.97)],
                                         startPoint: .top, endPoint: .bottom))
            }
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(BrandTheme.border, lineWidth: 1)
            }
            .overlay(alignment: .top) {
                LinearGradient(colors: [.clear, BrandTheme.ember.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(height: 1)
                    .padding(.horizontal, radius)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(0.45), radius: 16, y: 8)
    }
}

// MARK: - Buttons

/// Ember call to action (dark ink on coral) or a dark secondary button with a hairline
/// border (red text for a destructive choice). Presses sink a pixel, darken and click, like
/// the site's download buttons.
struct BrandButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, destructive }
    var kind: Kind = .primary

    func makeBody(configuration: Configuration) -> some View {
        if LookSkin.look == .today {
            BrandButtonFace(label: configuration.label, pressed: configuration.isPressed, kind: kind)
        } else {
            ArenaButtonStyle(kind: kind == .primary ? .primary : kind == .destructive ? .danger : .secondary, fontSize: 18, fullWidth: true).makeBody(configuration: configuration)
        }
    }
}

/// A real view (not inline style code) so enabled state and Reduce Motion always arrive
/// through the environment, even when another style forwards to this one.
private struct BrandButtonFace<Label: View>: View {
    let label: Label
    let pressed: Bool
    let kind: BrandButtonStyle.Kind
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.magicReduceMotion) private var reduceMotion
    @Environment(\.brandAmbientMotion) private var ambient

    @Environment(\.arenaBoard) private var arena

    var body: some View {
        if arena { arenaFace } else if TavernUIKit.available { tavernFace } else { plainFace }
    }

    /// The Arena menus: the board's capsule plaques (ember for the call to action, leather for the rest).
    private var arenaFace: some View {
        let primary = kind == .primary
        return label
            .pressSound(primary ? .uiConfirm : nil, isPressed: pressed)
            .font(ArenaMenuStyle.title(primary ? 19 : 16))
            .foregroundStyle(primary ? Color(red: 1, green: 0.94, blue: 0.78)
                             : kind == .destructive ? Color(red: 1, green: 0.8, blue: 0.72) : TavernPalette.parchment)
            .shadow(color: .black.opacity(0.75), radius: 1, y: 1)
            .padding(.horizontal, 22)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: primary ? 52 : 46)
            .contentShape(Capsule())
            .background {
                Group {
                    switch kind {
                    case .primary: TavernFill(material: .ember)
                    case .secondary: TavernFill(material: .leather)
                    case .destructive: TavernFill(material: .leather).overlay(MagicPalette.oxblood.opacity(0.7))
                    }
                }
                .clipShape(Capsule())
                .padding(3)
            }
            .overlay { TavernCapsuleRim() }
            .shadow(color: primary ? BrandTheme.ember.opacity(isEnabled ? 0.5 : 0) : .black.opacity(0.45),
                    radius: primary ? 12 : 4, y: primary ? 0 : 2)
            .saturation(isEnabled ? 1 : 0.15)
            .opacity(isEnabled ? 1 : 0.55)
            .brightness(pressed ? 0.06 : 0)
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: pressed)
    }

    /// Walnut & Ember: a riveted brass plaque, ember glass for the call to action, leather for
    /// the rest, oxblood leather for a destructive choice.
    private var tavernFace: some View {
        let primary = kind == .primary
        let shape = RoundedRectangle(cornerRadius: 21, style: .continuous)
        return label
            .pressSound(primary ? .uiConfirm : nil, isPressed: pressed)
            .font(TavernDisplayFont.font(primary ? 19 : 17))
            .foregroundStyle(primary ? Color(red: 1, green: 0.91, blue: 0.66)
                             : kind == .destructive ? Color(red: 1, green: 0.8, blue: 0.72) : TavernPalette.parchment)
            .shadow(color: .black.opacity(0.75), radius: 1, y: 1)
            .padding(.horizontal, 22)
            .padding(.vertical, primary ? 14 : 11)
            .frame(maxWidth: .infinity, minHeight: primary ? 58 : 50)
            .contentShape(shape)
            .background {
                Group {
                    switch kind {
                    case .primary: TavernFill(material: .ember)
                    case .secondary: TavernFill(material: .leather)
                    case .destructive: TavernFill(material: .leather).overlay(MagicPalette.oxblood.opacity(0.7))
                    }
                }
                .clipShape(shape)
                .padding(3)
            }
            .overlay {
                if primary && isEnabled && !reduceMotion && ambient { ShineSweep().clipShape(shape).padding(3).allowsHitTesting(false) }
            }
            .overlay { TavernCapsuleRim() }
            .shadow(color: primary ? BrandTheme.ember.opacity(isEnabled ? 0.4 : 0) : .black.opacity(0.4),
                    radius: primary ? 14 : 6, y: primary ? 2 : 3)
            .saturation(isEnabled ? 1 : 0.15)
            .opacity(isEnabled ? 1 : 0.55)
            .brightness(pressed ? -0.08 : 0)
            .offset(y: pressed ? 1 : 0)
            .scaleEffect(pressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: pressed)
    }

    private var plainFace: some View {
        let primary = kind == .primary
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return label
            .pressSound(primary ? .uiConfirm : nil, isPressed: pressed)
            .font(ArenaMenuStyle.label(primary ? 19 : 17, primary ? .heavy : .bold))
            .foregroundStyle(primary ? BrandTheme.emberInk : kind == .destructive ? BrandTheme.danger : BrandTheme.ink)
            .padding(.horizontal, 18)
            .padding(.vertical, primary ? 16 : 13)
            .frame(maxWidth: .infinity, minHeight: primary ? 58 : 50)
            .contentShape(shape)
            .background {
                if primary {
                    shape.fill(BrandTheme.emberGradient)
                        .overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center))
                                    .padding(1.5).mask(shape))
                } else {
                    shape.fill(LinearGradient(colors: [BrandTheme.surfaceRaised, BrandTheme.surface], startPoint: .top, endPoint: .bottom))
                }
            }
            .overlay {
                if primary && isEnabled && !reduceMotion && ambient { ShineSweep().clipShape(shape).allowsHitTesting(false) }
            }
            .overlay {
                shape.strokeBorder(primary ? AnyShapeStyle(ArenaMenuStyle.veil(0.22))
                                   : kind == .destructive ? AnyShapeStyle(BrandTheme.rust) : AnyShapeStyle(BrandTheme.border),
                                   lineWidth: 1)
            }
            .shadow(color: primary ? BrandTheme.ember.opacity(isEnabled ? 0.45 : 0) : .black.opacity(0.35),
                    radius: primary ? 16 : 8, y: primary ? 2 : 4)
            .saturation(isEnabled ? 1 : 0.1)
            .opacity(isEnabled ? 1 : 0.5)
            .brightness(pressed ? -0.08 : 0)
            .offset(y: pressed ? 1 : 0)
            .scaleEffect(pressed && !reduceMotion ? 0.985 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: pressed)
    }
}

/// A glint that crosses the button every few seconds. It is one full-size gradient whose
/// bright band moves, so nothing is ever drawn outside the button: an offset stripe would
/// widen the button's frame for VoiceOver and for UI-test tap points.
struct ShineSweep: View {
    @Environment(\.ambientResting) private var resting
    @State private var start = Date()

    var body: some View {
        let cycle = 3.6
        // Frames only while the band crosses (0.9 s of every 3.6 s); it is off the button otherwise, and while the menus rest.
        TimelineView(BurstTimelineSchedule(start: start, cycle: cycle, active: 0.9, paused: resting)) { timeline in
            // The band travels from just before the leading edge to just past the trailing one.
            let p = max(0, timeline.date.timeIntervalSince(start)).truncatingRemainder(dividingBy: cycle) / 0.9 * 1.4 - 0.2
            let band = 0.14
            LinearGradient(stops: [
                .init(color: .clear, location: min(1, max(0, p - band))),
                .init(color: .white.opacity(p > -band && p < 1 + band ? 0.5 : 0), location: min(1, max(0, p))),
                .init(color: .clear, location: min(1, max(0, p + band)))
            ], startPoint: UnitPoint(x: 0, y: 0.2), endPoint: UnitPoint(x: 1, y: 0.8))
            .blendMode(.plusLighter)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// Small-corner tile with an icon over a caption (menu utilities).
struct BrandIconButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    @Environment(\.arenaBoard) private var arena

    var body: some View {
        if arena {
            Button(action: action) {
                VStack(spacing: 5) {
                    ArenaEmblem(symbol: systemImage, size: 18)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                        .overlay(Circle().strokeBorder(ArenaGlass.hairline, lineWidth: 1))
                    Text(title).font(ArenaMenuStyle.font(12, .semibold)).foregroundStyle(ArenaMenuStyle.dim)
                }
                .frame(minWidth: 72, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(BrandPressStyle())
        } else {
            tavernButton
        }
    }

    private var tavernButton: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                // A round brass medallion with a leather face.
                Image(sign: systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(BrandTheme.brassGradient)
                    .frame(width: 50, height: 50)
                    .background { TavernFill(material: .leather).clipShape(Circle()) }
                    .overlay(Circle().strokeBorder(BrandTheme.brassGradient, lineWidth: 3))
                    .overlay(Circle().strokeBorder(.black.opacity(0.35), lineWidth: 1).padding(3))
                    .shadow(color: .black.opacity(0.5), radius: 6, y: 3)
                Text(title)
                    .font(ArenaMenuStyle.title(12, .semibold))
                    .foregroundStyle(BrandTheme.inkSecondary)
            }
            .frame(minWidth: 72, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
    }
}

/// Press feedback without chrome, for custom-drawn controls.
struct BrandPressStyle: ButtonStyle {
    @Environment(\.magicReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .brightness(configuration.isPressed ? -0.06 : 0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

// MARK: - Versus intro

/// A slab of the screen between two leaning cuts, each rising by twice `lean` from left to right (or, `upright`, leaning the same
/// way from foot to head). The first and last slabs keep the screen's own straight edge on their outer side.
struct SlantSlab: Shape {
    let first: Bool
    let last: Bool
    let lean: CGFloat
    var upright = false

    func path(in rect: CGRect) -> Path {
        let near = first ? 0 : 2 * lean, far = last ? 0 : 2 * lean
        return Path { path in
            path.addLines(upright
                ? [CGPoint(x: near, y: 0), CGPoint(x: rect.width, y: 0), CGPoint(x: rect.width - far, y: rect.height), CGPoint(x: 0, y: rect.height)]
                : [CGPoint(x: 0, y: near), CGPoint(x: rect.width, y: 0), CGPoint(x: rect.width, y: rect.height - far), CGPoint(x: 0, y: rect.height)])
            path.closeSubpath()
        }
    }
}

/// The table meets before the first draw (Caleb, 2026-12-30: the new versus, not the arches): everyone's commander fills a
/// leaning slab of the screen, yours at the foot, gold light on the cuts between them. The slabs slam together, hold long
/// enough to read, and open onto the table. Purely visual; a tap skips it.
struct VersusIntroOverlay: View {
    struct Seat: Identifiable, Equatable {
        let id: String
        let name: String
        let commander: String?
        /// The player's ranked tier, shown as its emblem beside their name. Nil for the AI.
        var tier: RankTier? = nil
    }

    let you: Seat
    let opponents: [Seat]
    let finished: () -> Void
    @State private var phase = 0
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let size = CGSize(width: proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing,
                              height: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom)
            if LookSkin.look != .today {
                let model = LookVersusModel(phase: phase, you: seat(you), opponents: opponents.map(seat), size: size, insets: proxy.safeAreaInsets)
                LookVersus(model: model)
                    .offset(x: -proxy.safeAreaInsets.leading, y: -proxy.safeAreaInsets.top)
            } else { slabs(size, insets: proxy.safeAreaInsets) }
        }
        // A look's two sides open onto the table themselves.
        .background(Color.black.opacity(phase >= 3 || LookSkin.look != .today ? 0 : 1).ignoresSafeArea())
        .contentShape(Rectangle()).onTapGesture(perform: leave).allowsHitTesting(phase < 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(you.name) versus \(opponents.map(\.name).joined(separator: ", "))")
        .task {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.86)) { phase = 1 }
            try? await BoardFXTime.sleep(LookSkin.look.manner.meets)
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.26, dampingFraction: 0.55)) { phase = max(phase, 2) }
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            #if DEBUG
            // The picture run (LookTour) waits for the art and moves on by itself.
            if ProcessInfo.processInfo.environment["MAGICMOBILE_TOUR"] != nil { return }
            #endif
            try? await BoardFXTime.sleep(LookSkin.look.manner.stays(crowd: opponents.count > 1))
            leave()
        }
    }

    /// An AI's seat goes by its deck; its commander's name is the large line for everyone.
    private func seat(_ seat: Seat) -> LookVersusModel.Seat {
        let title = seat.commander.map(ShowcaseText.short) ?? seat.name
        return LookVersusModel.Seat(id: seat.id, name: seat.name == title ? nil : seat.name, title: title, commander: seat.commander ?? "", tier: seat.tier, mine: seat.id == you.id)
    }

    private func slabs(_ size: CGSize, insets: EdgeInsets) -> some View {
            let wide = size.width > size.height, seats = wide ? [you] + opponents : opponents + [you]
            let length = wide ? size.width : size.height, lean = (wide ? size.height : size.width) * (wide ? 0.09 : 0.075)
            // Yours is a little larger than each of theirs.
            let weights = seats.map { $0.id == you.id && opponents.count > 1 ? 1.35 : 1 }, total = weights.reduce(0, +)
            let cuts = weights.indices.map { index in length * weights[..<index].reduce(0, +) / total } + [length]
            return ZStack(alignment: .topLeading) {
                Color.black
                ForEach(Array(seats.enumerated()), id: \.element.id) { index, seat in
                    let span = cuts[index + 1] - cuts[index], first = index == 0, last = index == seats.count - 1
                    slab(seat, wide: wide, first: first, insets: insets, lean: lean)
                        .frame(width: wide ? span + lean * 2 : size.width, height: wide ? size.height : span + lean * 2)
                        .clipShape(SlantSlab(first: first, last: last, lean: lean, upright: wide))
                        .offset(x: wide ? cuts[index] - lean : 0, y: wide ? 0 : cuts[index] - lean)
                        .offset(arrive(index, of: seats.count, wide: wide, size: size))
                }
                ForEach(1..<max(1, seats.count), id: \.self) { index in
                    seam(wide: wide, lean: lean, size: size).offset(x: wide ? cuts[index] - lean : 0, y: wide ? 0 : cuts[index] - lean)
                        .opacity(phase >= 2 ? 1 : 0)
                }
                // On the cut above (or beside) your slab; with a full table it stands to the side, clear of the names.
                let along: CGFloat = opponents.count > 1 && !wide ? 0.8 : 0.5
                medal.position(x: wide ? cuts[1] : size.width * along, y: wide ? size.height / 2 : cuts[seats.count - 1] + lean * (1 - 2 * along))
            }
            .frame(width: size.width, height: size.height)
            .offset(x: -insets.leading, y: -insets.top)
            .opacity(phase >= 3 ? 0 : 1).scaleEffect(phase >= 3 && !reduceMotion ? 1.06 : 1)
    }

    private func leave() {
        guard phase < 3 else { return }
        withAnimation(.easeIn(duration: 0.32)) { phase = 3 }
        Task { try? await BoardFXTime.sleep(0.34); finished() }
    }

    private func arrive(_ index: Int, of count: Int, wide: Bool, size: CGSize) -> CGSize {
        guard phase == 0, !reduceMotion else { return .zero }
        let side: CGFloat = index < count / 2 || (count == 2 && index == 0) ? -1 : 1
        return wide ? CGSize(width: side * size.width * 0.7, height: 0) : CGSize(width: (index % 2 == 0 ? -1 : 1) * size.width, height: 0)
    }

    private func slab(_ seat: Seat, wide: Bool, first: Bool, insets: EdgeInsets, lean: CGFloat) -> some View {
        let mine = seat.id == you.id, crowded = opponents.count > 1
        // An AI's seat goes by its deck; its commander's name is the large line for everyone.
        let commander = seat.commander.map(ShowcaseText.short) ?? seat.name
        return ZStack(alignment: mine || !first || wide ? .bottomLeading : .topTrailing) {
            // The sharper image: a slab draws the art far larger than a board card.
            ArenaArt(name: seat.commander ?? "", colors: [], variant: .inspection, focus: 0.2)
                .scaleEffect(phase >= 1 || reduceMotion ? 1.02 : 1.16)
            LinearGradient(stops: [.init(color: .black.opacity(0.1), location: 0), .init(color: .clear, location: 0.4), .init(color: .black.opacity(0.82), location: 1)],
                           startPoint: mine || !first || wide ? .top : .bottom, endPoint: mine || !first || wide ? .bottom : .top)
            VStack(alignment: mine || !first || wide ? .leading : .trailing, spacing: 2) {
                Text(commander).font(ArenaMenuStyle.title(crowded && !mine ? 27 : 38)).lineLimit(1).minimumScaleFactor(0.5)
                HStack(spacing: 7) {
                    if let tier = seat.tier { RankEmblem(tier: tier, size: 26) }
                    if seat.name != commander { Text(seat.name).font(ArenaMenuStyle.title(crowded && !mine ? 16 : 19, .semibold)).foregroundStyle(ArenaMenuStyle.text.opacity(0.9)).lineLimit(1) }
                }
            }
            .foregroundStyle(.white).shadow(color: .black.opacity(0.9), radius: 6, y: 1)
            .padding(.horizontal, 22 + (wide ? lean * 1.4 : 0))
            .padding(.top, wide ? 0 : lean + (first ? insets.top + 6 : 0))
            .padding(.bottom, wide ? 26 : lean * (mine ? 1 : 1.9) + (mine ? insets.bottom + 26 : 0))
            .opacity(phase >= 2 ? 1 : 0).offset(y: phase >= 2 || reduceMotion ? 0 : 14)
        }
    }

    /// The cut between two slabs, lit gold.
    private func seam(wide: Bool, lean: CGFloat, size: CGSize) -> some View {
        Path { path in
            path.move(to: wide ? CGPoint(x: lean * 2, y: 0) : CGPoint(x: 0, y: lean * 2))
            path.addLine(to: wide ? CGPoint(x: 0, y: size.height) : CGPoint(x: size.width, y: 0))
        }
        .stroke(ArenaMenuStyle.gold, lineWidth: 3)
        .shadow(color: ArenaMenuStyle.ember, radius: 9)
        .frame(width: wide ? lean * 2 : size.width, height: wide ? size.height : lean * 2)
    }

    private var medal: some View {
        Text("VS").font(ArenaMenuStyle.title(34, .black)).foregroundStyle(ArenaMenuStyle.metal)
            .frame(width: 92, height: 92)
            .background(Circle().fill(Color(red: 0.05, green: 0.055, blue: 0.075)))
            .overlay(Circle().strokeBorder(ArenaMenuStyle.gold, lineWidth: 2.5))
            .shadow(color: ArenaMenuStyle.ember.opacity(0.8), radius: 16)
            .scaleEffect(phase >= 2 ? 1 : reduceMotion ? 1 : 2.8).opacity(phase >= 2 ? 1 : 0)
    }
}

// MARK: - System controls

/// The system controls the app keeps (they carry the accessibility and UI-test contracts),
/// dressed in Walnut & Ember: leather segmented controls with an ember selection and serif
/// labels, ember switches, brass-ringed stepper buttons and serif navigation titles.
enum TavernAppearance {
    @MainActor static func apply() {
        let parchment = UIColor(red: 0.95, green: 0.90, blue: 0.78, alpha: 1)
        let ember = UIColor(red: 1, green: 0.5, blue: 0.35, alpha: 1)
        let leather = UIColor(red: 0.20, green: 0.12, blue: 0.075, alpha: 1)
        let segmented = UISegmentedControl.appearance()
        segmented.selectedSegmentTintColor = ember
        segmented.backgroundColor = leather
        segmented.setTitleTextAttributes([.font: serif(13, .semibold), .foregroundColor: parchment], for: .normal)
        segmented.setTitleTextAttributes([.font: serif(13, .bold),
                                          .foregroundColor: UIColor(red: 0.16, green: 0.08, blue: 0.04, alpha: 1)], for: .selected)
        UISwitch.appearance().onTintColor = ember
        let stepper = UIStepper.appearance()
        let clear = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { _ in }
        stepper.setBackgroundImage(clear, for: .normal)
        stepper.setDividerImage(clear, forLeftSegmentState: .normal, rightSegmentState: .normal)
        stepper.setIncrementImage(ring("plus"), for: .normal)
        stepper.setDecrementImage(ring("minus"), for: .normal)
        UINavigationBar.appearance().titleTextAttributes = [.font: serif(17, .semibold)]
        UINavigationBar.appearance().largeTitleTextAttributes = [.font: TavernDisplayFont.uiFont(32)]
    }

    private static func serif(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.serif) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }

    /// A 30 pt brass ring with a leather face and a gold symbol, for stepper buttons.
    private static func ring(_ symbol: String) -> UIImage {
        let size = CGSize(width: 30, height: 30)
        return UIGraphicsImageRenderer(size: size).image { context in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1.5, dy: 1.5)
            UIColor(red: 0.24, green: 0.14, blue: 0.08, alpha: 1).setFill()
            UIBezierPath(ovalIn: rect).fill()
            let colors = [UIColor(red: 1, green: 0.88, blue: 0.56, alpha: 1).cgColor, UIColor(red: 0.62, green: 0.42, blue: 0.15, alpha: 1).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                context.cgContext.saveGState()
                let ring = UIBezierPath(ovalIn: rect)
                ring.append(UIBezierPath(ovalIn: rect.insetBy(dx: 2.5, dy: 2.5)).reversing())
                ring.addClip()
                context.cgContext.drawLinearGradient(gradient, start: CGPoint(x: 0, y: rect.minY), end: CGPoint(x: 0, y: rect.maxY), options: [])
                context.cgContext.restoreGState()
            }
            let config = UIImage.SymbolConfiguration(pointSize: 13, weight: .heavy)
            if let glyph = UIImage.sign(symbol, configuration: config)?
                .withTintColor(UIColor(red: 1, green: 0.86, blue: 0.52, alpha: 1), renderingMode: .alwaysOriginal) {
                glyph.draw(at: CGPoint(x: (size.width - glyph.size.width) / 2, y: (size.height - glyph.size.height) / 2))
            }
        }.withRenderingMode(.alwaysOriginal)
    }
}

// MARK: - Walnut & Ember controls

/// A brass-rimmed switch: dark leather when off, glowing ember glass with the brass knob to
/// the right when on. Drawn under the real Toggle, which stays on top nearly invisible so
/// taps, VoiceOver and UI tests keep the system contract.
struct TavernToggle: View {
    let title: String
    @Binding var isOn: Bool
    var identifier: String? = nil
    /// A line of explanation under the title, in faded parchment.
    var subtitle: String? = nil
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.arenaBoard) private var arena

    var body: some View {
        if arena {
            // Arena's Options use checkboxes, not switches.
            ArenaCheckbox(title: title, isOn: $isOn, subtitle: subtitle, identifier: identifier)
        } else {
            tavernToggle
        }
    }

    private var tavernToggle: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(ArenaMenuStyle.title(16, .semibold))
                if let subtitle {
                    Text(subtitle)
                        .font(ArenaMenuStyle.title(12, .regular))
                        .opacity(0.65)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            TavernSwitchFace(isOn: isOn)
                .frame(width: 51, height: 31)
                .overlay {
                    Toggle(title, isOn: $isOn)
                        .labelsHidden()
                        .opacity(0.02)
                        .accessibilityIdentifier(identifier ?? title)
                }
        }
        .frame(minHeight: 44)
        .opacity(isEnabled ? 1 : 0.5)
    }
}

/// A level in the tavern style: an ember-filled groove in a brass rim with a brass knob.
/// The real Slider sits on top, nearly invisible, so touch, VoiceOver and UI tests use it.
struct TavernSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    let label: String
    var identifier: String? = nil
    @Environment(\.arenaBoard) private var arena

    var body: some View {
        if arena {
            ArenaSlider(value: $value, range: range, label: label, identifier: identifier)
        } else {
            tavernSlider
        }
    }

    private var tavernSlider: some View {
        GeometryReader { proxy in
            let fraction = CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
            let knob: CGFloat = 22
            let travel = max(proxy.size.width - knob, 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Color(red: 0.12, green: 0.07, blue: 0.04))
                    .frame(height: 8)
                    .overlay(Capsule().strokeBorder(BrandTheme.brassGradient, lineWidth: 1))
                Capsule()
                    .fill(LinearGradient(colors: [Color(red: 1, green: 0.62, blue: 0.32), Color(red: 0.74, green: 0.26, blue: 0.1)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: knob / 2 + travel * fraction, height: 6)
                    .padding(.leading, 1)
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 1, green: 0.9, blue: 0.62), Color(red: 0.70, green: 0.48, blue: 0.17),
                                                  Color(red: 0.40, green: 0.25, blue: 0.08)],
                                         center: .init(x: 0.35, y: 0.3), startRadius: 0, endRadius: 13))
                    .frame(width: knob, height: knob)
                    .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                    .offset(x: travel * fraction)
            }
            .frame(maxHeight: .infinity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .frame(height: 34)
        .overlay {
            Slider(value: $value, in: range) { Text(label) }
                .opacity(0.02)
                .accessibilityIdentifier(identifier ?? label)
        }
    }
}

struct TavernSwitchFace: View {
    let isOn: Bool
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(isOn ? AnyShapeStyle(LinearGradient(colors: [Color(red: 1, green: 0.55, blue: 0.3), Color(red: 0.72, green: 0.22, blue: 0.08)],
                                                          startPoint: .top, endPoint: .bottom))
                           : AnyShapeStyle(Color(red: 0.16, green: 0.10, blue: 0.06)))
                .overlay(Capsule().strokeBorder(BrandTheme.brassGradient, lineWidth: 1.5))
                .shadow(color: isOn ? BrandTheme.ember.opacity(0.55) : .clear, radius: 5)
            Circle()
                .fill(RadialGradient(colors: [Color(red: 1, green: 0.9, blue: 0.62), Color(red: 0.70, green: 0.48, blue: 0.17),
                                              Color(red: 0.40, green: 0.25, blue: 0.08)],
                                     center: .init(x: 0.35, y: 0.3), startRadius: 0, endRadius: 15))
                .frame(width: 25, height: 25)
                .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                .padding(3)
        }
        .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.75), value: isOn)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A stepper as two brass rings (−, +) at the spots the real Stepper's halves occupy; the
/// real Stepper sits on top nearly invisible, so taps, VoiceOver and UI tests use it.
struct TavernStepper: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var identifier: String? = nil
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.arenaBoard) private var arena

    var body: some View {
        if arena {
            // The title already says the value ("AI skill: 3").
            ArenaStepper(title: title, value: $value, range: range, identifier: identifier, showsValue: false)
        } else {
            tavernStepper
        }
    }

    private var tavernStepper: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(ArenaMenuStyle.title(16, .semibold))
            Spacer(minLength: 8)
            HStack(spacing: 15) {
                ring("minus", enabled: value > range.lowerBound)
                ring("plus", enabled: value < range.upperBound)
            }
            .frame(width: 94, height: 32)
            .overlay {
                Stepper(title, value: $value, in: range)
                    .labelsHidden()
                    .opacity(0.02)
                    .accessibilityIdentifier(identifier ?? title)
            }
        }
        .frame(minHeight: 44)
        .opacity(isEnabled ? 1 : 0.5)
    }

    private func ring(_ symbol: String, enabled: Bool) -> some View {
        Image(sign: symbol)
            .font(.system(size: 13, weight: .heavy))
            .foregroundStyle(BrandTheme.brassGradient)
            .frame(width: 32, height: 32)
            .background { TavernFill(material: .leather).clipShape(Circle()) }
            .overlay(Circle().strokeBorder(BrandTheme.brassGradient, lineWidth: 2.5))
            .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
            .opacity(enabled ? 1 : 0.4)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A choice as a recessed parchment slot (its title in brass, the current choice in ink)
/// that opens the tavern's leather pop-over instead of the system menu.
struct TavernPicker<Value: Hashable>: View {
    struct Section {
        var title: String?
        var options: [(label: String, value: Value)]
    }

    let title: String
    @Binding var selection: Value
    let sections: [Section]
    var identifier: String? = nil
    /// Off when a caption above already names the choice.
    var showsTitle = true

    @Environment(\.arenaBoard) private var arena
    /// The parchment slot's rust, kept here: Deck Studio's palette turned to the Arena menus' gold.
    private var rust: Color { Color(red: 0.60, green: 0.23, blue: 0.10) }

    private var current: String {
        sections.flatMap(\.options).first { $0.value == selection }?.label ?? "Choose"
    }

    /// The Arena menus' dropdown: the choice in light type on dark glass in the gold hairline.
    private var arenaSlot: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                if showsTitle { ArenaCaps(text: title, size: 9.5) }
                Text(current)
                    .font(ArenaMenuStyle.font(15, .semibold))
                    .foregroundStyle(ArenaMenuStyle.text)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            Spacer(minLength: 6)
            Image(sign: "chevron.down")
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(ArenaMenuStyle.gold)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: showsTitle ? 50 : 44, alignment: .leading)
        .background {
            if LookSkin.look == .today {
                let slot = RoundedRectangle(cornerRadius: 8, style: .continuous)
                slot.fill(Color.black.opacity(0.5)).overlay(slot.strokeBorder(ArenaGlass.hairline, lineWidth: 1).opacity(0.75))
            } else {
                LookChip()
            }
        }
        .contentShape(Rectangle())
    }

    private var parchmentSlot: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                if showsTitle {
                    Text(title.uppercased())
                        .font(ArenaMenuStyle.title(10, .heavy)).tracking(1.4)
                        .foregroundStyle(rust)
                }
                Text(current)
                    .font(ArenaMenuStyle.title(16, .semibold))
                    .foregroundStyle(TavernPalette.ink)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            Spacer(minLength: 6)
            Image(sign: "chevron.up.chevron.down")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(rust)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background {
            TavernFill(material: .parchment)
                .overlay(LinearGradient(colors: [.black.opacity(0.16), .clear], startPoint: .top, endPoint: .center))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(TavernPalette.brassLine, lineWidth: 1.2))
        .contentShape(Rectangle())
    }

    var body: some View {
        let count = sections.reduce(0) { $0 + $1.options.count + ($1.title == nil ? 0 : 1) }
        TavernMenu(arrowEdge: .top, scrollHeight: count > 7 ? 420 : nil, scrollAnchor: AnyHashable(selection)) {
            ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                if let heading = section.title {
                    Text(heading.uppercased())
                        .font(ArenaMenuStyle.title(10, .heavy)).tracking(1.6)
                        .foregroundStyle(BrandTheme.brassGradient)
                        .padding(.top, 4)
                }
                ForEach(Array(section.options.enumerated()), id: \.offset) { _, option in
                    TavernMenuItem(title: option.label, systemImage: option.value == selection ? "checkmark" : nil) {
                        selection = option.value
                    }
                    .id(AnyHashable(option.value))
                }
            }
        } label: {
            if arena { arenaSlot } else { parchmentSlot }
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityLabel("\(title), \(current)")
        .accessibilityIdentifier(identifier ?? title)
    }
}
