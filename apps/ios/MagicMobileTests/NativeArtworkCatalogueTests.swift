import XCTest
import zlib
@testable import MagicMobile

final class NativeArtworkCatalogueTests: XCTestCase {
    func testCommanderArtworkWinsOnlyAgainstExplicitSupplementalNameCollisions() throws {
        let regular: [String: Any] = ["id": UUID().uuidString, "name": "Red Herring", "layout": "normal", "set_type": "expansion", "image_uris": images("real")]
        let playtest: [String: Any] = ["id": UUID().uuidString, "name": "Red Herring", "layout": "normal", "set_type": "funny", "image_uris": images("playtest")]
        for cards in [[regular, playtest], [playtest, regular]] {
            XCTAssertEqual(try parse(cards).imageURL(name: "Red Herring", size: "grid")?.lastPathComponent, "real.jpg")
        }
        let spelling = try parse([
            ["id": UUID().uuidString, "name": "Set Phasers to . . .", "image_uris": images("phasers")],
            ["id": UUID().uuidString, "name": "Ratonhnhaké꞉ton", "image_uris": images("assassin")]])
        XCTAssertNotNil(spelling.imageURL(name: "Set Phasers to...", size: "grid"))
        XCTAssertNotNil(spelling.imageURL(name: "Ratonhnhaketon", size: "grid"))
    }
    func testEngineASCIINameResolvesAccentsWithoutGuessingCollisions() throws {
        let catalogue = try parse([
            ["id": UUID().uuidString, "name": "Éowyn, Shieldmaiden", "image_uris": images("eowyn")],
            ["id": UUID().uuidString, "name": "With Great Power…", "image_uris": images("power")],
            ["id": UUID().uuidString, "name": "Résumé", "image_uris": images("one")],
            ["id": UUID().uuidString, "name": "Resume", "image_uris": images("two")]])
        XCTAssertEqual(catalogue.imageURL(name: "Eowyn, Shieldmaiden", size: "grid")?.lastPathComponent, "eowyn.jpg")
        XCTAssertEqual(catalogue.imageURL(name: "With Great Power...", size: "grid")?.lastPathComponent, "power.jpg")
        XCTAssertNil(catalogue.imageURL(name: "Resume", size: "grid"))
        XCTAssertNil(catalogue.imageURL(name: "Eowin, Shieldmaiden", size: "grid"))
    }
    func testBothTokenFacesHaveIndependentMetadataImagesAndPersistentKeys() throws {
        let id = UUID()
        let catalogue = try parse([["id": id.uuidString, "name": "Snake // Zombie", "layout": "double_faced_token",
            "card_faces": [
                ["name": "Snake", "type_line": "Token Creature — Snake", "oracle_text": "Deathtouch", "power": "1", "toughness": "1", "colors": ["G"], "image_uris": images("snake-front")],
                ["name": "Zombie", "type_line": "Token Creature — Zombie", "oracle_text": "", "power": "2", "toughness": "2", "colors": ["B"], "image_uris": images("zombie-back")]]]])
        XCTAssertEqual(catalogue.allTokens.count, 2)
        XCTAssertEqual(Set(catalogue.allTokens.map(\.artworkKey)).count, 2)
        let back = try XCTUnwrap(catalogue.token(id: id, face: "back"))
        XCTAssertEqual(back.name, "Zombie")
        XCTAssertEqual(catalogue.imageURL(id: id, size: "grid", face: back.face)?.lastPathComponent, "zombie-back.jpg")
        XCTAssertEqual(catalogue.imageURL(id: id, size: "grid")?.lastPathComponent, "snake-front.jpg")
    }
    func testOnDemandZombieSkipsRealisticMultiFaceSearchRowsBeforePlainToken() async throws {
        let fixture = ZombieSearchFixture()
        let match = try await NativeArtworkCatalogue.searchToken(name: "Zombie Token", typeLine: "Creature — Zombie",
            oracleText: "", power: "2", toughness: "2", colors: ["B"], quality: .standard,
            transport: fixture, budget: DeckStudioScryfallBudget())
        XCTAssertEqual(match?.0.id, ZombieSearchFixture.plainID)
        XCTAssertEqual(match?.1.lastPathComponent, "plain-zombie.jpg")
        let count = await fixture.requests
        XCTAssertEqual(count, 1)
    }
    func testOnDemandSearchNormalizesOnlyTokenSuffixAndRejectsAmbiguousMetadata() async throws {
        let fixture = TokenSearchFixture()
        let match = try await NativeArtworkCatalogue.searchToken(name: "Cat Beast Token", typeLine: "Creature — Cat Beast",
            oracleText: "", power: "3", toughness: "2", colors: ["G"], quality: .standard,
            transport: fixture, budget: DeckStudioScryfallBudget())
        XCTAssertEqual(match?.0.id, TokenSearchFixture.tokenID)
        XCTAssertEqual(match?.1.host, "cards.scryfall.io")
        let requests = await fixture.requests
        XCTAssertEqual(requests.count, 1)
        let query = try XCTUnwrap(URLComponents(url: XCTUnwrap(requests.first?.url), resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(query.first { $0.name == "q" }?.value, "!\"Cat Beast\" t:token")
        XCTAssertEqual(query.first { $0.name == "page" }?.value, "1")
        // Rules worded differently (XMage's text, or an ability granted in play) still find the one Cat Beast with this
        // type, colors and P/T: the tile draws its picture, the engine still says what it does (Caleb, 2026-10-26).
        let reworded = try await NativeArtworkCatalogue.searchToken(name: "Cat Beast Token", typeLine: "Creature — Cat Beast",
            oracleText: "Flying", power: "3", toughness: "2", colors: ["G"], quality: .standard,
            transport: fixture, budget: DeckStudioScryfallBudget())
        XCTAssertEqual(reworded?.0.id, TokenSearchFixture.tokenID)
        let ambiguous = TokenSearchFixture(ambiguous: true)
        let unknown = try await NativeArtworkCatalogue.searchToken(name: "Cat Beast Token", typeLine: "Creature — Cat Beast",
            oracleText: "", power: "4", toughness: "4", colors: ["G"], quality: .standard,
            transport: ambiguous, budget: DeckStudioScryfallBudget())
        XCTAssertNil(unknown)
        let rejected = try await NativeArtworkCatalogue.searchToken(name: "Bad\" Name Token", typeLine: "Creature",
            oracleText: "", power: nil, toughness: nil, colors: [], quality: .standard,
            transport: fixture, budget: DeckStudioScryfallBudget())
        XCTAssertNil(rejected)
        let after = await fixture.requests.count
        XCTAssertEqual(after, 2, "Unsafe names must not send a request")
    }
    func testDeckCollectionsBatchNamesAndResolveExactTokenIDs() async throws {
        let transport = ArtworkCollectionFixture()
        let names = (0..<76).map { "Fixture \($0)" }
        let catalogue = try await NativeArtworkCatalogue.load(names: names, includeTokens: true, transport: transport, budget: DeckStudioScryfallBudget())
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 3, "76 names use two collection requests and one exact token batch")
        XCTAssertTrue(requests.allSatisfy { $0.httpMethod == "POST" && $0.url?.path == "/cards/collection" })
        XCTAssertEqual(catalogue.imageURL(name: "Fixture 75", size: "grid")?.host, "cards.scryfall.io")
        XCTAssertEqual(catalogue.relatedTokens(name: "Fixture 0").map(\.id), [ArtworkCollectionFixture.tokenID])
        XCTAssertEqual(catalogue.token(id: ArtworkCollectionFixture.tokenID)?.power, "1")
        XCTAssertEqual(catalogue.imageURL(id: ArtworkCollectionFixture.tokenID, size: "thumb")?.host, "cards.scryfall.io")
        let tokenRequest = try XCTUnwrap(requests.last?.httpBody)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: tokenRequest) as? [String: [[String: String]]])
        XCTAssertEqual(object["identifiers"], [["id": ArtworkCollectionFixture.tokenID.uuidString.lowercased()]])
    }

    func testDeckCollectionWithoutTokensDoesNotFetchRelatedCards() async throws {
        let transport = ArtworkCollectionFixture()
        let catalogue = try await NativeArtworkCatalogue.load(names: ["Fixture 0"], includeTokens: false, transport: transport, budget: DeckStudioScryfallBudget())
        let count = await transport.requests.count
        XCTAssertEqual(count, 1)
        XCTAssertNil(catalogue.token(id: ArtworkCollectionFixture.tokenID))
    }
    private let cardID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    private let tokenID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    private let missingID = UUID(uuidString: "00000000-0000-0000-0000-000000000003")!

    func testStreamingHandlesEscapedBracesAndSplitUnicodeInArrayAndJSONLines() throws {
        let objects = [["text": "brace } and quote \" and 🪷"], ["text": "next"]]
        for source in [try JSONSerialization.data(withJSONObject: objects),
                       try objects.map { try JSONSerialization.data(withJSONObject: $0) }.reduce(Data()) { $0 + $1 + Data([10]) }] {
            var parser = NativeArtworkCatalogue.ObjectStream()
            var decoded: [[String: String]] = []
            for byte in source {
                try parser.append([byte]) { decoded.append(try JSONDecoder().decode([String: String].self, from: $0)) }
            }
            try parser.finish()
            XCTAssertEqual(decoded, objects)
        }
    }

    func testRejectsTruncationTrailingCommaAndAdjacentJSONObjects() {
        for source in ["[{\"text\":\"unfinished", "[{},]", "{}{}", "[{}]x", "[{},", ""] {
            var parser = NativeArtworkCatalogue.ObjectStream()
            XCTAssertThrowsError(try {
                try parser.append(source.utf8) { _ in }
                try parser.finish()
            }())
        }
    }

    func testLimitsIndividualObjectBuffer() throws {
        var parser = NativeArtworkCatalogue.ObjectStream()
        try parser.append("{\"text\":\"".utf8) { _ in }
        XCTAssertThrowsError(try parser.append(repeatElement(UInt8(65), count: NativeArtworkCatalogue.maximumObjectBytes)) { _ in }) {
            XCTAssertEqual($0 as? NativeArtworkCatalogue.CatalogueError, .oversized)
        }
    }

    func testURLAllowlistAndBulkMetadataFormats() throws {
        for raw in ["http://data.scryfall.io/a", "https://user@data.scryfall.io/a", "https://data.scryfall.io.evil.test/a",
                    "https://data.scryfall.io:444/a", "https://data.scryfall.io/a#secret", "file:///a"] {
            XCTAssertFalse(NativeArtworkCatalogue.isAllowed(URL(string: raw)!, host: "data.scryfall.io"))
        }
        for key in ["download_uri", "jsonl_download_uri"] {
            let data = try JSONSerialization.data(withJSONObject: ["data": [["type": "oracle_cards", key: "https://data.scryfall.io/oracle/file.jsonl.gz"]]])
            XCTAssertEqual(try NativeArtworkCatalogue.bulkURL(data).host, "data.scryfall.io")
        }
        XCTAssertThrowsError(try NativeArtworkCatalogue.bulkURL(Data("{\"data\":[{\"type\":\"oracle_cards\",\"download_uri\":\"https://evil.test/x\"}]}".utf8)))
    }

    func testNamesFrontFaceTokenMetadataAndMissingPrintingStayExact() throws {
        let token: [String: Any] = ["id": tokenID.uuidString, "name": "Soldier", "type_line": "Token Creature — Soldier",
            "power": "1", "toughness": "1", "colors": ["W"], "oracle_text": "Vigilance", "image_uris": images("soldier")]
        let card: [String: Any] = ["id": cardID.uuidString, "name": "Front // Back", "type_line": "Creature",
            "card_faces": [["name": "Front", "image_uris": images("front")], ["name": "Back", "image_uris": images("back")]],
            "all_parts": [["id": tokenID.uuidString, "component": "token", "name": "Soldier"],
                          ["id": missingID.uuidString, "component": "token", "name": "Soldier"]]]
        let catalogue = try parse([card, token])
        XCTAssertEqual(catalogue.cardCount, 2)
        XCTAssertEqual(catalogue.tokenCount, 1)
        XCTAssertEqual(catalogue.allTokens.map(\.id), [tokenID])
        XCTAssertEqual(catalogue.imageURL(name: " front ", size: "grid"), catalogue.imageURL(name: "Front // Back", size: "grid"))
        XCTAssertEqual(catalogue.imageURL(name: "Front", size: "grid")?.lastPathComponent, "front.jpg")
        XCTAssertEqual(catalogue.imageURL(name: "Back", size: "grid")?.lastPathComponent, "back.jpg")
        XCTAssertEqual(catalogue.additionalFaceNames(for: ["Front"]), ["Back"])
        XCTAssertEqual(catalogue.additionalFaceNames(for: ["Front // Back"]), ["Back", "Front"])
        XCTAssertEqual(catalogue.additionalFaceNames(for: ["Front", "Back"]), [])
        XCTAssertNil(catalogue.imageURL(name: "Front", size: "arbitrary"))
        XCTAssertNil(catalogue.imageURL(id: tokenID, size: "arbitrary"))
        XCTAssertEqual(catalogue.relatedTokens(name: "Front").map(\.id), [tokenID, missingID])
        XCTAssertEqual(catalogue.token(id: tokenID)?.power, "1")
        XCTAssertNil(catalogue.token(id: missingID), "Absent printing must never select a same-name token")
        XCTAssertNil(catalogue.imageURL(id: missingID, size: "display"))
    }

    func testAmbiguousFrontAliasAndUntrustedImageAreNotReturned() throws {
        let first: [String: Any] = ["id": cardID.uuidString, "name": "Shared // One", "card_faces": [["name": "Shared", "image_uris": images("one")]]]
        let second: [String: Any] = ["id": tokenID.uuidString, "name": "Shared // Two", "card_faces": [["name": "Shared", "image_uris": images("two")]]]
        let unsafe: [String: Any] = ["id": missingID.uuidString, "name": "Unsafe", "image_uris": ["large": "https://evil.test/image.jpg"]]
        let catalogue = try parse([first, second, unsafe])
        XCTAssertNil(catalogue.imageURL(name: "Shared", size: "grid"))
        XCTAssertEqual(catalogue.additionalFaceNames(for: ["Shared // One", "Shared // Two"]), [])
        XCTAssertNotNil(catalogue.imageURL(name: "Shared // One", size: "grid"))
        XCTAssertNil(catalogue.imageURL(name: "Unsafe", size: "display"))
    }

    func testAllTokensSortByNameThenIDRegardlessOfInputOrder() throws {
        let objects: [[String: Any]] = [
            ["id": missingID.uuidString, "name": "Soldier", "type_line": "Token Creature — Soldier", "oracle_text": "", "power": "1", "toughness": "1", "colors": ["W"]],
            ["id": tokenID.uuidString, "name": "Soldier", "type_line": "Token Creature — Soldier", "oracle_text": "", "power": "1", "toughness": "1", "colors": ["W"]],
            ["id": cardID.uuidString, "name": "Angel", "type_line": "Token Creature — Angel", "oracle_text": "Flying", "power": "4", "toughness": "4", "colors": ["W"]]
        ]
        XCTAssertEqual(try parse(objects).allTokens.map(\.id), [cardID, tokenID, missingID])
        XCTAssertEqual(try parse(Array(objects.reversed())).allTokens.map(\.id), [cardID, tokenID, missingID])
    }

    func testCombinedSplitCardDoesNotInventBackFaceImage() throws {
        let card: [String: Any] = ["id": cardID.uuidString, "name": "Left // Right", "image_uris": images("combined"),
                                  "card_faces": [["name": "Left"], ["name": "Right"]]]
        let catalogue = try parse([card])
        XCTAssertEqual(catalogue.imageURL(name: "Left", size: "grid")?.lastPathComponent, "combined.jpg")
        XCTAssertNil(catalogue.imageURL(name: "Right", size: "grid"))
        XCTAssertEqual(catalogue.additionalFaceNames(for: ["Left"]), [])
    }

    func testEmblemDoesNotReplaceOrdinaryCardWithSameName() throws {
        let card: [String: Any] = ["id": cardID.uuidString, "name": "Planeswalker", "type_line": "Legendary Planeswalker", "image_uris": images("card")]
        let emblem: [String: Any] = ["id": tokenID.uuidString, "name": "Planeswalker", "layout": "emblem", "type_line": "Emblem", "oracle_text": "Creatures you control get +1/+1.", "colors": [], "image_uris": images("emblem")]
        for objects in [[card, emblem], [emblem, card]] {
            let catalogue = try parse(objects)
            XCTAssertEqual(catalogue.imageURL(name: "Planeswalker", size: "display")?.lastPathComponent, "card.jpg")
            XCTAssertEqual(catalogue.imageURL(id: tokenID, size: "display")?.lastPathComponent, "emblem.jpg")
            XCTAssertEqual(catalogue.allTokens.map(\.id), [tokenID])
            XCTAssertTrue(try XCTUnwrap(catalogue.token(id: tokenID)).hasMatchingMetadata)
        }
    }

    func testDuplicateOrdinaryNamesAreAmbiguousRegardlessOfOrder() throws {
        let first: [String: Any] = ["id": cardID.uuidString, "name": "Duplicate", "image_uris": images("one")]
        let second: [String: Any] = ["id": tokenID.uuidString, "name": "Duplicate", "image_uris": images("two")]
        for objects in [[first, second], [second, first]] {
            XCTAssertNil(try parse(objects).imageURL(name: "Duplicate", size: "grid"))
        }
    }

    func testArtSeriesCannotPoisonTransformAliasesInEitherOrder() throws {
        let transform: [String: Any] = ["id": cardID.uuidString, "name": "Delver of Secrets // Insectile Aberration", "layout": "transform",
            "card_faces": [["name": "Delver of Secrets", "image_uris": images("delver")],
                           ["name": "Insectile Aberration", "image_uris": images("insectile")]]]
        let art: [String: Any] = ["id": tokenID.uuidString, "name": "Delver of Secrets // Delver of Secrets", "layout": "art_series",
            "card_faces": [["name": "Delver of Secrets", "image_uris": images("art")]]]
        for objects in [[transform, art], [art, transform]] {
            let catalogue = try parse(objects)
            XCTAssertEqual(catalogue.imageURL(name: "Delver of Secrets", size: "grid")?.lastPathComponent, "delver.jpg")
            XCTAssertEqual(catalogue.imageURL(name: "Insectile Aberration", size: "grid")?.lastPathComponent, "insectile.jpg")
            XCTAssertEqual(catalogue.additionalFaceNames(for: ["Delver of Secrets"]), ["Insectile Aberration"])
            XCTAssertNil(catalogue.imageURL(id: tokenID, size: "grid"))
        }
    }

    func testDoubleFacedTokenMetadataUsesFrontAndInvalidTokensAreCounted() throws {
        let token: [String: Any] = ["id": tokenID.uuidString, "name": "Soldier // Angel", "layout": "double_faced_token",
            "card_faces": [["name": "Soldier", "type_line": "Token Creature — Soldier", "oracle_text": "Vigilance",
                            "power": "1", "toughness": "1", "colors": ["W"], "image_uris": images("soldier")]]]
        let invalid: [String: Any] = ["id": missingID.uuidString, "name": "Unknown", "layout": "token", "type_line": "Token Creature"]
        let catalogue = try parse([token, invalid])
        XCTAssertEqual(catalogue.allTokens.map(\.id), [tokenID])
        XCTAssertEqual(catalogue.allTokens.first?.name, "Soldier")
        XCTAssertEqual(catalogue.allTokens.first?.power, "1")
        XCTAssertEqual(catalogue.unavailableTokenCount, 1)
        XCTAssertEqual(catalogue.unavailableTokenNames, ["Unknown"])
        XCTAssertNotNil(catalogue.token(id: missingID))
    }

    func testLiveBulkFixtureWhenProvided() throws {
        guard let path = ProcessInfo.processInfo.environment["MAGICMOBILE_BULK_FIXTURE"], !path.isEmpty else {
            throw XCTSkip("Set MAGICMOBILE_BULK_FIXTURE to a downloaded local oracle bulk file; this test never accesses the network.")
        }
        let catalogue = try NativeArtworkCatalogue.parse(file: URL(fileURLWithPath: path))
        XCTAssertGreaterThan(catalogue.cardCount, 30_000)
        XCTAssertGreaterThan(catalogue.allTokens.count, 500)
        for (name, type, color) in [("Soldier", "Soldier", "W"), ("Human", "Human", "W"), ("Elf Warrior", "Elf Warrior", "G")] {
            let token = try XCTUnwrap(NativeAssetStore.matchTokenArtwork(catalogue.allTokens,
                name: name + " Token", typeLine: "Creature — " + type,
                oracleText: "", power: "1", toughness: "1", colors: [color]), name)
            XCTAssertNotNil(catalogue.imageURL(id: token.id, size: "grid", face: token.face))
        }
        let zombie = try XCTUnwrap(NativeAssetStore.matchTokenArtwork(catalogue.allTokens,
            name: "Zombie Token", typeLine: "Creature — Zombie", oracleText: "", power: "2", toughness: "2", colors: ["B"]))
        XCTAssertNotNil(catalogue.imageURL(id: zombie.id, size: "grid", face: zombie.face))
        let treasure = try XCTUnwrap(NativeAssetStore.matchTokenArtwork(catalogue.allTokens,
            name: "Treasure Token", typeLine: "Artifact — Treasure",
            oracleText: "{T}, Sacrifice this artifact: Add one mana of any color.", power: "0", toughness: "0", colors: []))
        XCTAssertNotNil(catalogue.imageURL(id: treasure.id, size: "grid", face: treasure.face))
        for (name, type, rules) in [
            ("Food", "Food", "{2}, {T}, Sacrifice Food Token: You gain 3 life."),
            ("Treasure", "Treasure", "{T}, Sacrifice Treasure Token: Add one mana of any color."),
            ("Clue", "Clue", "{2}, Sacrifice Clue Token: Draw a card."),
            ("Blood", "Blood", "{1}, {T}, Discard a card, Sacrifice Blood Token: Draw a card.")
        ] {
            let token = try XCTUnwrap(NativeAssetStore.matchTokenArtwork(catalogue.allTokens,
                name: name + " Token", typeLine: "Artifact — " + type,
                oracleText: rules, power: "0", toughness: "0", colors: []), name)
            XCTAssertNotNil(catalogue.imageURL(id: token.id, size: "grid", face: token.face))
        }
        XCTAssertNotNil(catalogue.imageURL(name: "Betor, Kin to All", size: "grid"))
        let names = try NativeDeckMetadataCatalogue.bundled().artworkCardNames
        let unresolved = names.filter { catalogue.imageURL(name: $0, size: "grid") == nil }
        print("ARTWORK_CATALOGUE_AUDIT cards=\(names.count) unresolved=\(unresolved.count) names=\(unresolved)")
        // The audit of what a full download would still miss: tokens and emblems cards point to that this bulk lacks.
        let uncovered = catalogue.referencedTokensWithoutDownload
        print("TOKEN_COVERAGE_AUDIT tokens=\(catalogue.allTokens.count) referencedWithoutDownload=\(uncovered.count) names=\(uncovered.prefix(40).map(\.name))")
        XCTAssertTrue(catalogue.allTokens.contains { $0.face == "back" })
        XCTAssertTrue(catalogue.allTokens.allSatisfy { catalogue.imageURL(id: $0.id, size: "grid", face: $0.face) != nil })
        XCTAssertTrue(catalogue.allTokens.allSatisfy(\.hasMatchingMetadata))
        XCTAssertTrue(catalogue.additionalFaceNames(for: ["Delver of Secrets"]).contains("Insectile Aberration"))
        let front = try XCTUnwrap(catalogue.imageURL(name: "Delver of Secrets", size: "display"))
        let back = try XCTUnwrap(catalogue.imageURL(name: "Insectile Aberration", size: "display"))
        XCTAssertNotEqual(front, back)
        XCTAssertTrue(back.path.contains("/back/"))
        let sorin = try XCTUnwrap(catalogue.imageURL(name: "Sorin, Lord of Innistrad", size: "grid"))
        let emblem = try XCTUnwrap(catalogue.allTokens.first {
            $0.name.contains("Sorin") && $0.typeLine?.localizedCaseInsensitiveContains("emblem") == true
        })
        XCTAssertNotEqual(sorin, try XCTUnwrap(catalogue.imageURL(id: emblem.id, size: "grid")))
    }

    func testGzipAndPlainFileProduceSameCatalogue() throws {
        let object: [String: Any] = ["id": cardID.uuidString, "name": "Example", "image_uris": images("example")]
        let raw = try JSONSerialization.data(withJSONObject: object)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let stream = try XCTUnwrap(gzopen(file.path, "wb"))
        let written = raw.withUnsafeBytes { gzwrite(stream, $0.baseAddress, UInt32($0.count)) }
        XCTAssertEqual(gzclose(stream), Z_OK)
        XCTAssertEqual(written, Int32(raw.count))
        XCTAssertEqual(try NativeArtworkCatalogue.parse(file: file).imageURL(name: "Example", size: "thumb"),
                       try parse([object]).imageURL(name: "Example", size: "thumb"))
    }

    func testCancelledTaskStopsBeforeReadingFile() async {
        let task = Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            return try NativeArtworkCatalogue.parse(file: URL(fileURLWithPath: "/nonexistent-artwork-test"))
        }
        do { _ = try await task.value; XCTFail("Cancellation must stop parsing") }
        catch { XCTAssertTrue(error is CancellationError) }
    }

    private func images(_ key: String) -> [String: String] {
        Dictionary(uniqueKeysWithValues: ["small", "normal", "large"].map { ($0, "https://cards.scryfall.io/\($0)/front/\(key).jpg") })
    }
    private func parse(_ objects: [[String: Any]]) throws -> NativeArtworkCatalogue {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try JSONSerialization.data(withJSONObject: objects).write(to: file)
        return try NativeArtworkCatalogue.parse(file: file)
    }
}

