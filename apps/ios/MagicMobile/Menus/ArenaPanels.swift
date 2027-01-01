import SwiftUI

/// Closes a menu page opened with `arenaPanel` (in place of dismissing a sheet: the page is not presented).
private struct ArenaPanelCloseKey: EnvironmentKey { static let defaultValue: (() -> Void)? = nil }

/// Opens the Sound Lab as a page of Options (Audio's Sound Lab button) instead of a sheet.
private struct ArenaOpenSoundLabKey: EnvironmentKey { static let defaultValue: (() -> Void)? = nil }

/// In a question that floats over what you were doing: its head stands on no page of its own.
private struct ArenaPanelFloatsKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var arenaPanelFloats: Bool {
        get { self[ArenaPanelFloatsKey.self] }
        set { self[ArenaPanelFloatsKey.self] = newValue }
    }
    var arenaPanelClose: (() -> Void)? {
        get { self[ArenaPanelCloseKey.self] }
        set { self[ArenaPanelCloseKey.self] = newValue }
    }
    var arenaOpenSoundLab: (() -> Void)? {
        get { self[ArenaOpenSoundLabKey.self] }
        set { self[ArenaOpenSoundLabKey.self] = newValue }
    }
}

/// The edge a menu page slides in from: the foot of the screen, or the side its button is on (friends, what's new).
enum ArenaPanelPlacement { case center, leading, trailing }

extension View {
    /// A page of the menus opened over the one you're on (Caleb, 2026-10-22: no iPhone sheets in the menus). It has the whole
    /// screen on the flat ground, as Play has (Caleb, 2026-12-30: "there's a combination of old and new everywhere"), and
    /// closes itself through `arenaPanelClose`.
    /// Narrower than `ArenaPanelMetrics.page` it is a question (a prompt, a card report over the game): it floats at `maxWidth`
    /// over what you were doing, blurred and dark, with no box round it, and a tap beside it closes it.
    /// `dismissable` false: it must be answered; a tap beside it does nothing.
    /// `fitsContent`: a question only as tall as what it asks (up to the screen). What it shows must report a height when asked
    /// for its ideal size (a ScrollView does; a GeometryReader does not).
    func arenaPanel<Content: View>(isPresented: Binding<Bool>, placement: ArenaPanelPlacement = .center, maxWidth: CGFloat = 680,
                                   dismissable: Bool = true, fitsContent: Bool = false, onDismiss: (() -> Void)? = nil,
                                   @ViewBuilder content: @escaping () -> Content) -> some View {
        overlay {
            ArenaMenuPanelHost(isPresented: isPresented, placement: placement, maxWidth: maxWidth, dismissable: dismissable,
                               fitsContent: fitsContent, onDismiss: onDismiss, content: content)
        }
    }
}

enum ArenaPanelMetrics {
    /// From this width a panel is a page with the whole screen; under it, a question that floats.
    static let page: CGFloat = 500
    /// A page's widest column (an iPad); every phone is narrower.
    static let column: CGFloat = 860
}

