import SwiftUI

/// A conversation with a friend: their picture and name over the messages, yours warm and theirs quiet glass, and the field
/// with quick replies at the foot (Caleb, 2026-12-30: the menus are one look). New messages arrive every few seconds while
/// it's open. Their words show with strong language masked, like table chat. Report and Block sit in the header menu.
/// Android's FriendConversationScreen has the same parts.
struct FriendConversationView: View {
    @ObservedObject var account: PlayerAccount
    let username: String
    let close: () -> Void

    @State private var messages: [FriendMessage] = []
    @State private var hasMore = false
    @State private var loaded = false
    @State private var failure: String?
    @State private var draft = ""
    @State private var sending = false
    @State private var loadingEarlier = false
    @State private var active = true
    @State private var confirmBlock = false
    @State private var showProfile = false
    @FocusState private var focused: Bool
    @Environment(\.scenePhase) private var scenePhase

    static var quickReplies: [String] {
        [String(localized: "Want to play?"), GameEmote.hello.text, GameEmote.goodGame.text, GameEmote.wellPlayed.text, GameEmote.thanks.text]
    }

    private var online: Bool? { account.friends.first { $0.username == username }?.online }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                header
                transcript
                composer
            }
            if let notice = account.notice, account.phase == .ready {
                SocialNotice(text: notice) { account.notice = nil }.padding(.bottom, 120)
            }
        }
        // A whole page: in the tavern it stands on the planks, as Friends does.
        .background(PageGround(page: LookSkin.look == .tavern ? .profile : .sheet))
        // Its menu and questions wear the same look when a Hearth game opens it.
        .environment(\.arenaBoard, true)
        .environment(\.tavernBoard, true)
        .preferredColorScheme(ArenaMenuStyle.scheme)
        .foregroundStyle(ArenaMenuStyle.text)
        .tint(ArenaMenuStyle.gold)
        .onChange(of: scenePhase) { _, phase in active = phase == .active }
        .task {
            while !Task.isCancelled {
                if active { await refresh() }
                try? await Task.sleep(nanoseconds: FriendMessageRules.pollSeconds * 1_000_000_000)
            }
        }
        .fullScreenCover(isPresented: $showProfile) {
            PublicProfileView(account: account, username: username) { showProfile = false }
        }
        .tavernConfirmation(active: true, title: String(localized: "Block \(username)?"),
                            message: String(localized: "They're removed from your friends and this conversation closes. You can unblock them in Friends later."),
                            isPresented: $confirmBlock,
                            actions: [TavernDialogAction(title: String(localized: "Block"), destructive: true) {
                                Task { await account.block(username); close() }
                            }])
    }

    private var header: some View {
        HStack(spacing: 6) {
            PlayBackButton(action: close).accessibilityLabel(String(localized: "Messages"))
            FriendPicture(name: username, online: online, size: 42)
            VStack(alignment: .leading, spacing: 1) {
                Text(username).font(ArenaMenuStyle.title(21)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                if let online {
                    Text(online ? String(localized: "Online now") : String(localized: "Offline"))
                        .font(ArenaMenuStyle.font(14, .medium))
                        .foregroundStyle(online ? FriendOnlineDot.color : ArenaMenuStyle.dim)
                        .accessibilityIdentifier("conversation.presence")
                }
            }
            .padding(.leading, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            menu
        }
        .padding(.horizontal, 10).padding(.top, 2).padding(.bottom, 6)
    }

    // MARK: Transcript

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if hasMore { earlier }
                    if messages.isEmpty { standIn }
                    ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                        if index == 0 || startsNewDay(message, after: messages[index - 1]) { day(message.sentAt) }
                        bubble(message, isLastMine: message.fromMe && message.id == messages.last(where: \.fromMe)?.id, endsRun: endsRun(index))
                            .id(message.id)
                            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
                    }
                }
                .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 16)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            // Opens on the newest message, however short the screen.
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
            .mask(ArenaScrollFade(depth: 14))
            .accessibilityIdentifier("conversation.transcript")
            .onChange(of: messages.last?.id) { _, id in
                guard let id else { return }
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(id, anchor: .bottom) }
            }
        }
    }

    private var earlier: some View {
        Button {
            Task { await loadEarlier() }
        } label: {
            Label(String(localized: "Earlier messages"), sign: "arrow.up.circle")
        }
        .buttonStyle(ArenaButtonStyle(kind: .secondary, compact: true))
        .disabled(loadingEarlier)
        .padding(.bottom, 6)
        .accessibilityIdentifier("conversation.earlier")
    }

    /// What stands where the messages will: opening, a failure, or a friend you haven't written to.
    @ViewBuilder private var standIn: some View {
        if !loaded {
            SocialWaiting(text: String(localized: "Opening your messages…")).padding(.top, 20)
        } else if let failure {
            Label(failure, sign: "wifi.exclamationmark")
                .font(ArenaMenuStyle.font(16, .medium)).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 20)
                .accessibilityIdentifier("conversation.error")
        } else {
            Text(String(localized: "Say hello to \(username).")).font(ArenaMenuStyle.title(21)).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.top, 48)
                .accessibilityIdentifier("conversation.empty")
        }
    }

    private func day(_ date: Date) -> some View {
        Text(date.formatted(.dateTime.weekday(.wide).month().day()))
            .font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.dim)
            .padding(.top, 14).padding(.bottom, 6)
    }

    private func bubble(_ message: FriendMessage, isLastMine: Bool, endsRun: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        return VStack(alignment: message.fromMe ? .trailing : .leading, spacing: 4) {
            Text(FriendMessageRules.shown(message))
                .font(ArenaMenuStyle.label(16))
                .foregroundStyle(message.fromMe ? Color(red: 1, green: 0.96, blue: 0.87) : ArenaMenuStyle.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(message.fromMe ? AnyShapeStyle(Self.warm) : AnyShapeStyle(ArenaMenuStyle.veil(0.09)), in: shape)
                .textSelection(.enabled)
            if endsRun || isLastMine { sentLine(message, read: isLastMine && message.read) }
        }
        .frame(maxWidth: .infinity, alignment: message.fromMe ? .trailing : .leading)
        .padding(message.fromMe ? .leading : .trailing, 48)
        .padding(.bottom, endsRun ? 8 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel((message.fromMe ? String(localized: "You") : username) + ": " + FriendMessageRules.shown(message))
        .accessibilityIdentifier("conversation.message.\(message.id)")
    }

    /// Your bubble: the Ember button's glass, without its fire.
    private static let warm = LinearGradient(colors: [Color(red: 0.56, green: 0.20, blue: 0.07), Color(red: 0.46, green: 0.14, blue: 0.05)],
                                             startPoint: .top, endPoint: .bottom)

    private func sentLine(_ message: FriendMessage, read: Bool) -> some View {
        let time = message.sentAt.formatted(date: .omitted, time: .shortened)
        return Text(read ? time + " · " + String(localized: "Read") : time)
            .font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim).padding(.horizontal, 6)
    }

    /// The time shows once under messages sent together: at a change of writer, a new day or five quiet minutes.
    private func endsRun(_ index: Int) -> Bool {
        guard index + 1 < messages.count else { return true }
        let message = messages[index], next = messages[index + 1]
        return next.fromMe != message.fromMe || startsNewDay(next, after: message) || next.sentAt.timeIntervalSince(message.sentAt) > 300
    }

    private func startsNewDay(_ message: FriendMessage, after previous: FriendMessage) -> Bool {
        !Calendar.current.isDate(message.sentAt, inSameDayAs: previous.sentAt)
    }

    // MARK: Composer

    private var composer: some View {
        VStack(spacing: 4) {
            quickReplies
            HStack(alignment: .bottom, spacing: 10) {
                TextField("", text: $draft, prompt: Text(String(localized: "Message \(username)")).foregroundStyle(ArenaMenuStyle.dim), axis: .vertical)
                    .lineLimit(1...4)
                    .focused($focused)
                    .submitLabel(.send)
                    .onSubmit { send(draft) }
                    .textFieldStyle(.plain)
                    .font(ArenaMenuStyle.label(16)).foregroundStyle(ArenaMenuStyle.text)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .frame(minHeight: 48)
                    .grimoireField(cornerRadius: 24)
                    .accessibilityIdentifier("conversation.field")
                Button { send(draft) } label: { Image(sign: "paperplane.fill") }
                    .buttonStyle(FriendSendStyle())
                    .disabled(sending || FriendMessageRules.sanitize(draft) == nil)
                    .accessibilityLabel(String(localized: "Send"))
                    .accessibilityIdentifier("conversation.send")
            }
            .padding(.horizontal, 20)
        }
        .frame(maxWidth: 680)
        .padding(.top, 2).padding(.bottom, 10)
    }

    private var quickReplies: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Self.quickReplies, id: \.self) { reply in
                    Button { send(reply) } label: {
                        Text(reply).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(LookSkin.look == .today ? ArenaMenuStyle.text : LookChip.words(on: false))
                            .padding(.horizontal, 14).frame(minHeight: 36)
                            .lookChip { Capsule().fill(ArenaMenuStyle.veil(0.08)) }
                            .frame(minHeight: 46).contentShape(Rectangle())
                    }
                    .buttonStyle(BrandPressStyle())
                    .disabled(sending)
                    .accessibilityIdentifier("conversation.quick.\(reply)")
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    private var menu: some View {
        TavernMenu(arrowEdge: .top) {
            TavernMenuItem(title: String(localized: "View profile"), systemImage: "person.crop.circle") { showProfile = true }
            TavernMenuItem(title: String(localized: "Report \(username)"), systemImage: "exclamationmark.bubble") {
                let lastTheirs = messages.last(where: { !$0.fromMe })?.body
                Task { await account.report(username, message: lastTheirs, context: "message") }
            }
            TavernMenuItem(title: String(localized: "Block"), systemImage: "hand.raised", destructive: true) { confirmBlock = true }
        } label: { FriendRowIcon(symbol: "ellipsis") }
        .accessibilityLabel(String(localized: "More about \(username)"))
        .accessibilityIdentifier("conversation.more")
    }

    // MARK: Loading and sending

    private func refresh() async {
        do {
            let page = try await account.thread(with: username)
            withAnimation(.easeOut(duration: 0.2)) {
                // The newest page replaces what it covers; earlier pages the player loaded stay.
                messages = FriendMessageRules.merged(messages, page.messages)
                if !loaded { hasMore = page.hasMore }
                loaded = true
                failure = nil
            }
        } catch {
            guard !Task.isCancelled else { return }
            loaded = true
            failure = PlayerAccountRules.message(for: SupabaseLite.code(of: error))
        }
    }

    private func loadEarlier() async {
        guard let first = messages.first else { return }
        loadingEarlier = true
        defer { loadingEarlier = false }
        if let page = try? await account.thread(with: username, before: first.id) {
            messages = FriendMessageRules.merged(messages, page.messages)
            hasMore = page.hasMore
        }
    }

    private func send(_ text: String) {
        guard !sending, FriendMessageRules.sanitize(text) != nil else { return }
        sending = true
        let previous = draft
        if text == draft { draft = "" }
        GameAudio.shared.play(.uiTap)
        Task {
            if let sent = await account.sendMessage(to: username, text) {
                withAnimation(.easeOut(duration: 0.2)) { messages = FriendMessageRules.merged(messages, [sent]) }
            } else if text == previous {
                draft = previous
            }
            sending = false
        }
    }
}