private actor ZombieSearchFixture: DeckStudioScryfallHTTP {
    static let plainID = UUID(uuidString: "00000000-0000-0000-0000-000000000125")!
    private(set) var requests = 0
    func send(_ request: URLRequest) async throws -> Data {
        requests += 1
        let face: [String: Any] = ["name": "Zombie", "type_line": "Token Creature — Zombie",
                                   "oracle_text": "", "power": "2", "toughness": "2", "colors": ["B"],
                                   "image_uris": ["normal": "https://cards.scryfall.io/normal/dualfaced-zombie.jpg"]]
        let rows: [[String: Any]] = [
            ["id": UUID().uuidString, "name": "Snake // Zombie", "object": "card", "layout": "double_faced_token",
             "type_line": NSNull(), "oracle_text": NSNull(), "power": NSNull(), "toughness": NSNull(),
             "colors": NSNull(), "card_faces": [["name": "Snake", "type_line": "Token Creature — Snake",
                  "oracle_text": "", "power": "1", "toughness": "1", "colors": ["G"]], face]],
            ["id": UUID().uuidString, "name": "Zombie // Zombie", "object": "card", "layout": "double_faced_token",
             "type_line": NSNull(), "oracle_text": NSNull(), "power": NSNull(), "toughness": NSNull(),
             "colors": NSNull(), "card_faces": [face, face]],
            ["id": Self.plainID.uuidString, "name": "Zombie", "object": "card", "layout": "token",
             "type_line": "Token Creature — Zombie", "oracle_text": "", "power": "2", "toughness": "2",
             "colors": ["B"], "image_uris": ["normal": "https://cards.scryfall.io/normal/plain-zombie.jpg"]]
        ]
        return try JSONSerialization.data(withJSONObject: ["object": "list", "has_more": false, "data": rows])
    }
}

