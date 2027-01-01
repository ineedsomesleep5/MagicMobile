import SwiftUI

/// Find players as you type, add friends, see who's online and join their tables in one tap, and open anyone's profile.
/// A page like Home and Play (Caleb, 2026-12-30: "when you click into friends, it's still the old UI... I need it to be
/// unified"): people as rows on the flat ground, Friends and Messages as words, no boxes. Your name is at the top and
/// requests are folded into a row, so your friends show first. Android's FriendsSheet (FriendsSheet.kt) still has the glass
/// panel.
struct FriendsView: View {
    @ObservedObject var account: PlayerAccount
    /// Joins a friend's open table by its code (the same path as an invite link).
    let join: (String) -> Void
    /// Your ranked step this season: Ranked challenges need a friend in the same tier.
    var myRankStep: Int? = nil
    /// Challenges a friend to a Quick Match or a Ranked game (nil hides the button).
    var challenge: ((PlayerFriend, PlayMode) -> Void)? = nil

    private enum Search: Equatable {
        case idle
        case searching
        case done
        case failed(String)
    }

    @State private var nameDraft = ""
    @State private var editingName = false
    @State private var query = ""
    @State private var results: [PlayerSearchResult] = []
    @State private var search: Search = .idle
    @State private var searchTask: Task<Void, Never>?
    @State private var confirmDelete = false
    @State private var confirmBlock: PlayerFriend?
    @State private var profileFor: ProfileTarget?
    @State private var tab: Tab = .friends
    @State private var conversationWith: ProfileTarget?
    @State private var showRequests = false
    @FocusState private var searchFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.arenaPanelClose) private var panelClose
    /// Closes the Arena menu panel this page is shown in, or the sheet elsewhere.
    private func closePanel() { if let panelClose { panelClose() } else { dismiss() } }

    private struct ProfileTarget: Identifiable { let name: String; var id: String { name } }
    private enum Tab: String, CaseIterable { case friends, messages }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                header
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        content
                        if named {
                            if low { profileRow.padding(.top, 18) }
                            deleteLink.padding(.top, low ? 0 : 26)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 6)
                    .padding(.bottom, 36)
                    .frame(maxWidth: low ? .infinity : 640, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .top)
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .mask(ArenaScrollFade(depth: 24))
            }
            if let notice = account.notice, account.phase == .ready {
                SocialNotice(text: notice) { account.notice = nil }
            }
        }
        .background(PageGround(page: LookSkin.look == .tavern ? .profile : .settings))
        .preferredColorScheme(ArenaMenuStyle.scheme)
        .foregroundStyle(ArenaMenuStyle.text)
        .tint(ArenaMenuStyle.gold)
        .task {
            if account.phase == .ready { await account.refresh() } else { await account.start() }
            #if DEBUG
            if let screen = SocialFixtures.openScreen {
                let parts = screen.split(separator: ":", maxSplits: 1).map(String.init)
                if parts.first == "public", parts.count == 2 { profileFor = ProfileTarget(name: parts[1]) }
                if parts.first == "search", parts.count == 2 { query = parts[1] }
                if parts.first == "messages" { tab = .messages }
                if parts.first == "conversation", parts.count == 2 { tab = .messages; conversationWith = ProfileTarget(name: parts[1]) }
            }
            #endif
        }
        .onChange(of: query) { _, _ in scheduleSearch() }
        .fullScreenCover(item: $conversationWith) { target in
            FriendConversationView(account: account, username: target.name) { conversationWith = nil }
        }
        .fullScreenCover(item: $profileFor) { target in
            PublicProfileView(account: account, username: target.name, challenge: challenge.map { handler in
                { name, mode in
                    if let friend = account.friends.first(where: { $0.username == name }) { handler(friend, mode) }
                }
            }, myRankStep: myRankStep) { profileFor = nil }
                .environment(\.joinFriendTable, { code in join(code); closePanel() })
        }
        .tavernConfirmation(active: true, title: String(localized: "Delete your profile?"),
                            message: String(localized: "Your player name, friends, blocks and game history are removed from MagicMobile's server for good. Your decks and games on this phone stay."),
                            isPresented: $confirmDelete,
                            actions: [TavernDialogAction(title: String(localized: "Delete profile"), destructive: true) {
                                Task { if await account.deleteAccount() { closePanel() } }
                            }])
        .tavernConfirmation(active: true, title: String(localized: "Block \(confirmBlock?.username ?? "")?"),
                            message: String(localized: "They're removed from your friends and can't send you requests. You can unblock them here later."),
                            isPresented: Binding(get: { confirmBlock != nil }, set: { if !$0 { confirmBlock = nil } }),
                            actions: confirmBlock.map { friend in
                                [TavernDialogAction(title: String(localized: "Block"), destructive: true) { Task { await account.block(friend.username) } }]
                            } ?? [])
    }

    // MARK: Content

    /// Signed in with a name: the lists show, not the name entry or a wait.
    private var named: Bool { account.phase == .ready && account.username != nil && !editingName }
    /// Held sideways the page is a few rows tall: the words stand in for the title, people stand two across, and you move to
    /// the foot.
    private var low: Bool { verticalSizeClass == .compact }

    @ViewBuilder private var header: some View {
        if LookSkin.look != .today, !(low && named) {
            LookPanelHead(model: LookPanelHeadModel(title: String(localized: "Friends"), close: closePanel, closeIdentifier: "friends.done"))
        } else { plainHeader }
    }

    private var plainHeader: some View {
        HStack(spacing: 12) {
            if low && named {
                words
            } else {
                Text(String(localized: "Friends")).font(ArenaMenuStyle.title(32)).foregroundStyle(ArenaMenuStyle.text)
                    .lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader).padding(.leading, 20)
                Spacer(minLength: 0)
            }
            if named, account.onlineFriendCount > 0 { onlineCount }
            PlayBackButton(symbol: "xmark", identifier: "friends.done", action: closePanel)
                .accessibilityLabel(String(localized: "Close"))
        }
        .padding(.trailing, 10).padding(.top, 6)
    }

    private var onlineCount: some View {
        HStack(spacing: 7) {
            FriendOnlineDot()
            Text(String(localized: "\(account.onlineFriendCount) online")).font(ArenaMenuStyle.font(15, .semibold))
                .foregroundStyle(ArenaMenuStyle.text.opacity(0.85)).lineLimit(1).fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var content: some View {
        if account.phase == .unavailable {
            VStack(alignment: .leading, spacing: 14) {
                Text(account.notice ?? PlayerAccountRules.message(for: "offline")).font(ArenaMenuStyle.font(16, .medium))
                    .fixedSize(horizontal: false, vertical: true)
                Button(String(localized: "Try again")) { Task { await account.start() } }
                    .buttonStyle(ArenaButtonStyle(kind: .secondary))
                    .accessibilityIdentifier("friends.retry")
            }
            .padding(.top, 14)
        } else if account.phase != .ready {
            SocialWaiting(text: String(localized: "Loading your profile…")).padding(.top, 14)
        } else if account.username == nil || editingName {
            nameEntry
        } else {
            if !low {
                profileRow
                // Its words line up with the page's edge, and run to it.
                words.padding(.horizontal, -20).padding(.bottom, 6)
            }
            if tab == .messages {
                FriendMessagesList(account: account) { openConversation($0) }
            } else {
                people
            }
        }
    }

    @ViewBuilder
    private var people: some View {
        searchRow
        let incoming = account.friends.filter(\.isIncoming)
        if !incoming.isEmpty { requestsRow(incoming) }
        friendsList
        let outgoing = account.friends.filter(\.isOutgoing)
        if !outgoing.isEmpty { sentList(outgoing) }
        if !account.blocked.isEmpty { blockedList }
    }

    /// Out of the way at the very foot, as small type (the judge, 2026-10-22: not a plaque in the social panel).
    private var deleteLink: some View {
        Button(String(localized: "Delete my profile")) { confirmDelete = true }
            .font(ArenaMenuStyle.font(14, .semibold))
            .foregroundStyle(ArenaMenuStyle.loss)
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            .accessibilityIdentifier("friends.deleteAccount")
    }

    private var nameEntry: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(localized: "Your player name")).font(ArenaMenuStyle.title(21)).accessibilityAddTraits(.isHeader)
            TextField("", text: $nameDraft, prompt: Text(String(localized: "Player name")).foregroundStyle(ArenaMenuStyle.dim))
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .textFieldStyle(.plain)
                .font(ArenaMenuStyle.title(19, .semibold))
                .padding(.horizontal, 16).frame(minHeight: 50)
                .grimoireField(cornerRadius: 14)
                .onChange(of: nameDraft) { _, value in
                    let clean = String(value.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }.prefix(20))
                    if clean != value { nameDraft = clean }
                }
                .accessibilityIdentifier("friends.nameField")
            Text(PlayerAccountRules.message(for: "invalid_username"))
                .font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button(editingName ? String(localized: "Save name") : String(localized: "Choose name")) {
                    Task { if await account.claim(nameDraft) { editingName = false } }
                }
                .buttonStyle(ArenaButtonStyle(kind: .primary))
                .disabled(!PlayerAccountRules.isValidUsername(nameDraft))
                .accessibilityIdentifier("friends.saveName")
                if editingName {
                    Button(String(localized: "Cancel")) { editingName = false }
                        .buttonStyle(ArenaButtonStyle(kind: .secondary))
                }
            }
        }
        .padding(.top, 14)
    }

    /// You, at the top of the page: your picture, name and who can see your profile.
    private var profileRow: some View {
        HStack(spacing: 10) {
            Button {
                if let name = account.username { profileFor = ProfileTarget(name: name) }
            } label: {
                FriendRowLabel(name: account.username ?? "",
                               line: account.visibilityKnown ? String(localized: "Profile: \(account.visibility.title)") : String(localized: "Your name at every table"))
            }
            .buttonStyle(BrandPressStyle())
            .accessibilityLabel(String(localized: "Your profile, \(account.username ?? "")"))
            .accessibilityHint(String(localized: "Opens your profile as others see it"))
            .accessibilityIdentifier("friends.myProfile")
            Button { nameDraft = account.username ?? ""; editingName = true } label: {
                Text(String(localized: "Change")).font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
                    .frame(minWidth: 44, minHeight: 48, alignment: .trailing).contentShape(Rectangle())
            }
            .buttonStyle(BrandPressStyle())
            .accessibilityIdentifier("friends.changeName")
        }
    }

    // MARK: Tabs

    private var words: some View { PlayWords(options: tabs, selection: $tab, size: 19) }

    /// Friends or Messages, with the unread count beside Messages.
    private var tabs: [(value: Tab, title: String, identifier: String)] {
        let messages = String(localized: "Messages")
        return [(.friends, String(localized: "Friends"), "friends.tab.friends"),
                (.messages, account.unreadMessages > 0 ? "\(messages) · \(account.unreadMessages)" : messages, "friends.tab.messages")]
    }

    private func openConversation(_ name: String) {
        searchFocused = false
        conversationWith = ProfileTarget(name: name)
    }

    // MARK: Search

    /// One field: live search, or add by exact name until the server has search. What it finds shows under it.
    private var searchRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                searchField
                if !account.searchAvailable {
                    Button(String(localized: "Add"), action: addByName)
                        .buttonStyle(ArenaButtonStyle(kind: .primary, compact: true))
                        .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel(String(localized: "Add friend"))
                        .accessibilityIdentifier("friends.add")
                }
            }
            if account.searchAvailable {
                searchResults
            } else if !query.isEmpty {
                Text(String(localized: "Live search arrives with the next server update. Until then, add a friend by their exact player name."))
                    .font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("friends.searchUnavailable")
            }
        }
        .padding(.top, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("friends.searchCard")
    }

    private var searchField: some View {
        let title = account.searchAvailable ? String(localized: "Find players") : String(localized: "Their exact player name")
        return HStack(spacing: 10) {
            Image(sign: "magnifyingglass").font(.system(size: 16, weight: .semibold)).foregroundStyle(ArenaMenuStyle.dim).accessibilityHidden(true)
            TextField(title, text: $query, prompt: Text(title).foregroundStyle(ArenaMenuStyle.dim))
                .focused($searchFocused)
                .textFieldStyle(.plain)
                .font(ArenaMenuStyle.label(16, .medium)).foregroundStyle(ArenaMenuStyle.text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(account.searchAvailable ? .search : .send)
                .onSubmit { if !account.searchAvailable { addByName() } }
                .accessibilityIdentifier(account.searchAvailable ? "friends.search" : "friends.addField")
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(sign: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(ArenaMenuStyle.dim)
                        .frame(width: 44, height: 46).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Clear search"))
            }
        }
        .padding(.leading, 14).padding(.trailing, query.isEmpty ? 14 : 0)
        .frame(minHeight: 46)
        .grimoireField(cornerRadius: 14)
        // A tap anywhere on the field starts typing, not only on the words.
        .contentShape(Rectangle())
        .onTapGesture { searchFocused = true }
    }

    @ViewBuilder
    private var searchResults: some View {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        // Nothing under an empty field, so the friends list stays at the top of the page.
        if !trimmed.isEmpty && PlayerSearchRules.normalized(trimmed) == nil {
            Text(trimmed.count < PlayerSearchRules.minimumLength ? String(localized: "Keep typing: two letters at least.")
                 : String(localized: "Player names have letters, numbers and underscores only."))
                .font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.dim).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("friends.search.hint")
        } else if case .failed(let message) = search {
            Text(message).font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.loss)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("friends.search.error")
        } else if search == .searching && results.isEmpty {
            SocialWaiting(text: String(localized: "Looking for players…"))
        } else if search == .done && results.isEmpty {
            Text(String(localized: "No players found starting with “\(trimmed)”."))
                .font(ArenaMenuStyle.font(15, .medium)).foregroundStyle(ArenaMenuStyle.dim).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("friends.search.empty")
        }
        if !results.isEmpty, PlayerSearchRules.normalized(trimmed) != nil {
            FriendColumns(items: results, id: \.username) { resultRow($0) }
            .opacity(search == .searching ? 0.6 : 1)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("friends.search.results")
        }
    }

    private func resultRow(_ result: PlayerSearchResult) -> some View {
        HStack(spacing: 4) {
            Button { openProfile(result.username) } label: {
                FriendRowLabel(name: result.username, line: resultLine(result), commander: result.favoriteCommander,
                               online: result.relation == "friend" ? result.online : nil, rank: result.position)
            }
            .buttonStyle(BrandPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(resultLabel(result))
            .accessibilityValue(result.visibility == .public ? "" : result.visibility.title)
            .accessibilityHint(String(localized: "Opens their profile"))
            .accessibilityIdentifier("friends.result.\(result.username)")
            Button { openProfile(result.username) } label: { FriendRowIcon(symbol: "person.crop.circle") }
                .buttonStyle(BrandPressStyle())
                .accessibilityLabel(String(localized: "View \(result.username)'s profile"))
                .accessibilityIdentifier("friends.result.profile.\(result.username)")
            // One width, so the marks before it stand in a column.
            relationAction(result).frame(minWidth: 82, alignment: .trailing)
        }
        .friendRowLine()
    }

    @ViewBuilder
    private func relationAction(_ result: PlayerSearchResult) -> some View {
        switch result.relation {
        case "friend":
            relationWord(String(localized: "Friends"))
        case "outgoing":
            relationWord(String(localized: "Requested"))
        case "incoming":
            Button(String(localized: "Accept")) { acceptFromSearch(result) }
                .buttonStyle(ArenaButtonStyle(kind: .primary, compact: true))
                .accessibilityLabel(String(localized: "Accept \(result.username)'s request"))
                .accessibilityIdentifier("friends.result.accept.\(result.username)")
        default:
            Button(String(localized: "Add")) { addFromSearch(result) }
                .buttonStyle(ArenaButtonStyle(kind: .primary, compact: true))
                .accessibilityLabel(String(localized: "Add \(result.username) as a friend"))
                .accessibilityIdentifier("friends.result.add.\(result.username)")
        }
    }

    private func relationWord(_ text: String) -> some View {
        Text(text).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(1).fixedSize()
    }

    /// Who may open the profile shows only when that isn't everyone.
    private func resultLine(_ result: PlayerSearchResult) -> String {
        let access = result.visibility == .public ? nil : result.visibility.title
        if let commander = result.favoriteCommander { return [access, commander].compactMap { $0 }.joined(separator: " · ") }
        return access ?? String(localized: "No games to show yet")
    }

    private func resultLabel(_ result: PlayerSearchResult) -> String {
        let rank = result.position.map { ", \($0.title)" } ?? ", unranked"
        let relation: String
        switch result.relation {
        case "friend": relation = ", friend" + (result.online == true ? ", online" : "")
        case "outgoing": relation = ", request sent"
        case "incoming": relation = ", wants to be your friend"
        default: relation = ""
        }
        return "\(result.username)\(rank)\(relation)"
    }

    /// Typing: wait a moment after the last key, and drop the request a newer one replaced.
    private func scheduleSearch() {
        searchTask?.cancel()
        guard account.searchAvailable, let text = PlayerSearchRules.normalized(query) else {
            results = []; search = .idle; return
        }
        search = .searching
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            do {
                let found = try await account.search(text)
                guard !Task.isCancelled, PlayerSearchRules.normalized(query) == text else { return }
                results = found
                search = .done
            } catch is CancellationError {
                // A newer search took over.
            } catch {
                guard !Task.isCancelled else { return }
                results = []
                // Without the server's search the field turns into a plain "add by name" one.
                search = account.searchAvailable ? .failed(PlayerAccountRules.message(for: SupabaseLite.code(of: error))) : .idle
            }
        }
    }

    private func addByName() {
        let name = query
        query = ""
        Task { await account.addFriend(name) }
    }

    private func addFromSearch(_ result: PlayerSearchResult) {
        results = results.map { $0.username == result.username ? $0.with(relation: "outgoing") : $0 }
        Task {
            await account.addFriend(result.username)
            await account.refresh()
            // A request they had already sent you makes you friends at once.
            if let now = account.friends.first(where: { $0.username == result.username }) {
                results = results.map { $0.username == result.username ? $0.with(relation: now.relation) : $0 }
            }
        }
    }

    private func acceptFromSearch(_ result: PlayerSearchResult) {
        guard let friend = account.friends.first(where: { $0.username == result.username }) else { return }
        results = results.map { $0.username == result.username ? $0.with(relation: "friend") : $0 }
        Task { await account.respond(to: friend, accept: true) }
    }

    private func openProfile(_ name: String) {
        GameAudio.shared.play(.uiOpen)
        searchFocused = false
        profileFor = ProfileTarget(name: name)
    }

    // MARK: Requests and friends

    /// Requests fold into one row with their count; it opens them in place.
    private func requestsRow(_ incoming: [PlayerFriend]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                GameAudio.shared.play(.uiTap)
                withAnimation(.easeOut(duration: 0.18)) { showRequests.toggle() }
            } label: {
                PlayRowLabel(title: String(localized: "Requests"), value: "\(incoming.count)", symbol: showRequests ? "chevron.up" : "chevron.down")
            }
            .buttonStyle(BrandPressStyle())
            .accessibilityLabel(String(localized: "Requests") + ", \(incoming.count)")
            .accessibilityValue(showRequests ? String(localized: "Expanded") : String(localized: "Collapsed"))
            .accessibilityIdentifier("friends.requests")
            if showRequests {
                FriendColumns(items: incoming, id: \.id) { requestRow($0) }.transition(.opacity)
            }
        }
        .padding(.top, 8)
    }

    private func requestRow(_ friend: PlayerFriend) -> some View {
        HStack(spacing: 4) {
            Button { openProfile(friend.username) } label: {
                FriendRowLabel(name: friend.username, line: String(localized: "Wants to be your friend"), rank: account.friendRanks[friend.username])
            }
            .buttonStyle(BrandPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(String(localized: "\(friend.username) wants to be your friend"))
            .accessibilityHint(String(localized: "Opens their profile"))
            .accessibilityIdentifier("friends.request.\(friend.username)")
            Button { Task { await account.respond(to: friend, accept: false) } } label: { FriendRowIcon(symbol: "xmark", tone: ArenaMenuStyle.dim) }
                .buttonStyle(BrandPressStyle())
                .accessibilityLabel(String(localized: "Decline"))
                .accessibilityIdentifier("friends.decline.\(friend.username)")
            Button(String(localized: "Accept")) { Task { await account.respond(to: friend, accept: true) } }
                .buttonStyle(ArenaButtonStyle(kind: .primary, compact: true))
                .accessibilityIdentifier("friends.accept.\(friend.username)")
        }
        .friendRowLine()
    }

    /// Your friends, one row each (picture, name, rank, state), online first as the server sends them, with Join or
    /// Challenge, Message and ⋯ at the end of the row (the judge, 2026-10-22). The page's title and tab already say
    /// Friends; the word comes back only under what a search found.
    private var friendsList: some View {
        let friends = account.friends.filter(\.isFriend)
        let searching = !query.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            if searching && !friends.isEmpty { PlayHead(text: String(localized: "Friends")) }
            if friends.isEmpty && !searching { nobody }
            FriendColumns(items: friends, id: \.id) { friendRow($0) }
        }
        .padding(.top, 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("friends.list")
    }

    /// No friends yet: one picture and one line, as the empty Tables page.
    private var nobody: some View {
        ZStack(alignment: .bottom) {
            ArenaFocusedArt(art: ArenaPlayMode.friends.art)
                .overlay {
                    LinearGradient(stops: [.init(color: ArenaGlass.ground, location: 0), .init(color: ArenaGlass.ground.opacity(0.1), location: 0.3),
                                           .init(color: ArenaGlass.ground.opacity(0.2), location: 0.55), .init(color: ArenaGlass.ground, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
            Text(String(localized: "Search for a player above to add your first friend."))
                .font(ArenaMenuStyle.title(19)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .shadow(color: ArenaMenuStyle.shade, radius: 6).padding(.horizontal, 30).padding(.bottom, 10)
        }
        .frame(height: 300)
        .padding(.horizontal, -20)
    }

    private func friendRow(_ friend: PlayerFriend) -> some View {
        HStack(spacing: 0) {
            Button { openProfile(friend.username) } label: {
                FriendRowLabel(name: friend.username, line: status(friend), online: friend.online, rank: account.friendRanks[friend.username],
                               lineTone: friend.joinableCode == nil ? ArenaMenuStyle.dim : ArenaMenuStyle.gold)
            }
            .buttonStyle(BrandPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(friendLabel(friend))
            .accessibilityHint(String(localized: "Opens their profile"))
            .accessibilityIdentifier("friends.card.\(friend.username)")
            if let code = friend.joinableCode {
                Button(String(localized: "Join")) { join(code); closePanel() }
                    .buttonStyle(ArenaButtonStyle(kind: .primary, compact: true))
                    .accessibilityLabel(String(localized: "Join \(friend.username)'s table"))
                    .accessibilityIdentifier("friends.join.\(friend.username)")
            } else if let challenge, friend.online {
                challengeMenu(friend, challenge)
            }
            if account.messagesAvailable { messageButton(friend) }
            moreMenu(friend)
        }
        // The last icon's own room reaches past the page's edge, so its mark lines up with it.
        .padding(.trailing, -10)
        .friendRowLine()
    }

    private func messageButton(_ friend: PlayerFriend) -> some View {
        Button {
            GameAudio.shared.play(.uiOpen)
            openConversation(friend.username)
        } label: { FriendRowIcon(symbol: "bubble.left.fill") }
            .buttonStyle(BrandPressStyle())
            .accessibilityLabel(String(localized: "Message \(friend.username)"))
            .accessibilityIdentifier("friends.message.\(friend.username)")
    }

    private func moreMenu(_ friend: PlayerFriend) -> some View {
        TavernMenu(arrowEdge: .top) {
            TavernMenuItem(title: String(localized: "View profile"), systemImage: "person.crop.circle") { openProfile(friend.username) }
            TavernMenuItem(title: String(localized: "Message"), systemImage: "bubble.left") { openConversation(friend.username) }
            TavernMenuItem(title: String(localized: "Remove friend"), systemImage: "person.fill.xmark", destructive: true) { Task { await account.remove(friend) } }
            TavernMenuItem(title: String(localized: "Block"), systemImage: "hand.raised", destructive: true) { confirmBlock = friend }
        } label: { FriendRowIcon(symbol: "ellipsis") }
        .accessibilityLabel(String(localized: "More about \(friend.username)"))
        .accessibilityIdentifier("friends.more.\(friend.username)")
    }

    /// Quick Match for any online friend; Ranked only in the same tier (Gold with Gold).
    private func challengeMenu(_ friend: PlayerFriend, _ challenge: @escaping (PlayerFriend, PlayMode) -> Void) -> some View {
        let mayRank = myRankStep.map { FriendChallengeRules.mayRank(myStep: $0, friendStep: account.friendRanks[friend.username]?.step) } ?? false
        return TavernMenu(arrowEdge: .top) {
            TavernMenuItem(title: String(localized: "Quick Match"), systemImage: "bolt.fill") { challenge(friend, .quick); closePanel() }
            TavernMenuItem(title: mayRank ? String(localized: "Ranked") : String(localized: "Ranked · same tier only"), systemImage: "shield.lefthalf.filled") {
                if mayRank { challenge(friend, .ranked); closePanel() }
            }
        } label: { FriendRowIcon(symbol: "flag.2.crossed.fill", tone: ArenaMenuStyle.emberWord) }
        .accessibilityLabel(String(localized: "Challenge \(friend.username)"))
        .accessibilityIdentifier("friends.challenge.\(friend.username)")
    }

    private func sentList(_ outgoing: [PlayerFriend]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: String(localized: "Sent"), count: outgoing.count).padding(.top, 26).padding(.bottom, 2)
            FriendColumns(items: outgoing, id: \.id) { friend in
                HStack(spacing: 8) {
                    Button { openProfile(friend.username) } label: { FriendRowLabel(name: friend.username) }
                        .buttonStyle(BrandPressStyle())
                        .accessibilityLabel(String(localized: "\(friend.username), request sent"))
                        .accessibilityIdentifier("friends.sent.\(friend.username)")
                    Button(String(localized: "Cancel")) { Task { await account.remove(friend) } }
                        .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
                        .accessibilityLabel(String(localized: "Cancel the request to \(friend.username)"))
                        .accessibilityIdentifier("friends.cancel.\(friend.username)")
                }
                .friendRowLine()
            }
        }
    }

    private var blockedList: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: String(localized: "Blocked"), count: account.blocked.count).padding(.top, 26).padding(.bottom, 2)
            FriendColumns(items: account.blocked, id: \.self) { name in
                HStack(spacing: 8) {
                    FriendRowLabel(name: name)
                    Button(String(localized: "Unblock")) { Task { await account.unblock(name) } }
                        .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
                        .accessibilityLabel(String(localized: "Unblock \(name)"))
                        .accessibilityIdentifier("friends.unblock.\(name)")
                }
                .friendRowLine()
            }
        }
    }

    private func friendLabel(_ friend: PlayerFriend) -> String {
        let rank = account.friendRanks[friend.username].map { ", \($0.title)" } ?? ""
        return "\(friend.username)\(rank), \(status(friend))"
    }

    /// Short enough to show whole on one line beside the row's buttons.
    private func status(_ friend: PlayerFriend) -> String {
        if friend.joinableCode != nil {
            let seats = friend.hostingOpenSeats ?? 1
            return seats == 1 ? String(localized: "Hosting · 1 seat") : String(localized: "Hosting · \(seats) seats")
        }
        if friend.online { return String(localized: "Online") }
        guard let seen = friend.lastSeenAt else { return String(localized: "Offline") }
        return String(localized: "Last seen \(seen.formatted(.relative(presentation: .named)))")
    }
}

// MARK: - People on a page (friends, messages, profiles)

/// The green light of someone who is online now.
struct FriendOnlineDot: View {
    static let color = Color(hex: 0x6FD27A)
    var size: CGFloat = 9

    var body: some View {
        Circle().fill(Self.color).frame(width: size, height: size).shadow(color: Self.color.opacity(0.8), radius: 4).accessibilityHidden(true)
    }
}

/// Someone's picture, round: the commander they play most where it is known, otherwise their initial, with a green dot while
/// they are online.
struct FriendPicture: View {
    let name: String
    var commander: String? = nil
    var online: Bool? = nil
    var size: CGFloat = 48

    /// Always the same colour for the same name.
    private var seat: Int { name.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % 4 } }

    var body: some View {
        Group {
            if let commander, !commander.isEmpty {
                ArenaArt(name: commander, focus: 0.15).frame(width: size, height: size).clipShape(Circle())
            } else {
                ArenaSeatAvatar(name: name, seat: seat, size: size)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if online == true { FriendOnlineDot(size: 12).background(Circle().fill(ArenaGlass.ground).padding(-2.5)) }
        }
        .accessibilityHidden(true)
    }
}

/// A person on one row: their picture, their name in serif beside their rank's emblem, and their state under it.
struct FriendRowLabel: View {
    let name: String
    var line: String? = nil
    var commander: String? = nil
    var online: Bool? = nil
    var rank: RankPosition? = nil
    var lineTone = ArenaMenuStyle.dim
    var lineWeight: Font.Weight = .medium

    var body: some View {
        HStack(spacing: 12) {
            FriendPicture(name: name, commander: commander, online: online)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name).font(ArenaMenuStyle.title(18)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.75)
                    if let rank { RankEmblem(tier: rank.tier, size: 20).accessibilityHidden(true) }
                }
                if let line {
                    Text(line).font(ArenaMenuStyle.font(14, lineWeight)).foregroundStyle(lineTone).lineLimit(1).minimumScaleFactor(0.93)
                }
            }
            // Not a Spacer: it would take half the row and cut a long name short.
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 66)
        .contentShape(Rectangle())
    }
}

