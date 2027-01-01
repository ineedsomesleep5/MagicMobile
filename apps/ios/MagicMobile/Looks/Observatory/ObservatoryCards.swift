import SwiftUI

// An ability where a card would stand, the back of a card, a picture that opens a page, a person, a deck's big name, in this world
// (LookCards.swift).

struct ObservatoryAbilityCard: View {
    let model: LookAbilityModel
    var body: some View { LookPlainAbilityCard(model: model) }
}

struct ObservatoryCardBack: View {
    var body: some View { LookPlainCardBack() }
}

struct ObservatoryDoor: View {
    let title: String
    let wide: Bool
    let art: AnyView
    var body: some View { LookPlainDoor(title: title, wide: wide, art: art) }
}

struct ObservatorySeat: View {
    let initial: String?
    let seat: Int
    let size: CGFloat
    var body: some View { LookPlainSeat(initial: initial, seat: seat, size: size) }
}

struct ObservatoryDeckName: View {
    let text: String
    var body: some View { LookPlainDeckName(text: text) }
}
