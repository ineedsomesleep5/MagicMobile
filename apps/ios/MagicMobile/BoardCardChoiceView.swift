import SwiftUI

/// One UUID per native PICK_TARGET response. XMage owns subsequent selection,
/// deselection and ordering prompts; the UI never invents a batch response.
struct BoardCardChoiceView: View {
    @Environment(\.arenaSafeArea) private var safeArea
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.tavernBoard) private var tavern
    @Environment(\.arenaBoard) private var arena
    let snapshot: GameSnapshot
    let prompt: PromptEnvelopeV2
    let pendingActionId: String?
    let runCommand: (GameCommand, String, String) -> Void
    let runAction: (LegalAction) -> Void
    let commitPlan: (CardChoicePlan) -> Void
    let close: () -> Void
    @State private var selectedID: String?
    @State private var draftIDs: [String] = []
    @State private var topIDs: [String] = []
    @State private var search = ""
    @FocusState private var searchFocused: Bool
    @State private var inspected: ZoneCard?
    @State private var promptTextHeight: CGFloat = 0
    /// The Arena browser's "View Battlefield": the browser steps aside while it's on.
    @State private var peeking = false

    private struct PromptTextHeightKey: PreferenceKey {
        static let defaultValue: CGFloat = 0
        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
            value = nextValue()
        }
    }

    private var cards: [ZoneCard] { prompt.cards ?? [] }
    private var targets: [ChoicePromptOption] {
        // A duplicate target must not bypass a card's disabled state.
        var seen = Set(cards.map(\.id))
        return (prompt.targets ?? []).filter { seen.insert($0.id).inserted }
    }
    private var selected: (id: String, label: String, isCard: Bool)? {
        guard let selectedID else { return nil }
        if let card = cards.first(where: { $0.id == selectedID && $0.isPromptSelectable }) {
            return (card.id, card.card.name, true)
        }
        if let target = targets.first(where: { $0.id == selectedID }) {
            return (target.id, target.label, false)
        }
        return nil
    }
    private var chosenIDs: [String] { prompt.options?["chosenTargets"]?.stringArrayValue ?? [] }
    private var draftKind: CardChoicePlan.Kind? {
        CardChoicePlan.supportsDraft(prompt) ? CardChoicePlan.kind(for: prompt) : nil
    }
    private var selectableIDs: [String] { cards.filter(\.isPromptSelectable).map(\.id) }
    private var draftActive: Bool { draftKind != nil }

    private func toggleSelection(_ id: String) {
        guard pendingActionId == nil,
              cards.contains(where: { $0.id == id && $0.isPromptSelectable }) || targets.contains(where: { $0.id == id }) else { return }
        if let kind = draftKind {
            if kind == .topOrder || kind == .bottomOrder {
                draftIDs = CardChoicePlan.toggled(draftIDs, id: id)
            } else if draftIDs.contains(id) {
                draftIDs = CardChoicePlan.toggled(draftIDs, id: id)
                if kind == .scry { topIDs.append(id) }
            } else {
                draftIDs = CardChoicePlan.toggled(draftIDs, id: id)
                topIDs.removeAll { $0 == id }
            }
            return
        }
        selectedID = selectedID == id ? nil : id
    }

    private func selectionState(_ id: String) -> String {
        if let kind = draftKind {
            if let index = draftIDs.firstIndex(of: id) {
                switch kind {
                case .scry: return "Put bottom, position \(index + 1)"
                case .selection: return "Selected \(index + 1)"
                default: return "Position \(index + 1)"
                }
            }
            if kind == .scry, let index = topIDs.firstIndex(of: id) { return "Keep top, position \(index + 1)" }
            return kind == .scry ? "Keep top" : "Tap to select"
        }
        if selectedID == id { return chosenIDs.contains(id) ? "Selected to remove" : "Selected" }
        return chosenIDs.contains(id) ? "Chosen · select to remove" : "Not selected"
    }

    var body: some View {
        GeometryReader { geometry in
            let layout = metrics(for: geometry.size)
            ZStack {
                // The Arena board's own browser over the table; typing a search in a short landscape screen keeps the
                // compact panel, which leaves room for the keyboard.
                if arena && !layout.keyboardCompact {
                    arenaStage(geometry.size)
                } else {
                    ArenaDim.color.opacity(0.58).ignoresSafeArea().accessibilityHidden(true)
                    chooserPanel(layout)
                }
                if let inspected { inspectionOverlay(inspected) }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .onAppear {
            guard draftActive else { return }
            draftIDs = chosenIDs.filter { selectableIDs.contains($0) }
            topIDs = selectableIDs.filter { !draftIDs.contains($0) }
        }
    }

    private struct ChoiceLayout {
        let width: CGFloat
        let height: CGFloat
        let headerLimit: CGFloat
        let cardWidth: CGFloat
        let columns: [GridItem]
        let sideBySideDraft: Bool
        let orderColumnWidth: CGFloat
        let keyboardCompact: Bool
    }

    private func metrics(for size: CGSize) -> ChoiceLayout {
        let compact = (1...2).contains(cards.count)
        let landscape = size.width > size.height
        let keyboardCompact = searchFocused && cards.count > 6 && size.height < 400
        let sideBySideDraft = draftActive && size.width >= 600 && size.width > size.height &&
            !dynamicTypeSize.isAccessibilitySize && !keyboardCompact
        let height: CGFloat = max(0, min(size.height - (keyboardCompact ? 12 : 24), 680))
        let headerLimit: CGFloat = keyboardCompact ? 44 : min(72, max(44, height * 0.2))
        // Draft contents scroll under a pinned footer; landscape shares the
        // remaining height between two independently scrolling columns.
        let searchHeight: CGFloat = cards.count > 6 && !keyboardCompact ? 44 : 0
        let pendingHeight: CGFloat = pendingActionId != nil ? 32 : 0
        let controlsHeight: CGFloat = headerLimit + searchHeight +
            (keyboardCompact ? 32 : 112) + pendingHeight
        let maximumCardWidth: CGFloat = compact ? 180 : 130
        let heightLimitedCard: CGFloat = max(keyboardCompact ? 70 : 90,
            min(maximumCardWidth, (height - controlsHeight) / 1.4))
        let preferredWidth: CGFloat
        if sideBySideDraft {
            preferredWidth = 600
        } else if compact {
            preferredWidth = cards.count == 1 ? 280 : min(420, max(350, heightLimitedCard * 2 + 60))
        } else {
            preferredWidth = landscape ? 600 : 420
        }
        let width: CGFloat = max(0, min(size.width - 24, preferredWidth))
        let orderColumnWidth: CGFloat = sideBySideDraft ? min(220, max(180, width * 0.33)) : 0
        let gridWidth = width - (sideBySideDraft ? orderColumnWidth + 12 : 0)
        let columnCount = compact && cards.count == 2 && gridWidth >= 240 ? 2 : 1
        let gridSpacing: CGFloat = CGFloat(columnCount - 1) * 12
        let availableCardWidth: CGFloat = (gridWidth - 48 - gridSpacing) / CGFloat(columnCount)
        let cardWidth: CGFloat = max(90, min(heightLimitedCard, availableCardWidth))
        let columns: [GridItem] = compact
            ? Array(repeating: GridItem(.fixed(cardWidth), spacing: 12), count: columnCount)
            : [GridItem(.adaptive(minimum: cardWidth), spacing: 12)]
        let panelHeight: CGFloat = draftActive ? height : compact && targets.isEmpty
            ? min(height, cardWidth * 1.4 + controlsHeight) : height
        return ChoiceLayout(width: width, height: panelHeight, headerLimit: headerLimit,
                            cardWidth: cardWidth, columns: columns,
                            sideBySideDraft: sideBySideDraft, orderColumnWidth: orderColumnWidth,
                            keyboardCompact: keyboardCompact)
    }

    private func chooserPanel(_ layout: ChoiceLayout) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !layout.keyboardCompact { chooserHeader(maxHeight: layout.headerLimit) }
            if cards.count > 6 {
                HStack(spacing: 8) {
                    searchField
                    if layout.keyboardCompact {
                        Button("Prompt") { searchFocused = false }
                            .frame(minHeight: 44)
                            .accessibilityLabel(Text(verbatim: "Read instruction: \(prompt.message)"))
                            .accessibilityHint("Dismiss the keyboard to read the full instruction")
                            .accessibilityIdentifier("board.choice.header")
                        Button("Done") { searchFocused = false }
                            .frame(minWidth: 44, minHeight: 44)
                        closeButton
                    }
                }
            }
            chooserBody(layout)
                .frame(maxHeight: .infinity)
            if !layout.keyboardCompact {
                chooserFooter
                if pendingActionId != nil {
                    ProgressView("Waiting for XMage…").font(.caption)
                }
            }
        }
        .padding(layout.keyboardCompact ? 8 : 12)
        .frame(width: layout.width, height: layout.height)
        .modifier(TavernPanelChrome(tavern: tavern, cornerRadius: 18, classicFill: MagicPalette.iron,
                                    classicStroke: MagicPalette.antiqueGold.opacity(0.6)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Card choice dialog")
        .accessibilityIdentifier("board.choice.dialog")
        .accessibilityAddTraits(.isModal)
    }

    private var searchField: some View {
        TextField("Name, type or rules text", text: $search)
            .modifier(LookFieldIf())
            .frame(minHeight: 44)
            .focused($searchFocused)
            .submitLabel(.done)
            .onSubmit { searchFocused = false }
            .accessibilityIdentifier("board.choice.search")
    }

    private var closeButton: some View {
        Button(action: close) {
            if tavern && TavernUIKit.available {
                TavernSealLabel()
            } else {
                Image(sign: "xmark").frame(width: 44, height: 44)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close card choices")
    }

    @ViewBuilder
    private func chooserBody(_ layout: ChoiceLayout) -> some View {
        if layout.keyboardCompact {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    if pendingActionId != nil {
                        ProgressView("Waiting for XMage…").font(.caption)
                    }
                    if !targets.isEmpty {
                        Text("Other targets").font(.subheadline.weight(.semibold))
                        ForEach(targets) { target in targetRow(target) }
                    }
                    ForEach(filteredCards) { card in compactCardRow(card) }
                    if draftActive { draftOrderControls }
                    if filteredCards.isEmpty && !search.isEmpty {
                        emptySearch
                    } else if cards.allSatisfy({ !$0.isPromptSelectable }) && targets.isEmpty {
                        Text("No legal cards to select. You can still hold a card to inspect it.")
                            .font(.subheadline)
                    }
                }
                .padding(6)
            }
            .accessibilityIdentifier("board.choice.cards")
        } else if layout.sideBySideDraft {
            HStack(alignment: .top, spacing: 12) {
                choiceContent(layout)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                ScrollView {
                    draftOrderControls
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .frame(width: layout.orderColumnWidth)
                .frame(maxHeight: .infinity)
                .accessibilityIdentifier("board.choice.order.scroll")
            }
            .frame(maxHeight: .infinity)
        } else if draftActive {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    choiceItems(layout)
                    draftOrderControls
                }
                .padding(8)
            }
            .frame(maxHeight: .infinity)
            .accessibilityIdentifier("board.choice.cards")
        } else {
            choiceContent(layout)
        }
    }

    private func chooserHeader(maxHeight: CGFloat) -> some View {
        HStack(alignment: .top) {
            ScrollView {
                Text(prompt.message)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        GeometryReader { proxy in
                            Color.clear.preference(key: PromptTextHeightKey.self, value: proxy.size.height)
                        }
                    }
                    .accessibilityIdentifier("board.choice.header")
            }
            .frame(height: min(maxHeight, max(24, promptTextHeight)))
            .accessibilityIdentifier("board.choice.message.scroll")
            .onPreferenceChange(PromptTextHeightKey.self) { measured in
                if measured.isFinite, measured > 0, abs(measured - promptTextHeight) > 0.5 {
                    promptTextHeight = measured
                }
            }
            Spacer(minLength: 8)
            closeButton
        }
    }

    private func choiceContent(_ layout: ChoiceLayout) -> some View {
        ScrollView {
            choiceItems(layout).padding(8)
        }
        .accessibilityIdentifier("board.choice.cards")
    }

    private func choiceItems(_ layout: ChoiceLayout) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if !targets.isEmpty {
                Text("Other targets").font(.subheadline.weight(.semibold))
                ForEach(targets) { target in targetRow(target) }
            }
            LazyVGrid(columns: layout.columns, alignment: .center, spacing: 14) {
                ForEach(filteredCards) { card in
                    cardRow(card, width: layout.cardWidth)
                }
            }
            if filteredCards.isEmpty && !search.isEmpty {
                emptySearch
            } else if cards.allSatisfy({ !$0.isPromptSelectable }) && targets.isEmpty {
                Text("No legal cards to select. You can still hold a card to inspect it.")
                    .font(.subheadline)
            }
        }
    }

    private var filteredCards: [ZoneCard] {
        cards.filter { PortraitInteractionPolicy.matchesCardSearch($0, query: search) }
    }

    private var emptySearch: some View {
        HStack {
            Text("No cards match your search.").font(.subheadline)
                .accessibilityIdentifier("board.choice.search.empty")
            Spacer(minLength: 8)
            Button("Clear search") { search = "" }
                .frame(minHeight: 44)
                .accessibilityIdentifier("board.choice.search.clear")
        }
    }

    private var draftOrderControls: some View {
        VStack(alignment: .leading, spacing: 5) {
            if draftKind == .scry {
                Text("Tap cards to Put bottom or Keep top. Use arrows to set each order.")
                    .font(.caption)
                orderRows(draftIDs, title: "Put bottom · first to last", top: false)
                orderRows(topIDs, title: "Keep top · top first", top: true)
            } else {
                Text("Tap cards in order. Tap a numbered card again to remove it.")
                    .font(.caption)
                if let bounds = CardChoicePlan.selectionBounds(prompt.message) {
                    Text(CardChoicePlan.isUnbounded(bounds) ? "\(draftIDs.count) selected · any number"
                         : bounds.0 == bounds.1 ? "\(draftIDs.count) of \(bounds.1) selected"
                         : "\(draftIDs.count) selected · choose \(bounds.0)–\(bounds.1)")
                        .font(.caption.weight(.semibold))
                    // Every legal card at once, when the choice allows that many (Goblin Recruiter, "any number").
                    HStack(spacing: 10) {
                        if bounds.1 >= selectableIDs.count, draftIDs.count < selectableIDs.count {
                            Button("Select all") { draftIDs = selectableIDs }
                                .buttonStyle(PanelActionButtonStyle())
                                .accessibilityIdentifier("board.choice.selectAll")
                        }
                        if !draftIDs.isEmpty {
                            Button("Clear") { draftIDs = [] }
                                .buttonStyle(PanelActionButtonStyle())
                                .accessibilityIdentifier("board.choice.clearSelection")
                        }
                    }
                }
                orderRows(draftIDs, title: "Choice order", top: false)
            }
        }
    }

    private func orderRows(_ ids: [String], title: String, top: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption.weight(.semibold))
            VStack(spacing: 6) {
                ForEach(Array(ids.enumerated()), id: \.element) { index, id in
                    HStack(spacing: 2) {
                        Text("\(index + 1). \(cards.first { $0.id == id }?.card.name ?? "Card")")
                            .font(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("board.choice.order.\(top ? "top" : "bottom").\(id)")
                        Button("Move earlier", sign: "chevron.up") { move(id, by: -1, top: top) }
                            .labelStyle(.iconOnly)
                            .frame(minWidth: 44, minHeight: 44)
                            .disabled(index == 0 || pendingActionId != nil)
                        Button("Move later", sign: "chevron.down") { move(id, by: 1, top: top) }
                            .labelStyle(.iconOnly)
                            .frame(minWidth: 44, minHeight: 44)
                            .disabled(index == ids.count - 1 || pendingActionId != nil)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(5)
                    .background { if LookSkin.look == .today { RoundedRectangle(cornerRadius: 6).fill(ArenaMenuStyle.veil(0.08)) } else { LookRow() } }
                    // Gold arrows in the Arena's hairline rows, not the system's blue.
                    .overlay { if arena && LookSkin.look == .today { RoundedRectangle(cornerRadius: 6).strokeBorder(ArenaGlass.hairline, lineWidth: 0.8) } }
                    .tint(arena ? ArenaMenuStyle.gold : nil)
                }
            }
        }
    }

    private func move(_ id: String, by delta: Int, top: Bool) {
        var ids = top ? topIDs : draftIDs
        guard let source = ids.firstIndex(of: id), ids.indices.contains(source + delta) else { return }
        ids.swapAt(source, source + delta)
        if top { topIDs = ids } else { draftIDs = ids }
    }

    private func targetRow(_ target: ChoicePromptOption) -> some View {
        let isSelected = selectedID == target.id
        let isMarked = isSelected || chosenIDs.contains(target.id)
        let traits: AccessibilityTraits = isSelected ? .isSelected : []
        let accent = arena || LookSkin.look != .today ? ArenaMenuStyle.gold : Color.purple
        let background: Color = isSelected ? accent.opacity(0.25) : Color.white.opacity(0.06)
        return Button { toggleSelection(target.id) } label: {
            HStack(spacing: 10) {
                if LookSkin.look == .today || isMarked {
                    Image(sign: LookSkin.look != .today ? "checkmark" : isMarked ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(accent)
                }
                if LookSkin.look != .today, let player = snapshot.players.first(where: { $0.playerId == target.id }) {
                    PlayerPortrait(player: player, size: 36).frame(width: 36, height: 36).clipShape(Circle())
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(target.label).font(LookSkin.look == .today ? nil : ArenaMenuStyle.title(17, .bold)).fixedSize(horizontal: false, vertical: true)
                    // The check says it in a look.
                    if isMarked, LookSkin.look == .today { Text(selectionState(target.id)).font(.caption) }
                }
                if LookSkin.look == .today { Spacer(minLength: 0) }
            }
            .padding(.vertical, LookSkin.look == .today ? 0 : 4)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: LookSkin.look == .today ? .leading : .center)
            .padding(.horizontal, LookSkin.look == .today ? 10 : 18)
            .background { if LookSkin.look == .today { RoundedRectangle(cornerRadius: 8).fill(background) } else { LookRow(state: isSelected ? .chosen : .plain) } }
            .overlay { if arena && LookSkin.look == .today { RoundedRectangle(cornerRadius: 8).strokeBorder(ArenaGlass.hairline, lineWidth: 0.8) } }
            .foregroundStyle(arena ? ArenaGlass.text : .primary)
        }
        .buttonStyle(.plain)
        .disabled(pendingActionId != nil)
        .accessibilityLabel(Text(verbatim: target.label))
        .accessibilityValue(Text(verbatim: selectionState(target.id)))
        .accessibilityAddTraits(traits)
        .accessibilityIdentifier("board.choice.target.\(target.id)")
    }

    private func cardRow(_ card: ZoneCard, width: CGFloat) -> some View {
        VStack(spacing: 5) {
            accessibleCardTile(card, width: width)
            Text(card.card.name).font(.caption.weight(.semibold)).lineLimit(2)
                .accessibilityIdentifier("board.choice.caption.\(card.id)")
            if draftActive || selectedID == card.id || chosenIDs.contains(card.id) {
                Text(selectionState(card.id)).font(.caption2)
            }
        }
        .frame(width: width)
    }

    private func compactCardRow(_ card: ZoneCard) -> some View {
        let isSelected = draftIDs.contains(card.id) || selectedID == card.id
        let traits: AccessibilityTraits = isSelected ? .isSelected : []
        let eligibility = card.isPromptSelectable ? "legal choice" : "not a legal choice"
        let selectAction = isSelected ? "Clear selection" : "Select card"
        let hint = card.isPromptSelectable
            ? (draftActive ? "Tap to add or remove from the draft. Inspect card is also available." : "Select, then confirm after dismissing the keyboard. Inspect card is also available.")
            : "This card cannot be selected. Inspect card is available."
        return HStack(spacing: 10) {
            cardArtwork(card, width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.card.name).font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("board.choice.caption.\(card.id)")
                Text("\(eligibility) · \(selectionState(card.id))")
                    .font(.caption)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
        .contentShape(Rectangle())
        // One accessibility element per card. iOS 27 otherwise repeats the label, identifier
        // and actions on the row's artwork and texts, so VoiceOver and UI tests find the card
        // several times, and an accessibility hit test on the row's empty space finds none.
        .accessibilityElement(children: .ignore)
        .onCardInteraction(tap: { toggleSelection(card.id) }, inspect: { inspected = card },
                           release: { if inspected?.id == card.id { inspected = nil } })
        .accessibilityLabel(Text(verbatim: "\(card.card.name), \(eligibility)"))
        .accessibilityValue(Text(verbatim: selectionState(card.id)))
        .accessibilityAddTraits(traits)
        .accessibilityHint(Text(verbatim: hint))
        .accessibilityAction { toggleSelection(card.id) }
        .accessibilityAction(named: Text(selectAction)) { toggleSelection(card.id) }
        .accessibilityAction(named: Text("Inspect card")) { inspected = card }
        .accessibilityIdentifier("board.choice.card.\(card.id)")
    }

    private static var pickedLight: Color { LookSkin.look == .today ? Color(red: 1, green: 0.82, blue: 0.4) : LookSignals.current.selected }

    private func cardArtwork(_ card: ZoneCard, width: CGFloat) -> some View {
        let selectable = card.isPromptSelectable
        let light: Color = LookSkin.look == .today ? .purple : LookSignals.current.selected
        let border: Color = selectable ? light : .clear
        let shadow: Color = selectable ? light.opacity(0.5) : .clear
        return CardTile(card: card, selected: draftIDs.contains(card.id) || selectedID == card.id, legal: false,
                        zoneName: "Choice", width: width, height: width * 1.4)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(border, lineWidth: 3))
            .shadow(color: shadow, radius: 6)
            .opacity(selectable ? 1 : 0.48)
            .overlay(alignment: .topTrailing) {
                if draftIDs.contains(card.id) || selectedID == card.id || chosenIDs.contains(card.id) {
                    Text(draftActive ? selectionState(card.id) : "✓")
                        .font(.caption2.weight(.bold)).padding(4)
                        .foregroundStyle(LookSkin.look == .today ? AnyShapeStyle(.primary) : AnyShapeStyle(LookChip.words(on: true)))
                        .background { if LookSkin.look == .today { Capsule().fill(.purple) } else { LookChip(on: true) } }
                }
            }
    }

    private func accessibleCardTile(_ card: ZoneCard, width: CGFloat) -> some View {
        let isSelected = draftIDs.contains(card.id) || selectedID == card.id
        let traits: AccessibilityTraits = isSelected ? .isSelected : []
        let eligibility = card.isPromptSelectable ? "legal choice" : "not a legal choice"
        let label = "\(card.card.name), \(eligibility)"
        let hint = card.isPromptSelectable
            ? (draftActive ? "Tap to add or remove from the draft. Inspect card is also available." : "Select, then confirm. Inspect card is also available.")
            : "This card cannot be selected. Inspect card is available."
        let selectAction = isSelected ? "Clear selection" : "Select card"
        return cardArtwork(card, width: width)
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore) // One element per card, as in compactCardRow.
            .onCardInteraction(tap: { toggleSelection(card.id) }, inspect: { inspected = card },
                               release: { if inspected?.id == card.id { inspected = nil } })
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityValue(Text(verbatim: selectionState(card.id)))
            .accessibilityAddTraits(traits)
            .accessibilityHint(Text(verbatim: hint))
            .accessibilityAction { toggleSelection(card.id) }
            .accessibilityAction(named: Text(selectAction)) { toggleSelection(card.id) }
            .accessibilityAction(named: Text("Inspect card")) { inspected = card }
            .accessibilityIdentifier("board.choice.card.\(card.id)")
    }

    private var confirmationLabel: String {
        guard let selected else { return targets.isEmpty ? "Select a card" : "Select an option" }
        if chosenIDs.contains(selected.id) { return "Remove selection" }
        return selected.isCard ? "Confirm card" : "Confirm target"
    }

    private var confirmationButton: some View {
        Button(draftActive ? "Confirm plan" : confirmationLabel, action: confirmSelection)
            .modifier(ConfirmChrome(tavern: tavern && TavernUIKit.available))
            .disabled((!draftActive && selected == nil) || pendingActionId != nil ||
                      (draftKind == .selection && !draftCountIsValid) ||
                      (draftKind == .topOrder || draftKind == .bottomOrder) && draftIDs.count != selectableIDs.count)
            .accessibilityValue(Text(verbatim: selected?.label ?? "No selection"))
            .accessibilityIdentifier("board.choice.confirm")
    }

    private var draftCountIsValid: Bool {
        guard let bounds = CardChoicePlan.selectionBounds(prompt.message) else { return false }
        return draftIDs.count >= bounds.0 && draftIDs.count <= bounds.1
    }

    private func confirmSelection() {
        if draftActive {
            let kind = CardChoicePlan.kind(for: prompt)
            let top = kind == .scry ? topIDs : []
            commitPlan(CardChoicePlan(snapshot: snapshot, prompt: prompt, selected: draftIDs, top: top))
            return
        }
        guard pendingActionId == nil, let selected,
              let command = PromptCommandBuilder.command(
                gameId: snapshot.id, promptEnvelope: prompt,
                type: prompt.responseCommand?.type ?? "choose_target", promptId: prompt.id,
                playerId: prompt.playerId, ids: [selected.id]
              ) else { return }
        runCommand(command, "Choose \(selected.label)", "\(prompt.id)-card-choice")
    }

    private var completionActions: [LegalAction] {
        (snapshot.legalActions ?? []).filter {
            $0.promptId == prompt.id && $0.type == "answer_yes_no" && $0.confirmed == false
        }
    }

    private var chooserFooter: some View {
        HStack {
            confirmationButton
            ForEach(draftActive ? [] : completionActions) { action in
                Button(action.label) { runAction(action) }
                    .buttonStyle(PanelActionButtonStyle())
                    .disabled(pendingActionId != nil)
                    .accessibilityIdentifier("board.choice.done")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func inspectionOverlay(_ card: ZoneCard) -> some View {
        CardInspector(card: card)
            .overlay(alignment: .topTrailing) {
                Button("Close inspection") { inspected = nil }
                    .padding(12).frame(minHeight: 44)
                    .accessibilityIdentifier("board.choice.inspection.close")
            }
            .inspectionTouchPassthrough()
    }
}

/// The dialog's confirm button: a bronze row, or on the tavern board the full-width ember plaque.
private struct ConfirmChrome: ViewModifier {
    let tavern: Bool

    func body(content: Content) -> some View {
        if tavern {
            content.buttonStyle(TavernButtonStyle(kind: .primary, fullWidth: true))
        } else {
            content.buttonStyle(PanelActionButtonStyle(isPrimary: true))
        }
    }
}

// MARK: - The Arena browser

/// Card choices on the Arena board, the reference game's way (Caleb, 2026-10-20): the table dims, a title names the
/// effect (Scry, Surveil, Search your library…) over one line of instructions, the cards lie in the middle (scry and
/// surveil in two zones, a tap moving a card across), the effect's source stands on the right, and an orange Done
/// answers. "View Battlefield" steps the browser aside. Answers are the same one-at-a-time native answers as the
/// panel's (CardChoicePlan).
extension BoardCardChoiceView {
    private enum ArenaZones { case scry, surveil, piles }

    private var arenaZones: ArenaZones? {
        guard let kind = draftKind else { return nil }
        if kind == .scry { return .scry }
        if kind == .selection, prompt.message.lowercased().contains("surveil") { return .surveil }
        // Fact or Fiction, Liliana: the cards you pick make the first pile, the rest the second.
        if kind == .selection, prompt.message.lowercased().contains("first pile") { return .piles }
        return nil
    }

    private var arenaTitle: String {
        let text = prompt.message.lowercased()
        switch draftKind {
        case .scry: return "Scry"
        case .topOrder: return "Order the top of your library"
        case .bottomOrder: return "Order the bottom of your library"
        default: break
        }
        if text.contains("surveil") { return "Surveil" }
        if text.contains("first pile") { return "Separate into two piles" }
        if text.contains("discard") { return "Discard" }
        if text.contains("search") || text.contains("from your library") { return "Search your library" }
        if text.contains("graveyard") { return "Choose from a graveyard" }
        if text.contains("exile") { return "Choose a card to exile" }
        return draftKind == .selection ? "Choose cards" : "Choose a card"
    }

    /// XMage's own words under the title, only when they add to it (what to search for, how many). Scry, surveil, piles
    /// and ordering say nothing more: the wells and the order badges show it (Caleb's copy rule, the judge 2026-10-22).
    private var arenaInstruction: String? {
        guard arenaZones == nil, draftKind != .topOrder, draftKind != .bottomOrder else { return nil }
        let message = PromptDisplayText.clean(CardChoicePlan.context(prompt))
        let words = message.trimmingCharacters(in: CharacterSet(charactersIn: ". ")).lowercased()
        return words.isEmpty || words == arenaTitle.lowercased() ? nil : message
    }

    private func arenaCardWidth(_ size: CGSize) -> CGFloat {
        if size.width > size.height {
            // The title starts under the opponent's medallion (safeArea.top(50)), so that much more is reserved.
            let reserved: CGFloat = 192 + (cards.count > 6 ? 46 : 0) + (targets.isEmpty ? 0 : 56) + (arenaZones != nil ? 30 : 0)
            return max(74, min(150, (size.height - reserved) / 1.4))
        }
        return arenaZones != nil ? min(112, (size.width - 72) / 3.2) : min(124, (size.width - 64) / 3)
    }

    /// Cards XMage lets you pick come first, as in the reference.
    private var arenaCards: [ZoneCard] {
        filteredCards.filter(\.isPromptSelectable) + filteredCards.filter { !$0.isPromptSelectable }
    }

    @ViewBuilder
    func arenaStage(_ size: CGSize) -> some View {
        let landscape = size.width > size.height
        let width = arenaCardWidth(size)
        let source = snapshot.stackTopFirst.first
        ZStack {
            ArenaDim.color.opacity(peeking ? 0 : LookSkin.look == .today ? 0.74 : ArenaDim.question).ignoresSafeArea()
                .allowsHitTesting(!peeking)
                .accessibilityHidden(true)
            VStack(spacing: landscape ? 6 : 10) {
                VStack(spacing: 4) {
                    Text(arenaTitle)
                        .font(ArenaMenuStyle.title(landscape ? 24 : 26))
                        .foregroundStyle(ArenaGlass.text)
                        .shadow(color: .black, radius: 2)
                        .accessibilityIdentifier("board.choice.title")
                    if let arenaInstruction {
                    Text(arenaInstruction)
                        .font(ArenaMenuStyle.font(13, .medium))
                        .foregroundStyle(ArenaGlass.text.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .padding(.horizontal, 24)
                        .accessibilityIdentifier("board.choice.header")
                    }
                }
                if cards.count > 6 {
                    TextField("Name, type or rules text", text: $search)
                        .focused($searchFocused)
                        .submitLabel(.done)
                        .onSubmit { searchFocused = false }
                        .modifier(TavernFieldChrome(tavern: true))
                        .frame(maxWidth: 360)
                        .accessibilityIdentifier("board.choice.search")
                }
                Group {
                    if let zones = arenaZones {
                        arenaZoneWells(zones, width: width, landscape: landscape,
                                       available: size.width - 40 - (landscape && source != nil ? 150 : 0))
                    } else {
                        arenaCardRow(width: width, landscape: landscape)
                    }
                }
                .frame(maxHeight: .infinity)
                if !targets.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) { ForEach(targets) { target in targetRow(target).frame(width: 220) } }
                            .padding(.horizontal, 24)
                            // A few stand in the middle, over the buttons.
                            .frame(minWidth: LookSkin.look == .today ? nil : size.width - (landscape ? 2 * safeArea.side + (source == nil ? 0 : 150) : 0))
                    }
                    .frame(maxHeight: 56)
                }
                arenaFooter
            }
            .padding(.top, safeArea.top(landscape ? 50 : 96))
            .padding(.horizontal, landscape ? safeArea.side : 0)
            .padding(.bottom, landscape ? 8 : 26)
            .padding(.trailing, landscape && source != nil ? 150 : 0)
            .opacity(peeking ? 0 : 1)
            .allowsHitTesting(!peeking)
            if landscape, let source, !peeking {
                arenaSource(source)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .padding(.trailing, 14)
            }
            ArenaPeekButton(peeking: $peeking, landscape: landscape, identifier: "board.choice.viewBattlefield")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Card choice dialog")
        .accessibilityIdentifier("board.choice.dialog")
        .accessibilityAddTraits(.isModal)
    }

    /// The spell or ability making you choose, as the reference shows it beside its browsers.
    private func arenaSource(_ object: XmageStackObject) -> some View {
        let size = CGSize(width: 124, height: 172)
        return Group {
            if ArenaStackCard.isAbility(object) || object.displaySourceCard == nil {
                ArenaAbilityCard(source: object.displaySourceCard, name: object.displaySourceCard == nil ? object.displayName : nil,
                                 text: object.rulesText ?? object.displayName, size: size)
            } else if let card = object.displaySourceCard {
                CardTile(card: card, selected: false, zoneName: "Stack", width: size.width, height: size.height, imageVariant: .inspection)
                    .allowsHitTesting(false)
            }
        }
        .shadow(color: .black.opacity(0.6), radius: 8, y: 4)
        .onCardInteraction(tap: { if let card = object.displaySourceCard { inspected = card } },
                           inspect: { if let card = object.displaySourceCard { inspected = card } },
                           release: { inspected = nil })
        .accessibilityLabel("Source: \(object.displayName)")
    }

    @ViewBuilder
    private func arenaCardRow(width: CGFloat, landscape: Bool) -> some View {
        if landscape {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(arenaCards) { card in arenaCard(card, width: width) }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 16)
            }
            .accessibilityIdentifier("board.choice.cards")
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(width), spacing: 12), count: 3), spacing: 18) {
                    ForEach(arenaCards) { card in arenaCard(card, width: width) }
                }
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("board.choice.cards")
        }
        if filteredCards.isEmpty && !search.isEmpty { emptySearch.frame(maxWidth: 360) }
    }

    /// Scry's Bottom and Top, surveil's Library and Graveyard: two wells side by side (stacked in portrait).
    private func arenaZoneWells(_ zones: ArenaZones, width: CGFloat, landscape: Bool, available: CGFloat) -> some View {
        let rest = selectableIDs.filter { !draftIDs.contains($0) }
        let left: (title: String, ids: [String], top: Bool)
        let right: (title: String, ids: [String], top: Bool)
        switch zones {
        case .scry: left = ("Bottom", draftIDs, false); right = ("Top", topIDs, true)
        case .surveil: left = ("Graveyard", draftIDs, false); right = ("Library", rest, true)
        case .piles: left = ("Pile 1", draftIDs, false); right = ("Pile 2", rest, true)
        }
        // Side by side, each well as wide as its cards (an empty one keeps room for one), the cards shrinking so all fit.
        let slots = CGFloat(max(1, left.ids.count) + max(1, right.ids.count))
        let fitted = landscape ? max(64, min(width, (available - 14 - 4 * 10) / slots - 10)) : width
        let layout = landscape ? AnyLayout(HStackLayout(alignment: .top, spacing: 14)) : AnyLayout(VStackLayout(spacing: 12))
        return layout {
            arenaWell(left.title, ids: left.ids, top: left.top, zones: zones, width: fitted, fill: !landscape)
            arenaWell(right.title, ids: right.ids, top: right.top, zones: zones, width: fitted, fill: !landscape)
        }
        .padding(.horizontal, 20)
    }

    private func arenaWell(_ title: String, ids: [String], top: Bool, zones: ArenaZones, width: CGFloat, fill: Bool) -> some View {
        VStack(spacing: 6) {
            Text(title.plated)
                .font(ArenaMenuStyle.font(13, .heavy)).plated(1.2)
                .foregroundStyle(ArenaMenuStyle.gold)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(ids, id: \.self) { id in
                        if let card = cards.first(where: { $0.id == id }) {
                            VStack(spacing: 4) {
                                arenaCard(card, width: width, number: zones == .scry && ids.count > 1 ? (ids.firstIndex(of: id) ?? 0) + 1 : nil)
                                if zones == .scry && ids.count > 1 { arenaMoveArrows(id, ids: ids, top: top) }
                            }
                        }
                    }
                    if ids.isEmpty {
                        // An empty well keeps its size; it says nothing (the card goes where you tap it).
                        Color.clear
                            .frame(width: width, height: width * 1.4 + (zones == .scry ? 34 : 0))
                    }
                }
                .padding(10)
                .frame(minWidth: fill ? nil : width + 20)
            }
            .frame(maxWidth: fill ? .infinity : CGFloat(max(1, ids.count)) * (width + 10) + 10)
            .background {
                if LookSkin.look != .today { LookWell() } else {
                    RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.35))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(ArenaGlass.hairline, lineWidth: 0.8).opacity(0.7))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .accessibilityIdentifier("board.choice.zone.\(title.lowercased())")
    }

    private func arenaMoveArrows(_ id: String, ids: [String], top: Bool) -> some View {
        let index = ids.firstIndex(of: id) ?? 0
        return HStack(spacing: 0) {
            Button("Move earlier", sign: "chevron.left") { move(id, by: -1, top: top) }
                .disabled(index == 0 || pendingActionId != nil)
            Button("Move later", sign: "chevron.right") { move(id, by: 1, top: top) }
                .disabled(index == ids.count - 1 || pendingActionId != nil)
        }
        .labelStyle(.iconOnly)
        .font(ArenaMenuStyle.label(13, .black))
        .tint(ArenaMenuStyle.gold)
        .frame(height: 30)
        .buttonStyle(.borderless)
        .controlSize(.small)
    }

    private func arenaCard(_ card: ZoneCard, width: CGFloat, number: Int? = nil) -> some View {
        let selectable = card.isPromptSelectable
        let picked = draftIDs.contains(card.id) || selectedID == card.id
        // Zones already say where a card goes; elsewhere a picked card rises in a gold glow with its order on a coin.
        let marked = arenaZones == nil && picked
        let order = arenaZones == nil && draftActive ? draftIDs.firstIndex(of: card.id).map { $0 + 1 } : number
        return VStack(spacing: 5) {
            CardTile(card: card, selected: false, legal: false, zoneName: "Choice", width: width, height: width * 1.4)
                .overlay {
                    RoundedRectangle(cornerRadius: width * 0.06)
                        .strokeBorder(marked ? Self.pickedLight : Color.white.opacity(selectable ? 0.35 : 0), lineWidth: marked ? 3 : 1)
                        .shadow(color: !marked ? .clear : LookSkin.look == .today ? Color(red: 1, green: 0.75, blue: 0.3) : Self.pickedLight, radius: 8)
                }
                .overlay(alignment: .top) {
                    if let order { ArenaCountBadge(count: order, size: 28).offset(y: -14) }
                    else if marked && !draftActive && LookSkin.look != .today {
                        Image(sign: "checkmark").font(.system(size: 14, weight: .heavy)).foregroundStyle(LookChip.words(on: true)).frame(width: 30, height: 28).background { LookChip(on: true) }.offset(y: -14)
                    } else if marked && !draftActive { Image(sign: "checkmark.circle.fill").font(.system(size: 24))
                        .foregroundStyle(Color(red: 1, green: 0.82, blue: 0.4)).background(Circle().fill(.black)).offset(y: -12) }
                }
                .opacity(selectable ? 1 : 0.42)
                .offset(y: marked ? -10 : 0)
                .shadow(color: .black.opacity(0.6), radius: 6, y: 4)
                .animation(.spring(response: 0.25, dampingFraction: 0.8), value: marked)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .onCardInteraction(tap: { toggleSelection(card.id) }, inspect: { inspected = card },
                           release: { if inspected?.id == card.id { inspected = nil } })
        .accessibilityLabel(Text(verbatim: "\(card.card.name), \(selectable ? "legal choice" : "not a legal choice")"))
        .accessibilityValue(Text(verbatim: selectionState(card.id)))
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityAction { toggleSelection(card.id) }
        .accessibilityAction(named: Text("Inspect card")) { inspected = card }
        .accessibilityIdentifier("board.choice.card.\(card.id)")
    }

    private var arenaCount: String? {
        guard draftKind == .selection, let bounds = CardChoicePlan.selectionBounds(prompt.message) else { return nil }
        if CardChoicePlan.isUnbounded(bounds) { return "\(draftIDs.count) chosen" }
        return bounds.0 == bounds.1 ? "\(draftIDs.count) of \(bounds.1)" : "\(draftIDs.count) · choose \(bounds.0)–\(bounds.1)"
    }

    private var arenaFooter: some View {
        HStack(spacing: 12) {
            if draftKind == .selection, let bounds = CardChoicePlan.selectionBounds(prompt.message) {
                if bounds.1 >= selectableIDs.count, draftIDs.count < selectableIDs.count, selectableIDs.count > 1, arenaZones == nil {
                    Button("Select all") { draftIDs = selectableIDs }
                        .buttonStyle(ArenaPlaqueButtonStyle(kind: .secondary, fontSize: 14))
                        .frame(width: 120, height: 40)
                        .accessibilityIdentifier("board.choice.selectAll")
                }
                if !draftIDs.isEmpty, arenaZones == nil {
                    Button("Clear") { draftIDs = [] }
                        .buttonStyle(ArenaPlaqueButtonStyle(kind: .secondary, fontSize: 14))
                        .frame(width: 100, height: 40)
                        .accessibilityIdentifier("board.choice.clearSelection")
                }
            }
            ForEach(draftActive ? [] : completionActions) { action in
                // XMage's "Done" here finishes without a card.
                Button(action.label.lowercased() == "done" ? "Choose none" : action.label) { runAction(action) }
                    .buttonStyle(ArenaPlaqueButtonStyle(kind: .secondary, fontSize: 15))
                    .frame(width: 130, height: 40)
                    .disabled(pendingActionId != nil)
                    .accessibilityIdentifier("board.choice.done")
            }
            Button(action: confirmSelection) {
                VStack(spacing: 0) {
                    Text(draftActive || selected != nil ? "Done" : targets.isEmpty ? "Choose a card" : "Choose one")
                    if let arenaCount { Text(arenaCount.plated).font(ArenaMenuStyle.title(.plate(8), .heavy)).opacity(0.85) }
                }
                // Ink's stroke rises to the right: two lines sit low on it, clear of its upper edge.
                .padding(.top, arenaCount != nil && LookSkin.look == .ink ? 9 : 0)
            }
            .buttonStyle(ArenaPlaqueButtonStyle(kind: .primary, fontSize: 16))
            // A new look's small letters are larger: two lines need the room.
            .frame(width: 170, height: arenaCount == nil || LookSkin.look == .today ? 42 : LookSkin.look == .ink ? 66 : 56)
            .disabled((!draftActive && selected == nil) || pendingActionId != nil ||
                      (draftKind == .selection && !draftCountIsValid) ||
                      (draftKind == .topOrder || draftKind == .bottomOrder) && draftIDs.count != selectableIDs.count)
            .accessibilityValue(Text(verbatim: selected?.label ?? "No selection"))
            .accessibilityIdentifier("board.choice.confirm")
            if pendingActionId != nil {
                ProgressView().tint(ArenaGlass.text)
            }
        }
    }
}

