import SwiftUI

// How pages, their parts and what opens over them move in each look (LookManner holds the numbers, docs/MOTION.md the table). A look's
// sweep from one page to the next is its own view, in `<Look>/<Prefix>Motion.swift`. Classic never comes here, and with Reduce Motion
// everything simply stands where it belongs.

extension LookArrival {
    var spring: Animation { .spring(response: response, dampingFraction: damping).delay(delay) }
}

// MARK: The parts of a page

private struct LookArriving: ViewModifier {
    let order: Int
    var own: LookArrival?
    var onPage = true
    @State private var here = false
    @Environment(\.magicReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let look = LookSkin.look, from = own ?? look.manner.part(order), stands = here || reduceMotion || look == .today
        content
            .rotationEffect(.degrees(stands ? 0 : from.angle))
            .scaleEffect(stands ? 1 : from.scale)
            .offset(x: stands ? 0 : from.x, y: stands ? 0 : from.y)
            // Uncovered by an edge, a part is there when the edge has passed: fading in as well, it would leave a hole behind it.
            .opacity(stands || onPage && look.manner.wipes ? 1 : 0)
            .onAppear {
                guard !here else { return }
                withAnimation(from.spring) { here = true }
            }
    }
}

extension View {
    /// A part of a page comes to its place when the page opens, in the look's own way: 0 the picture or the head, then 1, 2, 3 in the
    /// order they are read. Only for the few large parts of a main page, never for rows of a list. Words that come later on a page already
    /// there (`onPage` false) fade in with it.
    func lookArrive(_ order: Int, onPage: Bool = true) -> some View { modifier(LookArriving(order: order, onPage: onPage)) }

    /// The same with numbers of its own, for a look's own page.
    func lookArrive(_ from: LookArrival) -> some View { modifier(LookArriving(order: 0, own: from)) }

    /// Where a panel stands before (`shown` false) and after it has opened.
    func lookPanelPose(_ shown: Bool, anchor: UnitPoint = .center, reduceMotion: Bool) -> some View {
        let from = LookSkin.look.manner.panel, stands = shown || reduceMotion
        return rotationEffect(.degrees(stands ? 0 : from.angle), anchor: anchor)
            .scaleEffect(stands ? 1 : from.scale, anchor: anchor)
            .offset(x: stands ? 0 : from.x, y: stands ? 0 : from.y)
            .opacity(shown ? 1 : 0)
    }
}

// MARK: Panels

private struct LookPanelPose: ViewModifier {
    let shown: Bool
    func body(content: Content) -> some View { content.lookPanelPose(shown, reduceMotion: false) }
}

extension AnyTransition {
    /// A question or a panel over the page.
    static func lookPanel(reduceMotion: Bool) -> AnyTransition {
        if reduceMotion { return .opacity }
        if LookSkin.look == .today { return .scale(scale: 0.95).combined(with: .opacity) }
        return .asymmetric(insertion: .modifier(active: LookPanelPose(shown: false), identity: LookPanelPose(shown: true)),
                           removal: .opacity.animation(.easeOut(duration: 0.14)))
    }

    /// One page after another, uncovered by the look's sweep. The page before it stays until the sweep has passed over it.
    static func lookPage(reduceMotion: Bool, _ way: LookPageWay = .next) -> AnyTransition {
        let manner = LookSkin.look.manner
        guard manner != .still, !reduceMotion else { return .opacity }
        if way == .hidden {
            // Not .identity: a page taken away without a transition of its own still stands there as long as the change around it is animated.
            return .modifier(active: LookPageUnseen(q: 0), identity: LookPageUnseen(q: 1)).animation(.linear(duration: manner.page + 0.35))
        }
        let reveal = { (p: CGFloat) in LookPageReveal(p: p, look: LookSkin.look, heading: LookPageTurn.heading, way: way) }
        let curve: Animation = switch manner {
        case .drop: .spring(response: manner.page, dampingFraction: 0.68)
        case .slam, .neon: .linear(duration: manner.page)
        default: .timingCurve(0.25, 0.1, 0.1, 1, duration: manner.page)
        }
        // The old page's own clock only keeps it standing, a good while longer than the sweep: while the new one is being built the phone
        // is busy and that clock runs on. How much of it is still to be seen, the new page says (LookPageTurn.swept).
        let leave: AnyTransition = way == .next || way == .ground
            ? .modifier(active: LookPageLeaving(q: 1, manner: manner, stands: way == .ground), identity: LookPageLeaving(q: 0, manner: manner, stands: way == .ground)).animation(.linear(duration: manner.page + 0.35))
            : .opacity.animation(.easeOut(duration: 0.10))
        return .asymmetric(insertion: .modifier(active: reveal(0), identity: reveal(1)).animation(curve), removal: leave)
    }
}

