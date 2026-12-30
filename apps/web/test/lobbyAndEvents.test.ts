/** The table browser (src/core/tableBrowser.ts), the home's event card (src/core/homeEvent.ts) and "More time" (TurnClock). */
import { describe, expect, it } from "vitest";
import { AppConfig } from "../src/core/appConfig";
import { countdownText, doubleWeekend, homeEvent } from "../src/core/homeEvent";
import { houseRuleChip, Lobby, TableBrackets, tableRefusal, toggleTableTag, waitedFor } from "../src/core/tableBrowser";
import { TurnClock, TurnClockRules, TurnClockWire } from "../src/core/turnClock";

describe("table browser", () => {
  it("reads mm_lobby row by row, dropping rows that don't read", () => {
    const lobby = Lobby.parse({
      online: 7,
      tables: [
        { code: "ABC234", kind: "game", seats: 4, openSeats: 2, bracket: 3, rules: ["stax", "proxies", "combos"], host: "Jed", players: ["Ana", "", "Extra"], since: 125,
          tags: ["casual", "somethingNew", "voice"], bracketMin: 2, bracketMax: 3, commander: "Oloro, Ageless Ascetic" },
        { code: "abc234", kind: "game", seats: 2, openSeats: 1, rules: [], host: "Lower" },
        { code: "XYZ789", kind: "draft", seats: 3, openSeats: 3, rules: [], host: "Every seat open" },
        { code: "QRS456", kind: "draft", seats: 2, openSeats: 1, bracket: 9, rules: [], host: "Maren", bracketMin: 4, bracketMax: 2 },
      ],
    });
    expect(lobby?.online).toBe(7);
    expect(lobby?.tables).toEqual([
      { code: "ABC234", kind: "game", seats: 4, openSeats: 2, bracket: 3, rules: ["stax", "combos"], host: "Jed", players: ["Ana"], since: 125,
        tags: ["casual", "voice"], brackets: [2, 3], commander: "Oloro, Ageless Ascetic" },
      { code: "QRS456", kind: "draft", seats: 2, openSeats: 1, rules: [], host: "Maren", players: [] },
    ]);
    expect(Lobby.parse({ tables: [] })).toBeUndefined();
    expect(Lobby.parse(null)).toBeUndefined();
  });

  it("sends a listing as mm_table_publish's arguments and words rules as chips", () => {
    expect(Lobby.params({ code: "ABC234", kind: "draft", seats: 3, openSeats: 1, rules: ["extraTurns"] }))
      .toEqual({ p_code: "ABC234", p_kind: "draft", p_seats: 3, p_open_seats: 1, p_bracket: null, p_rules: ["extraTurns"], p_players: [],
        p_tags: [], p_bracket_min: null, p_bracket_max: null, p_commander: null });
    expect(Lobby.params({ code: "ABC234", kind: "game", seats: 3, openSeats: 1, rules: [], players: ["Ana"] }).p_players).toEqual(["Ana"]);
    expect(Lobby.same({ code: "ABC234", kind: "game", seats: 3, openSeats: 1, rules: [], players: ["Ana"] }, { code: "ABC234", kind: "game", seats: 3, openSeats: 1, rules: [] })).toBe(false);
    expect([waitedFor(20), waitedFor(250), waitedFor(7300)]).toEqual(["New", "4 min", "2 hr"]);
    expect(houseRuleChip("extraTurns")).toBe("No extra turns");
    expect(houseRuleChip("landDestruction")).toBe("No mass land destruction");
    expect(Lobby.same({ code: "ABC234", kind: "game", seats: 2, openSeats: 1, rules: [] }, { code: "ABC234", kind: "game", seats: 2, openSeats: 1, rules: [] })).toBe(true);
    expect(Lobby.same({ code: "ABC234", kind: "game", seats: 2, openSeats: 1, rules: [] }, undefined)).toBe(false);
  });
});

describe("table terms", () => {
  it("stretches, shrinks and clears the brackets a host takes", () => {
    const tap = (...taps: number[]) => taps.reduce<TableBrackets | undefined>((range, b) => TableBrackets.tapped(b, range), undefined);
    expect(tap(3)).toEqual([3, 3]);
    expect(tap(3, 2)).toEqual([2, 3]);
    expect(tap(3, 3)).toBeUndefined();
    expect(tap(2, 4, 2)).toEqual([3, 4]);
    expect(tap(2, 4, 4)).toEqual([2, 3]);
    expect(tap(1, 5, 3)).toEqual([3, 3]);
    expect([TableBrackets.title([3, 3]), TableBrackets.title([2, 3])]).toEqual(["Bracket 3 only", "Brackets 2–3"]);
  });

  it("takes only the decks its host asked for", () => {
    const three = { bracket: 3, isPrecon: false }, four = { bracket: 4, isPrecon: false }, precon = { bracket: 2, isPrecon: true };
    expect(tableRefusal(undefined, four)).toBeUndefined();
    expect(tableRefusal({ tags: ["casual"], brackets: [3, 3] }, three)).toBeUndefined();
    expect(tableRefusal({ brackets: [3, 3] }, four)).toBe("Bracket 3 only");
    expect(tableRefusal({ brackets: [1, 5] }, { isPrecon: false })).toBe("Brackets 1–5");
    expect(tableRefusal({ tags: ["precons"] }, three)).toBe("Precons only");
    expect(tableRefusal({ tags: ["precons"] }, precon)).toBeUndefined();
  });

  it("keeps one mood", () => {
    expect(toggleTableTag("cedh", ["casual", "voice"])).toEqual(["cedh", "voice"]);
    expect(toggleTableTag("voice", ["casual", "voice"])).toEqual(["casual"]);
    expect(toggleTableTag("newPlayers", ["voice", "casual"])).toEqual(["casual", "newPlayers", "voice"]);
  });
});

