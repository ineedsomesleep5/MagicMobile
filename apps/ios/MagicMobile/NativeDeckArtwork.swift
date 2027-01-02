import Foundation
import ImageIO

/// Artwork only; never resolves or changes rules/deck metadata.
/// Network callers must obtain consent to share card names and IP with Scryfall.
actor NativeDeckArtwork {
    static let shared = NativeDeckArtwork()
    static let maximumBytes = 2 * 1024 * 1024
    static let maximumPixels = 4_000_000
    enum Variant: String, Hashable {
        case compact = "thumb"
        case board = "grid"
        case inspection = "display"
        var minimumShortEdge: Int { self == .inspection ? 672 : 1 }
        var maximumDecodedEdge: Int { self == .inspection ? 1400 : 680 }
    }
    static let requestSpacing: TimeInterval = 0.51
    enum ArtworkError: Error, Equatable {
        case invalidInput, unsafeURL, invalidResponse, oversized, tooManyRedirects
        case httpStatus(Int), rateLimited
    }
    private let cache: URLCache
    private let assetStore: NativeAssetStore
    private let protocolClasses: [AnyClass]?
    private let requestBudget: DeckStudioScryfallBudget
    private let tokenLookup: @Sendable (String, String, String, String?, String?, [String], NativeArtworkQuality) async throws -> (NativeTokenArtwork, URL)?
    /// A double-faced card's reverse face names its front ("Insectile Aberration" gives "Delver of Secrets"),
    /// because Scryfall's image for a back-face name is the front face unless `face=back` asks otherwise.
    private let frontFaceOfReverse: @Sendable (String) async -> String?
    private var tokenBusy = Set<String>()
    private var tokenRetryAfter: [String: TimeInterval] = [:]
    private var networkBusy = false
    /// The pictures on their way, by the address asked for: a second view waits for the first one's answer.
    private var arriving = Set<URL>()
    private var thumbnailsInFlight = 0
    private var picturesInFlight = 0
    static let picturesAtOnce = 5
    private var nextRequestAt: TimeInterval = 0
    private var blockedUntil: TimeInterval = 0
    init(cache: URLCache = URLCache(memoryCapacity: 8 * 1024 * 1024,
                                  diskCapacity: 64 * 1024 * 1024, diskPath: "MagicMobileNativeDeckArtwork"),
         protocolClasses: [AnyClass]? = nil, requestBudget: DeckStudioScryfallBudget? = nil,
         assetStore: NativeAssetStore = .shared,
         tokenLookup: @escaping @Sendable (String, String, String, String?, String?, [String], NativeArtworkQuality) async throws -> (NativeTokenArtwork, URL)? = {
             try await NativeArtworkCatalogue.searchToken(name: $0, typeLine: $1, oracleText: $2,
                                                          power: $3, toughness: $4, colors: $5, quality: $6)
         },
         frontFaceOfReverse: @escaping @Sendable (String) async -> String? = { name in
             await Task.detached(priority: .utility) { (try? NativeDeckMetadataCatalogue.bundled())?.frontFace(ofReverse: name) }.value
         }) {
        self.cache = cache; self.protocolClasses = protocolClasses
        self.assetStore = assetStore
        self.tokenLookup = tokenLookup
        self.frontFaceOfReverse = frontFaceOfReverse
        // Production artwork and card-reference lookups share one budget.
        // Injected HTTP fixture sessions default to an isolated budget.
        self.requestBudget = requestBudget ?? (protocolClasses == nil ? .shared : DeckStudioScryfallBudget())
    }
    /// In the background: drop the artwork responses held in memory (the disk caches stay).
    /// Views load their art again from disk when they next appear.
    nonisolated static func purgeMemoryCaches() {
        purgeMemory(of: URLCache.shared)
        Task { await shared.purgeMemory() }
    }
    func purgeMemory() { Self.purgeMemory(of: cache) }
    nonisolated static func purgeMemory(of cache: URLCache) {
        let capacity = cache.memoryCapacity
        cache.memoryCapacity = 0
        cache.memoryCapacity = capacity
    }
    func imageData(name: String, variant: Variant = .board, allowNetwork: Bool,
                   tokenTypeLine: String? = nil, tokenOracleText: String? = nil,
                   tokenPower: String? = nil, tokenToughness: String? = nil, tokenColors: [String]? = nil,
                   tokenSourceName: String? = nil, art: CardArtChoices.Selection? = nil,
                   defaultArtFallback: Bool = true) async throws -> Data? {
        try Task.checkCancellation()
        if let tokenTypeLine {
            // Only a caller with an explicitly disclosed copy-source identity may
            // use ordinary card artwork; never infer one from a generic token name.
            if let tokenSourceName, Self.permitsSourceName(tokenSourceName) {
                return try await imageData(name: tokenSourceName, variant: variant, allowNetwork: allowNetwork, art: art)
            }
            let quality: NativeArtworkQuality = variant == .inspection ? .high : (variant == .board ? .standard : .compact)
            // A differently worded but unambiguous token counts online too (searchToken finds it the same way).
            let stored = await assetStore.tokenImage(name: name, typeLine: tokenTypeLine, oracleText: tokenOracleText,
                                                      power: tokenPower, toughness: tokenToughness, colors: tokenColors,
                                                      offlineFallback: true)
            if let stored, (!allowNetwork || quality.accepts(stored)) { return stored }
            guard allowNetwork, let tokenOracleText, let tokenColors, !tokenTypeLine.isEmpty,
                  !name.isEmpty, Set(tokenColors).isSubset(of: ["W", "U", "B", "R", "G"]),
                  Set(tokenColors).count == tokenColors.count else { return stored }
            let key = [name, tokenTypeLine, tokenOracleText, tokenPower ?? "", tokenToughness ?? "",
                       tokenColors.sorted().joined(), quality.rawValue].joined(separator: "\u{1f}")
            while tokenBusy.contains(key) { try await Task.sleep(for: .milliseconds(20)) }
            tokenBusy.insert(key)
            defer { tokenBusy.remove(key) }
            // Reserve before crossing another actor boundary. Otherwise two callers
            // can both observe a cache miss and issue duplicate catalogue searches.
            if let upgraded = await assetStore.tokenImage(name: name, typeLine: tokenTypeLine, oracleText: tokenOracleText,
                                                          power: tokenPower, toughness: tokenToughness, colors: tokenColors,
                                                          quality: quality, offlineFallback: true) { return upgraded }
            guard ProcessInfo.processInfo.systemUptime >= tokenRetryAfter[key, default: 0] else { return stored }
            do {
                guard let (token, url) = try await tokenLookup(name, tokenTypeLine, tokenOracleText,
                                                               tokenPower, tokenToughness, tokenColors, quality) else {
                    tokenRetryAfter[key] = ProcessInfo.processInfo.systemUptime + 600
                    return stored
                }
                // Recheck the exact visible identity even for an injected provider.
                guard NativeAssetStore.matchTokenArtwork([token], name: name, typeLine: tokenTypeLine,
                                                         oracleText: tokenOracleText, power: tokenPower,
                                                         toughness: tokenToughness, colors: tokenColors) != nil ||
                      NativeAssetStore.looseTokenArtwork([token], name: name, typeLine: tokenTypeLine, power: tokenPower,
                                                         toughness: tokenToughness, colors: tokenColors) != nil else { return stored }
                let data = try await downloadImage(name: token.name, quality: quality, imageURL: url)
                guard let data else { return stored }
                try Task.checkCancellation()
                try await assetStore.saveToken(token)
                try await assetStore.save(data, key: token.artworkKey, quality: quality)
                return data
            } catch is CancellationError { throw CancellationError() }
            catch {
                tokenRetryAfter[key] = ProcessInfo.processInfo.systemUptime + 120
                if let stored { return stored }
                throw error
            }
        }
        _ = try Self.request(name: name, variant: variant) // rejects an unusable name before any lookup
        // The art the player chose for this card, exactly that printing. It falls back to the card's
        // default art only when Scryfall has no such printing, or offline with nothing saved for it.
        if let art {
            if let data = try await printedImageData(art, name: name, variant: variant, allowNetwork: allowNetwork) { return data }
            // A view about to fetch the chosen printing waits for it instead of flashing the default art first.
            if !defaultArtFallback { return nil }
        }
        let downloaded = await assetStore.image(key: NativeAssetStore.cardKey(name))
        // Bulk-download quality stays untouched. Live upgrades use only the bounded
        // URL cache, and happen only with explicit network consent.
        if let downloaded {
            let quality: NativeArtworkQuality = variant == .inspection ? .high : (variant == .board ? .standard : .compact)
            if !allowNetwork || quality.accepts(downloaded) { return downloaded }
        }
        do {
            let original = try await nameRequest(name, variant: variant)
            guard let fetched = try await imageData(request: original, variant: variant, allowNetwork: allowNetwork) else { return downloaded }
            // Kept with the downloads, so a card seen once never needs Scryfall again (the URL cache holds a few hundred).
            // Never beside a download: the quality the player chose there stays theirs.
            if allowNetwork, downloaded == nil, variant != .compact {
                try? await assetStore.save(fetched, key: NativeAssetStore.cardKey(name), quality: variant == .inspection ? .high : .standard,
                                           announce: false)
            }
            return fetched
        }
        catch is CancellationError { throw CancellationError() }
        catch { if let downloaded { return downloaded }; throw error }
    }
    /// The saved image of a chosen printing, else Scryfall's image of exactly that printing.
    private func printedImageData(_ art: CardArtChoices.Selection, name: String, variant: Variant, allowNetwork: Bool) async throws -> Data? {
        let quality = Self.quality(for: variant)
        let stored = await assetStore.image(key: NativeAssetStore.printingKey(art.printing, back: art.back))
        if let stored, !allowNetwork || quality.accepts(stored) { return stored }
        do {
            let request = try Self.request(printing: art.printing, back: art.back, variant: variant)
            guard let fetched = try await imageData(request: request, variant: variant, allowNetwork: allowNetwork) else { return stored }
            // Kept with the downloads like default art, so a chosen printing seen once shows at once, offline too
            // (Caleb, 2026-10-27: the opening hand showed the default lands, then swapped to his choices every match).
            if allowNetwork, stored == nil, variant != .compact {
                try? await assetStore.save(fetched, key: NativeAssetStore.printingKey(art.printing, back: art.back), quality: quality,
                                           announce: false)
            }
            return fetched
        } catch is CancellationError { throw CancellationError() }
        catch ArtworkError.httpStatus(let status) where status == 404 || status == 422 {
            return stored // Scryfall has no such printing or face: the default art shows instead
        } catch {
            if let stored { return stored }
            if let fallback = await assetStore.image(key: NativeAssetStore.cardKey(name)) { return fallback }
            throw error
        }
    }
    private var prefetchTask: Task<Void, Never>?
    /// Saves the playing deck's chosen printings ahead of the game, one at a time, so its cards show the chosen art
    /// from the first frame. Only with live images on; a printing already saved costs no request.
    func prefetchChosenArt(_ cards: [(name: String, printing: CardPrinting)]) {
        prefetchTask?.cancel()
        guard UserDefaults.standard.bool(forKey: NativeArtworkPreference.key), !cards.isEmpty else { prefetchTask = nil; return }
        prefetchTask = Task(priority: .utility) { [self] in
            for card in cards {
                guard !Task.isCancelled else { return }
                _ = try? await imageData(name: card.name, variant: .board, allowNetwork: true,
                                         art: .init(printing: card.printing, back: false))
            }
        }
    }
    /// Saves the large picture of every card a game is about to show, so the opening hand is there when it is dealt. All their
    /// addresses come in one or two answers, then the pictures a few at a time, in the order given. Only with live images on; a card
    /// already saved costs nothing, and one with a chosen printing is `prefetchChosenArt`'s.
    func saveDecks(_ names: [String], transport: any DeckStudioScryfallHTTP = DeckStudioScryfallHTTPTransport()) async {
        guard UserDefaults.standard.bool(forKey: NativeArtworkPreference.key) else { return }
        var missing: [String] = [], seen = Set<String>()
        for name in names where seen.insert(NativeAssetStore.cardKey(name)).inserted && CardArtChoices.shared.selection(forName: name) == nil {
            if await assetStore.image(key: NativeAssetStore.cardKey(name)) == nil { missing.append(name) }
        }
        guard !missing.isEmpty, !Task.isCancelled,
              let found = try? await NativeArtworkCatalogue.load(names: missing, includeTokens: false, transport: transport, budget: requestBudget) else { return }
        await withTaskGroup(of: Void.self) { group in
            for (index, name) in missing.enumerated() {
                if index >= Self.picturesAtOnce - 1 { await group.next() }
                guard !Task.isCancelled, let address = found.imageURL(name: name, size: NativeArtworkQuality.high.imageSizeString) else { continue }
                group.addTask(priority: .utility) { [self] in
                    guard let data = try? await downloadImage(name: name, quality: .high, imageURL: address) else { return }
                    try? await assetStore.save(data, key: NativeAssetStore.cardKey(name), quality: .high, announce: false)
                }
            }
        }
    }
    /// Saves a few cards' large pictures before the page that shows them, one at a time. Only with live images on.
    func saveAhead(_ names: [String]) async {
        guard UserDefaults.standard.bool(forKey: NativeArtworkPreference.key) else { return }
        for name in names {
            guard !Task.isCancelled else { return }
            _ = try? await imageData(name: name, variant: .inspection, allowNetwork: true)
        }
    }
    /// Scryfall's image route for a card name; a double-faced card's reverse face asks its front for `face=back`.
    private func nameRequest(_ name: String, variant: Variant) async throws -> URLRequest {
        if let front = await frontFaceOfReverse(name) { return try Self.request(name: front, variant: variant, back: true) }
        return try Self.request(name: name, variant: variant)
    }
    func downloadImage(name: String, quality: NativeArtworkQuality, imageURL: URL? = nil) async throws -> Data? {
        let variant = Self.variant(for: quality)
        let request: URLRequest
        if let imageURL { request = try Self.request(url: imageURL) } else { request = try await nameRequest(name, variant: variant) }
        return try await imageData(request: request, variant: variant, allowNetwork: true)
    }
    /// A chosen printing for the offline pack: its resolved image URL, else Scryfall's route for it.
    func downloadImage(printing: CardPrinting, back: Bool = false, quality: NativeArtworkQuality, imageURL: URL? = nil) async throws -> Data? {
        let variant = Self.variant(for: quality)
        let request = try imageURL.map { try Self.request(url: $0) } ?? Self.request(printing: printing, back: back, variant: variant)
        return try await imageData(request: request, variant: variant, allowNetwork: true)
    }
    static func request(printing: CardPrinting, back: Bool = false, variant: Variant = .board) throws -> URLRequest {
        guard let url = printing.imageURL(version: variant.rawValue, back: back) else { throw ArtworkError.invalidInput }
        return try request(url: url)
    }
    static func quality(for variant: Variant) -> NativeArtworkQuality {
        variant == .inspection ? .high : (variant == .board ? .standard : .compact)
    }
    func imageData(id: UUID, allowNetwork: Bool, quality: NativeArtworkQuality = .high, imageURL: URL? = nil, face: String? = nil) async throws -> Data? {
        if let data = await assetStore.image(key: NativeAssetStore.tokenKey(id, face: face), quality: quality) { return data }
        let url = imageURL ?? URL(string: "https://api.scryfall.com/cards/\(id.uuidString.lowercased())?format=image&version=\(quality.imageSizeString)\(face == "back" ? "&face=back" : "")")!
        return try await imageData(request: Self.request(url: url), variant: Self.variant(for: quality), allowNetwork: allowNetwork)
    }
    private static func variant(for quality: NativeArtworkQuality) -> Variant {
        switch quality {
        case .compact: return .compact
        case .standard: return .board
        case .high: return .inspection
        }
    }
    private func imageData(request original: URLRequest, variant: Variant, allowNetwork: Bool) async throws -> Data? {
        if let data = cachedData(for: original, variant: variant) { return data }
        guard allowNetwork else { return nil }
        guard let address = original.url else { throw ArtworkError.invalidInput }
        while arriving.contains(address) { try await Task.sleep(for: .milliseconds(10)) }
        try Task.checkCancellation()
        if let data = cachedData(for: original, variant: variant) { return data }
        arriving.insert(address)
        defer { arriving.remove(address) }
        // Scryfall's API answers one question at a time. Its image host has no such limit, so the pictures themselves come side by
        // side (Caleb, 2027-01-02: an opening hand took a second a card).
        var asking = false, fetching = false
        defer { if asking { networkBusy = false }; if fetching { picturesInFlight -= 1 } }
        let configuration = URLSessionConfiguration.ephemeral
        if let protocolClasses { configuration.protocolClasses = protocolClasses }
        configuration.httpCookieStorage = nil; configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil; configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 15; configuration.timeoutIntervalForResource = 25
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        return try await withTaskCancellationHandler {
            var request = original
            for hop in 0...5 {
                if request.url?.host?.lowercased() == "cards.scryfall.io" {
                    if asking { asking = false; networkBusy = false }
                    while !fetching, picturesInFlight >= Self.picturesAtOnce { try await Task.sleep(for: .milliseconds(10)) }
                    try Task.checkCancellation()
                    guard ProcessInfo.processInfo.systemUptime >= blockedUntil else { throw ArtworkError.rateLimited }
                    if !fetching { fetching = true; picturesInFlight += 1 }
                } else {
                    while !asking, networkBusy { try await Task.sleep(for: .milliseconds(10)) }
                    try Task.checkCancellation()
                    asking = true; networkBusy = true
                    try await reserveRequest()
                    do { try await requestBudget.reserve() }
                    catch is CancellationError { throw CancellationError() }
                    catch { throw ArtworkError.rateLimited }
                }
                let (bytes, response) = try await session.bytes(for: request, delegate: NoRedirects())
                defer { bytes.task.cancel() }
                try Task.checkCancellation()
                guard let http = response as? HTTPURLResponse,
                      let responseURL = http.url, Self.isAllowed(responseURL) else { throw ArtworkError.invalidResponse }
                if http.statusCode == 429 {
                    let delay = Self.retryDelay(http.value(forHTTPHeaderField: "Retry-After"))
                    blockedUntil = ProcessInfo.processInfo.systemUptime + delay
                    await requestBudget.backOff(delay)
                    throw ArtworkError.rateLimited
                }
                if [301, 302, 303, 307, 308].contains(http.statusCode) {
                    guard hop < 5 else { throw ArtworkError.tooManyRedirects }
                    request = try Self.redirectRequest(response: http)
                    continue
                }
                try Self.validate(http)
                var data = Data()
                for try await byte in bytes { try Task.checkCancellation(); try Self.append(byte, to: &data) }
                guard Self.isSufficient(data, for: variant) else { throw ArtworkError.invalidResponse }
                try Task.checkCancellation()
                cache.storeCachedResponse(CachedURLResponse(response: http, data: data, storagePolicy: .allowed), for: original)
                return data
            }
            throw ArtworkError.tooManyRedirects
        } onCancel: { session.invalidateAndCancel() }
    }
    /// A small picture straight from Scryfall's image host, for choosing among printings. It spends none
    /// of the API budget (the address comes from a search the player asked for), runs a few at a time
    /// and is kept in the URL cache. Only an https `cards.scryfall.io` address is fetched.
    func thumbnailData(url: URL, allowNetwork: Bool) async throws -> Data? {
        guard Self.isAllowed(url), url.host?.lowercased() == "cards.scryfall.io" else { throw ArtworkError.unsafeURL }
        let request = try Self.request(url: url)
        if let data = cachedData(for: request, variant: .compact) { return data }
        guard allowNetwork else { return nil }
        while thumbnailsInFlight >= 4 { try await Task.sleep(for: .milliseconds(20)) }
        try Task.checkCancellation()
        thumbnailsInFlight += 1
        defer { thumbnailsInFlight -= 1 }
        let configuration = URLSessionConfiguration.ephemeral
        if let protocolClasses { configuration.protocolClasses = protocolClasses }
        configuration.httpCookieStorage = nil; configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil; configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 15; configuration.timeoutIntervalForResource = 25
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        return try await withTaskCancellationHandler {
            let (bytes, response) = try await session.bytes(for: request, delegate: NoRedirects())
            defer { bytes.task.cancel() }
            try Task.checkCancellation()
            guard let http = response as? HTTPURLResponse else { throw ArtworkError.invalidResponse }
            try Self.validate(http)
            var data = Data()
            for try await byte in bytes { try Task.checkCancellation(); try Self.append(byte, to: &data) }
            guard Self.isSufficient(data, for: .compact) else { throw ArtworkError.invalidResponse }
            cache.storeCachedResponse(CachedURLResponse(response: http, data: data, storagePolicy: .allowed), for: request)
            return data
        } onCancel: { session.invalidateAndCancel() }
    }
    private func cachedData(for request: URLRequest, variant: Variant) -> Data? {
        guard let entry = cache.cachedResponse(for: request), let http = entry.response as? HTTPURLResponse,
              (try? Self.validate(http)) != nil, !entry.data.isEmpty,
              Self.isSufficient(entry.data, for: variant) else { return nil }
        return entry.data
    }
    static func isSufficient(_ data: Data, for variant: Variant) -> Bool {
        guard let source = boundedSource(data),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return false }
        return min(width, height) >= variant.minimumShortEdge
    }
    private static func boundedSource(_ data: Data) -> CGImageSource? {
        guard !data.isEmpty, data.count <= maximumBytes,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) == 1,
              CGImageSourceGetStatus(source) == .statusComplete,
              let type = CGImageSourceGetType(source) as String?, ScryfallPicture.fileTypes.contains(type),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= maximumPixels / height else { return nil }
        return source
    }
    static func decodedImage(_ data: Data, variant: Variant) -> CGImage? {
        guard let source = boundedSource(data) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: variant.maximumDecodedEdge,
            kCGImageSourceShouldCacheImmediately: true
        ] as CFDictionary)
    }
    /// Deck-cover presentation only: crop inside the illustration window of a
    /// conventional card, leaving the stored/full inspection image untouched.
    static func illustrationImage(_ image: CGImage) -> CGImage? {
        let window = CardIllustrationCrop.window, width = CGFloat(image.width), height = CGFloat(image.height)
        let bounds = CGRect(x: width * window.minX, y: height * window.minY, width: width * window.width, height: height * window.height)
        return image.cropping(to: bounds.integral)
    }
    static func localImageData(at url: URL) -> Data? {
        guard url.isFileURL, let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
              values.isRegularFile == true, let size = values.fileSize, size > 0, size <= maximumBytes,
              let data = try? Data(contentsOf: url, options: .mappedIfSafe), boundedSource(data) != nil else { return nil }
        return data
    }
    private func reserveRequest() async throws {
        while true {
            try Task.checkCancellation()
            let now = ProcessInfo.processInfo.systemUptime
            guard now >= blockedUntil else { throw ArtworkError.rateLimited }
            let delay = nextRequestAt - now
            if delay <= 0 { nextRequestAt = now + Self.requestSpacing; return }
            try await Task.sleep(for: .seconds(delay))
        }
    }
    /// `back` asks for a double-faced card's reverse face; `name` is then its front face.
    static func request(name: String, variant: Variant = .board, back: Bool = false) throws -> URLRequest {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.utf8.count <= 512,
              !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { throw ArtworkError.invalidInput }
        var url = URLComponents(string: "https://api.scryfall.com/cards/named")!
        url.queryItems = [URLQueryItem(name: "exact", value: name), URLQueryItem(name: "format", value: "image"), URLQueryItem(name: "version", value: variant.rawValue)]
        if back { url.queryItems?.append(URLQueryItem(name: "face", value: "back")) }
        guard let endpoint = url.url else { throw ArtworkError.invalidInput }
        return try request(url: endpoint)
    }
    static func permitsSourceName(_ name: String) -> Bool {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return !["", "hidden card", "face-down card", "face down card", "face-down", "face down",
                 "card details unavailable"].contains(normalized)
    }
    private static func request(url: URL) throws -> URLRequest {
        guard isAllowed(url) else { throw ArtworkError.unsafeURL }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpShouldHandleCookies = false
        request.setValue("MagicMobile-NativeDeckArtwork/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue(ScryfallPicture.accept, forHTTPHeaderField: "Accept")
        return request
    }
    static func isAllowed(_ url: URL) -> Bool {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        return parts.scheme?.lowercased() == "https" && parts.user == nil && parts.password == nil &&
            (parts.port == nil || parts.port == 443) && parts.fragment == nil &&
            ["api.scryfall.com", "cards.scryfall.io"].contains(parts.host?.lowercased() ?? "")
    }
    static func redirectRequest(response: HTTPURLResponse) throws -> URLRequest {
        guard let location = response.value(forHTTPHeaderField: "Location"), let base = response.url,
              let url = URL(string: location, relativeTo: base)?.absoluteURL else { throw ArtworkError.unsafeURL }
        return try request(url: url)
    }
    static func validate(_ response: HTTPURLResponse) throws {
        guard let url = response.url, isAllowed(url) else { throw ArtworkError.unsafeURL }
        guard response.statusCode == 200 else { throw ArtworkError.httpStatus(response.statusCode) }
        guard response.expectedContentLength <= Int64(maximumBytes) else { throw ArtworkError.oversized }
        guard ScryfallPicture.mimeTypes.contains(response.mimeType?.lowercased() ?? "") else { throw ArtworkError.invalidResponse }
    }
    static func append(_ byte: UInt8, to data: inout Data) throws {
        guard data.count < maximumBytes else { throw ArtworkError.oversized }
        data.append(byte)
    }
    static func retryDelay(_ value: String?, now: Date = Date()) -> TimeInterval {
        if let value, let seconds = TimeInterval(value), seconds.isFinite { return max(30, seconds) }
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss z"
        return max(30, value.flatMap(formatter.date(from:))?.timeIntervalSince(now) ?? 30)
    }
    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
        func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
                        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
            completionHandler(challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust ? .performDefaultHandling : .cancelAuthenticationChallenge, nil)
        }
    }
}

/// Online card images (Scryfall) are opt-in. Here, beside the loader, so the presentation checks build it too.
enum NativeArtworkPreference {
    /// One spelling of the consent key, so a new surface cannot drift onto its own store.
    static let key = "magicmobile.deckArtworkNetworkEnabled"
}
