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

/** The sleeve's colours by the season's quarter (so each season's looks its own): [edge, glow]. */
export function sleeveColours(season: string): [string, string] {
  const month = Number(season.split("-")[1] ?? 1);
  const quarter = Math.floor(((month + 1) % 12) / 3); // Nov–Jan 0, Feb–Apr 1, May–Jul 2, Aug–Oct 3
  return ([["#d9a441", "255,184,77"], ["#6fc3a0", "111,195,160"], ["#e0674f", "255,120,90"], ["#7f8be0", "140,150,255"]] as [string, string][])[quarter];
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

/** "Season 2026-11" sleeves by name: the season's months ("Nov–Jan 2027 Sleeve"). */
export function sleeveName(season: string): string {
  const [year, month] = season.split("-").map(Number);
  const names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  if (!year || !month) return "Season Sleeve";
  const end = (month + 1) % 12, endYear = month + 2 > 12 ? year + 1 : year;
  return `${names[month - 1]}–${names[end]} ${endYear} Sleeve`;
}
