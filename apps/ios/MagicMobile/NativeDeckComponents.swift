import SwiftUI
import UIKit

/// Presentation components shared by the saved-deck browser and durable draft editor.
struct NativeDeckCover: View {
    let record: DeckLibraryRecord
    let selected: Bool

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            NativeDeckCardImage(name: record.commander?.cardName ?? record.entries.first?.cardName ?? "",
                                contentMode: .fill)
                .frame(height: 200).clipped()
            LinearGradient(colors: [.clear, .black.opacity(0.92)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .top) {
                    Text(record.name).font(.headline).lineLimit(2)
                    Spacer(minLength: 0)
                    if selected { Image(sign: "checkmark.circle.fill").foregroundStyle(MagicPalette.antiqueGold) }
                }
                Text("Commander · \(CardCountText.label(record.cardCount))").font(.caption)
            }.foregroundStyle(.white).padding(12)
        }
        .frame(height: 200)
        .background(ArenaMenuStyle.veil(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(selected ? MagicPalette.antiqueGold : .white.opacity(0.12)))
        .contentShape(Rectangle())
    }
}

struct NativeDeckManaCost: View {
    let cost: String?
    private var symbols: [String] {
        guard let cost else { return [] }
        return cost.split(separator: "{").compactMap { token in
            guard let end = token.firstIndex(of: "}") else { return nil }
            return String(token[..<end])
        }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            symbolsRow
            Text(cost?.replacingOccurrences(of: "{*}", with: " // ") ?? "")
                .font(.caption).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(cost.map { "Mana cost \($0.replacingOccurrences(of: "{*}", with: " // "))" } ?? "Mana cost unavailable")
    }

    private var symbolsRow: some View {
        HStack(spacing: 3) {
            ForEach(Array(symbols.enumerated()), id: \.offset) { _, symbol in
                if symbol == "*" {
                    Text("//").font(.caption).foregroundStyle(.secondary)
                } else if ["W", "U", "B", "R", "G", "C"].contains(symbol) {
                    ManaSymbolView(symbol: symbol, size: 19)
                } else {
                    Text(symbol).font(.board(11, .bold, design: .rounded))
                        .foregroundStyle(.black).frame(minWidth: 19, minHeight: 19)
                        .padding(.horizontal, symbol.count > 1 ? 3 : 0)
                        .background(Color.gray.opacity(0.7), in: Capsule())
                }
            }
        }
    }

}

struct NativeDeckCardRow: View {
    let name: String
    let quantity: Int
    var manaCost: String? = nil
    var typeLine: String? = nil
    let inspect: () -> Void
    var decrease: (() -> Void)? = nil
    var increase: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 8) {
            Button(action: inspect) {
                HStack(spacing: 10) {
                    NativeCardArtworkView(name: name, variant: .board) { _, _ in
                        Image(sign: "rectangle.portrait")
                            .font(.title3).foregroundStyle(MagicPalette.parchment.opacity(0.7))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(ArenaMenuStyle.veil(0.06))
                    }
                        .frame(width: 43, height: 60)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(MagicPalette.parchment)
                            .fixedSize(horizontal: false, vertical: true)
                        if let manaCost, !manaCost.isEmpty { NativeDeckManaCost(cost: manaCost) }
                        else if let typeLine { Text(typeLine).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("nativeDeck.inspect.\(name)")
                .accessibilityValue("\(quantity) copies")
            if decrease != nil || increase != nil {
                VStack(spacing: 0) {
                    Text("\(quantity)").font(.subheadline.bold()).monospacedDigit()
                        .accessibilityLabel("Quantity \(quantity)")
                    HStack(spacing: 0) {
                        Button { decrease?() } label: { Image(sign: "minus").frame(width: 44, height: 44) }
                            .disabled(decrease == nil).accessibilityLabel("Remove one \(name)")
                        Button { increase?() } label: { Image(sign: "plus").frame(width: 44, height: 44) }
                            .disabled(increase == nil).accessibilityLabel("Add one \(name)")
                    }.buttonStyle(.borderless)
                }
            } else {
                Text("\(quantity)×").font(.subheadline.bold()).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 5)
    }
}

struct NativeDeckGroupHeader: View {
    let title: String
    let count: Int
    var body: some View {
        HStack {
            Text(title).font(.subheadline.bold())
            Spacer()
            Text(CardCountText.label(count)).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .background(ArenaMenuStyle.veil(0.07), in: RoundedRectangle(cornerRadius: 6))
    }
}

struct NativeDeckFilterBar: View {
    @Binding var cardType: String
    @Binding var color: String
    var body: some View {
        HStack {
            Picker("Card type", selection: $cardType) {
                Text("All types").tag("")
                ForEach(["Creature", "Instant", "Sorcery", "Artifact", "Enchantment", "Planeswalker", "Land", "Battle"], id: \.self) {
                    Text($0).tag($0)
                }
            }
            Picker("Printed colors (exact)", selection: $color) {
                Text("All colors").tag("")
                Text("White only").tag("W"); Text("Blue only").tag("U"); Text("Black only").tag("B")
                Text("Red only").tag("R"); Text("Green only").tag("G"); Text("Colorless").tag("C")
            }
            Spacer(minLength: 0)
            if !cardType.isEmpty || !color.isEmpty {
                Button("Clear") { cardType = ""; color = "" }
            }
        }.pickerStyle(.menu).font(.caption).frame(minHeight: 44)
    }
}

struct NativeDeckBasicLandTools: View {
    let count: (String) -> Int
    let supported: (String) -> Bool
    let change: (String, Int) -> Void
    let canAdd: Bool

    var body: some View {
        DisclosureGroup("Basic lands · manual counts") {
            Text("Changes only these main-deck basics. No suggested total or automatic balancing.")
                .font(.caption).foregroundStyle(.secondary).padding(.vertical, 6)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 90))], spacing: 8) {
                ForEach(NativeDeckDraft.basicLandNames, id: \.self) { name in
                    VStack(spacing: 3) {
                        Text(name).font(.caption.bold())
                        Text("\(count(name))").font(.title3.bold()).monospacedDigit()
                        HStack(spacing: 0) {
                            Button { change(name, -1) } label: { Image(sign: "minus").frame(width: 44, height: 44) }
                                .disabled(count(name) == 0).accessibilityLabel("Remove one basic \(name)")
                                .accessibilityIdentifier("nativeDeck.basic.remove.\(name)")
                            Button { change(name, 1) } label: { Image(sign: "plus").frame(width: 44, height: 44) }
                                .disabled(!supported(name) || !canAdd).accessibilityLabel("Add one basic \(name)")
                                .accessibilityIdentifier("nativeDeck.basic.add.\(name)")
                        }.buttonStyle(.borderless)
                    }.padding(.top, 8).background(ArenaMenuStyle.veil(0.05), in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }.font(.subheadline.weight(.semibold))
    }
}

struct NativeDeckStatsPanel: View {
    let statistics: NativeDeckMetadataCatalogue.Statistics
    let types: [String: Int]
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Main deck only · \(CardCountText.label(statistics.cardCount))").font(.headline)
            Text("Commander, companion and other sections excluded: \(CardCountText.label(statistics.excludedCardCount)).")
                .font(.caption).foregroundStyle(.secondary)
            Text("Mana value · nonlands").font(.headline)
            let curve = statistics.manaCurve
            let maximum = max(curve.values.max() ?? 0, 1)
            if !curve.isEmpty { ScrollView(.horizontal) {
              HStack(alignment: .bottom, spacing: 12) {
                ForEach(curve.keys.sorted(), id: \.self) { value in
                    VStack(spacing: 6) {
                        Text("\(curve[value] ?? 0)").font(.caption).monospacedDigit()
                        RoundedRectangle(cornerRadius: 4).fill(MagicPalette.antiqueGold)
                            .frame(height: max(2, CGFloat(curve[value] ?? 0) / CGFloat(maximum) * 140))
                        Text(value.formatted()).font(.caption)
                    }.frame(width: 38)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Mana value \(value.formatted()): \(CardCountText.label(curve[value] ?? 0))")
                }
              }.frame(height: 180, alignment: .bottom)
            } }
            if curve.isEmpty { Text("No known nonland mana values in the main deck.").font(.caption).foregroundStyle(.secondary) }
            if let average = statistics.averageManaValue { LabeledContent("Average nonland mana value", value: average.formatted(.number.precision(.fractionLength(2)))) }
            LabeledContent("Lands", value: String(statistics.landCount))
            Text("Card types").font(.headline)
            ForEach(types.keys.sorted(), id: \.self) { type in
                HStack { Text(type); Spacer(); Text("\(types[type] ?? 0)").monospacedDigit() }
                    .font(.subheadline)
            }
            if !statistics.manaSymbolCounts.isEmpty {
                Text("Printed mana symbols").font(.headline)
                ForEach(statistics.manaSymbolCounts.keys.sorted(), id: \.self) { symbol in
                    HStack {
                        NativeDeckManaCost(cost: "{\(symbol)}")
                        Spacer()
                        Text("\(statistics.manaSymbolCounts[symbol] ?? 0) occurrences").font(.subheadline).monospacedDigit()
                    }
                }
                Text("Counts printed symbols across card quantities. Hybrid symbols stay separate; a generic number is one symbol, not one mana. This is not mana production.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("Counts include quantities. Multitype cards can appear in more than one type total. Unknown type: \(statistics.unknownTypeCount); unknown mana value: \(statistics.unknownManaValueCount); unknown mana cost: \(statistics.unknownManaCostCount). Unknown types are excluded from the curve. These statistics do not certify legality or predict mana production.")
                .font(.caption).foregroundStyle(.secondary)
        }.padding(16).background(ArenaMenuStyle.veil(0.05), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct NativeDeckStatisticsView: View {
    let deck: DeckList
    let metadata: NativeDeckMetadataCatalogue?
    var body: some View {
        if let metadata {
            switch Result(catching: { try metadata.statistics(for: deck) }) {
            case .success(let statistics):
                NativeDeckStatsPanel(statistics: statistics, types: typeCounts(metadata))
            case .failure(let error): Text(error.localizedDescription).foregroundStyle(MagicPalette.warningAmber)
            }
        } else {
            Text("Local card metadata is unavailable. No statistics are inferred.").foregroundStyle(.secondary)
        }
    }

    private func typeCounts(_ metadata: NativeDeckMetadataCatalogue) -> [String: Int] {
        var counts: [String: Int] = [:]
        for entry in deck.entries where ["main", "deck"].contains(entry.section.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) {
            for type in metadata.card(named: entry.cardName)?.types ?? [] { counts[type.capitalized, default: 0] += entry.quantity }
        }
        return counts
    }
}

/// View-only grouping/filtering; never changes names, sections, quantities or commander roles.
enum NativeDeckDisplay {
    static func matches(name: String, query: String, type: String, color: String, metadata: NativeDeckMetadataCatalogue?) -> Bool {
        let card = metadata?.card(named: name)
        let nameMatches = query.isEmpty || name.localizedCaseInsensitiveContains(query) || card?.oracleText?.localizedCaseInsensitiveContains(query) == true
        let typeMatches = type.isEmpty || card?.typeLine?.localizedCaseInsensitiveContains(type) == true
        let colors: Set<String>? = card?.colors.map { Set($0) }
        let colorMatches = color.isEmpty || colors == (color == "C" ? Set<String>() : Set([color]))
        return nameMatches && typeMatches && colorMatches
    }

    static func group(section: String, primary: Bool, card: NativeDeckMetadataCatalogue.Card?) -> String {
        if primary { return "Commander" }
        switch section.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "commander", "commanders": return "Commander"
        case "companion", "companions": return "Companion"
        case "deck", "main":
            for type in ["CREATURE", "PLANESWALKER", "INSTANT", "SORCERY", "ARTIFACT", "ENCHANTMENT", "LAND", "BATTLE"] {
                if card?.types?.contains(type) == true { return type.capitalized }
            }
            return "Main · other / unknown type"
        default: return section.capitalized
        }
    }

    static func groupOrder(_ left: String, _ right: String) -> Bool {
        let order = ["Commander", "Companion", "Creature", "Planeswalker", "Instant", "Sorcery", "Artifact", "Enchantment", "Land", "Battle"]
        let a = order.firstIndex(of: left) ?? order.count
        let b = order.firstIndex(of: right) ?? order.count
        return a == b ? left < right : a < b
    }
}

struct NativeArtworkPreferenceView: View {
    @AppStorage(NativeArtworkPreference.key) private var remoteArtwork = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TavernToggle(title: "Scryfall live images", isOn: $remoteArtwork, identifier: "nativeArtwork.downloads")
            Text("Show saved art first, then sharper images online. Offline download quality stays unchanged.")
                .font(.caption).foregroundStyle(.secondary)
            Text("Scryfall receives card names—including your hand—and your IP address.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct NativeDeckCardImage: View {
    let name: String
    var inspection = false
    var contentMode: ContentMode = .fit
    var body: some View {
        NativeCardArtworkView(name: name, variant: inspection ? .inspection : .board, contentMode: contentMode) { _, failed in
            VStack(spacing: 10) {
                Image(sign: "rectangle.portrait.on.rectangle.portrait").font(.largeTitle)
                Text(name.isEmpty ? "Your next deck" : name).font(.caption.bold()).multilineTextAlignment(.center)
                Text(failed ? "Artwork unavailable" : "Artwork downloads are optional").font(.caption2)
            }.padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
                .foregroundStyle(MagicPalette.parchment)
                .background(ArenaMenuStyle.veil(0.06), in: RoundedRectangle(cornerRadius: 10))
        }.accessibilityElement(children: .ignore).accessibilityLabel(name.isEmpty ? "Deck cover" : name)
    }
}

enum NativeCardArtworkPolicy {
    static func permitsLookup(card: ZoneCard) -> Bool {
        permitsLookup(name: card.card.name) &&
            (card.card.faceDown == true || !(card.cardIcons ?? []).contains { $0.iconType.uppercased() == "OTHER_FACEDOWN" })
    }

    static func permitsLookup(name: String) -> Bool {
        NativeDeckArtwork.permitsSourceName(name)
    }

    /// A card nobody may look at here (a face-down permanent, a hidden library card) shows our card back; a card whose
    /// details didn't arrive keeps its placeholder.
    static func showsBack(card: ZoneCard) -> Bool {
        let name = card.card.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return ["hidden card", "face-down card", "face down card", "face-down", "face down"].contains(name)
            || (card.card.faceDown != true && (card.cardIcons ?? []).contains { $0.iconType.uppercased() == "OTHER_FACEDOWN" })
    }
}

/// The one consent-aware artwork route for native deck and gameplay cards.
/// AppStorage inherits the native root's default store, including isolated UI-test suites.
struct NativeCardArtworkView<Placeholder: View>: View {
    let name: String
    let variant: CardImageCacheVariant
    var contentMode: ContentMode = .fit
    var artOnly = false
    var tokenTypeLine: String? = nil
    var tokenOracleText: String? = nil
    var tokenPower: String? = nil
    var tokenToughness: String? = nil
    var tokenColors: [String]? = nil
    /// Supply only an explicitly identified, visible card that the token copies.
    var tokenSourceName: String? = nil
    /// Which printing's art to draw. By default the player's choice for this card name; a deck row
    /// passes its own (or `.exact(nil)` for the default art) so another deck's choice never shows there.
    var art: CardArtSelection = .active
    /// Told the picture this view settled on, once nothing better is coming (ArenaCardFace draws its card from it).
    var settled: ((UIImage) -> Void)? = nil
    @ViewBuilder let placeholder: (_ loading: Bool, _ failed: Bool) -> Placeholder
    @AppStorage(NativeArtworkPreference.key) private var remoteArtwork = false
    @Environment(\.artBand) private var band
    @Environment(\.artEye) private var eye
    @State private var artwork: UIImage?
    @State private var completedRequest: Request?
    @State private var failedRequest: Request?
    @State private var downloadRevision = 0
    /// The same card's previous picture, shown while a refreshed one loads (a finished download, a
    /// changed artwork setting), so the card never blinks to its placeholder in between.
    @State private var stale: (subject: NSString, image: UIImage)?

    private struct Request: Hashable {
        let name: String
        var variant: NativeDeckArtwork.Variant
        let allowNetwork: Bool
        let tokenTypeLine: String?
        let tokenOracleText: String?
        let tokenPower: String?
        let tokenToughness: String?
        let tokenColors: [String]?
        let tokenSourceName: String?
        let downloadRevision: Int
        let artOnly: Bool
        /// The chosen printing this card is drawn from; nil is the card's default art.
        let art: CardArtChoices.Selection?
        /// The player's own picture for this card (CustomCardArt), by revision; nil when it has none.
        let customArt: String?

        /// The chosen printing in a key; empty for the card's default art.
        private var artKey: String {
            guard let art else { return "" }
            return art.printing.key + (art.back ? ":back" : "")
        }
        private var customKey: String { customArt.map { "custom:" + $0 } ?? "" }
        /// Names the decoded image in NativeArtworkMemory (everything that decides the pixels shown).
        var memoryKey: NSString {
            let parts: [String] = [name, variant.rawValue, allowNetwork ? "n" : "l", artOnly ? "a" : "f", tokenTypeLine ?? "", tokenOracleText ?? "",
                                   tokenPower ?? "", tokenToughness ?? "", (tokenColors ?? []).joined(separator: ","), tokenSourceName ?? "", artKey, customKey]
            return parts.joined(separator: "\u{1F}") as NSString
        }
        /// A whole card at inspection size is large: the last few are kept apart, so they never push the table's pictures out.
        var isLarge: Bool { variant == .inspection && !artOnly }
        /// The same picture at table size: it stands in while the large one is read, so a card held up is never blank.
        var small: Request { var small = self; small.variant = .board; return small }
        /// Which card and crop this is, whatever the download state: two requests with one subject
        /// show the same card.
        var subject: NSString {
            let parts: [String] = [name, variant.rawValue, artOnly ? "a" : "f", tokenTypeLine ?? "", tokenOracleText ?? "",
                                   tokenPower ?? "", tokenToughness ?? "", (tokenColors ?? []).joined(separator: ","), tokenSourceName ?? "", artKey, customKey]
            return parts.joined(separator: "\u{1F}") as NSString
        }
    }

    /// The printing this view draws: an exact one, else the player's choice for this card (for a token
    /// copy, for the card it copies). Real tokens have no printing to choose.
    private var chosenArt: CardArtChoices.Selection? {
        if case .exact(let printing) = art, tokenTypeLine == nil { return printing.map { .init(printing: $0, back: false) } }
        if case .exactBack(let printing) = art, tokenTypeLine == nil { return .init(printing: printing, back: true) }
        let subject = tokenTypeLine == nil ? name : tokenSourceName
        guard let subject, NativeDeckArtwork.permitsSourceName(subject) else { return nil }
        return CardArtChoices.shared.selection(forName: subject)
    }

    var body: some View {
        let request = Request(name: name, variant: variant == .inspection ? .inspection : .board,
                              allowNetwork: remoteArtwork, tokenTypeLine: tokenTypeLine, tokenOracleText: tokenOracleText,
                              tokenPower: tokenPower, tokenToughness: tokenToughness, tokenColors: tokenColors,
                              tokenSourceName: tokenSourceName,
                              downloadRevision: downloadRevision, artOnly: artOnly, art: chosenArt,
                              customArt: tokenTypeLine == nil && NativeCardArtworkPolicy.permitsLookup(name: name)
                                  ? CustomCardArt.shared.revision(forName: name) : nil)
        let permitted = NativeCardArtworkPolicy.permitsLookup(name: name)
        // A card seen before shows from memory in its first frame, before the task below runs.
        let shown: UIImage? = !permitted ? nil
            : (completedRequest == request ? artwork : nil)
                ?? NativeArtworkMemory.shared.image(request.memoryKey)
                ?? (completedRequest != request && stale?.subject == request.subject ? stale?.image : nil)
                ?? (request.variant == .inspection ? NativeArtworkMemory.shared.image(request.small.memoryKey) : nil)
        Group {
            if let shown {
                let picture = Image(uiImage: shown).resizable().aspectRatio(contentMode: contentMode)
                if artOnly, contentMode == .fill { FocusedArt(head: ArtFocus.head(shown), band: band, eye: eye) { picture } } else { picture }
            } else {
                placeholder(permitted && remoteArtwork && completedRequest != request && failedRequest != request,
                            permitted && failedRequest == request)
            }
        }
            .onReceive(NotificationCenter.default.publisher(for: NativeAssetDownloads.didFinish)) { _ in
                NativeArtworkMemory.shared.remove(request.memoryKey)
                downloadRevision += 1
            }
            .onReceive(NotificationCenter.default.publisher(for: NativeAssetStore.didStoreArtwork).receive(on: RunLoop.main)) { note in
                guard let key = note.userInfo?["key"] as? String else { return }
                if NativeAssetStore.artworkChangeAffects(key: key, storedName: note.userInfo?["name"] as? String,
                                                       name: name, isToken: tokenTypeLine != nil, sourceName: tokenSourceName,
                                                       printing: request.art?.printing, back: request.art?.back ?? false) {
                    NativeArtworkMemory.shared.remove(request.memoryKey)
                    downloadRevision += 1
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: CustomCardArt.didChange)) { _ in downloadRevision += 1 }
            // The player chose other art for this card (or cleared the choice) while it was showing.
            .onReceive(NotificationCenter.default.publisher(for: CardArtChoices.didChange).receive(on: RunLoop.main)) { _ in
                if case .active = art, chosenArt != request.art { downloadRevision += 1 }
            }
            .task(id: request) {
                guard permitted else { artwork = nil; completedRequest = nil; failedRequest = nil; return }
                defer { if !Task.isCancelled, completedRequest == request, let artwork { settled?(artwork) } }
                if let remembered = NativeArtworkMemory.shared.image(request.memoryKey) {
                    artwork = remembered; completedRequest = request; failedRequest = nil
                    return
                }
                // The picture already showing for this card stays up until the refreshed one is decided.
                if let artwork, let completedRequest, completedRequest.subject == request.subject {
                    stale = (request.subject, artwork)
                } else if stale?.subject != request.subject {
                    stale = nil
                }
                defer { if !Task.isCancelled { stale = nil } }
                artwork = nil; completedRequest = nil; failedRequest = nil
                // Copy-token art is always the illustration alone, even without `artOnly`:
                // TokenCopyCardFace draws the token's own name, type line and live stats around it,
                // and the printed source card (whose name or stats can differ) never shows.
                let illustration = artOnly || tokenSourceName != nil
                let name = name
                let picture = request.customArt == nil ? nil
                    : await Task.detached(priority: .userInitiated) { CustomCardArt.shared.image(forName: name) }.value
                // CardImageURL only supplies art an earlier build saved on this phone; it never fetches.
                if tokenTypeLine == nil, request.art == nil, let url = CardImageURL.image(name, variant: variant), url.isFileURL,
                   let (data, image) = await NativeArtworkDecoding.localImage(at: url, variant: request.variant, illustration: illustration, picture: picture) {
                    guard !Task.isCancelled else { return }
                    artwork = image; completedRequest = request
                    let quality: NativeArtworkQuality = request.variant == .inspection ? .high : .standard
                    if !request.allowNetwork || quality.accepts(data) {
                        NativeArtworkMemory.shared.store(image, for: request.memoryKey, subject: tokenSourceName ?? name, large: request.isLarge)
                        return
                    }
                    // Keep a safe low-resolution image visible offline or if upgrade fails.
                } else if tokenTypeLine == nil, request.art == nil, request.variant == .inspection,
                          let url = CardImageURL.image(name, variant: .board), url.isFileURL,
                          let (_, image) = await NativeArtworkDecoding.localImage(at: url, variant: .inspection, illustration: illustration, picture: picture) {
                    guard !Task.isCancelled else { return }
                    artwork = image; completedRequest = request
                }
                do {
                    if artwork == nil,
                       let cached = try await NativeDeckArtwork.shared.imageData(name: name, variant: .board, allowNetwork: false,
                                                                                tokenTypeLine: tokenTypeLine, tokenOracleText: tokenOracleText,
                                                                                tokenPower: tokenPower, tokenToughness: tokenToughness, tokenColors: tokenColors,
                                                                                tokenSourceName: tokenSourceName, art: request.art,
                                                                                defaultArtFallback: !request.allowNetwork),
                       let image = await NativeArtworkDecoding.image(cached, variant: .inspection, illustration: illustration, picture: picture) {
                        try Task.checkCancellation()
                        artwork = image; completedRequest = request
                    }
                    guard !Task.isCancelled, request.allowNetwork == remoteArtwork else { return }
                    let data = try await NativeDeckArtwork.shared.imageData(name: name, variant: request.variant, allowNetwork: request.allowNetwork,
                                                                           tokenTypeLine: tokenTypeLine, tokenOracleText: tokenOracleText,
                                                                           tokenPower: tokenPower, tokenToughness: tokenToughness, tokenColors: tokenColors,
                                                                           tokenSourceName: tokenSourceName, art: request.art)
                    try Task.checkCancellation()
                    guard request.allowNetwork == remoteArtwork else { return }
                    if let data, let image = await NativeArtworkDecoding.image(data, variant: request.variant, illustration: illustration, picture: picture) {
                        try Task.checkCancellation()
                        artwork = image
                    }
                    completedRequest = request
                    failedRequest = request.allowNetwork && artwork == nil ? request : nil
                    if let artwork { NativeArtworkMemory.shared.store(artwork, for: request.memoryKey, subject: tokenSourceName ?? name, large: request.isLarge) }
                } catch is CancellationError { } catch {
                    guard !Task.isCancelled else { return }
                    failedRequest = request
                }
            }
    }
}

/// Reading and decoding card art off the main thread: a board or a deck page of cards appearing at
/// once no longer stalls frames while each image is decoded.
enum NativeArtworkDecoding {
    /// `picture` is the player's own art for the card (CustomCardArt), laid over the art box before any crop.
    static func image(_ data: Data, variant: NativeDeckArtwork.Variant, illustration: Bool, picture: CGImage? = nil) async -> UIImage? {
        let image = await Task.detached(priority: .userInitiated) { decoded(data, variant: variant, illustration: illustration, picture: picture) }.value
        if illustration, let image { await ArtFocus.note(image) }
        return image
    }

    /// Art an earlier build saved on this phone, with its bytes (for the quality check).
    static func localImage(at url: URL, variant: NativeDeckArtwork.Variant, illustration: Bool, picture: CGImage? = nil) async -> (Data, UIImage)? {
        let found = await Task.detached(priority: .userInitiated) { () -> (Data, UIImage)? in
            guard let data = NativeDeckArtwork.localImageData(at: url),
                  let image = decoded(data, variant: variant, illustration: illustration, picture: picture) else { return nil }
            return (data, image)
        }.value
        if illustration, let found { await ArtFocus.note(found.1) }
        return found
    }

    private static func decoded(_ data: Data, variant: NativeDeckArtwork.Variant, illustration: Bool, picture: CGImage?) -> UIImage? {
        guard var image = NativeDeckArtwork.decodedImage(data, variant: variant) else { return nil }
        if let picture, let composed = CustomCardArt.compose(image, picture: picture) { image = composed }
        return UIImage(cgImage: illustration ? (NativeDeckArtwork.illustrationImage(image) ?? image) : image)
    }
}

/// Decoded card art kept for reuse (board sizes only): a card that scrolls back into view or moves
/// between zones shows at once instead of being read and decoded again. iOS trims it under memory
/// pressure; it is emptied in the background and whenever new artwork is stored.
final class NativeArtworkMemory: @unchecked Sendable {
    static let shared = NativeArtworkMemory()
    private let cache = NSCache<NSString, UIImage>()
    /// Whole cards at inspection size: the one being read and its neighbours in the hand.
    private let large = NSCache<NSString, UIImage>()
    /// The keys kept for each card the store names, so a picture that was stored again forgets that card and no other (a flying card
    /// whose picture was forgotten for another's sake flew dark).
    private var keys: [String: Set<NSString>] = [:]
    private let lock = NSLock()
    private var observers: [NSObjectProtocol] = []

    private init() {
        // About fifty board-size cards beyond the ones on screen (which their views hold anyway).
        cache.totalCostLimit = 64 * 1024 * 1024
        large.totalCostLimit = 32 * 1024 * 1024
        observers.append(NotificationCenter.default.addObserver(forName: NativeAssetDownloads.didFinish, object: nil, queue: nil) { [weak self] _ in
            self?.purge()
        })
        observers.append(NotificationCenter.default.addObserver(forName: NativeAssetStore.didStoreArtwork, object: nil, queue: nil) { [weak self] note in
            self?.forget(stored: note.userInfo?["key"] as? String ?? "")
        })
    }

    /// A card's usual picture ("card:<name>") was stored: only views of that card are stale. A token's or a chosen printing's
    /// may be any view's, so everything goes.
    func forget(stored key: String) {
        guard key.hasPrefix("card:") else { purge(); return }
        lock.lock()
        let stale = keys.removeValue(forKey: key) ?? []
        lock.unlock()
        stale.forEach(remove)
    }

    func image(_ key: NSString) -> UIImage? { cache.object(forKey: key) ?? large.object(forKey: key) }

    /// `subject`: the card whose stored picture this is (a token copy's is the card it copies).
    func store(_ image: UIImage, for key: NSString, subject: String, large isLarge: Bool = false) {
        lock.lock()
        keys[NativeAssetStore.cardKey(subject), default: []].insert(key)
        lock.unlock()
        (isLarge ? large : cache).setObject(image, forKey: key, cost: image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0)
    }

    func remove(_ key: NSString) {
        cache.removeObject(forKey: key)
        large.removeObject(forKey: key)
    }
    func purge() {
        cache.removeAllObjects()
        large.removeAllObjects()
    }
}

extension NativeCardArtworkView {
    /// A game card's artwork. A token looks up its public template (the battlefield card's
    /// `tokenArtwork`, else its live face), and a token copy its explicitly identified source.
    init(card: ZoneCard, variant: CardImageCacheVariant, contentMode: ContentMode = .fit, artOnly: Bool = false,
         settled: ((UIImage) -> Void)? = nil, @ViewBuilder placeholder: @escaping (_ loading: Bool, _ failed: Bool) -> Placeholder) {
        let token = card.card.isToken == true
        self.init(name: card.card.name, variant: variant, contentMode: contentMode, artOnly: artOnly,
                  tokenTypeLine: token ? (card.card.tokenArtwork?.typeLine ?? card.card.typeLine) : nil,
                  tokenOracleText: token ? (card.card.tokenArtwork?.oracleText ?? card.card.oracleText) : nil,
                  tokenPower: token ? (card.card.tokenArtwork?.power ?? card.displayPower) : nil,
                  tokenToughness: token ? (card.card.tokenArtwork?.toughness ?? card.displayToughness) : nil,
                  tokenColors: token ? (card.card.tokenArtwork?.colors ?? card.card.tokenColors) : nil,
                  tokenSourceName: token ? card.card.copySourceArtworkName : nil,
                  settled: settled, placeholder: placeholder)
    }
}

/// Keeps the table-size art of cards that may come to the table next in memory, so a card that flies or lands has its picture
/// from its first frame. Draws nothing and runs nothing once they are read.
struct ArtworkReadyView: View {
    let cards: [ZoneCard]

    var body: some View {
        ZStack {
            ForEach(cards.filter { NativeCardArtworkPolicy.permitsLookup(card: $0) && !NativeCardArtworkPolicy.showsBack(card: $0) }) { card in
                NativeCardArtworkView(card: card, variant: .board, contentMode: .fill, artOnly: true) { _, _ in Color.clear }
            }
        }
        .frame(width: 1, height: 1).clipped().opacity(0).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A double-faced card turning over: the front until the turn passes edge-on, then the back.
/// With Reduce Motion the faces cross-fade instead.
struct CardFlipView<Front: View, Back: View>: View {
    let flipped: Bool
    @ViewBuilder let front: () -> Front
    @ViewBuilder let back: () -> Back
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            front()
                .opacity(flipped ? 0 : 1)
                .rotation3DEffect(.degrees(reduceMotion || !flipped ? 0 : -180), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
                .accessibilityHidden(flipped)
            back()
                .opacity(flipped ? 1 : 0)
                .rotation3DEffect(.degrees(reduceMotion || flipped ? 0 : 180), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
                .accessibilityHidden(!flipped)
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.82), value: flipped)
    }
}
