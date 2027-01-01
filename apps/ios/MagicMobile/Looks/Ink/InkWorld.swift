import SwiftUI

// Settings' head, a table to join, the top of a deck's page and a card in a list, in this world (LookWorlds.swift).

struct InkPanelHead: View {
    let model: LookPanelHeadModel
    var body: some View { LookPlainPanelHead(model: model) }
}

struct InkTableTile: View {
    let model: LookTableTileModel
    var body: some View { LookPlainTableTile(model: model) }
}

struct InkDeckHero: View {
    let model: LookDeckHeroModel
    let size: CGSize
    var body: some View { LookPlainDeckHero(model: model, size: size) }
}

struct InkCardRow: View {
    let model: LookCardRowModel
    var body: some View { LookPlainCardRow(model: model) }
}