/// What the page that opens does to the one before it.
enum LookPageWay {
    /// Takes its place.
    case next
    /// Lies over it, on a ground of its own; the one below stays as it is.
    case over
    /// Play: it opens over the page below, which stays until the sweep has passed (LookPageUnder), and fades when it is left.
    case play
    /// What is painted behind a page: it comes with its page, and the one before it stands until then.
    case ground
    /// A page that Play covers comes and goes unseen.
    case hidden
}

/// Which way the menu is going: to a page further right along the foot bar (1) or further left (-1).
enum LookPageTurn {
    nonisolated(unsafe) static var heading: CGFloat = 1
    /// How far the sweep over the page being left has come. Written by the new page as it is uncovered, read by the old one, so the two
    /// always share one edge however late the new page's first picture is.
    nonisolated(unsafe) static var swept: CGFloat = 1

    static func go(from: ArenaMenuTab?, to: ArenaMenuTab) {
        let tabs = LookTabBar.tabs
        guard let old = from.flatMap(tabs.firstIndex(of:)), let new = tabs.firstIndex(of: to), old != new else { return }
        heading = new > old ? 1 : -1
    }
}

/// The new page at `p` of the way, 0 to 1. The page itself is only clipped or moved, never drawn through a mask, and at the end the clip
/// is a plain box far outside it, which costs nothing.
private struct LookPageReveal: ViewModifier, Animatable {
    var p: CGFloat
    let look: AppLook
    let heading: CGFloat
    let way: LookPageWay

    var animatableData: CGFloat { get { p } set { p = newValue } }

    func body(content: Content) -> some View {
        let manner = look.manner, left = 1 - min(1, p)
        // A page long there may be drawn again while another one comes: only the end of a sweep may say that it is over.
        if way == .next || way == .play, p < 1 || LookPageTurn.swept > 0.5 { LookPageTurn.swept = min(1, p) }
        return content
            // Only drawn so: a page that is laid out tipped has no screen edges, and its art stays short of them when it stands.
            .modifier(LookPageTip(degrees: manner == .drop && way != .ground ? -11 * (1 - p) : 0, rise: manner == .drop && way != .ground ? -16 * (1 - p) : 0).ignoredByLayout())
            .offset(x: manner == .slide && way != .ground ? 34 * heading * left : 0)
            .clipShape(LookPageClip(p: p, manner: manner, heading: heading))
            // Its value is the sweep's already: animated once more it would run behind it.
            .animation(nil) { $0.opacity(opacity) }
            .overlay {
                if p > 0, p < 1, manner != .drop, way != .ground {
                    LookSweep(p: p, look: look, heading: heading).padding(.vertical, -170).allowsHitTesting(false).accessibilityHidden(true)
                        // It comes and goes outside the page; fading in, its paint would be thin.
                        .transition(.identity)
                }
            }
    }

    private var opacity: Double {
        switch look.manner {
        case .drop: min(1, Double(p) * 2.2)
        default: 1
        }
    }
}

/// A page that swings on its upper edge, as a board on its chains.
private struct LookPageTip: GeometryEffect {
    let degrees: CGFloat
    let rise: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        var tip = CATransform3DIdentity
        tip.m34 = -0.5 / max(size.width, size.height, 1)
        tip = CATransform3DRotate(tip, degrees * .pi / 180, 1, 0, 0)
        let middle = CATransform3DConcat(CATransform3DMakeTranslation(-size.width / 2, 0, 0), tip)
        return ProjectionTransform(CATransform3DConcat(middle, CATransform3DMakeTranslation(size.width / 2, rise, 0)))
    }
}

/// The page being left: what the sweep has not passed yet. `q` is its own clock (lookPage), nothing more.
private struct LookPageLeaving: ViewModifier, Animatable {
    var q: CGFloat
    let manner: LookManner
    /// A ground: the next one is laid over it.
    var stands = false

    /// Once the stripes have passed, the page is gone for good: a second turn right after the first begins at 0 again and would bring it back.
    private final class Gone { var yes = false }
    @State private var gone = Gone()

    var animatableData: CGFloat { get { q } set { q = newValue } }

    func body(content: Content) -> some View {
        // Ember's sweep takes longer than this clock's first third: told earlier that it is over, it has not begun.
        let waits = q == 0 || stands || manner == .neon && q < 0.35 && LookPageTurn.swept >= 1
        let _ = q == 0 ? (gone.yes = false) : !waits && manner == .neon && LookPageTurn.swept >= 0.5 ? (gone.yes = true) : ()
        let p = waits ? 0 : gone.yes ? 1 : LookPageTurn.swept
        content
            .clipShape(LookPageClip(p: p, manner: manner, heading: LookPageTurn.heading, leaving: true))
            .animation(nil) { $0.opacity(manner == .drop ? 1 - min(1, Double(p) * 2.2) : 1) }
            .allowsHitTesting(q == 0).accessibilityHidden(q > 0)
    }
}

