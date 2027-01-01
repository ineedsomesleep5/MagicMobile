#if canImport(AppKit)
import AppKit
import XCTest

/// Every look but today's draws its own icons (Looks/LookSkin.swift, `LookGlyph`), so a new symbol needs a drawing too.
final class LookGlyphTests: XCTestCase {
    private let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("MagicMobile")

    private func sources() throws -> [(String, String)] {
        let files = try XCTUnwrap(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)).compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        XCTAssertGreaterThan(files.count, 100)
        return try files.map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) }
    }

    func testEverySystemSymbolTheAppNamesHasALooksOwnDrawing() throws {
        let glyphs = app.appendingPathComponent("Assets.xcassets/Looks/Glyphs")
        let drawn = Set(try FileManager.default.contentsOfDirectory(atPath: glyphs.path).filter { $0.hasSuffix(".symbolset") }
            .map { $0.replacingOccurrences(of: ".symbolset", with: "").split(separator: ".").dropFirst(2).joined(separator: ".") })
        // Apple's and Google's marks are theirs.
        let kept: Set<String> = ["apple.logo", "g.circle.fill"]
        // In LookSkin "bold" is the weight of a drawing, not the system's letter B.
        let name = try NSRegularExpression(pattern: "\"([a-z0-9]+(?:\\.[a-z0-9]+)*)\"")
        var missing: [String] = []
        for (file, text) in try sources() {
            for line in text.split(separator: "\n") {
                // A name with a dot is an icon wherever it stands; a plain word only beside one of these.
                let about = ["systemName", "systemImage", "sign:", "symbol", "icon", "glyph"].contains(where: line.contains)
                for match in name.matches(in: String(line), range: NSRange(line.startIndex..., in: line)) {
                    let word = String(line[Range(match.range(at: 1), in: line)!])
                    if about || word.contains("."), !(word == "bold" && file == "LookSkin.swift"), !drawn.contains(word), !kept.contains(word), NSImage(systemSymbolName: word, accessibilityDescription: nil) != nil { missing.append("\(word) in \(file)") }
                }
            }
        }
        XCTAssertEqual(missing, [], "Add a line to ICONS in scripts/looks/glyphs.py")
    }

    /// The margins are the width a line of text and a round button give the icon; too narrow, it lies over the words beside it.
    func testEveryIconSaysHowWideItIs() throws {
        let glyphs = app.appendingPathComponent("Assets.xcassets/Looks/Glyphs")
        let edge = try NSRegularExpression(pattern: "id=\"(left|right)-margin-Regular-M\"[^>]* x1=\"([0-9.]+)\"")
        var narrow: [String] = []
        for folder in try FileManager.default.contentsOfDirectory(atPath: glyphs.path).filter({ $0.hasSuffix(".symbolset") }) {
            let name = folder.replacingOccurrences(of: ".symbolset", with: "")
            let text = try String(contentsOf: glyphs.appendingPathComponent("\(folder)/\(name).svg"), encoding: .utf8)
            let edges = edge.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Double(text[Range($0.range(at: 2), in: text)!]) }
            if edges.count != 2 || edges[1] - edges[0] < 30 { narrow.append(name) }
        }
        XCTAssertEqual(narrow, [], "Run scripts/looks/glyphs.py again")
    }

    func testNoViewShowsASystemSymbolPastTheLooks() throws {
        let system = try NSRegularExpression(pattern: "\\b(UI)?Image\\(systemName:")
        // LookSkin is the one door; GameLogPresentation draws a mana symbol whose picture is missing offline.
        let around = try sources().filter { !["LookSkin.swift", "GameLogPresentation.swift"].contains($0.0) }
            .filter { system.firstMatch(in: $0.1, range: NSRange($0.1.startIndex..., in: $0.1)) != nil }.map(\.0)
        XCTAssertEqual(around, [], "Write Image(sign:) instead")
    }
}
#endif