private actor TokenSearchFixture: DeckStudioScryfallHTTP {
    static let tokenID = UUID(uuidString: "00000000-0000-0000-0000-000000000124")!
    private(set) var requests: [URLRequest] = []
    private let ambiguous: Bool
    init(ambiguous: Bool = false) { self.ambiguous = ambiguous }
    func send(_ request: URLRequest) async throws -> Data {
        requests.append(request)
        func row(_ id: UUID, _ power: String) -> [String: Any] {
            ["id": id.uuidString, "name": "Cat Beast", "object": "card", "layout": "token",
             "type_line": "Token Creature — Cat Beast", "oracle_text": "", "power": power, "toughness": power == "3" ? "2" : power,
             "colors": ["G"], "image_uris": ["normal": "https://cards.scryfall.io/normal/cat-beast.jpg"]]
        }
        var cards = [row(Self.tokenID, "3")]
        if ambiguous { cards.append(row(UUID(), "2")) }
        return try JSONSerialization.data(withJSONObject: ["object": "list", "has_more": false, "data": cards])
    }
}

private actor ArtworkCollectionFixture: DeckStudioScryfallHTTP {
    static let tokenID = UUID(uuidString: "00000000-0000-0000-0000-000000000123")!
    private(set) var requests: [URLRequest] = []
    func send(_ request: URLRequest) async throws -> Data {
        requests.append(request)
        let body = try XCTUnwrap(request.httpBody)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: [[String: String]]])
        let identifiers = try XCTUnwrap(object["identifiers"])
        XCTAssertLessThanOrEqual(identifiers.count, 75)
        let cards: [[String: Any]] = identifiers.map { identifier in
            let token = identifier["id"] != nil
            var card: [String: Any] = ["id": token ? Self.tokenID.uuidString : UUID().uuidString,
                "name": token ? "Soldier" : identifier["name"]!, "object": "card",
                "type_line": token ? "Token Creature — Soldier" : "Creature", "layout": token ? "token" : "normal",
                "oracle_text": "", "power": "1", "toughness": "1", "colors": ["W"],
                "image_uris": Dictionary(uniqueKeysWithValues: ["small", "normal", "large"].map { ($0, "https://cards.scryfall.io/\($0)/front/fixture.jpg") })]
            if identifier["name"] == "Fixture 0" {
                card["all_parts"] = [["id": Self.tokenID.uuidString, "component": "token", "name": "Soldier"]]
            }
            return card
        }
        // The live collection endpoint omits has_more (unlike paginated search).
        return try JSONSerialization.data(withJSONObject: ["object": "list", "not_found": [], "data": cards])
    }
}

