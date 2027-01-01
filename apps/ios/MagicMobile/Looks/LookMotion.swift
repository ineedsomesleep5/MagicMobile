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
    @State private var here = false
    @Environment(\.magicReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let look = LookSkin.look, from = own ?? look.manner.part(order), stands = here || reduceMotion || look == .today
        content
            .rotationEffect(.degrees(stands ? 0 : from.angle))
            .scaleEffect(stands ? 1 : from.scale)
            .offset(x: stands ? 0 : from.x, y: stands ? 0 : from.y)
            .opacity(stands ? 1 : 0)
            .onAppear {
                guard !here else { return }
                withAnimation(from.spring) { here = true }
            }
    }
}

extension View {
    /// A part of a page comes to its place when the page opens, in the look's own way: 0 the picture or the head, then 1, 2, 3 in the
    /// order they are read. Only for the few large parts of a main page, never for rows of a list.
    func lookArrive(_ order: Int) -> some View { modifier(LookArriving(order: order)) }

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

    /// One page after another. The page before it is gone almost at once; the new one is uncovered by the look's sweep.
    static func lookPage(reduceMotion: Bool) -> AnyTransition {
        let manner = LookSkin.look.manner
        guard manner != .still, !reduceMotion else { return .opacity }
        let reveal = { (p: CGFloat) in LookPageReveal(p: p, look: LookSkin.look, heading: LookPageTurn.heading) }
        let curve: Animation = switch manner {
        case .drop: .spring(response: manner.page, dampingFraction: 0.68)
        case .slam, .neon: .linear(duration: manner.page)
        default: .timingCurve(0.25, 0.1, 0.1, 1, duration: manner.page)
        }
        return .asymmetric(insertion: .modifier(active: reveal(0), identity: reveal(1)).animation(curve),
                           removal: .opacity.animation(.easeOut(duration: 0.10).delay(manner.covers ? manner.page * 0.45 : 0)))
    }
}

/// Which way the menu is going: to a page further right along the foot bar (1) or further left (-1).
enum LookPageTurn {
    nonisolated(unsafe) static var heading: CGFloat = 1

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

    var animatableData: CGFloat { get { p } set { p = newValue } }

    func body(content: Content) -> some View {
        let manner = look.manner, left = 1 - min(1, p)
        content
            .rotation3DEffect(.degrees(manner == .drop ? -11 * (1 - p) : 0), axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.5)
            .offset(x: manner == .slide ? 34 * heading * left : 0, y: manner == .drop ? -16 * (1 - p) : 0)
            .clipShape(LookPageClip(p: p, manner: manner, heading: heading))
            .opacity(opacity)
            .overlay {
                if p > 0, p < 1, manner != .drop {
                    LookSweep(p: p, look: look, heading: heading).padding(.vertical, -170).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
    }

    private var opacity: Double {
        switch look.manner {
        case .slam, .neon: p < 0.5 ? 0 : 1
        case .slide, .drop: min(1, Double(p) * 2.2)
        default: 1
        }
    }
}

private struct LookPageClip: Shape {
    let p: CGFloat
    let manner: LookManner
    let heading: CGFloat

    func path(in rect: CGRect) -> Path {
        let all = CGRect(x: -4000, y: -4000, width: 9000, height: 9000)
        guard p < 1 else { return Path(all) }
        switch manner {
        case .gild:
            let x = LookSweep.edge(p, width: rect.width, heading: heading)
            return Path(CGRect(x: heading > 0 ? -4000 : x, y: -4000, width: heading > 0 ? 4000 + x : 4000 + rect.width, height: 9000))
        case .stone:
            return Path(CGRect(x: rect.midX - rect.width / 2 * p, y: -4000, width: rect.width * p, height: 9000))
        case .stars:
            let radius = LookSweep.radius(p, in: rect.size)
            return Path(ellipseIn: CGRect(x: rect.midX - radius, y: rect.midY - radius, width: radius * 2, height: radius * 2))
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

    /// Where a sweep from side to side has come to.
    static func edge(_ p: CGFloat, width: CGFloat, heading: CGFloat) -> CGFloat { heading > 0 ? width * p : width * (1 - p) }
    /// How far a ring from the middle has opened; at the end it is past the corners.
    static func radius(_ p: CGFloat, in size: CGSize) -> CGFloat { hypot(size.width, size.height) / 2 * p * 1.05 }
}
