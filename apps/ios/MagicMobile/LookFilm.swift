#if DEBUG
import SwiftUI

/// What board_motion_record.sh can film besides the board's scenes: how a look moves. `MAGICMOBILE_BOARD_FX_SCENE=moments` shows the
/// table meeting, the turn's word, a rank won and lost, an award, a reward and both endings; `pages` walks the menus and opens their
/// panels. Steps are timed by the effects' clock and print `MMSCENE <unix time> <step>` like a board scene.
enum LookFilm {
    static let current: String? = {
        let name = ProcessInfo.processInfo.environment["MAGICMOBILE_BOARD_FX_SCENE"] ?? ""
        return ["moments", "pages"].contains(name) ? name : nil
    }()

    /// What the menus do next (OnDeviceRootView).
    static let menu = Notification.Name("LookFilm.menu")
    /// A step of `pages` and how long it stays, in seconds at true speed.
    static let pages: [(String, TimeInterval)] = [
        ("home", 0.6), ("decks", 1.1), ("home", 1.0), ("play", 1.1), ("play-close", 0.9), ("ranked", 1.1), ("profile", 1.1), ("home", 1.0), ("settings", 1.1), ("settings-close", 0.9),
        ("question", 1.0), ("question-close", 0.8), ("friends", 1.1), ("friends-close", 0.8),
    ]

    static func step(_ index: String) { print("MMSCENE \(Date().timeIntervalSince1970) \(index)") }

    /// A busy Mac can take a minute to start its recorder, so the recorder says when it runs (board_motion_record.sh); by hand a scene starts after four seconds.
    private static let go = "com.calebfeliciano.magicmobile.film"
    @MainActor private static var filming = false

    @MainActor static func warmup() async throws {
        setvbuf(stdout, nil, _IOLBF, 0)
        guard let longest = ProcessInfo.processInfo.environment["MAGICMOBILE_BOARD_FX_WARMUP"].flatMap(Double.init) else { return try await Task.sleep(for: .seconds(4)) }
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in Task { @MainActor in LookFilm.filming = true } },
                                        go as CFString, nil, .deliverImmediately)
        print("MMREADY")
        let end = Date().addingTimeInterval(longest)
        while !filming, Date() < end { try await Task.sleep(for: .milliseconds(100)) }
    }
}

struct LookFilmHost<Board: View, Page: View>: View {
    @ViewBuilder let board: (String) -> Board
    @ViewBuilder let page: () -> Page

    var body: some View {
        if LookFilm.current == "pages" {
            page().task {
                do {
                    try await LookFilm.warmup()
                    for (index, step) in LookFilm.pages.enumerated() {
                        LookFilm.step("\(index)")
                        NotificationCenter.default.post(name: LookFilm.menu, object: step.0)
                        try await BoardFXTime.sleep(step.1)
                    }
                    LookFilm.step("end")
                } catch { return }
            }
        } else { LookFilmMoments(board: board) }
    }
}

private struct LookFilmMoments<Board: View>: View {
    @ViewBuilder let board: (String) -> Board
    @State private var index = -1

    private typealias Moment = LookFilmMoment.Moment
    private var moment: Moment? { Moment.allCases.indices.contains(index) ? Moment.allCases[index] : nil }

    private static func hold(_ moment: Moment) -> TimeInterval {
        switch moment {
        case .versus: 2.6
        case .table: 3.0
        case .turn, .theirs: 1.2
        case .up, .down: 3.4
        case .award, .reward: 2.0
        case .victory, .defeat: 3.0
        }
    }

    var body: some View {
        ZStack {
            // Every picture the film needs is on the screen once before it starts.
            if index < 0 { warm } else {
                board(moment == .victory ? "victory" : moment == .defeat ? "defeat" : "normal-battlefield").id(moment == .victory ? 1 : moment == .defeat ? 2 : 0)
            }
            if let moment { LookFilmMoment(moment: moment).id(index) }
        }
        .environment(\.arenaBoard, true)
        .task {
            do {
                try await LookFilm.warmup()
                for next in Moment.allCases.indices {
                    withAnimation(.easeOut(duration: 0.3)) { index = next }
                    LookFilm.step("\(next)")
                    try await BoardFXTime.sleep(Self.hold(Moment.allCases[next]))
                }
                LookFilm.step("end")
            } catch { return }
        }
    }

    private var warm: some View {
        ZStack {
            board("normal-battlefield")
            ForEach([LookFilmMoment.you] + LookFilmMoment.others) { ArenaArt(name: $0.commander ?? "", variant: .inspection).frame(width: 200, height: 300) }.opacity(0.01)
        }
    }
}

/// One moment over whatever is behind it; the picture tour shows them one by one too (LookTour, `moment:versus`).
struct LookFilmMoment: View {
    enum Moment: String, CaseIterable { case versus, table, turn, theirs, up, down, award, reward, victory, defeat }
    let moment: Moment

    static var you: VersusIntroOverlay.Seat { .init(id: "you", name: "Caleb", commander: "Emmara, Soul of the Accord", tier: .gold) }
    static var others: [VersusIntroOverlay.Seat] {
        [.init(id: "one", name: "Grave Danger", commander: "Gisa and Geralf"), .init(id: "two", name: "Ruthie", commander: "Atraxa, Praetors' Voice", tier: .diamond),
         .init(id: "three", name: "Maren", commander: "Krenko, Mob Boss", tier: .silver)]
    }

    var body: some View {
        // A new rank, an award and a reward come over the menus, where a light look has its day.
        let _ = [.up, .down, .award, .reward].contains(moment) ? LookSkin.use(.stored) : ()
        switch moment {
        case .versus: VersusIntroOverlay(you: Self.you, opponents: [Self.others[0]]) {}
        case .table: VersusIntroOverlay(you: Self.you, opponents: Self.others) {}
        case .turn: BoardTurnBanner(title: String(localized: "Your turn"), turn: 7, isViewer: true).transition(.opacity)
        case .theirs: BoardTurnBanner(title: "Grave Danger", turn: 8, isViewer: false).transition(.opacity)
        case .up:
            RankCeremonyOverlay(change: RankChange(outcome: .win, before: RankPosition(tier: .silver, division: 1, pips: 3), after: RankPosition(tier: .gold, division: 4, pips: 0), bonuses: [])) {}
        case .down:
            RankCeremonyOverlay(change: RankChange(outcome: .loss, before: RankPosition(tier: .gold, division: 4, pips: 0), after: RankPosition(tier: .silver, division: 1, pips: 3), bonuses: [])) {}
        case .award: AwardCeremony(award: Award(id: "film", name: "Founder", detail: "Here from the first season.", tint: Award.gold, rarity: 3), isNew: true) {}
        case .reward: PassCeremony(reward: .sleeve, season: "2027-01", commander: "Emmara, Soul of the Accord", close: {}, openCollection: {})
        case .victory, .defeat: EmptyView()
        }
    }
}
#endif
