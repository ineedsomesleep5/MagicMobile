/**
 * The free season pass (Caleb, 2026-12-01: "a reason to come back"): every game you finish this season, against the AI or
 * people, moves it on; games on a Saturday or Sunday count twice while the server's `doubleWeekends` switch is on (on
 * unless named off). Three cosmetic rewards, each yours for good once reached:
 *   10 games: the season's card sleeve on your library,
 *   25 games: a gilded foil on your commander,
 *   50 games: choosing your table in Quick Match and Ranked.
 * Progress is read from your games (this browser's and, signed in, every device's: mm_my_games), so it needs nothing new
 * on the server. Checked by test/seasonPass.test.ts.
 */
import type { MatchRecord } from "./playerRecord";
import { RankLadder } from "./rankLadder";

export type PassReward = "sleeve" | "gilded" | "tables";
export const PASS_REWARDS: readonly { at: number; reward: PassReward; title: string }[] = [
  { at: 10, reward: "sleeve", title: "Season Sleeve" },
  { at: 25, reward: "gilded", title: "Gilded Foil" },
  { at: 50, reward: "tables", title: "Choose Your Table" },
];
export const PASS_LENGTH = PASS_REWARDS[PASS_REWARDS.length - 1].at;

/** Saturday or Sunday where the game was played. */
export const isWeekend = (date: number) => { const day = new Date(date).getDay(); return day === 0 || day === 6; };

export interface PassProgress { season: string; points: number; games: number; weekendGames: number; reached: PassReward[] }

/** This season's games, once each by id, the weekend ones twice when `doubleWeekends`. */
export function passProgress(matches: readonly MatchRecord[], now: number, doubleWeekends: boolean): PassProgress {
  const season = RankLadder.season(now);
  const seen = new Set<string>();
  let games = 0, weekendGames = 0;
  for (const match of matches) {
    if (seen.has(match.id) || RankLadder.season(match.date) !== season) continue;
    seen.add(match.id);
    games += 1;
    if (isWeekend(match.date)) weekendGames += 1;
  }
  const points = games + (doubleWeekends ? weekendGames : 0);
  return { season, points, games, weekendGames, reached: PASS_REWARDS.filter((r) => points >= r.at).map((r) => r.reward) };
}

interface Store { get(key: string): string | undefined; set(key: string, value: string): void }

/** Options switches for the rewards once earned (on unless turned off). */
export const PASS_SLEEVE_KEY = "mm.web.pass.sleeve";
export const PASS_GILDED_KEY = "mm.web.pass.gilded";

/**
 * Rewards kept in this browser: once reached they stay through later seasons (the pass starts again; what you earned
 * doesn't). Sleeves are per season, so each season's sleeve is its own.
 */
export class PassRewards {
  static readonly key = "mm.web.pass.rewards";
  constructor(private readonly store: Store) {}

  private read(): Record<string, string> {
    try { const value = JSON.parse(this.store.get(PassRewards.key) ?? "{}"); return value && typeof value === "object" ? value : {}; } catch { return {}; }
  }

  /** Remembers what `progress` reached; true when something new was earned. */
  keep(progress: PassProgress): boolean {
    const kept = this.read();
    let added = false;
    for (const reward of progress.reached) {
      const id = reward === "sleeve" ? `sleeve:${progress.season}` : reward;
      if (kept[id] === undefined) { kept[id] = progress.season; added = true; }
    }
    if (added) this.store.set(PassRewards.key, JSON.stringify(kept));
    return added;
  }

  has(reward: Exclude<PassReward, "sleeve">) { return this.read()[reward] !== undefined; }
  /** The seasons whose sleeve you earned, newest first. */
  sleeves(): string[] { return Object.keys(this.read()).filter((k) => k.startsWith("sleeve:")).map((k) => k.slice(7)).sort().reverse(); }
}

