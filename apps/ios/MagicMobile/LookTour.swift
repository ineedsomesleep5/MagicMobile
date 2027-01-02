#if DEBUG
import SwiftUI

/// Walks through boards and pages one after the other without starting the app again, for the picture run (LookTourUITests):
/// `MAGICMOBILE_TOUR=board:crowded-battlefield,board:normal-battlefield|MAGICMOBILE_ARENA_HAND=pop,page:home,page:settings:look`.
/// `moment:versus` is a moment of a game or of the ladder (LookFilmMoment), `moment:roll` the starting roll.
/// A step names what to show and the fixture switches it needs. The test moves it on with a Darwin notification, which reaches the app
/// whatever covers the screen.
struct LookTourHost<Page: View>: View {
    struct Step { let board: String?, page: String?, moment: String?, switches: [String: String] }

    static var steps: [Step] {
        (ProcessInfo.processInfo.environment["MAGICMOBILE_TOUR"] ?? "").split(separator: ",").map { raw in
            let parts = raw.split(separator: "|").map(String.init), name = parts[0].split(separator: ":", maxSplits: 1).map(String.init)
            let switches = parts.dropFirst().compactMap { part -> (String, String)? in
                let pair = part.split(separator: "=", maxSplits: 1).map(String.init)
                return pair.count == 2 ? (pair[0], pair[1]) : nil
            }
            return Step(board: name[0] == "board" ? name[1] : nil, page: name[0] == "page" ? name[1] : nil, moment: name[0] == "moment" ? name[1] : nil, switches: Dictionary(uniqueKeysWithValues: switches))
        }
    }

    @ViewBuilder let board: (String) -> AnyView
    @ViewBuilder let page: () -> Page
    @State private var index = 0
    @State private var resting = false

    init(board: @escaping (String) -> AnyView, page: @escaping () -> Page) {
        self.board = board; self.page = page
        if let first = Self.steps.first { Self.prepare(first, after: nil) }
    }

    var body: some View {
        let step = Self.steps[index]
        Group {
            if resting { Color.black.ignoresSafeArea() }
            else if let name = step.board { board(name).id(index) }
            else if step.moment == "chat" { ZStack { board("normal-battlefield"); LookTourChat() }.environment(\.arenaBoard, true).id(index) }
            else if step.moment == "roll" { StartingRollFixtureScreen().environment(\.arenaBoard, true).id(index) }
            else if let moment = step.moment.flatMap(LookFilmMoment.Moment.init) {
                ZStack { board("normal-battlefield"); LookFilmMoment(moment: moment) }.environment(\.arenaBoard, true).id(index)
            } else { page().id(index) }
        }
        .onAppear { LookTourSignal.listen() }
        .onReceive(NotificationCenter.default.publisher(for: LookTourSignal.local)) { _ in next() }
    }

    private func next() {
        guard index + 1 < Self.steps.count else { return }
        // Whatever the last step presented goes first, or it would stay over the next one.
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.keyWindow?.rootViewController?.dismiss(animated: false)
        }
        resting = true
        let before = Self.steps[index]
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            index += 1
            Self.prepare(Self.steps[index], after: before)
            resting = false
        }
    }

    private static func prepare(_ step: Step, after before: Step?) {
        for key in (before?.switches ?? [:]).keys { unsetenv(key) }
        for (key, value) in step.switches { setenv(key, value, 1) }
        // `CARD_DESIGN=fullArt`: the board with our own cards, beside the same board with the printed ones.
        UserDefaults.standard.set(step.switches["CARD_DESIGN"], forKey: CardDesign.key)
        // `CARD_FRAMES=off`: Tavern's battlefield without its painted frames.
        UserDefaults.standard.set(step.switches["CARD_FRAMES"] != "off", forKey: CardFramesPreference.tavernKey)
        if let board = step.board ?? step.moment.map({ _ in "normal-battlefield" }) { setenv("MAGICMOBILE_DESIGN_PREVIEW", board, 1) } else { unsetenv("MAGICMOBILE_DESIGN_PREVIEW") }
        if let page = step.page, page != "home" { setenv("MAGICMOBILE_UI_TEST_OPEN", page, 1) } else { unsetenv("MAGICMOBILE_UI_TEST_OPEN") }
    }
}

/// A game hides the clock; a fixture's wish to do so doesn't get through the app's own host. Under the clock no touch arrives, and Classic's
/// gear stands there, so a tour of the table asks for it from outside.
struct LookTourClock: ViewModifier {
    func body(content: Content) -> some View {
        if ProcessInfo.processInfo.environment["MAGICMOBILE_UI_TEST_NO_CLOCK"] == "1" { content.statusBarHidden() } else { content }
    }
}

/// The table's chat as it comes up over a game with other people.
private struct LookTourChat: View {
    @StateObject private var center = EmoteCenter()
    @State private var open = false

    var body: some View {
        Color.clear.allowsHitTesting(false)
            .onAppear {
                center.sendText = { _ in }
                center.receive(text: "Good luck, have fun", fromName: "Ruthie")
                center.say(text: "You too! Is that the new commander?")
                center.receive(text: "It is. First game with it", fromName: "Ruthie")
                open = true
            }
            .sheet(isPresented: $open) { TableChatPanel(center: center, snapshot: GameBoardPreviewFixtures.snapshot(.normalBattlefield)).presentationDetents([.medium, .large]) }
    }
}

enum LookTourSignal {
    static let name = "com.calebfeliciano.magicmobile.tour.next"
    static let local = Notification.Name("LookTour.next")
    nonisolated(unsafe) private static var listening = false

    static func listen() {
        guard !listening else { return }
        listening = true
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in
            DispatchQueue.main.async { NotificationCenter.default.post(name: LookTourSignal.local, object: nil) }
        }, name as CFString, nil, .deliverImmediately)
    }
}
#endif
