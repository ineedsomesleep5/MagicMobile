/** The free season pass (src/core/seasonPass.ts). */
import { describe, expect, it } from "vitest";
import type { MatchRecord } from "../src/core/playerRecord";
import { chosenSleeve, DeckLooks, nextReward, PASS_REWARDS, PassRewards, passProgress, sleeveColours, sleeveName } from "../src/core/seasonPass";
import { RankLadder } from "../src/core/rankLadder";

const game = (id: string, date: Date) => ({ id, date: date.getTime() }) as MatchRecord;
// Wednesday 2 December 2026 and Saturday 5 December 2026, noon local time; both in the Nov 2026 – Jan 2027 season.
const wednesday = new Date(2026, 11, 2, 12), saturday = new Date(2026, 11, 5, 12);

describe("season pass", () => {
  it("counts this season's games once each, weekend games twice", () => {
    const matches = [game("a", wednesday), game("a", wednesday), game("b", saturday), game("old", new Date(2026, 8, 1, 12))];
    expect(passProgress(matches, saturday.getTime(), true)).toMatchObject({ season: RankLadder.season(saturday), games: 2, weekendGames: 1, points: 3 });
    expect(passProgress(matches, saturday.getTime(), false).points).toBe(2);
  });

  it("reaches its rewards at 10, 25 and 50", () => {
    const matches = Array.from({ length: 25 }, (_, i) => game(`g${i}`, wednesday));
    expect(passProgress(matches, wednesday.getTime(), true).reached).toEqual(["sleeve", "gilded"]);
    expect(PASS_REWARDS.map((r) => r.at)).toEqual([10, 25, 50]);
  });

  it("keeps what you earned through the next season, a sleeve per season", () => {
    const store = new Map<string, string>();
    const rewards = new PassRewards({ get: (k) => store.get(k), set: (k, v) => void store.set(k, v) });
    const ten = Array.from({ length: 10 }, (_, i) => game(`g${i}`, wednesday));
    expect(rewards.keep(passProgress(ten, wednesday.getTime(), true))).toBe(true);
    expect(rewards.keep(passProgress(ten, wednesday.getTime(), true))).toBe(false);
    // The next season starts the pass again; the sleeve stays.
    const later = new Date(2027, 2, 3, 12).getTime();
    expect(passProgress(ten, later, true).points).toBe(0);
    expect(rewards.sleeves()).toEqual([RankLadder.season(wednesday)]);
    expect(rewards.has("gilded")).toBe(false);
  });

  it("gives each quarter its own sleeve colours", () => {
    expect(sleeveColours("2026-11")).not.toEqual(sleeveColours("2027-02"));
  });
});

describe("season pass display (2026-12-02)", () => {
  it("wears the chosen sleeve, none when off, else the newest earned", () => {
    expect(chosenSleeve(["2027-02", "2026-11"], undefined)).toBe("2027-02");
    expect(chosenSleeve(["2027-02", "2026-11"], "2026-11")).toBe("2026-11");
    expect(chosenSleeve(["2027-02", "2026-11"], "off")).toBeUndefined();
    expect(chosenSleeve(["2027-02"], "2025-05")).toBe("2027-02");
    expect(chosenSleeve([], "on")).toBeUndefined();
  });

  it("names the next reward and the games left, nothing once complete", () => {
    expect(nextReward(3)).toEqual({ reward: "sleeve", title: "Season Sleeve", left: 7 });
    expect(nextReward(10)).toEqual({ reward: "gilded", title: "Gilded Foil", left: 15 });
    expect(nextReward(50)).toBeUndefined();
  });

  it("names a season's sleeve by its months", () => {
    expect(sleeveName("2026-11")).toBe("Hearthfire 2026–27");
    expect(sleeveName("2027-02")).toBe("Verdant 2027");
    expect(sleeveName("2027-08")).toBe("Starfall 2027");
  });
});

describe("deck looks (2026-12-02)", () => {
  const memory = () => { const m = new Map<string, string>(); return { get: (k: string) => m.get(k), set: (k: string, v: string) => { m.set(k, v); } }; };
  it("lets a deck wear its own sleeve and table, falling back to the Collection's", () => {
    const looks = new DeckLooks(memory());
    const earned = ["2027-02", "2026-11"];
    expect(looks.sleeve("precon:a", earned, "2026-11")).toBe("2026-11");
    looks.set("precon:a", { sleeve: "2027-02", table: "volcano" });
    expect(looks.sleeve("precon:a", earned, "2026-11")).toBe("2027-02");
    expect(looks.get("precon:a").table).toBe("volcano");
    looks.set("precon:a", { sleeve: "off" });
    expect(looks.sleeve("precon:a", earned, "2026-11")).toBeUndefined();
    looks.set("precon:a", { sleeve: "2019-05" });
    expect(looks.sleeve("precon:a", earned, "2026-11")).toBe("2026-11");
    looks.set("precon:a", { sleeve: undefined, table: undefined });
    expect(looks.get("precon:a")).toEqual({});
  });
});
