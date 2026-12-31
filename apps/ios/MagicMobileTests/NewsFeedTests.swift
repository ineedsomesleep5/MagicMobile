import XCTest
@testable import MagicMobile

/// NewsFeed (mm_news, docs/NEWS.md): the reply read safely, links only where their source may lead, the last good copy kept,
/// and the server asked at most hourly.
final class NewsFeedTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_446_400) // 2027-01-20 12:00 UTC

    private func reply(_ items: String...) -> Data { Data(#"{"v": 1, "generatedAt": "2027-01-20T11:00:00Z", "items": [\#(items.joined(separator: ","))]}"#.utf8) }

    private func item(_ id: String, kind: String = "headline", source: String = "edhrec", url: String? = "https://edhrec.com/articles/a",
                      expires: String = "2027-02-01T00:00:00Z", extra: String = "") -> String {
        let link = url.map { #""url": "\#($0)","# } ?? ""
        return #"{"id": "\#(id)", "kind": "\#(kind)", "title": "Title \#(id)", "source": "\#(source)", \#(link) "publishedAt": "2027-01-19T09:00:00Z", "expiresAt": "\#(expires)"\#(extra)}"#
    }

    private func makeStore() throws -> (store: NewsFeedStore, reopen: () -> NewsFeedStore) {
        let suite = "NewsFeedTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        addTeardownBlock {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: folder)
        }
        let open = { NewsFeedStore(file: folder.appendingPathComponent("news.json"), defaults: defaults) }
        return (open(), open)
    }

    func testTheReplyIsRead() throws {
        let feed = try XCTUnwrap(NewsFeed.parse(reply(
            item("c", kind: "commander", source: "scryfall-commanders", url: "https://scryfall.com/card/zzz/1/hero",
                 extra: #", "sourceName": "Scryfall", "cardName": "Made-up Hero", "artist": "A Painter", "setCode": "zzz", "pinned": true"#),
            item("h"))))
        XCTAssertEqual(feed.generatedAt, now.addingTimeInterval(-3600))
        XCTAssertEqual(feed.items.map(\.id), ["c", "h"], "the server's order")
        let first = feed.items[0]
        XCTAssertEqual(first.kind, .commander)
        XCTAssertEqual([first.sourceName, first.cardName, first.artist, first.setCode], ["Scryfall", "Made-up Hero", "A Painter", "zzz"])
        XCTAssertTrue(first.pinned)
        XCTAssertEqual(feed.items[1].sourceName, "edhrec")
        XCTAssertFalse(feed.items[1].pinned)
    }

    func testUnknownKindsAndFieldsStayAndBrokenItemsGo() throws {
        let feed = try XCTUnwrap(NewsFeed.parse(reply(
            item("new", kind: "tournament", source: "magicmobile", url: nil, extra: #", "mood": {"a": [1]}, "pinned": "yes""#),
            item("new"), "7", "null", #"{"id": "x"}"#, item("undated").replacingOccurrences(of: "2027-01-19T09:00:00Z", with: "soon"),
            item("no-link", url: nil), item("last"))))
        XCTAssertEqual(feed.items.map(\.id), ["new", "last"])
        XCTAssertEqual(feed.items[0].kind, .other("tournament"))
        XCTAssertEqual(NewsFeed.parse(Data(#"{"v": 2, "items": [], "more": 1}"#.utf8))?.items, [])
        for bad in ["", "[]", "{}", #"{"v": 1}"#, #"{"v": "1", "items": []}"#, #"{"message": "not found"}"#] {
            XCTAssertNil(NewsFeed.parse(Data(bad.utf8)), bad)
        }
        XCTAssertNil(NewsFeed.parse(reply(item(String(repeating: "x", count: NewsFeed.maxBytes)))))
        XCTAssertEqual(NewsFeed.parse(Data(#"{"v": 1, "items": [\#((0..<60).map { item("\($0)") }.joined(separator: ","))]}"#.utf8))?.items.count, 40)
    }

    func testLinksOnlyLeadWhereTheSourceMay() throws {
        XCTAssertEqual(NewsItem.link("https://www.mtggoldfish.com/articles/a?b=1", source: "mtggoldfish")?.host, "www.mtggoldfish.com")
        for bad in ["http://edhrec.com/a", "https://scryfall.com/a", "https://edhrec.com.evil.test/", "https://evil-edhrec.com/", "javascript:alert(1)",
                    "https://edhrec.com@evil.test/", "https://a:b@edhrec.com/", "https://edhrec.com:8443/", #"https://evil.test\\@edhrec.com/"#, "edhrec.com/a", "", "magicmobile://x"] {
            XCTAssertNil(NewsItem.link(bad, source: "edhrec"), bad)
        }
        XCTAssertNil(NewsItem.link("https://edhrec.com/a", source: "somebody"))
        XCTAssertEqual(NewsFeed.parse(reply(item("bad", url: "https://evil.test/"), item("good")))?.items.map(\.id), ["good"])
    }

    func testASetCountsDownByThePlayersCalendar() throws {
        let set = try XCTUnwrap(NewsFeed.parse(Data(#"{"v": 1, "items": [{"id": "set:zzz", "kind": "set", "title": "Set", "source": "scryfall-sets", "publishedAt": "2027-02-05T00:00:00Z"}]}"#.utf8))?.items.first)
        for zone in ["America/Los_Angeles", "UTC", "Pacific/Auckland"] {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
            func at(_ month: Int, _ day: Int) throws -> Date { try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: 21))) }
            XCTAssertEqual(set.daysUntilRelease(now: try at(1, 20), calendar: calendar), 16, zone)
            XCTAssertEqual(set.daysUntilRelease(now: try at(2, 5), calendar: calendar), 0, zone)
            XCTAssertNil(set.daysUntilRelease(now: try at(2, 6), calendar: calendar), zone)
        }
        XCTAssertNil(NewsFeed.parse(reply(item("h")))?.items[0].daysUntilRelease(now: now))
    }

    func testTheServerIsAskedAtMostHourly() async throws {
        let (store, reopen) = try makeStore()
        var asked = 0
        func ask(_ store: NewsFeedStore, _ minutes: Double) async {
            await store.refresh(now: now.addingTimeInterval(minutes * 60)) { asked += 1; return reply(item("\(asked)")) }
        }
        await ask(store, 0)
        await ask(store, 59)
        await ask(reopen(), 59)
        XCTAssertEqual(asked, 1, "a relaunch doesn't ask again")
        await ask(store, 60)
        XCTAssertEqual(store.items(now: now).map(\.id), ["2"])
        await ask(store, -600)
        XCTAssertEqual(asked, 3, "a clock set back doesn't stop the news")
        await store.refresh(now: now.addingTimeInterval(6000)) { asked += 1; throw URLError(.timedOut) }
        await ask(store, 101)
        XCTAssertEqual(asked, 4, "a failed ask counts too")
    }

    func testTheLastGoodCopyStaysAndOldItemsDrop() async throws {
        let (store, reopen) = try makeStore()
        XCTAssertEqual(store.items(now: now), [])
        let good = reply(item("short", expires: "2027-01-20T13:00:00Z"), item("long"))
        await store.refresh(now: now) { good }
        await store.refresh(now: now.addingTimeInterval(3600)) { Data("<html>".utf8) }
        await store.refresh(now: now.addingTimeInterval(7200)) { throw URLError(.notConnectedToInternet) }
        XCTAssertEqual(store.items(now: now).map(\.id), ["short", "long"])
        XCTAssertEqual(reopen().items(now: now.addingTimeInterval(3600)).map(\.id), ["long"], "kept on disk, without what is over")
    }
}
