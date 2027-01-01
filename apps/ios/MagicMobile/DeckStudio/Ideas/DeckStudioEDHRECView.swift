import SwiftUI
import WebKit

/// One temporary browser per workspace. The site runs its own scripts; the app
/// injects none and never reads recommendation content or submits the deck.
@MainActor
final class DeckStudioEDHRECModel: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    @Published private(set) var webView: WKWebView?
    @Published private(set) var loading = false
    @Published private(set) var resolving = false
    @Published private(set) var canBack = false
    @Published private(set) var canForward = false
    @Published private(set) var currentURL: URL?
    @Published var error: String?
    @Published var externalURL: URL?
    private var navigationToken = UUID()
    private var resolutionToken = UUID()
    private var timeout: Task<Void, Never>?
    private var resolution: Task<Void, Never>?
    private func cancelResolution() { resolutionToken = UUID(); resolution?.cancel(); resolution = nil; resolving = false }
    func open(_ url: URL) {
        guard DeckStudioEDHRECPolicy.allowsEmbeddedNavigation(url) else { return }
        cancelResolution()
        if webView == nil {
            let configuration = WKWebViewConfiguration()
            configuration.websiteDataStore = .nonPersistent()
            configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
            configuration.mediaTypesRequiringUserActionForPlayback = .all
            let view = WKWebView(frame: .zero, configuration: configuration)
            view.navigationDelegate = self; view.uiDelegate = self
            view.allowsBackForwardNavigationGestures = true; view.allowsLinkPreview = false
            webView = view
        }
        error = nil; webView?.load(URLRequest(url: url, timeoutInterval: 30))
    }
    /// Only a deliberate user tap contacts Scryfall to retrieve its public EDHREC
    /// card link. No guessed commander slug, hidden EDHREC query, or deck upload.
    func openCommander(_ name: String) {
        cancelResolution(); let token = resolutionToken
        resolving = true; error = nil
        resolution = Task { [weak self] in
            do {
                guard let record = try await DeckStudioScryfallClient.shared.named(name, allowNetwork: true),
                      record.card.name == name || record.card.faces?.contains(where: { $0.name == name }) == true,
                      let url = record.card.edhrecURL, DeckStudioEDHRECPolicy.allowsEmbeddedNavigation(url) else {
                    throw DeckStudioScryfallError.invalidResponse
                }
                try Task.checkCancellation()
                guard let self, self.resolutionToken == token else { return }
                self.resolving = false; self.resolution = nil; self.open(url)
            } catch {
                guard let self, self.resolutionToken == token else { return }
                self.resolving = false; self.resolution = nil
                if !(error is CancellationError) { self.error = "Could not resolve this commander's EDHREC link. Browse EDHREC or copy the name instead. \(error.localizedDescription)" }
            }
        }
    }
    func back() { cancelResolution(); if canBack { webView?.goBack() } }
    func forward() { cancelResolution(); if canForward { webView?.goForward() } }
    func reload() { cancelResolution(); error = nil; webView?.reload() }
    func pause() { cancelResolution(); timeout?.cancel(); webView?.stopLoading(); webView?.pauseAllMediaPlayback(completionHandler: nil); loading = false }
    func clear() {
        pause(); navigationToken = UUID(); webView?.navigationDelegate = nil; webView?.uiDelegate = nil
        webView = nil; currentURL = nil; canBack = false; canForward = false; error = nil; externalURL = nil
    }
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        guard self.webView === webView else { return }
        loading = true; error = nil; navigationToken = UUID(); let token = navigationToken
        timeout?.cancel()
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(30)) } catch { return }
            guard let self, self.loading, self.navigationToken == token else { return }
            self.pause(); self.error = "The page took too long to load. Retry or open it in Safari."
        }
        update(webView)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { guard self.webView === webView else { return }; timeout?.cancel(); loading = false; update(webView) }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { guard self.webView === webView else { return }; update(webView) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error, webView) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error, webView) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard self.webView === webView else { return }
        pause(); error = "The browser was released by iOS. Reload to continue; the previous scroll position may be lost."
    }
    private func update(_ webView: WKWebView) { currentURL = webView.url; canBack = webView.canGoBack; canForward = webView.canGoForward }
    private func failed(_ failure: Error, _ view: WKWebView) {
        guard webView === view else { return }
        timeout?.cancel(); loading = false; update(view)
        if (failure as NSError).code != NSURLErrorCancelled { error = "EDHREC could not load. Check your connection or open the page in Safari." }
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard self.webView === webView, let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        if navigationAction.targetFrame?.isMainFrame == false { decisionHandler(.allow); return }
        if DeckStudioEDHRECPolicy.allowsEmbeddedNavigation(url) { decisionHandler(.allow); return }
        if navigationAction.navigationType == .linkActivated && DeckStudioEDHRECPolicy.allowsExternalBrowser(url) { externalURL = url }
        else { error = "This navigation needs the full browser. Use Open in Safari." }
        decisionHandler(.cancel)
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard self.webView === webView, navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url else { return nil }
        if DeckStudioEDHRECPolicy.allowsEmbeddedNavigation(url) { open(url) }
        else if DeckStudioEDHRECPolicy.allowsExternalBrowser(url) { externalURL = url }
        return nil
    }
}

