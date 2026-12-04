/**
 * The free season pass (Caleb, 2026-12-01: "a reason to come back"; 2026-12-03: "make sure the XP actually gains
 * something"). Every game you finish this season earns XP: 2 for a win, 1 otherwise, and twice that on a Saturday or Sunday
 * while the server's `doubleWeekends` switch is on (on unless named off). Seven cosmetic rewards, each yours for good once
 * reached:
 *   10 XP: the season's card sleeve on your library,
 *   20 XP: the Volcano table, yours to pick in Quick Match and Ranked,
 *   25 XP: a gilded foil on your commander,
 *   35 XP: the Utopia table,
 *   50 XP: every table,
 *   75 XP: the living sleeve (your sleeve's light moves),
 *  100 XP: the gilded deck (gold on every card you play) and the season's trophy on your profile shelf (the server's
 *          `pass_xp` award rule counts the same XP from your saved games).
 * Progress is read from your games (this browser's and, signed in, every device's: mm_my_games). Checked by
 * test/seasonPass.test.ts; iOS mirrors it in SeasonPass.swift.
 */
import type { MatchRecord } from "./playerRecord";
import { RankLadder } from "./rankLadder";

export type PassReward = "sleeve" | "tableVolcano" | "gilded" | "tableUtopia" | "tables" | "livingSleeve" | "gildedDeck";
export const PASS_REWARDS: readonly { at: number; reward: PassReward; title: string }[] = [
  { at: 10, reward: "sleeve", title: "Season Sleeve" },
  { at: 20, reward: "tableVolcano", title: "Volcano Table" },
  { at: 25, reward: "gilded", title: "Gilded Foil" },
  { at: 35, reward: "tableUtopia", title: "Utopia Table" },
  { at: 50, reward: "tables", title: "Every Table" },
  { at: 75, reward: "livingSleeve", title: "Living Sleeve" },
  { at: 100, reward: "gildedDeck", title: "Gilded Deck" },
];
export const PASS_LENGTH = PASS_REWARDS[PASS_REWARDS.length - 1].at;
/** The tables single rewards give; "tables" gives them all. */
export const PASS_TABLES: Partial<Record<PassReward, string>> = { tableVolcano: "volcano", tableUtopia: "utopia" };
/** The XP a table unlocks at: its own reward, or every table's (walnut comes with the first). */
export function tableUnlockAt(table: string): number {
  const own = PASS_REWARDS.find((r) => PASS_TABLES[r.reward] === table);
  return own?.at ?? (table === "walnut" ? PASS_REWARDS.find((r) => PASS_TABLES[r.reward])!.at : rewardAt("tables"));
}

/** Saturday or Sunday where the game was played. */
export const isWeekend = (date: number) => { const day = new Date(date).getDay(); return day === 0 || day === 6; };

/** One game's XP: 2 for a win, 1 for a loss or draw, doubled on a weekend while double weekends are on. */
export const gameXP = (match: Pick<MatchRecord, "outcome" | "date">, doubleWeekends: boolean) =>
  (match.outcome === "win" ? 2 : 1) * (doubleWeekends && isWeekend(match.date) ? 2 : 1);

export interface PassProgress { season: string; points: number; games: number; wins: number; weekendGames: number; reached: PassReward[] }

/** This season's XP from its games, once each by id. */
export function passProgress(matches: readonly MatchRecord[], now: number, doubleWeekends: boolean): PassProgress {
  const season = RankLadder.season(now);
  const seen = new Set<string>();
  let games = 0, wins = 0, weekendGames = 0, points = 0;
  for (const match of matches) {
    if (seen.has(match.id) || RankLadder.season(match.date) !== season) continue;
    seen.add(match.id);
    games += 1;
    if (match.outcome === "win") wins += 1;
    if (isWeekend(match.date)) weekendGames += 1;
    points += gameXP(match, doubleWeekends);
  }
  return { season, points, games, wins, weekendGames, reached: PASS_REWARDS.filter((r) => points >= r.at).map((r) => r.reward) };
}

interface Store { get(key: string): string | undefined; set(key: string, value: string): void }

/** Options switches for the rewards once earned (on unless turned off). */
export const PASS_SLEEVE_KEY = "mm.web.pass.sleeve";
export const PASS_GILDED_KEY = "mm.web.pass.gilded";
export const PASS_LIVING_KEY = "mm.web.pass.living";
export const PASS_GILDED_DECK_KEY = "mm.web.pass.gildedDeck";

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
  /**
   * The tables you may pick, kept or just `reached`: every one with "tables", else those the single rewards gave, with the
   * walnut house table alongside the first. Empty until then: every game draws its own.
   */
  tables(all: readonly string[], reached: readonly PassReward[] = []): string[] {
    const owns = (reward: Exclude<PassReward, "sleeve">) => this.has(reward) || reached.includes(reward);
    const picked = new Set(owns("tables") ? all : (Object.entries(PASS_TABLES) as [Exclude<PassReward, "sleeve">, string][]).filter(([reward]) => owns(reward)).map(([, table]) => table));
    if (picked.size > 0) picked.add("walnut");
    return all.filter((table) => picked.has(table));
  }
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

/** The XP a reward is reached at. */
export const rewardAt = (reward: PassReward) => PASS_REWARDS.find((r) => r.reward === reward)!.at;

/** Which reward comes next and how much XP is left to it; undefined once the pass is complete. */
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
