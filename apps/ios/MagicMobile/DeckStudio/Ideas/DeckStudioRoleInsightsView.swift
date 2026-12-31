import SwiftUI

/// Analysis remains independent of the saved deck/engine DTO. Preferences are
/// local to the deck, with explicit source labels and no opaque quality score.
struct DeckStudioRoleInsightsView: View {
    let draft: NativeDeckDraft
    let metadata: NativeDeckMetadataCatalogue?
    let contextID: String?
    let inspect: (String) -> Void
    @State private var preferences = DeckStudioRolePreferences()
    @State private var loadedKey: String?
    @State private var blocked = false
    @State private var error: String?
    @State private var selectedRole: DeckStudioRole?
    @State private var review: RoleReview?
    @State private var showTargets = false
    @State private var assigning = false
    private let defaults = UserDefaults.standard
    private var key: String { "deckStudio.roles.v1." + (contextID ?? "new") }
    private struct RoleReview: Identifiable {
        let name: String
        let roles: Set<DeckStudioRole>
        let key: String
        var id: String { name }
    }
    private var analysis: DeckStudioRoleAnalysis? {
        let rows = draft.rows.filter { DeckStudioDraftPresentation.section($0) == "deck" }
        return try? DeckStudioRoleAnalysis(entries: rows.map { row in
            let card = metadata?.card(named: row.cardName)
            return .init(name: row.cardName, quantity: row.quantity, text: card?.oracleText, types: card?.types,
                         curated: (card?.roles ?? []).compactMap(DeckStudioRole.init(rawValue:)))
        }, overrides: preferences.overrides)
    }
    var body: some View {
        PageSection(title: "What your cards do") {
            if let error { Text(error).font(ArenaMenuStyle.label(14)).foregroundStyle(DeckStudioPalette.warning) }
            if let analysis {
                let most = max(1, DeckStudioRole.allCases.map(analysis.count).max() ?? 1)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(DeckStudioRole.allCases) { role in
                        let open = selectedRole == role, target = preferences.targets[role]
                        Button { GameAudio.shared.play(.uiTap); withAnimation(.easeOut(duration: 0.2)) { selectedRole = open ? nil : role } } label: {
                            ShareRow(label: role.title, count: analysis.count(role), most: most, color: role.color,
                                     note: target?.comparison(analysis.count(role)).map { "\($0) · \(target?.lower ?? 0)–\(target?.upper ?? 0)" }, open: open)
                        }
                        .buttonStyle(.plain).accessibilityLabel("\(role.title), \(CardCountText.label(analysis.count(role))). Review detected cards.")
                        if open {
                            let matching = analysis.cards.filter { $0.evidence.contains { $0.role == role } }
                            if matching.isEmpty { Text("No cards tagged").font(ArenaMenuStyle.label(15)).foregroundStyle(ArenaMenuStyle.dim).padding(.bottom, 10) }
                            else { CardStrip(cards: matching.map { ($0.name, $0.quantity) }, metadata: metadata, inspect: inspect).padding(.vertical, 8) }
                        }
                    }
                }
                HStack(spacing: 10) {
                    Button("Set targets") { showTargets = true }.buttonStyle(ArenaButtonStyle(kind: .secondary, fontSize: 15, fullWidth: true))
                    Button("Change roles") { withAnimation(.easeOut(duration: 0.2)) { assigning.toggle() } }.buttonStyle(ArenaButtonStyle(kind: .secondary, fontSize: 15, fullWidth: true))
                }
                .disabled(blocked || contextID == nil)
                if assigning {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(analysis.cards) { card in
                            Button { review = RoleReview(name: card.name, roles: Set(card.evidence.map(\.role)), key: key) } label: {
                                HStack(spacing: 10) {
                                    Text(card.name).font(ArenaMenuStyle.label(16, .medium)).lineLimit(1)
                                    Spacer(minLength: 8)
                                    Text(card.evidence.isEmpty ? "None" : card.evidence.map(\.role.title).joined(separator: ", ")).font(ArenaMenuStyle.label(14))
                                        .foregroundStyle(card.userReviewed ? ArenaMenuStyle.gold : ArenaMenuStyle.dim).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).disabled(blocked || contextID == nil)
                        }
                    }
                }
                DisclosureGroup("Where roles come from") {
                    Text("Scryfall's community card tags, bundled with the app, then the card's own text. \(analysis.unclassifiedCount) of \(analysis.mainCount) cards have none. A card can have several, and your own changes always win.\(contextID == nil ? " Save the deck once to change roles or set targets." : "")")
                        .font(ArenaMenuStyle.label(14)).foregroundStyle(ArenaMenuStyle.dim)
                }
                .font(ArenaMenuStyle.label(15, .medium))
            } else {
                Text("Not available for this draft").font(ArenaMenuStyle.label(15)).foregroundStyle(ArenaMenuStyle.dim)
            }
        }
        .task(id: key) { load() }
        .sheet(item: $review) { selection in
            DeckStudioRoleReviewSheet(name: selection.name, original: selection.roles) { tags in
                guard selection.key == key else { return false }
                return change { value in
                    if let tags { value.overrides[selection.name] = tags }
                    else { value.overrides.removeValue(forKey: selection.name) }
                }
            }
        }
        .sheet(isPresented: $showTargets) {
            DeckStudioRoleTargetsSheet(original: preferences.targets, save: { targets in change { $0.targets = targets } })
        }
    }
    private func load() {
        guard loadedKey != key else { return }
        review = nil; showTargets = false
        do {
            preferences = contextID == nil ? DeckStudioRolePreferences() : try DeckStudioRolePreferences.load(key: key, defaults: defaults)
            loadedKey = key; blocked = false; error = nil
        } catch {
            loadedKey = key; blocked = true; preferences = DeckStudioRolePreferences()
            self.error = "Analysis preferences need recovery. The stored data is preserved and editing these settings is paused; deck editing still works."
        }
    }
    private func change(_ edit: (inout DeckStudioRolePreferences) -> Void) -> Bool {
        guard contextID != nil, !blocked, loadedKey == key else { return false }
        var changed = preferences; edit(&changed)
        do {
            try changed.save(key: key, defaults: defaults)
            preferences = changed; error = nil; return true
        } catch { self.error = error.localizedDescription; return false }
    }
}