/// People down the page, or two across when it is held sideways. Every row is there from the start (a lazy grid leaves the
/// ones out of view out of VoiceOver's reach too).
struct FriendColumns<Person, ID: Hashable, Row: View>: View {
    let items: [Person]
    let id: KeyPath<Person, ID>
    @ViewBuilder let row: (Person) -> Row
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        if verticalSizeClass == .compact {
            HStack(alignment: .top, spacing: 36) { ForEach(0..<2, id: \.self) { side in column(side) } }
        } else {
            VStack(spacing: 0) { ForEach(items, id: id) { row($0) } }
        }
    }

    private func column(_ side: Int) -> some View {
        let half = items.enumerated().filter { $0.offset % 2 == side }.map(\.element)
        return VStack(spacing: 0) { ForEach(half, id: id) { row($0) } }.frame(maxWidth: .infinity, alignment: .top)
    }
}

/// What a row can do, as one mark at its end.
struct FriendRowIcon: View {
    let symbol: String
    var tone = ArenaMenuStyle.gold

    var body: some View {
        Image(sign: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(tone)
            .frame(width: 44, height: 48).contentShape(Rectangle())
    }
}

extension View {
    /// The faint line between one person and the next.
    func friendRowLine() -> some View {
        overlay(alignment: .bottom) { Rectangle().fill(ArenaMenuStyle.veil(0.08)).frame(height: 1) }
    }
}