/// Scryfall's pictures are WebP under new size names since January 1, 2027.
final class ScryfallPictureTests: XCTestCase {
    /// A flat 672 × 936 picture, as Scryfall's "display" size is.
    private static let webp = Data(base64Encoded: "UklGRsAEAABXRUJQVlA4ILQEAACwigCdASqgAqgDP83m8XO/uDOsoAgD8DmJaW7hd2EbQAnsA99snIe+2TkPfbJyHvtk5D32yclPt5mf7e+80eS+/+3vvNHkvv/t77zRt4B77ZOQ99snIe+2TkPfbJyHvtk5D32ych77ZOQ99snIe+2Tkf88nIe+2TkPfbJyHvtk5D32yc5SL6Xa8XJyHvtk5D32ych77ZOQ99snIe+2TkPfbJyHvtk5D32ych77ZOQ99snIe+2TkPfbJyP+eTkPfbJyHvtk5D32ych77ZQMvFych77ZOQ99snIe+2TkPfbmX6e2TkPfbJyHvtk5D32ych8B+l2vFych77ZOQ99snIe+2TkRA8nIe+2TkPfbJyHvtk5D32yc4iLk5D32ych77ZOQ99snIe+2Yy09snIe+2TkPfbJyHvtk5D34AgHvtk5D32ych77ZOQ99snIfQvpdrxcnIe+2TkPfbJyHvtk5H/PJyHvtk5D32ych77ZOQ99soGXi5OQ99snIe+2TkPfbJyHvtzL9PbJyHvtk5D32ych77ZOQ+A/S7Xi5OQ99snIe+2TkPfbJyIgeTkPfbJyHvtk5D32ych77ZOcRFych77ZOQ99snIe+2TkPfbMZae2TkPfbJyHvtk5D32ych78AQD32ych77ZOQ99snIe+2TkPoX0u14uTkPfbJyHvtk5D32ycj/nk5D32ych77ZOQ99snIe+2UDLxcnIe+2TkPfbJyHvtk5D325l+ntk5D32ych77ZOQ99snIfAfpdrxcnIe+2TkPfbJyHvtk5EQPJyHvtk5D32ych77ZOQ99snOIi5OQ99snIe+2TkPfbJyHvtmMtPbJyHvtk5D32ych77ZOQ9+AIB77ZOQ99snIe+2TkPfbJyH0L6Xa8XJyHvtk5D32ych77ZOR/zych77ZOQ99snIe+2TkPfbKBl4uTkPfbJyHvtk5D32ych77cy/T2ych77ZOQ99snIe+2TkPgP0u14uTkPfbJyHvtk5D32yciIHk5D32ych77ZOQ99snIe+2TnERcnIe+2TkPfbJyHvtk5D32zGWntk5D32ych77ZOQ99snIe/AEA99snIe+2TkPfbJyHvtk5D6F9LteLk5D32ych77ZOQ99snI/55OQ99snIe+2TkPfbJyHvtlAy8XJyHvtk5D32ych77ZOQ99uZfp7ZOQ99snIe+2TkPfbJyHwH6Xa8XJyHvtk5D32ych77ZOREDych77ZOQ99snIe+2TkPfbJziIuTkPfbJyHvtk5D32ych77ZjLT2ych77ZOQ99snIe+2TkPfgCAe+2TkPfbJyHvtk5D32ych9C+l2vFych77ZOQ99snIe+2Tkf88nIe+2TkPfbJyHvtk5D32ygZeLk5D32ych77ZOQ99snIe+3Mv09snIe+2TkPfbJyHvtk5D4D9LteLk5D32ych77ZOQ99snIiB5OQ99snIe+2TkPfbJyHvtk5xEXJyHvtk5D32ych77ZOQ99YAAD+/zX1ir16XjwIRMsb1S8CTZwwJwnDAlTDUgQAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA")!