/// Send: the Ember button as a round mark beside the field, the quiet glass while there is nothing to send.
private struct FriendSendStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ArenaButtonFace(label: configuration.label, font: .board(18, .bold), pressed: configuration.isPressed, pad: 0, glow: 0.6)
            .frame(width: 48, height: 48)
    }
}

// MARK: - Messages list and hub

/// The Messages list: friends you've written to by their last message (newest first, unread counts in ember), then
/// friends you haven't written to yet. Shown in Friends and, through FriendMessagesHub, from the game menu; both already
/// say Messages over it.
struct FriendMessagesList: View {
    @ObservedObject var account: PlayerAccount
    let open: (String) -> Void
    @State private var conversations: [MessageConversation] = []
    @State private var loaded = false

    var body: some View {
        let friends = account.friends.filter(\.isFriend)
        let rows = FriendMessageRules.ordered(friends: friends.map(\.username), conversations: conversations)
        VStack(alignment: .leading, spacing: 0) {
            if !account.messagesAvailable {
                note(String(localized: "Messages arrive with the next server update."))
            } else if friends.isEmpty {
                note(String(localized: "Add a friend to start a conversation."))
            } else if !loaded {
                SocialWaiting(text: String(localized: "Opening your messages…"))
            } else {
                FriendColumns(items: rows, id: \.name) { row in
                    messageRow(row.name, row.conversation, online: friends.first { $0.username == row.name }?.online)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("messages.list")
        .task {
            while !Task.isCancelled {
                if let list = await account.conversations() { conversations = list }
                loaded = true
                try? await Task.sleep(nanoseconds: 10_000_000_000)
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(ArenaMenuStyle.font(16, .medium)).foregroundStyle(ArenaMenuStyle.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
    }

    /// Unread messages read bright and bold, with their count at the row's end.
    private func messageRow(_ name: String, _ conversation: MessageConversation?, online: Bool?) -> some View {
        let unread = conversation?.unread ?? 0
        return Button {
            GameAudio.shared.play(.uiOpen)
            open(name)
        } label: {
            HStack(spacing: 8) {
                FriendRowLabel(name: name, line: line(conversation), online: online, rank: account.friendRanks[name],
                               lineTone: unread > 0 ? ArenaMenuStyle.text : ArenaMenuStyle.dim, lineWeight: unread > 0 ? .semibold : .medium)
                if unread > 0 {
                    Text("\(unread)").font(ArenaMenuStyle.label(13, .bold)).monospacedDigit().foregroundStyle(LookSkin.look == .today ? .black : LookChip.words(on: true))
                        .padding(.horizontal, 7).frame(minWidth: 24, minHeight: 24)
                        .lookChip(on: true) { Capsule().fill(ArenaMenuStyle.ember) }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(BrandPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(accessibility(name, conversation))
        .accessibilityIdentifier("messages.row.\(name)")
        .friendRowLine()
    }

    private func line(_ conversation: MessageConversation?) -> String {
        guard let last = conversation?.last else { return String(localized: "Say hello") }
        let text = FriendMessageRules.shown(last)
        return last.fromMe ? String(localized: "You: \(text)") : text
    }

    private func accessibility(_ name: String, _ conversation: MessageConversation?) -> String {
        guard let conversation else { return String(localized: "\(name), no messages yet") }
        let unread = conversation.unread > 0 ? String(localized: ", \(conversation.unread) unread") : ""
        return "\(name)\(unread), \(line(conversation))"
    }
}

/// Messages over a game: the list, then a conversation in its place. Opened from the game menu and from the new-message
/// banner.
struct FriendMessagesHub: View {
    @ObservedObject var account: PlayerAccount
    var initial: String? = nil
    @State private var open: String?
    @State private var started = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let open {
                FriendConversationView(account: account, username: open) { self.open = nil }
            } else {
                VStack(spacing: 0) {
                    if LookSkin.look != .today {
                        LookPanelHead(model: LookPanelHeadModel(title: String(localized: "Messages"), close: { dismiss() }, closeIdentifier: "messages.done"))
                    } else {
                    HStack(spacing: 10) {
                        Text(String(localized: "Messages")).font(ArenaMenuStyle.title(32)).accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 8)
                        PlayBackButton(symbol: "xmark", identifier: "messages.done") { dismiss() }
                            .accessibilityLabel(String(localized: "Done"))
                    }
                    .padding(.leading, 20).padding(.trailing, 10).padding(.top, 14)
                    }
                    ScrollView {
                        FriendMessagesList(account: account) { open = $0 }
                            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 36)
                            .frame(maxWidth: 760)
                            .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
                    .mask(ArenaScrollFade(depth: 24))
                }
                .background(PageGround(page: .sheet))
                .environment(\.arenaBoard, true)
                .environment(\.tavernBoard, true)
                .preferredColorScheme(ArenaMenuStyle.scheme)
                .foregroundStyle(ArenaMenuStyle.text)
            }
        }
        .onAppear {
            guard !started else { return }
            started = true
            open = initial
        }
    }
}

/// Friend messages for views that don't hold the account (the game menu): the unread count and the hub to open.
struct FriendMessagesEntry {
    let unread: Int
    let hub: () -> AnyView
}

private struct FriendMessagesKey: EnvironmentKey { static let defaultValue: FriendMessagesEntry? = nil }

extension EnvironmentValues {
    var friendMessages: FriendMessagesEntry? {
        get { self[FriendMessagesKey.self] }
        set { self[FriendMessagesKey.self] = newValue }
    }
}

/// A friend's new message during a game: a small banner at the top, their picture beside it; a tap opens the conversation.
struct FriendMessageBanner: View {
    let name: String
    let text: String
    let open: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            FriendPicture(name: name, size: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(ArenaMenuStyle.title(16)).lineLimit(1)
                Text(text).font(ArenaMenuStyle.font(14, .medium)).foregroundStyle(ArenaMenuStyle.text.opacity(0.85)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: dismiss) {
                LookClose {
                    Image(sign: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(ArenaMenuStyle.dim)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Dismiss"))
        }
        .foregroundStyle(ArenaMenuStyle.text)
        .padding(.leading, 8).padding(.trailing, 4).padding(.vertical, 6)
        .padding(.horizontal, LookSkin.look == .today ? 0 : 8)
        .background {
            if LookSkin.look == .today { Capsule().fill(ArenaGlass.ground.opacity(0.95)).shadow(color: .black.opacity(0.6), radius: 10, y: 4) } else { LookPanel(kind: .slip) }
        }
        .frame(maxWidth: 420)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(String(localized: "New message from \(name): \(text)"))
        .accessibilityHint(String(localized: "Opens the conversation"))
        .accessibilityIdentifier("messages.banner")
    }
}