/// A page opened over the one in the menu has a head of its own: the menu's top bar makes way, else two titles stand in one place.
struct ArenaPageOverPage: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// A panel as tall as its page's ideal height, never taller than `cap`; the page scrolls past that.
private struct ArenaPanelFit: Layout {
    let cap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        guard let page = subviews.first else { return CGSize(width: width, height: 0) }
        return CGSize(width: width, height: min(cap, page.sizeThatFits(ProposedViewSize(width: width, height: nil)).height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}

private struct ArenaMenuPanelHost<Content: View>: View {
    @Binding var isPresented: Bool
    let placement: ArenaPanelPlacement
    let maxWidth: CGFloat
    let dismissable: Bool
    let fitsContent: Bool
    let onDismiss: (() -> Void)?
    @ViewBuilder let content: () -> Content
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if isPresented {
                    if maxWidth >= ArenaPanelMetrics.page {
                        page.transition(reduceMotion ? .opacity : LookSkin.look == .today ? .move(edge: edge).combined(with: .opacity) : .lookPage(reduceMotion: false, .over))
                    } else {
                        blur.transition(.opacity)
                        question(proxy.size).transition(.lookPanel(reduceMotion: reduceMotion))
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .animation(reduceMotion ? .easeOut(duration: 0.12) : LookSkin.look == .today ? .spring(response: 0.34, dampingFraction: 0.9) : LookSkin.look.manner.panel.spring, value: isPresented)
        }
        .preference(key: ArenaPageOverPage.self, value: isPresented && maxWidth >= ArenaPanelMetrics.page)
        .onChange(of: isPresented) { _, shown in if !shown { onDismiss?() } }
    }

    private var edge: Edge {
        switch placement {
        case .center: .bottom
        case .leading: .leading
        case .trailing: .trailing
        }
    }

    /// The whole screen, whichever way the phone is held; what it shows keeps clear of the island and the home bar.
    private var page: some View {
        shown
            .frame(maxWidth: ArenaPanelMetrics.column, maxHeight: .infinity, alignment: .top)
            .frame(maxWidth: .infinity)
            .background { if LookSkin.look == .today { ArenaGlass.ground.ignoresSafeArea() } else { LookGround(page: .settings) } }
    }

    /// What you were doing, blurred and dark behind a question.
    private var blur: some View {
        PageVeil(haze: 0.6)
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { if dismissable { close() } }
            .accessibilityHidden(true)
    }

    private func question(_ size: CGSize) -> some View {
        let cap = size.height - 28
        return Group {
            if fitsContent { ArenaPanelFit(cap: cap) { shown } } else { shown.frame(height: cap) }
        }
        .environment(\.arenaPanelFloats, true)
        .frame(width: min(size.width - 28, maxWidth))
    }

    private var shown: some View {
        content()
            .environment(\.arenaPanelClose, close)
            .environment(\.arenaBoard, true)
            .foregroundStyle(ArenaMenuStyle.text)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape) { if dismissable { close() } }
    }

    private func close() {
        GameAudio.shared.play(.uiBack)
        isPresented = false
    }
}

/// The head of a page opened over another: its title in large type, back on the left when there is a page behind it, close on
/// the right. The same buttons as Play's (`PlayBackButton`).
struct ArenaPanelHeader: View {
    let title: String
    var back: (() -> Void)? = nil
    var closeIdentifier = "panel.close"
    @Environment(\.arenaPanelClose) private var panelClose
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @ViewBuilder var body: some View {
        if LookSkin.look == .today { today } else {
            LookPanelHead(model: LookPanelHeadModel(title: title, back: back, close: { if let panelClose { panelClose() } else { dismiss() } }, closeIdentifier: closeIdentifier))
        }
    }

    private var today: some View {
        HStack(spacing: 8) {
            if let back { PlayBackButton(identifier: "panel.back", action: back) }
            Text(title).font(ArenaMenuStyle.title(verticalSizeClass == .compact ? 25 : 30)).foregroundStyle(ArenaMenuStyle.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            ArenaPanelCloseButton(identifier: closeIdentifier) { if let panelClose { panelClose() } else { dismiss() } }
        }
        .padding(.leading, back == nil ? 20 : 10).padding(.trailing, 10)
        .padding(.top, 6)
    }
}

/// Play's round button with an x, called Close (`PlayBackButton` calls itself Back).
private struct ArenaPanelCloseButton: View {
    let identifier: String
    let action: () -> Void

