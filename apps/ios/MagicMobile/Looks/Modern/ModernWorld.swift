import SwiftUI

// Settings' head, a table to join, the top of a deck's page and a card in a list, in this world (LookWorlds.swift).

struct ModernPanelHead: View {
    let model: LookPanelHeadModel
    var body: some View { LookPlainPanelHead(model: model) }
}

struct ModernTableTile: View {
    let model: LookTableTileModel
    var body: some View { LookPlainTableTile(model: model) }
}

struct ModernDeckHero: View {
    let model: LookDeckHeroModel
    let size: CGSize
    var body: some View { LookPlainDeckHero(model: model, size: size) }
}

struct ModernCardRow: View {
    let model: LookCardRowModel
    var body: some View { LookPlainCardRow(model: model) }
}
