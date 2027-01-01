import SwiftUI

/// Send feedback (Options and About): Bug or Feature idea, the note, an optional contact. The account attaches the
/// build and the phone. Success and failure stay on this page; a failure keeps the note so it can be sent again.
struct FeedbackForm: View {
    var send: (String, String, String) async -> String
    @State private var kind = "bug"
    @State private var message = ""
    @State private var contact = ""
    @State private var sending = false
    @State private var outcome: String?

    private var sent: Bool { outcome == "sent" }
    private var canSend: Bool { !sending && !sent && FeedbackDraft.message(message) != nil && FeedbackDraft.contact(contact).ok }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if sent {
                Text(FeedbackDraft.notice(for: "sent"))
                    .font(ArenaMenuStyle.title(21))
                    .foregroundStyle(ArenaMenuStyle.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("feedback.status")
                Button(String(localized: "Send another")) { outcome = nil; message = ""; contact = "" }
                    .buttonStyle(ArenaButtonStyle(kind: .secondary))
                    .accessibilityIdentifier("feedback.another")
            } else {
                SettingWords(options: Self.kinds, selection: $kind, size: 19)
                note
                contactField
                if let outcome {
                    Text(FeedbackDraft.notice(for: outcome))
                        .font(ArenaMenuStyle.font(14, .semibold))
                        .foregroundStyle(ArenaMenuStyle.emberWord)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("feedback.status")
                }
                Button(sending ? String(localized: "Sending…") : String(localized: "Send")) { submit() }
                    .buttonStyle(ArenaPlayButtonStyle(fontSize: 21)).frame(height: 54)
                    .disabled(!canSend)
                    .accessibilityIdentifier("feedback.send")
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static let kinds: [SettingOption<String>] = [
        ("bug", String(localized: "Bug"), "feedback.kind.\(String(localized: "Bug"))"),
        ("feature", String(localized: "Feature idea"), "feedback.kind.\(String(localized: "Feature idea"))"),
    ]

    private var note: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .topLeading) {
                if message.isEmpty {
                    Text(String(localized: "What happened, or what should MagicMobile do?"))
                        .font(ArenaMenuStyle.font(16, .regular))
                        .foregroundStyle(ArenaMenuStyle.dim)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                }
                TextEditor(text: Binding(get: { message }, set: { message = FeedbackDraft.cleanMessage($0); clearError() }))
                    .font(ArenaMenuStyle.font(16, .regular))
                    .foregroundStyle(ArenaMenuStyle.text)
                    .scrollContentBackground(.hidden)
                    .tint(ArenaMenuStyle.gold)
                    .frame(minHeight: 140)
                    .accessibilityLabel(String(localized: "Message"))
                    .accessibilityIdentifier("feedback.message")
            }
            .padding(.horizontal, 9).padding(.vertical, 6)
            .grimoireField(cornerRadius: 14)
            Text("\(FeedbackDraft.chars(message))/\(FeedbackDraft.maxMessage)")
                .font(ArenaMenuStyle.font(13, .medium))
                .foregroundStyle(ArenaMenuStyle.dim)
                .monospacedDigit()
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var contactField: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("", text: Binding(get: { contact }, set: { contact = FeedbackDraft.cleanContact($0); clearError() }),
                      prompt: Text(String(localized: "Email or handle, if you want a reply")).foregroundStyle(ArenaMenuStyle.dim))
                .font(ArenaMenuStyle.font(16, .regular))
                .foregroundStyle(ArenaMenuStyle.text)
                .tint(ArenaMenuStyle.gold)
                .textFieldStyle(.plain)
                .textInputAutocapitalization(.never)
                .keyboardType(.emailAddress)
                .autocorrectionDisabled()
                .padding(.horizontal, 14)
                .frame(minHeight: 50)
                .grimoireField(cornerRadius: 14)
                .accessibilityLabel(String(localized: "Contact"))
                .accessibilityIdentifier("feedback.contact")
            if !FeedbackDraft.contact(contact).ok {
                Text(FeedbackDraft.notice(for: "invalid_contact"))
                    .font(ArenaMenuStyle.font(13, .semibold))
                    .foregroundStyle(ArenaMenuStyle.emberWord)
            }
        }
    }

    private func clearError() { if outcome != "sent" { outcome = nil } }

    private func submit() {
        guard canSend else { return }
        sending = true
        let chosenKind = kind
        let chosenMessage = message
        let chosenContact = contact
        Task { @MainActor in
            let code = await send(chosenKind, chosenMessage, chosenContact)
            sending = false
            outcome = code
        }
    }
}
