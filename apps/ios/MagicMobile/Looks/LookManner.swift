import CoreGraphics
import Foundation

/// How a look moves (docs/MOTION.md, "Each style's own"). What a spell, an attack or a life total does is the same in every look; how a
/// page comes, how a big word lands and what flies off it belongs to one look only (Caleb, 2027-01-01: "the ones that are catered to
/// the style make sure it's only on that style"). Everything here is arithmetic, so the tests can read it.
enum LookManner: String, CaseIterable, Sendable {
    /// Classic: the app's own fades, as they were.
    case still
    /// Modern: a thin line is drawn and the words rise from behind it.
    case slide
    /// Ink: letters slam down white hot, the ink splashes and the page shakes.
    case slam
    /// Ember: letters come down white hot between their cyan and magenta shadows, a yellow slab flashes under the word and slanted shards fly.
    case neon
    /// Arcana: gilding runs across.
    case gild
    /// Tavern: heavy brass letters drop, one thud each, and settle.
    case drop
    /// Observatory: every letter comes on where a star stood, and a line joined them.
    case stars
    /// The Gate: light opens from a crack in the stone.
    case stone

    /// Letters that hit white hot, splashes, comic bursts and a shaking page. They are a comic's, and only a comic's: Ink's and Ember's.
    var bursts: Bool { self == .slam || self == .neon }
    /// Its sweep covers the page half way, and there the new page stands.
    var covers: Bool { self == .slam || self == .neon }
    /// When the two sides of a table have met, in seconds: the blow in the hand, and from then on the names may stand.
    var meets: Double { self == .neon ? 0.54 : 0.33 }
    /// How long they then stay before the table opens, with one opponent and with more.
    func stays(crowd: Bool) -> Double { (crowd ? 2.2 : 1.75) + (self == .neon ? 0.3 : 0) }
    /// How far its letters lean, as a share of their height: a word is cut between them along that line.
    var lean: CGFloat { self == .neon ? 0.21 : 0 }
    /// From page to page its sweep is an edge: behind it lies the new page, before it still the old one.
    var wipes: Bool { self == .slide || self == .gild || self == .stars || self == .stone }
}

extension AppLook {
    var manner: LookManner {
        switch self {
        case .today: .still
        case .modern: .slide
        case .ink: .slam
        case .ember: .neon
        case .arcana: .gild
        case .tavern: .drop
        case .observatory: .stars
        case .gate: .stone
        }
    }
}

// MARK: A big word

/// One letter of a big word at a moment: lengths in letter heights, the angle in degrees.
struct LookLetterPose: Equatable {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var scale: CGFloat = 1
    var angle: CGFloat = 0
    var opacity: CGFloat = 1
    /// How much of it still glows (Ink: white hot; the others: their own light).
    var heat: CGFloat = 0
    /// How much of it is uncovered, from its first edge (Arcana) or from its middle (The Gate).
    var reveal: CGFloat = 1

    static let landed = LookLetterPose()
}

/// When each letter of a word starts, lands and is still, in seconds.
struct LookWordTiming: Equatable {
    let manner: LookManner
    /// A defeat comes without heat and without force.
    let quiet: Bool
    let letters: Int

    init(_ manner: LookManner, letters: Int, quiet: Bool = false) {
        self.manner = manner; self.letters = max(1, letters); self.quiet = quiet
    }

    /// Between one letter and the next; a long word is not slower than a short one.
    var step: Double {
        let own: Double = switch manner {
        case .still: 0
        case .slide: 0.030
        case .slam: 0.060
        case .neon: 0.060
        case .gild: 0.055
        case .drop: 0.065
        case .stars: 0.050
        case .stone: 0.035
        }
        return min(own, 0.52 / Double(letters))
    }
    /// From a letter's start until it stands where it belongs.
    var flight: Double {
        let own: Double = switch manner {
        case .still: 0
        case .slide: 0.42
        case .slam: 0.15
        case .neon: 0.16
        case .gild: 0.24
        case .drop: 0.24
        case .stars: 0.50
        case .stone: 0.48
        }
        return quiet ? own * 1.5 : own
    }
    /// From there until nothing moves or glows.
    var settle: Double {
        switch manner {
        case .still: 0
        case .slide: 0.16
        case .slam: 0.34
        case .neon: 0.34
        case .gild: 0.42
        case .drop: 0.36
        case .stars: 0.34
        case .stone: 0.40
        }
    }
    var total: Double { Double(letters - 1) * step + flight + settle }

