import Foundation

/// Scryfall's picture sizes. They are WebP since January 1, 2027: that day its JPEGs small, large, art_crop and border_crop went
/// away and normal became jpeg (scryfall.com/blog, "New WebP images"). The old names are still read where they were saved.
enum ScryfallPicture {
    static let mimeTypes = ["image/webp", "image/jpeg", "image/png"]
    static let accept = "image/webp,image/jpeg;q=0.9,image/png;q=0.8"
    /// What ImageIO calls those files.
    static let fileTypes = ["org.webmproject.webp", "public.jpeg", "public.png"]
    private static let renamed = ["small": "thumb", "normal": "grid", "large": "display", "art_crop": "art", "border_crop": "crop"]

    /// The address of `size` ("thumb", "grid", "display") in a card's `image_uris`, from before the change or after it.
    static func address(_ size: String, in uris: [String: String]) -> String? {
        uris[size] ?? renamed.first { $0.value == size }.flatMap { uris[$0.key] } ?? (size == "grid" ? uris["jpeg"] : nil)
    }

    /// An address saved before the change (a download that was still running), as it is now; any other address is left alone.
    static func current(_ url: URL) -> URL {
        guard url.host?.lowercased() == "cards.scryfall.io", url.pathExtension.lowercased() == "jpg", url.pathComponents.count > 2,
              let size = renamed[url.pathComponents[1]], var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        parts.path = "/" + ([size] + url.deletingPathExtension().pathComponents.dropFirst(2)).joined(separator: "/") + ".webp"
        return parts.url ?? url
    }
}