    var body: some View {
        PlayBackButton(symbol: "xmark", identifier: identifier, action: action)
            .accessibilityRepresentation {
                Button(String(localized: "Close"), action: action).accessibilityIdentifier(identifier)
            }
    }
}

// MARK: - Options

/// Options: every page of it as one large row on the ground, the menu's other pages under them, then support, about and
/// feedback (Caleb, 2026-12-30, in place of the centred pills and underlined links: "the settings and inbox have the old UI
/// look"). A row opens its page in the same place with a back chevron; the pages are rows too (Board/MainMenuViews.swift).
struct ArenaOptionsView: View {
    @Binding var portraitModeEnabled: Bool
    var upstreamCommit: String? = nil
    /// Bug or feature idea. Returns a FeedbackDraft notice code ("sent", "offline", …).
    var sendFeedback: (String, String, String) async -> String = { _, _, _ in "offline" }
    /// The menu's other pages, a tap from here on an upright phone: what's new, downloads, how to play.
    var more: [(title: String, identifier: String, open: () -> Void)] = []
    @State private var page: Page?
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    init(portraitModeEnabled: Binding<Bool>, upstreamCommit: String? = nil, startPage: Page? = nil,
         more: [(title: String, identifier: String, open: () -> Void)] = [],
         sendFeedback: @escaping (String, String, String) async -> String = { _, _, _ in "offline" }) {
        _portraitModeEnabled = portraitModeEnabled
        self.upstreamCommit = upstreamCommit
        self.sendFeedback = sendFeedback
        self.more = more
        _page = State(initialValue: startPage)
    }

    enum Page: String, CaseIterable, Identifiable {
        case look, gameplay, board, audio, display, performance, support, about, feedback, soundLab, phaseStops
        var id: String { rawValue }
        /// The settings, then what stands under them. The Sound Lab opens from Audio and Phase Stops from Gameplay.
        static let listed: [Page] = (AppLook.offered().count > 1 ? [.look] : []) + [.gameplay, .board, .audio, .display, .performance]
        static let links: [Page] = [.support, .about, .feedback]

        var title: String {
            switch self {
            case .look: return String(localized: "Look")
            case .gameplay: return String(localized: "Gameplay")
            case .board: return String(localized: "Board")
            case .audio: return String(localized: "Audio")
            case .display: return String(localized: "Display & Artwork")
            case .performance: return String(localized: "Performance")
            case .support: return String(localized: "Support")
            case .about: return String(localized: "About")
            case .feedback: return String(localized: "Send feedback")
            case .soundLab: return String(localized: "Sound Lab")
            case .phaseStops: return String(localized: "Phase Stops")
            }
        }

        /// Where the back chevron goes from this page.
        var parent: Page? {
            switch self {
            case .soundLab: return .audio
            case .phaseStops: return .gameplay
            default: return nil
            }
        }
    }

    private var wide: Bool { verticalSizeClass == .compact }

    var body: some View {
        if page == .soundLab {
            SoundLabView(back: { page = .audio })
                // Its parts stand on the page, not in cards (ArenaCard).
                .environment(\.arenaMenuBackdrop, true)
        } else {
            options
        }
    }

    private var options: some View {
        VStack(spacing: 0) {
            ArenaPanelHeader(title: page?.title ?? String(localized: "Options"), back: back, closeIdentifier: "settings.close")
            ScrollView {
                Group {
                    if let page { content(page) } else { root }
                }
                .frame(maxWidth: wide ? 820 : 560, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 26)
            }
            .id(page)
            .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
            .mask(ArenaScrollFade(depth: 22))
            .accessibilityIdentifier(page.map { "settings.page.\($0.rawValue)" } ?? "settings.pages")
            .transition(.opacity)
        }
        .animation(.easeOut(duration: 0.18), value: page)
    }

    private var back: (() -> Void)? {
        guard let page else { return nil }
        return { self.page = page.parent }
    }

