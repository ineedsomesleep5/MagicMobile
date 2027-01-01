import SwiftUI
import UIKit

/// A small round sign on a card: how many stand here, its counters, a power or toughness gem with its number. Each is one kept
/// picture.
struct InnSign: View {
    enum Kind: Hashable {
        /// How many stand here, on parchment.
        case count
        /// +1/+1 green, -1/-1 violet, every other counter blue; a plain word on leather.
        case plus, minus, other, word
    }

    let text: String
    let kind: Kind
    let height: CGFloat
    /// The widest it may get.
    let room: CGFloat
    @Environment(\.displayScale) private var scale

    var body: some View {
        let tall = (height * 2).rounded() / 2, wide = room.rounded(.down)
        Image(uiImage: InnPictures.kept("sign|\(text)|\(kind)|\(tall)|\(wide)|\(scale)") { draw(tall, room: wide) })
            .padding(-Self.edge)
            .accessibilityHidden(true)
    }

    private static let edge: CGFloat = 3

    private static func size(_ text: String, kind: Kind, height: CGFloat, room: CGFloat) -> CGFloat {
        InnInk.fitting(text, face: kind == .word ? .label : .title, size: height * (kind == .word ? 0.74 : kind == .count ? 0.84 : 0.7), room: room - height * 0.4)
    }
    static func width(_ text: String, kind: Kind, height: CGFloat, room: CGFloat) -> CGFloat {
        max(height, min(room, ceil(InnInk.unit(text, kind == .word ? .label : .title) * size(text, kind: kind, height: height, room: room)) + height * 0.45))
    }

    private func draw(_ height: CGFloat, room: CGFloat) -> UIImage {
        let parchment = kind == .count, face: InnStyle.Face = kind == .word ? .label : .title, edge = Self.edge
        let size = Self.size(text, kind: kind, height: height, room: room), width = Self.width(text, kind: kind, height: height, room: room)
        return InnPictures.draw(CGSize(width: width + 2 * edge, height: height + 2 * edge), scale: scale) { cg in
            let rect = CGRect(x: edge, y: edge, width: width, height: height)
            func capsule(_ out: CGFloat) -> UIBezierPath { UIBezierPath(roundedRect: rect.insetBy(dx: -out, dy: -out), cornerRadius: height / 2 + out) }
            UIColor(InnStyle.outline).setFill()
            capsule(1.2).fill()
            if !parchment {
                UIColor(Color(hex: 0xE9B352)).setFill()
                capsule(0).fill()
            }
            let colors: [UInt32] = switch kind {
            case .count: [0xFFF1CF, 0xEFD59C]
            case .plus: [0x6FCB86, 0x2E8B4C, 0x124E29]
            case .minus: [0xB48AE6, 0x6B3FA8, 0x33175C]
            case .other: [0x82C6EA, 0x2C7DB0, 0x0F4066]
            case .word: [0x6A4128, 0x2E170E]
            }
            cg.saveGState()
            capsule(parchment ? 0 : -1.4).addClip()
            if let blend = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map { UIColor(Color(hex: $0)).cgColor } as CFArray, locations: nil) {
                cg.drawLinearGradient(blend, start: CGPoint(x: 0, y: rect.minY), end: CGPoint(x: 0, y: rect.maxY), options: [])
            }
            cg.restoreGState()

            let font = InnStyle.uiFont(face, size)
            func word(_ color: UInt32) -> NSAttributedString { NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor(Color(hex: color))]) }
            let place = CGPoint(x: rect.midX - word(0).size().width / 2, y: rect.midY - font.ascender + font.capHeight / 2)
            if !parchment {
                for (x, y) in [(-1, 0), (1, 0), (0, -1), (0, 1.3)] as [(CGFloat, CGFloat)] { word(InnStyle.outlineInk).draw(at: CGPoint(x: place.x + x, y: place.y + y)) }
            }
            word(parchment ? 0x3A1608 : InnStyle.numberInk).draw(at: place)
        }
    }
}

/// Power on amber, toughness on red. The number is as large as the gem allows.
struct InnGem: View {
    let text: String
    let power: Bool
    var color: UInt32 = InnStyle.numberInk
    let width: CGFloat
    @Environment(\.displayScale) private var scale

    var body: some View {
        let wide = (width * 2).rounded() / 2
        Image(uiImage: InnPictures.kept("gem|\(text)|\(power)|\(color)|\(wide)|\(scale)") { draw(CGSize(width: wide, height: wide * InnStyle.Tile.gemRatio)) })
            .frame(width: width, height: width * InnStyle.Tile.gemRatio)
            .accessibilityHidden(true)
    }

    private func draw(_ gem: CGSize) -> UIImage {
        // The number may stand a little over the gem's edge: two digits stay as readable as one.
        let edge: CGFloat = 3, size = InnInk.fitting(text, size: gem.width * 0.72, room: gem.width * 0.98)
        let box = CGSize(width: gem.width + 2 * edge, height: gem.height + 2 * edge)
        return InnPictures.draw(box, scale: scale) { _ in
            UIImage(named: power ? "inn-gem-power" : "inn-gem-toughness")?.draw(in: CGRect(x: edge, y: edge, width: gem.width, height: gem.height))
            let font = InnStyle.uiFont(.title, size)
            func word(_ color: UInt32) -> NSAttributedString { NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor(Color(hex: color))]) }
            let place = CGPoint(x: box.width / 2 - word(0).size().width / 2, y: box.height / 2 - font.ascender + font.capHeight / 2)
            for (x, y) in [(-1.4, 0), (1.4, 0), (0, -1.4), (0, 1.9), (-1, -1), (1, -1), (-1, 1), (1, 1)] as [(CGFloat, CGFloat)] {
                word(InnStyle.outlineInk).draw(at: CGPoint(x: place.x + x, y: place.y + y))
            }
            word(color).draw(at: place)
        }
    }
}