/** A season's sleeve look by its quarter (so each season's is its own): the trim, its glow, and the cloth's two shades. */
export interface SleevePalette { edge: string; glow: string; deep: string; mid: string; name: string }
const SLEEVE_PALETTES: SleevePalette[] = [
  { edge: "#e8b955", glow: "255,184,77", deep: "#2a080c", mid: "#7a1a20", name: "Hearthfire" }, // Nov–Jan
  { edge: "#9fe3c4", glow: "111,195,160", deep: "#04201a", mid: "#0f5a45", name: "Verdant" }, // Feb–Apr
  { edge: "#ffc07a", glow: "255,120,90", deep: "#2e0e04", mid: "#a33a12", name: "Emberfall" }, // May–Jul
  { edge: "#b9c3ff", glow: "140,150,255", deep: "#090c2c", mid: "#2c3890", name: "Starfall" }, // Aug–Oct
];
export function sleevePalette(season: string): SleevePalette {
  const month = Number(season.split("-")[1] ?? 1);
  return SLEEVE_PALETTES[Math.floor(((month + 1) % 12) / 3)]; // Nov–Jan 0, Feb–Apr 1, May–Jul 2, Aug–Oct 3
}
/** The sleeve's trim and glow: [edge, glow]. */
export function sleeveColours(season: string): [string, string] {
  const { edge, glow } = sleevePalette(season);
  return [edge, glow];
}

/**
 * The sleeve your library wears: the one chosen in the Collection (a season id), none for "off", else the newest you
 * earned ("on" or nothing chosen yet). A chosen season you no longer hold falls back to the newest.
 */
export function chosenSleeve(earned: readonly string[], choice: string | undefined): string | undefined {
  if (choice === "off") return undefined;
  if (choice && earned.includes(choice)) return choice;
  return earned[0];
}

/** Which reward comes next and how many games are left to it; undefined once the pass is complete. */
export function nextReward(points: number): { reward: PassReward; title: string; left: number } | undefined {
  const next = PASS_REWARDS.find((r) => points < r.at);
  return next && { reward: next.reward, title: next.title, left: next.at - points };
}

/** A season's sleeve by name: its look and its years ("Hearthfire 2026–27", "Verdant 2027"). */
export function sleeveName(season: string): string {
  const [year, month] = season.split("-").map(Number);
  if (!year || !month) return "Season Sleeve";
  const endYear = month + 2 > 12 ? year + 1 : year;
  return `${sleevePalette(season).name} ${endYear === year ? year : `${year}–${String(endYear).slice(2)}`}`;
}

/**
 * A deck's own look (Caleb, 2026-12-02: "edit your sleeve and mat in the deck tab"): its sleeve (a season id, or "off") and
 * its table, each falling back to your Collection's choice when unset. Kept in this browser by deck selection id.
 */
export const DECK_LOOKS_KEY = "mm.web.pass.deckLooks";
export interface DeckLook { sleeve?: string; table?: string }
export class DeckLooks {
  constructor(private readonly store: Store) {}
  private read(): Record<string, DeckLook> {
    try { const value = JSON.parse(this.store.get(DECK_LOOKS_KEY) ?? "{}"); return value && typeof value === "object" ? value : {}; } catch { return {}; }
  }
  get(deckID: string): DeckLook { return this.read()[deckID] ?? {}; }
  /** Sets or clears (undefined) one part of a deck's look. */
  set(deckID: string, patch: DeckLook) {
    const all = this.read();
    const next: DeckLook = { ...all[deckID], ...patch };
    for (const k of Object.keys(next) as (keyof DeckLook)[]) if (next[k] === undefined) delete next[k];
    if (Object.keys(next).length === 0) delete all[deckID]; else all[deckID] = next;
    this.store.set(DECK_LOOKS_KEY, JSON.stringify(all));
  }
  /** The sleeve a game with this deck wears: the deck's own when it still holds, else your Collection's. */
  sleeve(deckID: string | undefined, earned: readonly string[], collectionChoice: string | undefined): string | undefined {
    const own = deckID ? this.get(deckID).sleeve : undefined;
    return own === undefined ? chosenSleeve(earned, collectionChoice) : chosenSleeve(earned, own === "off" || earned.includes(own) ? own : collectionChoice);
  }
}