    /// The Gate's light starts in the middle; every other word is read from its first letter.
    func start(_ letter: Int) -> Double {
        guard manner == .stone else { return Double(letter) * step }
        return abs(Double(letter) - Double(letters - 1) / 2) * step * 2
    }
    func lands(_ letter: Int) -> Double { start(letter) + flight }

    func pose(_ letter: Int, at time: Double) -> LookLetterPose {
        guard manner != .still, time < total else { return .landed }
        let local = time - start(letter)
        guard local > 0 else { return LookLetterPose(opacity: 0, reveal: 0) }
        let p = CGFloat(min(1, local / flight)), s = CGFloat(min(1, max(0, local - flight) / settle))
        let odd: CGFloat = letter.isMultiple(of: 2) ? 1 : -1, glow: CGFloat = quiet ? 0 : 1
        var pose = LookLetterPose()
        switch manner {
        case .still: break
        case .slide:
            pose.y = 1.05 * pow(1 - p, 4)
        case .slam:
            let fall = 1 - p * p
            pose.scale = 1 + (quiet ? 0.35 : 1.35) * fall - (p == 1 && !quiet ? 0.10 * (1 - s) * cos(s * 9) : 0)
            pose.angle = odd * 7 * fall
            pose.y = -0.22 * fall
            pose.opacity = min(1, p * 2.5)
            pose.heat = glow * (p < 1 ? 1 : pow(1 - s, 2))
        case .neon:
            pose.scale = 1 + (quiet ? 0.5 : 1.3) * pow(1 - p, 3) + (p == 1 && !quiet ? 0.07 * sin(min(1, s * 2.1) * .pi) : 0)
            pose.opacity = min(1, p * 2.5)
            pose.heat = glow * CGFloat(min(1, max(0, 1 - (local - 0.7 * flight) / settle)))
        case .gild:
            pose.reveal = p
            pose.heat = glow * (1 - s)
        case .drop:
            pose.y = -(quiet ? 0.5 : 1.15) * (1 - p * p) - (p == 1 && !quiet ? 0.075 * sin(min(1, s * 2) * .pi) : 0)
            pose.angle = odd * 4 * (1 - p) + (p == 1 && !quiet ? odd * 1.4 * (1 - s) * sin(s * 11) : 0)
            pose.opacity = min(1, p * 4)
            pose.heat = glow * 0.5 * (p < 1 ? 0 : 1 - s)
        case .stars:
            let ease = 1 - pow(1 - p, 3), far = Self.scatter(letter)
            pose.x = far.x * (1 - ease); pose.y = far.y * (1 - ease)
            pose.scale = 0.72 + 0.28 * ease
            pose.opacity = p * p
            pose.heat = glow * (1 - s)
        case .stone:
            pose.reveal = 1 - pow(1 - p, 3)
            pose.heat = glow * (1 - s)
        }
        return pose
    }

    /// Where a letter's star stands before it is a letter, in letter heights; the same every time.
    static func scatter(_ letter: Int) -> CGPoint {
        let places: [(CGFloat, CGFloat)] = [(-0.5, -0.9), (0.3, 0.8), (-0.2, -1.2), (0.45, -0.6), (-0.35, 0.95), (0.15, -1.05), (0.5, 0.7), (-0.45, -0.75), (0.2, 1.0)]
        let place = places[letter % places.count]
        return CGPoint(x: place.0, y: place.1)
    }

    /// How far the word is thrown about by its letters landing, in points.
    func shake(at time: Double) -> CGSize {
        guard manner.bursts, !quiet else { return .zero }
        let since = (0..<letters).map { time - lands($0) }.filter { $0 >= 0 }.min() ?? 1
        guard since < 0.2 else { return .zero }
        let left = CGFloat(1 - since / 0.2)
        return CGSize(width: 4 * left * sin(CGFloat(time) * 95), height: 3 * left * cos(CGFloat(time) * 80))
    }
}

// MARK: A part of a page, a pop-up, a whole page

/// Where a part comes from and how it stops. Lengths in points.
struct LookArrival: Equatable {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var scale: CGFloat = 1
    var angle: CGFloat = 0
    /// A spring's time and its damping (1 never swings back).
    var response = 0.4
    var damping = 1.0
    var delay = 0.0
}

