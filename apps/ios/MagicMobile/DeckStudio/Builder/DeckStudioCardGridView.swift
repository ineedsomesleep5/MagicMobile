import SwiftUI

/// A card at whatever width its place gives it, as the showcase face; with no downloaded art its colours stand in.
struct DeckStudioCardImageTile: View {
    let name: String
    let card: NativeDeckMetadataCatalogue.Card?
    var art: CardArtSelection = .active
    var body: some View {
        GeometryReader { proxy in
            ShowcaseCard(name: name, card: card, width: proxy.size.width, style: .fitting(proxy.size.width), art: art)
        }
        .aspectRatio(1 / ShowcaseCard.aspect, contentMode: .fit)
    }
}

/// The long-press preview: the card at a readable size.
struct DeckStudioCardPreview: View {
    let name: String
    let card: NativeDeckMetadataCatalogue.Card?
    var art: CardArtSelection = .active
    var body: some View {
        ShowcaseCard(name: name, card: card, width: 300, art: art)
           .padding(8).background(GrimoirePaper.piece)
            .preferredColorScheme(ArenaMenuStyle.scheme).grimoirePage(.loose)
    }
}

/// Inline quick-check badges on a Cards row or grid tile.
struct DeckStudioIssueBadges: View {
    let issues: [DeckStudioPreflight.Issue]
    var body: some View {
        if !issues.isEmpty {
            HStack(spacing: 4) {
                ForEach(issues) { issue in
                    Text(issue.badge).font(.caption2.weight(.semibold)).lineLimit(1)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .foregroundStyle(DeckStudioPalette.warning)
                        .background(DeckStudioPalette.warning.opacity(0.12), in: Capsule())
                }
            }.accessibilityElement(children: .ignore)
                .accessibilityLabel("Quick check: " + issues.map(\.badge).joined(separator: ", "))
        }
    }
}