/// The pages below Play. They are never taken away, so that one comes back as it was left: while Play opens, its sweep passes over them as over
/// any page, then they rest unseen.
struct LookPageUnder: ViewModifier {
    let covered: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        let manner = reduceMotion ? LookManner.still : LookSkin.look.manner
        let turn: Animation = covered && manner != .still ? .linear(duration: manner.page + 0.35)
            : reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.34, dampingFraction: 0.88)
        content.animation(turn) { $0.modifier(LookPageCovered(q: covered ? 1 : 0, covered: covered, manner: manner)) }
            .allowsHitTesting(!covered).accessibilityHidden(covered)
    }
}

/// A page put below Play, or taken from there: nobody sees it come or go.
private struct LookPageUnseen: ViewModifier, Animatable {
    var q: CGFloat

    var animatableData: CGFloat { get { q } set { q = newValue } }

    func body(content: Content) -> some View { content.animation(nil) { $0.opacity(q < 1 ? 0 : 1) } }
}

private struct LookPageCovered: ViewModifier, Animatable {
    var q: CGFloat
    let covered: Bool
    let manner: LookManner

    var animatableData: CGFloat { get { q } set { q = newValue } }

    func body(content: Content) -> some View {
        let waits = manner == .neon && q < 0.35 && LookPageTurn.swept >= 1, p = covered && q > 0 && manner != .still && !waits ? LookPageTurn.swept : 0
        content.clipShape(LookPageClip(p: p, manner: manner, heading: LookPageTurn.heading, leaving: true)).animation(nil) { $0.opacity(opacity(p)) }
    }

    private func opacity(_ p: CGFloat) -> Double {
        if manner.covers { return 1 }
        guard covered, manner != .still else { return 1 - q }
        if q >= 1 { return 0 }
        return switch manner {
        case .drop: 1 - min(1, p * 2.2)
        default: 1
        }
    }
}

/// Behind a sweep's edge, or (`leaving`) what lies before it.
struct LookPageClip: Shape {
    let p: CGFloat
    let manner: LookManner
    let heading: CGFloat
    var leaving = false

    func path(in rect: CGRect) -> Path {
        let all = CGRect(x: -4000, y: -4000, width: 9000, height: 9000)
        guard p < 1 else { return leaving ? Path() : Path(all) }
        guard p > 0 || !leaving else { return Path(all) }
        switch manner {
        case .gild, .slide:
            // Gilding runs the way the menu goes; Modern's fold comes to meet it, as a page is turned.
            let ahead = manner == .gild ? heading : -heading, x = rect.minX + LookSweep.edge(p, width: rect.width, heading: ahead)
            let left = CGRect(x: all.minX, y: all.minY, width: x - all.minX, height: all.height), right = CGRect(x: x, y: all.minY, width: all.maxX - x, height: all.height)
            return Path((ahead > 0) != leaving ? left : right)
        case .stone:
            let gap = CGRect(x: rect.midX - rect.width / 2 * p, y: all.minY, width: rect.width * p, height: all.height)
            guard leaving else { return Path(gap) }
            return Path { $0.addRects([CGRect(x: all.minX, y: all.minY, width: gap.minX - all.minX, height: all.height),
                                       CGRect(x: gap.maxX, y: all.minY, width: all.maxX - gap.maxX, height: all.height)]) }
        case .stars:
            let radius = LookSweep.radius(p, in: rect.size)
            let lens = Path(ellipseIn: CGRect(x: rect.midX - radius, y: rect.midY - radius, width: radius * 2, height: radius * 2))
            return leaving ? Path(all).subtracting(lens) : lens
        // All of it or nothing, half way under the stripes. A clip jumps; an opacity runs with the animation round it, and the page being
        // left would fade before the first stripe is there.
        case .slam, .neon: return (p < 0.5) != leaving ? Path() : Path(all)
        default: return Path(all)
        }
    }
}

/// What passes over the page while it is uncovered: the look's own.
struct LookSweep: View {
    let p: CGFloat
    let look: AppLook
    let heading: CGFloat

    var body: some View {
        switch look {
        case .ink: InkSweep(p: p, heading: heading)
        case .ember: EmberSweep(p: p, heading: heading)
        case .arcana: ArcanaSweep(p: p, heading: heading)
        case .observatory: ObservatorySweep(p: p)
        case .gate: GateSweep(p: p)
        case .modern: ModernSweep(p: p, heading: heading)
        case .tavern, .today: EmptyView()
        }
    }

    /// Keeps the canvas the page's size, so that its picture never has to be moved with the edge.
    static func hold(_ size: CGSize, in context: inout GraphicsContext) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(0.002)))
    }
    /// Where a sweep from side to side has come to.
    static func edge(_ p: CGFloat, width: CGFloat, heading: CGFloat) -> CGFloat { heading > 0 ? width * p : width * (1 - p) }
    /// How far a ring from the middle has opened; at the end it is past the corners.
    static func radius(_ p: CGFloat, in size: CGSize) -> CGFloat { hypot(size.width, size.height) / 2 * p * 1.05 }
}
