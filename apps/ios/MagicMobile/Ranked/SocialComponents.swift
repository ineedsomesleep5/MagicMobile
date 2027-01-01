import SwiftUI

/// The small pieces the friends panel and public profiles share.

/// A notice that floats at the bottom, on a dark pill so it reads over whatever is behind it. Tap to dismiss.
struct SocialNotice: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        Button(action: dismiss) {
            Text(text)
                .font(ArenaMenuStyle.font(15, .semibold))
                .foregroundStyle(ArenaMenuStyle.text)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20).padding(.vertical, 11)
                .frame(minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(LookSkin.current.light ? LookSkin.current.glassTop : Color(red: 0.10, green: 0.105, blue: 0.13)))
                .shadow(color: .black.opacity(0.6), radius: 12, y: 4)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20).padding(.bottom, 10)
        .accessibilityLabel(text)
        .accessibilityHint(String(localized: "Dismisses this message"))
        .accessibilityIdentifier("friends.notice")
    }
}

/// A line of waiting, drawn without a system spinner: three gold pips that breathe in turn.
struct SocialWaiting: View {
    let text: String
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                HStack(spacing: 5) {
                    ForEach(0..<3, id: \.self) { index in
                        Circle().fill(ArenaMenuStyle.gold)
                            .frame(width: 7, height: 7)
                            .opacity(reduceMotion ? 0.8 : 0.35 + 0.65 * (0.5 + 0.5 * sin(t * 4 - Double(index) * 0.9)))
                    }
                }
            }
            Text(text).font(ArenaMenuStyle.font(15, .medium)).foregroundStyle(ArenaMenuStyle.dim)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 36)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

extension PlayerSearchResult {
    func with(relation: String) -> PlayerSearchResult {
        PlayerSearchResult(username: username, favoriteCommander: favoriteCommander, season: season, rankStep: rankStep, pips: pips,
                           visibility: visibility, relation: relation, online: relation == "friend" ? online : nil)
    }
}