extension DeckStudioRole {
    /// The same colours as the deck page's make-up bar.
    var color: Color {
        switch self {
        case .ramp: DeckMakeup.ramp.color
        case .cardFlow, .tutor: DeckMakeup.draw.color
        case .interaction, .boardWipe, .graveyardHate: DeckMakeup.removal.color
        case .protection, .recursion: DeckMakeup.protection.color
        }
    }
}

private struct DeckStudioRoleReviewSheet: View {
    let name: String
    let save: (Set<DeckStudioRole>?) -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<DeckStudioRole>
    init(name: String, original: Set<DeckStudioRole>, save: @escaping (Set<DeckStudioRole>?) -> Bool) {
        self.name = name; self.save = save; _selected = State(initialValue: original)
    }
    var body: some View {
        NavigationStack {
            GrimoireForm {
                Section {
                    ForEach(DeckStudioRole.allCases) { role in
                        Toggle(role.title, isOn: Binding(get: { selected.contains(role) }, set: { enabled in
                            if enabled { selected.insert(role) } else { selected.remove(role) }
                        }))
                    }
                } header: { Text(name) } footer: { Text("These are your functional tags, not XMage legality or EDHREC statistics. An empty selection explicitly clears automatic hints for this card.") }
                Button("Use automatic hints again") { if save(nil) { dismiss() } }
            }.binderLeaf("Review roles", leading: BinderLeafAction(title: "Cancel") { dismiss() },
                         trailing: BinderLeafAction(title: "Save") { if save(selected) { dismiss() } })
        }.tint(DeckStudioPalette.accent).preferredColorScheme(ArenaMenuStyle.scheme).grimoirePage(.loose)
    }
}

private struct DeckStudioRoleTargetsSheet: View {
    let save: ([DeckStudioRole: DeckStudioRolePreferences.Target]) -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var targets: [DeckStudioRole: DeckStudioRolePreferences.Target]
    init(original: [DeckStudioRole: DeckStudioRolePreferences.Target], save: @escaping ([DeckStudioRole: DeckStudioRolePreferences.Target]) -> Bool) {
        self.save = save; _targets = State(initialValue: original)
    }
    var body: some View {
        NavigationStack {
            GrimoireForm {
                Text("Choose your own ranges. All targets start off; there is no universal ideal Commander deck. These targets compare tagged main-deck quantities, not unrecognized effects.").font(.caption)
                ForEach(DeckStudioRole.allCases) { role in
                    Section(role.title) {
                        Toggle("Compare with my target", isOn: Binding(get: { targets[role]?.enabled ?? false }, set: {
                            targets[role, default: .init()].enabled = $0
                        }))
                        if targets[role]?.enabled == true {
                            BinderStepper("Minimum: \(targets[role]?.lower ?? 0)", value: Binding(get: { targets[role]?.lower ?? 0 }, set: {
                                targets[role, default: .init()].lower = $0
                                targets[role, default: .init()].upper = max($0, targets[role]?.upper ?? 0)
                            }), in: 0...2000)
                            BinderStepper("Maximum: \(targets[role]?.upper ?? 0)", value: Binding(get: { targets[role]?.upper ?? 0 }, set: {
                                targets[role, default: .init()].upper = $0
                                targets[role, default: .init()].lower = min($0, targets[role]?.lower ?? 0)
                            }), in: 0...2000)
                        }
                    }
                }
            }.binderLeaf("My target ranges", leading: BinderLeafAction(title: "Cancel") { dismiss() },
                         trailing: BinderLeafAction(title: "Save") { if save(targets) { dismiss() } })
        }.tint(DeckStudioPalette.accent).preferredColorScheme(ArenaMenuStyle.scheme).grimoirePage(.loose)
    }
}