/// EDHREC inside the deck (Caleb, 2026-12-30: "inline", with "a full screen section", and going "back to your deck like
/// flawlessly"): one browser, shown in the page or over the whole screen. It keeps its place when you leave it, so the deck
/// and the website are one press apart.
struct DeckStudioEDHRECPanel: View {
    @ObservedObject var model: DeckStudioEDHRECModel
    let commanders: [String]
    /// Inside the workspace's own scroll (portrait): no ScrollView here, and the page, which
    /// scrolls itself, keeps `webHeight`.
    var embedded = false
    var webHeight: CGFloat = 480
    @Environment(\.openURL) private var openURL
    @State private var full = false

    private var leaders: [String] { Array(Set(commanders)).sorted() }

    var body: some View {
        VStack(spacing: 12) {
            if model.resolving {
                HStack(spacing: 12) { ProgressView(); Text("Opening EDHREC").font(ArenaMenuStyle.label(15)).foregroundStyle(ArenaMenuStyle.dim); Spacer(); Button("Cancel") { model.pause() }.foregroundStyle(ArenaMenuStyle.gold) }
                    .frame(minHeight: 44)
            }
            if let error = model.error { Text(error).font(ArenaMenuStyle.label(14)).foregroundStyle(DeckStudioPalette.warning).frame(maxWidth: .infinity, alignment: .leading) }
            if let webView = model.webView {
                EDHRECControls(model: model, commanders: leaders, full: false, toggle: { GameAudio.shared.play(.uiOpen); full = true })
                DeckStudioWebSurface(webView: webView, active: !full)
                    .frame(height: embedded ? webHeight : nil)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(alignment: .top) { if model.loading { EDHRECProgress() } }
            } else { start }
        }
        .padding(.horizontal, embedded ? 0 : 20)
        .fullScreenCover(isPresented: $full) {
            if let webView = model.webView {
                VStack(spacing: 0) {
                    DeckStudioWebSurface(webView: webView, active: full).overlay(alignment: .top) { if model.loading { EDHRECProgress() } }
                    EDHRECControls(model: model, commanders: leaders, full: true, toggle: { GameAudio.shared.play(.uiBack); full = false })
                        .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 4)
                }
                .background(PageGround(page: .sheet))
                .binderOverlayHost()
                .modifier(leaving(in: true))
            }
        }
        .modifier(leaving(in: false))
        .onChange(of: commanders) { _, _ in model.pause() }
        .onDisappear { if !full { model.pause() } }
    }

    private func leaving(in whole: Bool) -> EDHRECLeaving { EDHRECLeaving(model: model, shown: whole == full, open: { openURL($0) }) }

    /// Before a page is open. Nothing is sent until one of these is pressed.
    private var start: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let first = leaders.first { ShowcaseHeadline(name: first) }
            ForEach(leaders, id: \.self) { name in
                Button("See \(ShowcaseText.short(name)) on EDHREC") { model.openCommander(name) }
                    .buttonStyle(ArenaButtonStyle(kind: .primary, fontSize: 16, fullWidth: true)).disabled(model.resolving)
                    .accessibilityLabel("Browse \(name)")
            }
            HStack(spacing: 10) {
                Button("All commanders") { model.open(DeckStudioEDHRECPolicy.browseURL) }.buttonStyle(ArenaButtonStyle(kind: .secondary, fontSize: 15, fullWidth: true))
                Button("Deck recs") { model.open(DeckStudioEDHRECPolicy.recsURL) }.buttonStyle(ArenaButtonStyle(kind: .secondary, fontSize: 15, fullWidth: true))
            }
            DisclosureGroup("What EDHREC sees") {
                Text("Scryfall gets the commander's name to find its page, then EDHREC and its providers get your visit and IP address. MagicMobile sends no deck and reads nothing from the site. Its cookies are dropped when you close it.")
                    .font(ArenaMenuStyle.label(14)).foregroundStyle(ArenaMenuStyle.dim)
            }
            .font(ArenaMenuStyle.label(15, .medium))
        }
    }
}

