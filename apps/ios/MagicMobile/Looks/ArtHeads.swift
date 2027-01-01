#if targetEnvironment(simulator) || os(macOS)
import CoreGraphics
import Foundation

/// Vision's attention map answers in the Simulator, but with the same point for every picture, so a picture taken there would show art framed
/// on nothing. The look tour brings the points a Mac found instead: `scripts/looks/heads.swift` writes one line for each picture, its mark and
/// the point of its head. Never in the app on a phone.
enum ArtHeads {
    /// A picture's rough light and dark, which stays the same through other sizes and compressions.
    static func mark(_ art: CGImage) -> UInt64? {
        let across = 9, down = 8, cell = 8, width = across * cell, height = down * cell
        var light = [UInt8](repeating: 0, count: width * height)
        let drawn = light.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(art, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        func mean(_ x: Int, _ y: Int) -> Int { (0..<cell * cell).reduce(0) { $0 + Int(light[(y * cell + $1 / cell) * width + x * cell + $1 % cell]) } }
        var mark: UInt64 = 0
        for y in 0..<down { for x in 0..<across - 1 { mark = mark << 1 | (mean(x, y) < mean(x + 1, y) ? 1 : 0) } }
        return mark
    }

    static func line(_ mark: UInt64, _ head: CGPoint, _ name: String) -> String {
        String(mark, radix: 16) + String(format: " %.3f %.3f ", head.x, head.y) + name
    }

    private static let known: [(mark: UInt64, head: CGPoint)] = {
        guard let path = ProcessInfo.processInfo.environment["MAGICMOBILE_HEADS"], let text = try? String(contentsOfFile: path, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 3)
            guard parts.count > 2, let mark = UInt64(parts[0], radix: 16), let x = Double(parts[1]), let y = Double(parts[2]) else { return nil }
            return (mark, CGPoint(x: x, y: y))
        }
    }()

    static func head(_ art: CGImage) -> CGPoint? {
        guard !known.isEmpty, let mark = mark(art) else { return nil }
        func apart(_ other: UInt64) -> Int { (other ^ mark).nonzeroBitCount }
        return known.min { apart($0.mark) < apart($1.mark) }.flatMap { apart($0.mark) <= 8 ? $0.head : nil }
    }
}
#endif
