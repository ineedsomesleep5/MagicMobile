import SwiftUI

/// The first thing a player without a name sees (Caleb, 2026-10-29: "make them have to login"): a name for every table,
/// or sign in to the account that already has one. Covers the menus until the profile has a name; offline, or with the
/// profile server down, the app plays as before (PlayerAccount.needsName is false). It stands on Play's scaffold: art, what
/// it asks on the page, one button at the foot.
struct NameGateView: View {
    @ObservedObject var account: PlayerAccount
    @State private var name = ""
    @State private var saving = false
    @State private var google = GoogleNativeSignIn()
    @State private var apple = AppleNativeSignIn()
    @FocusState private var focused: Bool
    @Environment(\.verticalSizeClass) private var verticalSize

    var body: some View {
        PlayScaffold(compact: verticalSize != .compact, art: PlayHeroArt(shipped: ArenaHomeArt(asset: "home-art-ur-dragon", focus: UnitPoint(x: 0.64, y: 0.3)))) {
            // Dark words don't read on dark art: a light look sets them on its own ground.
            if !LookSkin.current.light { title.shadow(color: ArenaMenuStyle.shade.opacity(0.9), radius: 5, y: 1) }
        } words: {
            EmptyView()
        } options: {
            if LookSkin.current.light { title.padding(.bottom, 10) }
            nameField
            accounts.padding(.top, 34)
        } foot: {
            Button(String(localized: "Continue"), action: save)
                .buttonStyle(ArenaPlayButtonStyle(fontSize: 23)).frame(height: 58)
                .disabled(!PlayerAccountRules.isValidUsername(name) || saving || account.isSigningIn)
                .accessibilityIdentifier("nameGate.continue")
        }
        .onAppear { account.notice = nil; focused = true }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("nameGate")
    }

    private var title: some View {
        Text(String(localized: "Choose your name")).font(ArenaMenuStyle.title(34)).foregroundStyle(ArenaMenuStyle.text).accessibilityAddTraits(.isHeader)
    }

    /// The name in large type over a lit line, and under it what a name may be or what went wrong.
    private var nameField: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("", text: $name, prompt: Text(String(localized: "Player name")).foregroundStyle(ArenaMenuStyle.text.opacity(0.3)))
                .textFieldStyle(.plain).textInputAutocapitalization(.never).autocorrectionDisabled()
                .font(ArenaMenuStyle.title(29)).foregroundStyle(ArenaMenuStyle.gold).tint(ArenaMenuStyle.gold)
                .frame(minHeight: 52)
                .overlay(alignment: .bottom) { Capsule().fill(focused ? ArenaMenuStyle.emberWord : ArenaMenuStyle.veil(0.2)).frame(height: 2) }
                .focused($focused)
                .submitLabel(.go)
                .onSubmit(save)
                .onChange(of: name) { _, value in
                    let clean = String(value.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }.prefix(20))
                    if clean != value { name = clean }
                }
                .accessibilityIdentifier("nameGate.field")
            Text(account.notice ?? String(localized: "3–20 letters, numbers or underscores"))
                .font(ArenaMenuStyle.font(14, .medium))
                .foregroundStyle(account.notice == nil ? ArenaMenuStyle.dim : ArenaMenuStyle.loss)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The account that already has a name.
    private var accounts: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "Already have a profile?")).font(ArenaMenuStyle.title(19)).foregroundStyle(ArenaMenuStyle.text)
            Button { signIn("apple") { try await apple.signIn() } } label: {
                Label(String(localized: "Continue with Apple"), sign: "apple.logo")
            }
            .buttonStyle(ArenaButtonStyle(kind: .secondary, fullWidth: true))
            .accessibilityIdentifier("nameGate.apple")
            Button { signIn("google") { try await google.signIn() } } label: {
                Label(String(localized: "Continue with Google"), sign: "g.circle.fill")
            }
            .buttonStyle(ArenaButtonStyle(kind: .secondary, fullWidth: true))
            .accessibilityIdentifier("nameGate.google")
            if account.isSigningIn { SocialWaiting(text: String(localized: "Signing in…")) }
        }
        .disabled(saving || account.isSigningIn)
    }

    private func save() {
        guard PlayerAccountRules.isValidUsername(name), !saving else { return }
        saving = true
        Task { _ = await account.claim(name); saving = false }
    }

    private func signIn(_ provider: String, _ flow: @escaping () async throws -> (idToken: String, nonce: String)) {
        Task {
            do {
                let result = try await flow()
                await account.signIn(provider: provider, idToken: result.idToken, nonce: result.nonce)
            } catch {
                account.notice = PlayerAccountRules.message(for: SupabaseLite.code(of: error))
            }
        }
    }
}