    /// Upright one list; sideways the settings on the left and the rest on the right, all in view.
    @ViewBuilder private var root: some View {
        if wide {
            HStack(alignment: .top, spacing: 40) {
                VStack(spacing: 0) { rows(Page.listed) }
                VStack(spacing: 0) { rows(Page.links) }
            }
        } else {
            VStack(spacing: 0) {
                rows(Page.listed)
                Color.clear.frame(height: 20)
                if !more.isEmpty {
                    ForEach(more, id: \.identifier) { OptionsRow(title: $0.title, identifier: $0.identifier, action: $0.open) }
                    Color.clear.frame(height: 20)
                }
                rows(Page.links)
            }
        }
    }

    private func rows(_ pages: [Page]) -> some View {
        ForEach(pages) { item in
            OptionsRow(title: item.title, identifier: "settings.open.\(item.rawValue)") { page = item }
        }
    }

    @ViewBuilder private func content(_ page: Page) -> some View {
        switch page {
        case .look:
            LookPicker()
        case .gameplay:
            GameplayOptions().environment(\.arenaOpenPhaseStops, { self.page = .phaseStops })
        case .phaseStops:
            PhaseStopsGrid()
        case .board:
            BoardOptions()
        case .audio:
            AudioOptions().environment(\.arenaOpenSoundLab, { self.page = .soundLab })
        case .soundLab:
            EmptyView()
        case .display:
            SettingColumns {
                PortraitModeToggle(isOn: $portraitModeEnabled)
            } second: {
                OnlineArtRow(title: "Scryfall live images",
                             terms: String(localized: "Scryfall receives card names—including your hand—and your IP address."))
            }
        case .performance:
            GamePerformancePanel()
        case .support:
            SupportSettingsPanel()
        case .about:
            about
        case .feedback:
            FeedbackForm(send: sendFeedback)
        }
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingValue(title: String(localized: "MagicMobile"), value: InstalledBuild.text)
            if let upstreamCommit { SettingValue(title: String(localized: "XMage revision"), value: String(upstreamCommit.prefix(12))) }
            PlayRow(title: String(localized: "Send feedback"), value: "", identifier: "settings.about.feedback") { page = .feedback }
            Text(SupportProject.note).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 18)
        }
    }
}

/// The version and build on this phone, "0.1.1 (88)".
enum InstalledBuild {
    static var text: String { "\(info("CFBundleShortVersionString")) (\(info("CFBundleVersion")))" }
    private static func info(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "—" }
}

/// One of Options' pages: its name in large type; the whole row opens it.
private struct OptionsRow: View {
    let title: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button { GameAudio.shared.play(.uiOpen); action() } label: {
            HStack(spacing: 10) {
                Text(title).font(ArenaMenuStyle.title(20, .semibold)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Image(sign: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(ArenaMenuStyle.gold.opacity(0.8))
            }
            .frame(minHeight: 54)
            .settingRule()
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier)
    }
}

// MARK: - Prompt

/// A question in the menus: its title, a few words, and the two answers side by side, one size, over the page blurred.
struct ArenaPromptPanel: View {
    let title: String
    let message: String
    let primary: String
    let secondary: String
    var identifier = "prompt"
    let action: () -> Void
    @Environment(\.arenaPanelClose) private var panelClose

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                Text(title).font(ArenaMenuStyle.title(27)).foregroundStyle(ArenaMenuStyle.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 6)
                Spacer(minLength: 0)
                ArenaPanelCloseButton(identifier: "\(identifier).close") { panelClose?() }
            }
            Text(message).font(ArenaMenuStyle.font(15, .medium)).foregroundStyle(ArenaMenuStyle.text.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
            HStack(spacing: 12) {
                Button(secondary) { panelClose?() }
                    .buttonStyle(ArenaButtonStyle(kind: .secondary, fontSize: 16, fullWidth: true))
                    .accessibilityIdentifier("\(identifier).secondary")
                Button(primary, action: action)
                    .buttonStyle(ArenaButtonStyle(kind: .primary, fontSize: 16, fullWidth: true))
                    .accessibilityIdentifier("\(identifier).primary")
            }
            .padding(.top, 22)
        }
        .padding(.horizontal, 10).padding(.vertical, 12)
    }
}