describe("home event card", () => {
  // Wednesday 2 December 2026, Saturday the 5th and Sunday the 6th, local time.
  const wednesday = new Date(2026, 11, 2, 15).getTime(), saturday = new Date(2026, 11, 5, 9).getTime(), sunday = new Date(2026, 11, 6, 22).getTime();
  const sat0 = new Date(2026, 11, 5).getTime(), mon0 = new Date(2026, 11, 7).getTime();

  it("knows the weekend running now or the next one", () => {
    expect(doubleWeekend(wednesday)).toEqual({ starts: sat0, ends: mon0 });
    expect(doubleWeekend(saturday)).toEqual({ starts: sat0, ends: mon0 });
    expect(doubleWeekend(sunday)).toEqual({ starts: sat0, ends: mon0 });
  });

  it("counts down to a double-XP weekend, then to its end; nothing with the switch off", () => {
    expect(homeEvent(wednesday, undefined, true)).toMatchObject({ id: "weekend", title: "Double XP weekend", countdown: { label: "Starts in", at: sat0 } });
    expect(homeEvent(saturday, undefined, true)).toMatchObject({ kicker: "Double XP", countdown: { label: "Ends in", at: mon0 } });
    expect(homeEvent(wednesday, undefined, false)).toBeUndefined();
  });

  it("shows the server's event until it ends, ahead of the weekend", () => {
    const config = AppConfig.parse({ event: { id: "draft-weekend", title: "Draft Weekend", starts: "2026-12-04T18:00:00Z", ends: "2026-12-07T06:00:00Z", play: "draft", extra: 1 } });
    const event = config!.event!;
    expect(event).toEqual({ id: "draft-weekend", title: "Draft Weekend", starts: Date.parse("2026-12-04T18:00:00Z"), ends: Date.parse("2026-12-07T06:00:00Z"), play: "draft" });
    expect(homeEvent(wednesday, event, true)).toMatchObject({ id: "event-draft-weekend", kicker: "Event", play: "draft", countdown: { label: "Starts in", at: event.starts } });
    expect(homeEvent(Date.parse("2026-12-05T00:00:00Z"), event, false)).toMatchObject({ countdown: { label: "Ends in", at: event.ends } });
    expect(homeEvent(Date.parse("2026-12-08T00:00:00Z"), event, false)).toBeUndefined();
    expect(AppConfig.parse({ event: { id: "x", title: "No end" } })!.event).toBeUndefined();
  });

  it("writes the countdown in its two largest units", () => {
    expect(countdownText((2 * 86400 + 4 * 3600 + 59) * 1000)).toBe("2d 4h");
    expect(countdownText((5 * 3600 + 12 * 60) * 1000)).toBe("5h 12m");
    expect(countdownText((12 * 60 + 30) * 1000)).toBe("12m 30s");
    expect(countdownText(-5)).toBe("0s");
  });
});

describe("More time", () => {
  const prompt = (id: string) => ({ id, revision: 1 });
  it("adds 30 s to a running decision, once a decision and three times a game, within the wire's limit", () => {
    const clock = new TurnClock();
    clock.observe("player2", prompt("a"), 0);
    expect(clock.moreTime("player1", 50)).toBe(false);
    expect(clock.moreTime("player2", 50)).toBe(true);
    expect(clock.entries(50)[0]).toMatchObject({ remaining: 40, limit: 40 });
    expect(clock.moreTime("player2", 60)).toBe(false);
    // The packet stays valid for every phone.
    expect(() => TurnClockWire.parse(TurnClockWire.packet("e", false, clock.entries(55)))).not.toThrow();
    clock.observe("player2", prompt("b"), 100);
    expect(clock.moreTime("player2", 100)).toBe(true);
    expect(clock.entries(100)[0].limit).toBe(TurnClockRules.decision + TurnClockRules.moreTime);
    clock.observe("player2", prompt("c"), 200);
    expect(clock.moreTime("player2", 200)).toBe(true);
    clock.observe("player2", prompt("d"), 300);
    expect(clock.moreTime("player2", 300)).toBe(false);
  });

  it("does nothing while the table is paused or after the clock has answered", () => {
    const clock = new TurnClock();
    clock.observe("player1", prompt("a"), 0);
    clock.setPaused(true, 10);
    expect(clock.moreTime("player1", 10)).toBe(false);
    clock.setPaused(false, 20);
    expect(clock.timeout("player1", prompt("a"), true, 200)).toBe("answer");
    expect(clock.moreTime("player1", 200)).toBe(false);
  });
});