extension LookManner {
    /// A page's parts, in the order they are read: 0 is the picture or the head, then what stands under it.
    func part(_ order: Int) -> LookArrival {
        let odd: CGFloat = order.isMultiple(of: 2) ? 1 : -1, after = 0.06 + Double(min(order, 6))
        return switch self {
        case .still: LookArrival(delay: 0)
        case .slide: LookArrival(y: 16, response: 0.42, damping: 1, delay: after * 0.035)
        case .slam: LookArrival(x: -46 * odd, angle: -1.5 * odd, response: 0.26, damping: 0.70, delay: after * 0.045)
        // The picture comes up from a little nearer; the plates fly along their own slant, 40 ms apart.
        case .neon: order == 0 ? LookArrival(scale: 1.05, response: 0.30, damping: 1) : LookArrival(x: 150 * odd, y: -16 * odd, response: 0.24, damping: 0.70, delay: after * 0.040)
        case .gild: LookArrival(y: 8, scale: 0.985, response: 0.50, damping: 1, delay: after * 0.050)
        case .drop: LookArrival(y: -22, angle: 1.2 * odd, response: 0.40, damping: 0.62, delay: after * 0.050)
        case .stars: LookArrival(y: 6, scale: 0.94, response: 0.55, damping: 1, delay: after * 0.050)
        case .stone: LookArrival(y: 18, response: 0.55, damping: 1, delay: after * 0.050)
        }
    }

    /// A panel, a list or a question opening over a page.
    var panel: LookArrival {
        switch self {
        case .still: LookArrival(scale: 0.95, response: 0.26, damping: 0.84)
        case .slide: LookArrival(y: 14, response: 0.30, damping: 1)
        case .slam: LookArrival(x: -18, scale: 1.08, angle: -2, response: 0.22, damping: 0.66)
        case .neon: LookArrival(x: 44, y: -7, scale: 1.03, response: 0.22, damping: 0.70)
        case .gild: LookArrival(scale: 0.965, response: 0.36, damping: 1)
        case .drop: LookArrival(y: -30, angle: 1, response: 0.34, damping: 0.64)
        case .stars: LookArrival(scale: 0.90, response: 0.38, damping: 0.92)
        case .stone: LookArrival(y: 20, response: 0.38, damping: 1)
        }
    }

    /// How long one page takes to become the next. A tap is answered at once: the new page is under the sweep from the first frame.
    var page: Double {
        switch self {
        case .still: 0.26
        case .slide: 0.28
        case .slam: 0.40
        case .neon: 0.40
        case .gild: 0.42
        case .drop: 0.42
        case .stars: 0.44
        case .stone: 0.44
        }
    }
}

// MARK: Cutting a word into its letters

/// A big word may be type, a painted picture or a sprite. It is drawn once, finished, and cut where there is least of it, so the letters
/// that fly in are the look's own and the last frame is the word itself.
enum LookLetterCuts {
    /// Where to cut: `letters` + 1 columns, the first and last at the word's edges. `columns`: how much is drawn in each column.
    static func cuts(_ columns: [Int], letters: Int) -> [Int] {
        guard let first = columns.firstIndex(where: { $0 > 0 }), let last = columns.lastIndex(where: { $0 > 0 }) else { return [0, columns.count] }
        let width = last - first + 1, letters = min(max(1, letters), max(1, width / 3))
        guard letters > 1 else { return [first, last + 1] }
        let most = Double(columns.max() ?? 1), mean = Double(width) / Double(letters), least = max(1, Int(mean * 0.28))
        func odd(_ size: Int) -> Double { pow(Double(size) / mean - 1, 2) * 0.35 }
        // The cheapest way to end letter `n` before column x: little under every knife, and no letter far from the usual width.
        var cost = (0...width).map { $0 >= least ? odd($0) + ink($0) : .infinity }
        var from = [[Int]]()
        func ink(_ x: Int) -> Double { x >= width ? 0 : Double(columns[first + x]) / most * 2 }
        for letter in 2...letters {
            var next = [Double](repeating: .infinity, count: width + 1), back = [Int](repeating: 0, count: width + 1)
            for x in stride(from: least * letter, through: width, by: 1) where letter < letters || x == width {
                let widest = Int(mean * 2.4)
                for y in max(least * (letter - 1), x - widest)...(x - least) where cost[y] < .infinity {
                    let price = cost[y] + odd(x - y) + ink(x)
                    if price < next[x] { next[x] = price; back[x] = y }
                }
            }
            cost = next
            from.append(back)
        }
        guard cost[width] < .infinity else { return (0...letters).map { first + width * $0 / letters } }
        var x = width, cuts = [width]
        for back in from.reversed() { x = back[x]; cuts.append(x) }
        cuts.append(0)
        return cuts.reversed().map { first + $0 }
    }
}
