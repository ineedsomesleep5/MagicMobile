// Where the heads are in the cards the look tour shows, for the Simulator, whose Vision can't see (Looks/ArtHeads.swift).
//   cd apps/ios && xcrun swiftc -O ../../scripts/looks/heads.swift MagicMobile/Looks/ArtHeads.swift MagicMobile/Looks/Modern/FigureFit.swift -parse-as-library -o /tmp/heads
//   /tmp/heads names.txt > MagicMobileUITests/heads.txt      (one card name a line; Scryfall's usual printing is taken)
// Shipped pictures (Assets.xcassets/home-art-*) are added by themselves.
import AppKit
import Vision

@main enum Heads {
    /// As `ArtFocus.gaze`.
    static func gaze(_ art: CGImage) -> CGPoint? {
        let request = VNGenerateAttentionBasedSaliencyImageRequest()
        guard (try? VNImageRequestHandler(cgImage: art).perform([request])) != nil, let buffer = request.results?.first?.pixelBuffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: Float.self) else { return nil }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer), row = CVPixelBufferGetBytesPerRow(buffer) / 4
        return FigureFit.spot((0..<width * height).map { base[$0 / width * row + $0 % width] }, width: width, height: height)
    }

    static func load(_ request: URLRequest) async -> Data? {
        var request = request
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    static func say(_ name: String, _ art: CGImage) {
        guard let mark = ArtHeads.mark(art), let head = gaze(art) else { return FileHandle.standardError.write(Data("no head: \(name)\n".utf8)) }
        print(ArtHeads.line(mark, head, name))
    }

    static func main() async throws {
        let names = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8).split(separator: "\n").map(String.init)
        var pictures: [(String, URL)] = []
        for start in stride(from: 0, to: names.count, by: 75) {
            var request = URLRequest(url: URL(string: "https://api.scryfall.com/cards/collection")!)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: ["identifiers": names[start..<min(start + 75, names.count)].map { ["name": $0] }])
            guard let data = await load(request), let found = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { fatalError("no answer from Scryfall") }
            for card in found["data"] as? [[String: Any]] ?? [] {
                for face in [card] + (card["card_faces"] as? [[String: Any]] ?? []) {
                    guard let uris = face["image_uris"] as? [String: String], let raw = uris["display"] ?? uris["large"], let url = URL(string: raw) else { continue }
                    pictures.append((face["name"] as? String ?? "", url))
                }
            }
            for missing in found["not_found"] as? [[String: String]] ?? [] { FileHandle.standardError.write(Data("not found: \(missing)\n".utf8)) }
            try await Task.sleep(for: .milliseconds(150))
        }
        for start in stride(from: 0, to: pictures.count, by: 8) {
            let some = Array(pictures[start..<min(start + 8, pictures.count)])
            let loaded = await withTaskGroup(of: (Int, Data?).self) { group in
                for (index, picture) in some.enumerated() { group.addTask { (index, await load(URLRequest(url: picture.1))) } }
                return await group.reduce(into: [Int: Data]()) { $0[$1.0] = $1.1 }
            }
            for (index, picture) in some.enumerated() {
                guard let data = loaded[index], let card = NSBitmapImageRep(data: data)?.cgImage else { continue }
                // The app's own cut: CardIllustrationCrop.window.
                let width = CGFloat(card.width), height = CGFloat(card.height)
                if let art = card.cropping(to: CGRect(x: width * 0.08, y: height * 0.12, width: width * 0.84, height: height * 0.41).integral) { say(picture.0, art) }
            }
        }
        for file in FileManager.default.enumerator(atPath: "MagicMobile/Assets.xcassets")?.allObjects as? [String] ?? [] where file.hasSuffix(".jpg") && file.contains("home-art-") {
            if let art = NSImage(contentsOfFile: "MagicMobile/Assets.xcassets/" + file)?.cgImage(forProposedRect: nil, context: nil, hints: nil) { say((file as NSString).lastPathComponent, art) }
        }
    }
}