    func testReadsTheNewSizesAndOnesSavedBeforeTheChange() {
        let now = ["thumb": "t", "grid": "g", "display": "d", "art": "a", "jpeg": "j"], before = ["small": "s", "normal": "n", "large": "l"]
        XCTAssertEqual(["thumb", "grid", "display"].map { ScryfallPicture.address($0, in: now) }, ["t", "g", "d"])
        XCTAssertEqual(["thumb", "grid", "display"].map { ScryfallPicture.address($0, in: before) }, ["s", "n", "l"])
        XCTAssertEqual(ScryfallPicture.address("grid", in: ["jpeg": "j"]), "j")
        XCTAssertNil(ScryfallPicture.address("display", in: ["jpeg": "j"]))
    }

    func testAnAddressSavedBeforeTheChangeMovesToItsWebP() {
        func moved(_ raw: String) -> String { ScryfallPicture.current(URL(string: raw)!).absoluteString }
        XCTAssertEqual(moved("https://cards.scryfall.io/large/front/8/e/8ee4.jpg?1789644446"), "https://cards.scryfall.io/display/front/8/e/8ee4.webp?1789644446")
        XCTAssertEqual(moved("https://cards.scryfall.io/normal/back/8/e/8ee4.jpg"), "https://cards.scryfall.io/grid/back/8/e/8ee4.webp")
        for same in ["https://cards.scryfall.io/display/front/8/e/8ee4.webp?1", "https://cards.scryfall.io/fixture.jpg", "https://example.com/large/front/a.jpg"] {
            XCTAssertEqual(moved(same), same)
        }
    }

