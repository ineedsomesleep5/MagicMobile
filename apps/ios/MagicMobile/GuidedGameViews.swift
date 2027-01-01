import SwiftUI

/// The guided game's note: a leather slip in brass trim at the top of the table, with the
/// moment's title, a sentence or two, Got it and Turn off tips. It never covers more than it
/// needs; the rest of the table stays live under it.
struct GuidedGameCoachCard: View {
    let tip: GuidedGameTip
    let dismiss: () -> Void
    let turnOff: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TavernTag(text: "GUIDE", accent: TavernPalette.ember)
                TavernPanelTitle(text: GuidedGameText.title(tip))
                    .accessibilityAddTraits(.isHeader)
            }
            Text(GuidedGameText.body(tip))
                .font(ArenaMenuStyle.title(14, .medium))
                .foregroundStyle(TavernPalette.parchment)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("guided.tip.body")
            HStack(spacing: 10) {
                Button(GuidedGameText.turnOff, action: turnOff)
                    .buttonStyle(TavernButtonStyle(kind: .secondary, compact: true))
                    .accessibilityIdentifier("guided.turnOff")
                Spacer(minLength: 0)
                Button(GuidedGameText.gotIt, action: dismiss)
                    .buttonStyle(TavernButtonStyle(kind: .primary, compact: true))
                    .accessibilityIdentifier("guided.gotIt")
            }
        }
        .padding(14)
        .frame(maxWidth: 420)
        .modifier(TavernPanelChrome(tavern: true, cornerRadius: 12))
        .shadow(color: .black.opacity(0.55), radius: 10, y: 4)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("guided.tip.\(tip.rawValue)")
    }
}

/// The first launch's welcome: a guided game, the How to Play slideshow, or straight to the menu.
struct GuidedGameWelcomeView: View {
    let playGuided: () -> Void
    let readHowToPlay: () -> Void
    let skip: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width > proxy.size.height
            let page = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            page {
                // The first picture a new player sees, fading into the page where the words begin.
                ArenaFocusedArt(art: ArenaHomeArt(asset: "home-art-giada", focus: UnitPoint(x: 0.6, y: 0.4)))
                    .overlay {
                        if LookSkin.look == .today {
                            LinearGradient(colors: [.clear, ArenaGlass.ground], startPoint: UnitPoint(x: wide ? 0.6 : 0.5, y: wide ? 0.5 : 0.6),
                                           endPoint: wide ? .trailing : .bottom)
                        }
                    }
                    // A look's ground is painted: the art fades into whatever is there.
                    .mask {
                        LinearGradient(colors: [.black, LookSkin.look == .today ? .black : .clear], startPoint: UnitPoint(x: wide ? 0.6 : 0.5, y: wide ? 0.5 : 0.6),
                                       endPoint: wide ? .trailing : .bottom)
                    }
                    .frame(width: wide ? proxy.size.width * 0.44 : nil).ignoresSafeArea()
                words.padding(.horizontal, 24).padding(.bottom, wide ? 0 : 20).padding(.top, wide ? 0 : 4)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .background(PageGround(page: .sheet))
        .environment(\.tavernBoard, true)
        .preferredColorScheme(ArenaMenuStyle.scheme)
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled()
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text([.today, .tavern].contains(LookSkin.look) ? GuidedGameText.welcomeTitle : GuidedGameText.plainWelcomeTitle).font(ArenaMenuStyle.title(34)).foregroundStyle(ArenaMenuStyle.text).accessibilityAddTraits(.isHeader)
                Text(GuidedGameText.welcomeBody).font(ArenaMenuStyle.label(17)).foregroundStyle(ArenaMenuStyle.dim)
            }
            .fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
            Button(LessonText.start, action: playGuided).buttonStyle(ArenaPlayButtonStyle(fontSize: 22)).frame(height: 58)
                .accessibilityIdentifier("guided.welcome.play")
            HStack(spacing: 12) {
                Button(GuidedGameText.readHowToPlay, action: readHowToPlay).buttonStyle(ArenaButtonStyle(kind: .secondary, fullWidth: true))
                    .accessibilityIdentifier("guided.welcome.howToPlay")
                Button(GuidedGameText.skip, action: skip).buttonStyle(ArenaButtonStyle(kind: .secondary, fullWidth: true))
                    .accessibilityIdentifier("guided.welcome.skip")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