/// A commander's art, wide, with its name: the head of a page about it.
struct ShowcaseHeadline: View {
    let name: String
    var title: String? = nil
    var body: some View {
        ArenaArt(name: name, variant: .inspection, focus: 0.2).frame(height: 170)
            .overlay(alignment: .bottomLeading) {
                Text(title ?? name).font(ArenaMenuStyle.title(23)).foregroundStyle(ArenaMenuStyle.caption).shadow(color: LookSkin.current.light ? .black.opacity(0.6) : ArenaMenuStyle.shade, radius: 4, y: 1).padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [.clear, ArenaMenuStyle.captionShade], startPoint: .top, endPoint: .bottom))
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct EDHRECProgress: View {
    @State private var lit = false
    var body: some View {
        Rectangle().fill(ArenaMenuStyle.gold).frame(height: 3).opacity(lit ? 1 : 0.25)
            .onAppear { withAnimation(.easeInOut(duration: 0.7).repeatForever()) { lit = true } }.accessibilityLabel("Loading")
    }
}

/// Back, forward, reload, the commanders and Safari, and the way in and out of the whole screen.
private struct EDHRECControls: View {
    @ObservedObject var model: DeckStudioEDHRECModel
    let commanders: [String]
    let full: Bool
    let toggle: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(spacing: 2) {
            if full {
                Button(action: toggle) { Label("Deck", sign: "chevron.down") }.buttonStyle(ArenaButtonStyle(kind: .primary, compact: true, fontSize: 16))
                    .accessibilityLabel("Back to your deck").accessibilityIdentifier("deckStudio.edhrec.exitFull")
                Spacer(minLength: 0)
            }
            symbol("chevron.left", "Previous web page", model.back).disabled(!model.canBack)
            symbol("chevron.right", "Next web page", model.forward).disabled(!model.canForward)
            symbol("arrow.clockwise", "Reload EDHREC", model.reload)
            BinderMenu(accessibilityLabel: "More") {
                BinderMenuHeading("Open on EDHREC")
                ForEach(commanders, id: \.self) { name in BinderMenuButton(name, systemImage: "crown") { model.openCommander(name) } }
                BinderMenuButton("All commanders", systemImage: "list.bullet") { model.open(DeckStudioEDHRECPolicy.browseURL) }
                BinderMenuDivider()
                BinderMenuButton("Open in Safari", systemImage: "safari") { openURL(model.currentURL ?? DeckStudioEDHRECPolicy.browseURL) }
                if !full { BinderMenuButton("Close EDHREC", systemImage: "xmark") { model.clear() } }
            } label: { face("ellipsis") }
            if !full {
                Spacer(minLength: 0)
                Button(action: toggle) { Label("Full screen", sign: "arrow.up.left.and.arrow.down.right") }
                    .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true, fontSize: 15)).accessibilityIdentifier("deckStudio.edhrec.full")
            }
        }
    }

    private func face(_ name: String) -> some View {
        Image(sign: name).font(.system(size: 17, weight: .semibold)).foregroundStyle(ArenaMenuStyle.text).frame(width: 44, height: 44).contentShape(Rectangle())
    }
    private func symbol(_ name: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button { GameAudio.shared.play(.uiTap); action() } label: { face(name) }.buttonStyle(FadedWhenOff()).accessibilityLabel(label)
    }
    private struct FadedWhenOff: ButtonStyle {
        @Environment(\.isEnabled) private var on
        func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(on ? (configuration.isPressed ? 0.5 : 1) : 0.28) }
    }
}

/// Asks before a link leaves EDHREC for Safari.
private struct EDHRECLeaving: ViewModifier {
    @ObservedObject var model: DeckStudioEDHRECModel
    let shown: Bool
    let open: (URL) -> Void
    func body(content: Content) -> some View {
        content.binderConfirm("Open external website?", isPresented: Binding(get: { shown && model.externalURL != nil }, set: { if !$0 { model.externalURL = nil } }),
                              message: "This link leaves EDHREC.") {
            if let url = model.externalURL { Button("Open \(url.host ?? "website") in Safari") { model.externalURL = nil; open(url) } }
        }
    }
}

/// Holds the one web view wherever it is showing: the page or the whole screen, whichever is `active`.
private struct DeckStudioWebSurface: UIViewRepresentable {
    let webView: WKWebView
    let active: Bool
    func makeUIView(context: Context) -> UIView { let view = UIView(); view.backgroundColor = UIColor(ArenaGlass.ground); return view }
    func updateUIView(_ view: UIView, context: Context) {
        guard active, webView.superview !== view else { return }
        webView.removeFromSuperview()
        webView.frame = view.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(webView)
    }
}