    func testAWebPPictureIsTakenAndDrawn() throws {
        XCTAssertTrue(NativeDeckArtwork.isSufficient(Self.webp, for: .inspection))
        let image = try XCTUnwrap(NativeDeckArtwork.decodedImage(Self.webp, variant: .inspection))
        XCTAssertEqual([image.width, image.height], [672, 936])
        XCTAssertTrue(NativeArtworkQuality.high.accepts(Self.webp))
        let url = URL(string: "https://cards.scryfall.io/display/front/a.webp")!
        XCTAssertNoThrow(try NativeDeckArtwork.validate(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "image/webp"])!))
        XCTAssertThrowsError(try NativeDeckArtwork.validate(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "text/html"])!))
        XCTAssertEqual(try NativeDeckArtwork.request(name: "Sol Ring", variant: .inspection).url?.query, "exact=Sol%20Ring&format=image&version=display")
    }

    /// What Scryfall answers from January 1, 2027: none of the old names.
    func testACatalogueWithOnlyTheNewSizesHasEveryPicture() throws {
        let uris = Dictionary(uniqueKeysWithValues: ["thumb", "grid", "display", "art", "crop"].map { ($0, "https://cards.scryfall.io/\($0)/front/a.webp") })
        let data = try JSONSerialization.data(withJSONObject: [["id": UUID().uuidString, "name": "Sol Ring", "layout": "normal", "image_uris": uris]])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try data.write(to: file)
        let catalogue = try NativeArtworkCatalogue.parse(file: file)
        for size in NativeArtworkQuality.allCases.map(\.imageSizeString) {
            XCTAssertEqual(catalogue.imageURL(name: "Sol Ring", size: size)?.path, "/\(size)/front/a.webp")
        }
    }
}
