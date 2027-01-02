import SwiftUI

/// Every look as its own Home, the chosen one lit: on Settings' Look page and in the Collection. A tap changes the whole app at once. One the
/// season pass still has to give says at how much XP; over the table only what you have is shown.
struct LookPicker: View {
    /// On a panel over the table: all of them at a glance, four to a row, and in one row on a phone on its side.
    var small = false
    @Environment(\.verticalSizeClass) private var room
    @AppStorage(AppLook.key) private var stored = AppLook.defaultValue
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        let chosen = AppLook.resolved(stored)
        let open = AppLook.open, looks = AppLook.offered().filter { !small || open.contains($0) }
        let columns = small ? Array(repeating: GridItem(.flexible(maximum: 104), spacing: 10), count: room == .compact ? max(looks.count, 4) : 4)
            : [GridItem(.adaptive(minimum: 104, maximum: 150), spacing: 14)]
        LazyVGrid(columns: columns, alignment: .leading, spacing: small ? 16 : 20) {
            ForEach(looks) { look in
                let on = look == chosen, locked = open.contains(look) ? nil : SeasonPass.unlockAt(look)
                Button {
                    guard !on else { return }
                    GameAudio.shared.play(.uiConfirm); GameHaptics.selection()
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { stored = look.rawValue }
                } label: {
                    VStack(spacing: 8) {
                        Image("look-\(look.rawValue)").resizable().aspectRatio(390 / 844, contentMode: .fit)
                            .brightness(locked == nil ? 0 : -0.22).saturation(locked == nil ? 1 : 0.7)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? ArenaMenuStyle.gold : .clear, lineWidth: 2.5).padding(-4) }
                            .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                            .overlay(alignment: .topTrailing) { if locked != nil { PrizeSeal(earned: false).offset(x: 7, y: -7) } }
                        VStack(spacing: 1) {
                            Text(look.title).font(ArenaMenuStyle.font(small ? 13 : 15, on ? .bold : .semibold)).foregroundStyle(on ? ArenaMenuStyle.gold : ArenaMenuStyle.text)
                                .lineLimit(1).minimumScaleFactor(small ? 1 : 0.8).fixedSize(horizontal: small, vertical: false)
                            if let locked { Text(String(localized: "At \(locked) XP")).font(ArenaMenuStyle.font(13, .medium)).foregroundStyle(ArenaMenuStyle.dim) }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle()).disabled(locked != nil)
                .accessibilityElement(children: .ignore).accessibilityLabel(look.title).accessibilityValue(locked.map { String(localized: "At \($0) XP on the season pass") } ?? "")
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("settings.look.\(look.rawValue)")
            }
        }
        .padding(.horizontal, 4).padding(.top, 6)
    }
}

/// The looks on the table, from the game's menu: a tap dresses the game at once, and the panel stays to try another.
struct LookPanelPicker: View {
    @Environment(\.boardPanelClose) private var close
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Look").font(ArenaMenuStyle.title(24)).foregroundStyle(ArenaMenuStyle.text).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 10)
                PlayBackButton(symbol: "xmark", identifier: "board.looks.done") { if let close { close() } else { dismiss() } }.accessibilityLabel("Done")
            }
            // As high as its pictures; it scrolls only where they don't fit (a phone on its side).
            ViewThatFits(in: .vertical) {
                LookPicker(small: true).padding(.bottom, 10)
                ScrollView(showsIndicators: false) { LookPicker(small: true).padding(.bottom, 10) }
            }
        }
        .padding(18)
        .accessibilityElement(children: .contain).accessibilityIdentifier("board.looks")
    }
}
