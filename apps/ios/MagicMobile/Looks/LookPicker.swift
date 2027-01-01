import SwiftUI

/// Settings' Look page: every built look as its own Home, the chosen one lit. A tap changes the whole app at once.
struct LookPicker: View {
    @AppStorage(AppLook.key) private var stored = AppLook.defaultValue
    @Environment(\.magicReduceMotion) private var reduceMotion

    var body: some View {
        let chosen = AppLook.resolved(stored)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104, maximum: 150), spacing: 14)], spacing: 20) {
            ForEach(AppLook.offered()) { look in
                let on = look == chosen
                Button {
                    guard !on else { return }
                    GameAudio.shared.play(.uiConfirm); GameHaptics.selection()
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { stored = look.rawValue }
                } label: {
                    VStack(spacing: 8) {
                        Image("look-\(look.rawValue)").resizable().aspectRatio(390 / 844, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? ArenaMenuStyle.gold : .clear, lineWidth: 2.5).padding(-4) }
                            .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                        Text(look.title).font(ArenaMenuStyle.font(15, on ? .bold : .semibold)).foregroundStyle(on ? ArenaMenuStyle.gold : ArenaMenuStyle.text)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(BrandPressStyle())
                .accessibilityElement(children: .ignore).accessibilityLabel(look.title)
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("settings.look.\(look.rawValue)")
            }
        }
        .padding(.horizontal, 4).padding(.top, 6)
    }
}
