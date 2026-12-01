/** The free season pass (src/core/seasonPass.ts). */
import { describe, expect, it } from "vitest";
import type { MatchRecord } from "../src/core/playerRecord";
import { PASS_REWARDS, PassRewards, passProgress, sleeveColours } from "../src/core/seasonPass";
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
