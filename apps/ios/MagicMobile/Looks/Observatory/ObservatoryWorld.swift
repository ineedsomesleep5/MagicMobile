import SwiftUI

// Settings' head, a table to join, the top of a deck's page and a card in a list, in this world (LookWorlds.swift).

struct ObservatoryPanelHead: View {
    let model: LookPanelHeadModel
    var body: some View { LookPlainPanelHead(model: model) }
}

struct ObservatoryTableTile: View {
    let model: LookTableTileModel
    var body: some View { LookPlainTableTile(model: model) }
}

struct ObservatoryDeckHero: View {
    let model: LookDeckHeroModel
    let size: CGSize
    var body: some View { LookPlainDeckHero(model: model, size: size) }
}

struct ObservatoryCardRow: View {
    let model: LookCardRowModel
    var body: some View { LookPlainCardRow(model: model) }
}
