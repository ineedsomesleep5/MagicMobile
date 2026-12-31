import SwiftUI

/// Report a card, over the game blurred behind it, with no box: which card, what went wrong, a few words if they help, and the
/// table it happened on.
struct CardReportPanel: View {
    let names: [String]
    let table: String
    let send: (String) async -> String
    let close: () -> Void
    @State private var report: CardReport
    @State private var sending = false
    @State private var outcome: String?

    init(card: String?, names: [String], table: String, send: @escaping (String) async -> String, close: @escaping () -> Void) {
        self.names = names; self.table = table; self.send = send; self.close = close
        _report = State(initialValue: CardReport(card: card ?? ""))
    }

    private var message: String? { report.message(table: table) }

    var body: some View {
        VStack(spacing: 0) {
            ArenaPanelHeader(title: String(localized: "Report a card"), closeIdentifier: "report.close")
            // A short phone, or one held sideways, scrolls to Send.
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if outcome == "sent" { thanks } else { form }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
        }
        .animation(.easeOut(duration: 0.18), value: outcome)
    }

    @ViewBuilder private var thanks: some View {
        Text(FeedbackDraft.notice(for: "sent")).font(ArenaMenuStyle.font(16, .medium)).foregroundStyle(ArenaMenuStyle.text)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("report.status")
        Button(String(localized: "Back to the game"), action: close)
            .buttonStyle(ArenaPlayButtonStyle(fontSize: 19)).frame(height: 52)
    }

    @ViewBuilder private var form: some View {
        cardRow
        SettingWords(options: CardReport.Problem.allCases.map { ($0, $0.title, "report.problem.\($0.rawValue)") }, selection: $report.problem)
        TextField(String(localized: "What should have happened?"), text: Binding(get: { report.note }, set: { report.note = String($0.prefix(1200)) }),
                  prompt: Text(String(localized: "What should have happened?")).foregroundStyle(ArenaMenuStyle.dim), axis: .vertical)
            .lineLimit(2...4)
            .font(ArenaMenuStyle.font(16, .regular)).foregroundStyle(ArenaMenuStyle.text).tint(ArenaMenuStyle.gold)
            .textFieldStyle(.plain)
            .padding(.horizontal, 14).padding(.vertical, 12)
            .grimoireField(cornerRadius: 14)
            .accessibilityIdentifier("report.note")
        if !table.isEmpty { tableRow }
        if let outcome {
            Text(FeedbackDraft.notice(for: outcome)).font(ArenaMenuStyle.font(14, .semibold)).foregroundStyle(ArenaMenuStyle.emberWord)
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("report.status")
        }
        Button(sending ? String(localized: "Sending…") : String(localized: "Send")) { submit() }
            .buttonStyle(ArenaPlayButtonStyle(fontSize: 20)).frame(height: 54)
            .disabled(sending || message == nil)
            .accessibilityIdentifier("report.send")
            .padding(.top, 4)
    }

    /// The table goes along only while the switch is on, and what goes is shown.
    @ViewBuilder private var tableRow: some View {
        SettingToggle(title: "Send the table with it", isOn: $report.includesTable, identifier: "report.table")
        if report.includesTable {
            Text(table).font(ArenaMenuStyle.font(13, .regular)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(5)
                .accessibilityIdentifier("report.table.text")
        }
    }

    private var cardRow: some View {
        TavernMenu(arrowEdge: .top, scrollHeight: 300, scrollAnchor: AnyHashable(report.card)) {
            ForEach(names, id: \.self) { name in
                TavernMenuItem(title: name, systemImage: name == report.card ? "diamond.fill" : nil) { report.card = name }
                    .id(AnyHashable(name))
            }
        } label: {
            HStack(spacing: 10) {
                if !report.card.isEmpty {
                    ArenaArt(name: report.card, focus: 0.2).frame(width: 64, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                Text(report.card.isEmpty ? String(localized: "Which card?") : report.card)
                    .font(ArenaMenuStyle.title(19)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 6)
                Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(ArenaMenuStyle.gold.opacity(0.8))
            }
            .frame(maxWidth: .infinity, minHeight: 60).settingRule().contentShape(Rectangle())
        }
        .accessibilityIdentifier("report.card")
    }

    private func submit() {
        guard let message, !sending else { return }
        sending = true; outcome = nil
        Task {
            outcome = await send(message)
            sending = false
        }
    }
}

/// Opens the report for a card (nil lets the player choose one). Set by the game screen; nil hides the way in.
struct CardReportHandler {
    let open: @MainActor (_ card: String?) -> Void
}

private struct CardReportKey: EnvironmentKey { static let defaultValue: CardReportHandler? = nil }

extension EnvironmentValues {
    var cardReport: CardReportHandler? {
        get { self[CardReportKey.self] }
        set { self[CardReportKey.self] = newValue }
    }
}
