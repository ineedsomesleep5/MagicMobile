import SwiftUI

/// Report a card, over the game: which card, what went wrong, a few words if they help, and the table it happened on.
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
            VStack(alignment: .leading, spacing: 14) {
                if outcome == "sent" {
                    Text(FeedbackDraft.notice(for: "sent")).font(ArenaMenuStyle.font(15, .semibold)).foregroundStyle(ArenaMenuStyle.gold)
                        .accessibilityIdentifier("report.status")
                    Button(String(localized: "Back to the game"), action: close)
                        .buttonStyle(ArenaPlayButtonStyle(fontSize: 16)).frame(height: 44)
                } else {
                    cardRow
                    FlowChips(spacing: 6) {
                        ForEach(CardReport.Problem.allCases) { problem in
                            ArenaRuleChip(text: problem.title, on: report.problem == problem, toggle: { report.problem = problem },
                                          identifier: "report.problem.\(problem.rawValue)")
                        }
                    }
                    TextField(String(localized: "What should have happened?"), text: Binding(get: { report.note }, set: { report.note = String($0.prefix(1200)) }),
                              axis: .vertical)
                        .lineLimit(2...4)
                        .font(ArenaMenuStyle.font(15, .medium)).foregroundStyle(ArenaMenuStyle.text).tint(ArenaMenuStyle.gold)
                        .padding(.vertical, 8)
                        .overlay(alignment: .bottom) { Rectangle().fill(ArenaMenuStyle.gold.opacity(0.4)).frame(height: 1) }
                        .accessibilityIdentifier("report.note")
                    if !table.isEmpty {
                        TavernToggle(title: "Send the table with it", isOn: $report.includesTable, identifier: "report.table")
                        if report.includesTable {
                            Text(table).font(ArenaMenuStyle.font(11.5, .medium)).foregroundStyle(ArenaMenuStyle.dim).lineLimit(5)
                                .accessibilityIdentifier("report.table.text")
                        }
                    }
                    if let outcome {
                        Text(FeedbackDraft.notice(for: outcome)).font(ArenaMenuStyle.font(13, .semibold)).foregroundStyle(ArenaMenuStyle.ember)
                            .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("report.status")
                    }
                    Button(sending ? String(localized: "Sending…") : String(localized: "Send")) { submit() }
                        .buttonStyle(ArenaPlayButtonStyle(fontSize: 17)).frame(height: 46)
                        .disabled(sending || message == nil)
                        .accessibilityIdentifier("report.send")
                }
            }
            .padding(18)
        }
        .animation(.easeOut(duration: 0.18), value: outcome)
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
                    ArenaArt(name: report.card, focus: 0.2).frame(width: 54, height: 40)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                Text(report.card.isEmpty ? String(localized: "Which card?") : report.card)
                    .font(ArenaMenuStyle.font(17, .bold)).foregroundStyle(ArenaMenuStyle.text).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 6)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .heavy)).foregroundStyle(ArenaMenuStyle.gold)
            }
            .frame(maxWidth: .infinity, minHeight: 46).contentShape(Rectangle())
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
