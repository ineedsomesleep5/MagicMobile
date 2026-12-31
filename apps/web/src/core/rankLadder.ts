/**
 * Port of RankLadder.swift (Android RankLadder.kt): the ranked ladder (1v1). Bronze to Diamond in four divisions
 * each (IV lowest, I highest), then Mythic. Four pips fill a division. Wins and losses both move you, so you can
 * rank down too. Checked by test/rankLadder.test.ts against parity/ranked-cases.json.
 */

import { CommanderBracket } from "./brackets";

export type RankTier = "bronze" | "silver" | "gold" | "platinum" | "diamond" | "mythic";
export const RankTier = {
  all: ["bronze", "silver", "gold", "platinum", "diamond", "mythic"] as RankTier[],
  /** Swift's raw value, 0 (Bronze) to 5 (Mythic); tiers compare by it. */
  index: (tier: RankTier) => RankTier.all.indexOf(tier),
  at: (index: number): RankTier => RankTier.all[index] ?? "bronze",
  min: (a: RankTier, b: RankTier): RankTier => (RankTier.index(a) <= RankTier.index(b) ? a : b),
  name: (tier: RankTier) => tier.charAt(0).toUpperCase() + tier.slice(1),
  /** The badge art (iOS Assets.xcassets tavern-rank-*). */
  assetName: (tier: RankTier) => `tavern-rank-${tier}`,
  /**
   * Brackets your opponents' decks come from at this tier, as [lower, upper]. Bracket 1 is never asked for: the
   * Exhibition AI decks are tribal lists no weaker than Battlecruiser, so Bronze plays precons instead.
   */
  opponentBrackets(tier: RankTier): [number, number] {
    switch (tier) {
      case "bronze": case "silver": return [2, 2];
      case "gold": return [2, 3];
      case "platinum": return [3, 3];
      case "diamond": return [3, 4];
      case "mythic": return [4, 4];
    }
  },
  /** The strongest deck you may queue with here; Diamond and Mythic take any. A weaker deck is allowed and earns an extra pip per win. */
  maxDeckBracket: (tier: RankTier) => (RankTier.index(tier) >= RankTier.index("diamond") ? CommanderBracket.unlimited : RankTier.opponentBrackets(tier)[1]),
  /** Pips a ranked win earns here (Arena's Bo1 steps; ladder option B, Caleb 2026-10-15): two up to Gold, one from Platinum. */
  winPips: (tier: RankTier) => (RankTier.index(tier) <= RankTier.index("gold") ? 2 : 1),
  /** Pips a ranked loss costs here: none in Bronze. */
  lossPips: (tier: RankTier) => (tier === "bronze" ? 0 : 1),
  /** Bronze AI opponents play only the official precons, the gentlest decks in the pool. */
  preconOpponentsOnly: (tier: RankTier) => tier === "bronze",
  /**
   * XMage AI skill for AI opponents at this tier (AIDifficulty.java): Bronze to Gold look fewer moves ahead and make
   * deliberate mistakes, Platinum plays upstream's full strength, Diamond and Mythic play as experts. Mythic stops at 6.
   */
  aiSkill: (tier: RankTier) => RankTier.index(tier) + 1,
} as const;

/**
 * A place on the ladder. `division` is 4 (lowest) to 1, 0 for Mythic; `pips` is 0–3 below Mythic and counts up
 * without limit in Mythic. Plain data (it is stored as JSON); build one with `RankPosition.make` to normalise it.
 */
export interface RankPosition { tier: RankTier; division: number; pips: number }
export const RankPosition = {
  pipsPerDivision: 4,
  divisions: 4,
  /** Steps below Mythic: five tiers of four divisions. */
  mythicStep: 20,

  /** Swift's memberwise init: clamps division and pips. */
  make(tier: RankTier, division: number, pips: number): RankPosition {
    return {
      tier,
      division: tier === "mythic" ? 0 : Math.min(4, Math.max(1, division)),
      pips: Math.max(0, tier === "mythic" ? pips : Math.min(RankPosition.pipsPerDivision - 1, pips)),
    };
  },

  /** Every pip ever earned, as one number, back to a place. */
  fromPoints(value: number): RankPosition {
    const points = Math.max(0, value);
    const step = Math.floor(points / RankPosition.pipsPerDivision);
    if (step >= RankPosition.mythicStep) return RankPosition.make("mythic", 0, points - RankPosition.mythicStep * RankPosition.pipsPerDivision);
    return RankPosition.make(RankTier.at(Math.floor(step / RankPosition.divisions)), RankPosition.divisions - (step % RankPosition.divisions),
      points % RankPosition.pipsPerDivision);
  },

  atStep: (step: number) => RankPosition.fromPoints(Math.max(0, Math.min(RankPosition.mythicStep, step)) * RankPosition.pipsPerDivision),

  /** A standing as the profile server keeps it: the ladder step and pips. */
  published(step: number, pips: number): RankPosition {
    const base = RankPosition.atStep(step);
    return RankPosition.make(base.tier, base.division, pips);
  },

  start: { tier: "bronze", division: 4, pips: 0 } as RankPosition,

  /** 0 (Bronze IV) to 20 (Mythic). */
  step: (p: RankPosition) => (p.tier === "mythic" ? RankPosition.mythicStep : RankTier.index(p.tier) * RankPosition.divisions + (RankPosition.divisions - p.division)),
  /** Every pip ever earned, as one number: losing below 0 pips steps down a division. */
  points: (p: RankPosition) => RankPosition.step(p) * RankPosition.pipsPerDivision + p.pips,

  compare: (a: RankPosition, b: RankPosition) => RankPosition.points(a) - RankPosition.points(b),
  equal: (a: RankPosition, b: RankPosition) => a.tier === b.tier && a.division === b.division && a.pips === b.pips,
  max: (a: RankPosition, b: RankPosition) => (RankPosition.compare(a, b) < 0 ? b : a),

  divisionNumeral: (p: RankPosition) => ["", "I", "II", "III", "IV"][Math.min(4, Math.max(0, p.division))],
  /** "Gold II", "Mythic". */
  title: (p: RankPosition) => (p.tier === "mythic" ? RankTier.name(p.tier) : `${RankTier.name(p.tier)} ${RankPosition.divisionNumeral(p)}`),

  /** The AI's bracket here: the lower bracket of a tier's range in divisions IV–III, the upper in II–I. */
  opponentBracket(p: RankPosition): number {
    const [lower, upper] = RankTier.opponentBrackets(p.tier);
    return p.division >= 3 ? lower : upper;
  },
} as const;

export type RankOutcome = "win" | "loss" | "draw";

/** A third straight win below Gold (declared, never awarded: parity case "no streak bonus"), or a win with a deck below the tier's opponent brackets. */
export type RankBonus = "streak" | "underdog";
export type RankChangeKind = "none" | "pipUp" | "pipDown" | "divisionUp" | "divisionDown" | "tierUp" | "tierDown" | "placing" | "placed";

/** How one ranked result moved you. */
export interface RankChange {
  outcome: RankOutcome; before: RankPosition; after: RankPosition; bonuses: RankBonus[];
  /** A placement match: the placements still to play after it. */
  placementLeft?: number;
}
export const RankChange = {
  pipDelta: (change: RankChange) => RankPosition.points(change.after) - RankPosition.points(change.before),
  /** What the game did on the ladder itself: placements don't move you pip by pip. */
  ladderDelta: (change: RankChange) => (change.placementLeft === undefined ? RankChange.pipDelta(change) : undefined),
  /** "Placement 3 of 5", counting the game just played, while the climb stays hidden; undefined on the last game, when the rank shows. */
  placementTitle(change: RankChange): string | undefined {
    const left = change.placementLeft;
    return left === undefined || left <= 0 ? undefined : `Placement ${RankLadder.placementMatches - left} of ${RankLadder.placementMatches}`;
  },
  kind(change: RankChange): RankChangeKind {
    const { before, after } = change;
    if (change.placementLeft !== undefined) return change.placementLeft === 0 ? "placed" : "placing";
    if (after.tier !== before.tier) return RankTier.index(after.tier) > RankTier.index(before.tier) ? "tierUp" : "tierDown";
    if (after.division !== before.division) return after.division < before.division ? "divisionUp" : "divisionDown";
    if (after.pips !== before.pips) return after.pips > before.pips ? "pipUp" : "pipDown";
    return "none";
  },
  /** A game's move on the ladder in words (ProfileGame.rankLine): "Gold II: 3 → 5 pips", or "Gold II → Gold I" across a title and in Mythic. */
  line(change: RankChange): string {
    const placement = RankChange.placementTitle(change);
    if (placement !== undefined) return placement;
    const before = RankPosition.title(change.before), after = RankPosition.title(change.after);
    return before === after && change.after.tier !== "mythic" ? `${after}: ${change.before.pips} → ${change.after.pips} pips` : `${before} → ${after}`;
  },
} as const;

/** The server's move on the ladder for a ranked AI result (RankedStanding.Change). */
export interface ServerRankChange { pointsBefore: number; pointsAfter: number; bonuses?: string[]; placementLeft?: number }

/** The server's word on a ranked AI result (iOS RankSettlement), for the result screen and the game history. */
export const RankSettlement = {
  /** A win the server held back from the ladder. */
  held: (settlement: string | undefined) => ["too_soon", "capped", "unverified"].includes(settlement ?? ""),
  /** Why a ranked win left the ladder alone, as the player reads it; undefined when it counted. */
  note(settlement: string | undefined, check: string | undefined, deckBracket: number): string | undefined {
    switch (settlement) {
      case "too_soon": return "Not ranked: the game ended too quickly";
      case "capped": return "Not ranked: 12 ranked wins a day";
      case "unverified":
        switch (check) {
          case "too_short": return `Not ranked: wins before turn ${deckBracket >= 5 ? 3 : 5} don't count`;
          case "too_fast": return "Not ranked: the game ended too quickly";
          default: return "Not ranked: this win couldn't be checked";
        }
      default: return undefined;
    }
  },
} as const;

export interface SeasonRecord { season: string; final: RankPosition; peak: RankPosition; wins: number; losses: number }

/** The player's ranked standing for the current season, plus past seasons (newest first). */
export interface RankState {
  season: string;
  position: RankPosition;
  peak: RankPosition;
  wins: number;
  losses: number;
  draws: number;
  winStreak: number;
  history: SeasonRecord[];
  /** Placement matches still to play. Optional because profiles saved before placements have no such field. */
  placementGames?: number;
}
export const RankState = {
  fresh: (season: string): RankState =>
    ({ season, position: RankPosition.start, peak: RankPosition.start, wins: 0, losses: 0, draws: 0, winStreak: 0, history: [] }),
  /** A new player's first season starts with placements too. */
  newPlayer: (season: string): RankState => ({ ...RankState.fresh(season), placementGames: RankLadder.placementMatches }),

  placementLeft: (state: RankState) => state.placementGames ?? 0,
  isPlacing: (state: RankState) => RankState.placementLeft(state) > 0,
  /** The rank to show: while placing, the climb stays hidden until the last game. */
  shownPosition: (state: RankState) => (RankState.isPlacing(state) ? RankPosition.start : state.position),
  /** "Placement 2 of 5", counting the game about to be played, or the rank's own title. */
  shownTitle: (state: RankState) => (RankState.isPlacing(state)
    ? `Placement ${RankLadder.placementMatches - RankState.placementLeft(state) + 1} of ${RankLadder.placementMatches}`
    : RankPosition.title(state.position)),
  /** The tier whose deck limit applies. Placements start low, so they take decks up to the highest place they can reach. */
  deckLimitTier: (state: RankState): RankTier => (RankState.isPlacing(state) ? RankLadder.placementTier : state.position.tier),
} as const;

const DAY = 86_400_000;

export const RankLadder = {
  /**
   * The first quarterly season (Caleb, 2026-10-26), as year * 12 + month index: October 2026 was a month; from November
   * 2026 a season is three months, named by its first ("2026-11" runs November to January). RankLadder.swift; mm_season_for.
   */
  firstQuarter: 2026 * 12 + 10,

  /** The season holding a date, in UTC: "2026-10", then "2026-11", "2027-02", … */
  season(date: Date | number): string {
    const value = new Date(date);
    let index = value.getUTCFullYear() * 12 + value.getUTCMonth();
    if (index >= RankLadder.firstQuarter) index = RankLadder.firstQuarter + Math.floor((index - RankLadder.firstQuarter) / 3) * 3;
    return `${String(Math.floor(index / 12)).padStart(4, "0")}-${String((index % 12) + 1).padStart(2, "0")}`;
  },

  /** How many months a season lasts; undefined for a malformed season. */
  seasonMonths(season: string): number | undefined {
    // Swift: split on "-" (empty pieces dropped), keep the pieces that read as integers, expect exactly two.
    const parts = season.split("-").filter((piece) => piece.length > 0 && /^[+-]?\d+$/.test(piece)).map(Number);
    if (parts.length !== 2) return undefined;
    return parts[0] * 12 + parts[1] - 1 >= RankLadder.firstQuarter ? 3 : 1;
  },

  /**
   * The season's number on its badge: October 2026 is Season 1, the first quarter (November 2026) Season 2, and so on;
   * undefined before October 2026 or for a malformed season (RankLadder.seasonNumber).
   */
  seasonNumber(season: string): number | undefined {
    const parts = season.split("-").filter((piece) => piece.length > 0 && /^[+-]?\d+$/.test(piece)).map(Number);
    if (parts.length !== 2) return undefined;
    const index = parts[0] * 12 + parts[1] - 1;
    if (index < RankLadder.firstQuarter) return index === RankLadder.firstQuarter - 1 ? 1 : undefined;
    return 2 + Math.floor((index - RankLadder.firstQuarter) / 3);
  },

  /** "ends in 34 days", "ends today"; undefined once the season is over (the leaderboard's live strip; iOS seasonCountdown). */
  seasonCountdown(season: string, now: number = Date.now()): string | undefined {
    const end = RankLadder.seasonEnd(season);
    if (end === undefined || end.getTime() <= now) return undefined;
    const days = Math.ceil((end.getTime() - now) / DAY);
    return days <= 1 ? "ends today" : `ends in ${days} days`;
  },

  /** When a season ends (the next season starts, UTC); undefined for a malformed season. */
  seasonEnd(season: string): Date | undefined {
    const months = RankLadder.seasonMonths(season);
    if (months === undefined) return undefined;
    const [year, month] = season.split("-").filter((piece) => piece.length > 0).map(Number);
    return new Date(Date.UTC(year, month - 1 + months, 1));
  },

  /** "October 2026", or a quarter's span: "Nov 2026 – Jan 2027" (in `locale`, the browser's by default). */
  seasonName(season: string, locale?: string): string {
    const end = RankLadder.seasonEnd(season);
    if (end === undefined) return season;
    const last = new Date(end.getTime() - DAY);
    if (RankLadder.seasonMonths(season) !== 3) {
      return new Intl.DateTimeFormat(locale, { month: "long", year: "numeric", timeZone: "UTC" }).format(last);
    }
    const short = new Intl.DateTimeFormat(locale, { month: "short", year: "numeric", timeZone: "UTC" });
    const [year, month] = season.split("-").map(Number);
    return `${short.format(new Date(Date.UTC(year, month - 1, 1)))} – ${short.format(last)}`;
  },

  /**
   * Placement matches open every season (Caleb, 2026-11-01). A win climbs two divisions and a loss or draw changes nothing,
   * so five wins reach Gold II. Making Mythic starts you two divisions higher, so five wins reach Platinum IV. Opponents
   * follow your climb. Server: mm_ranked_apply.
   */
  placementMatches: 5,
  placementWinPips: 2 * RankPosition.pipsPerDivision,
  placementTier: "gold" as RankTier,

  /** A new season: last season goes into history and you start your placements. The same season returns `state` itself. */
  rollover(state: RankState, season: string): RankState {
    if (state.season === season) return state;
    const next = RankState.fresh(season);
    const played = state.wins + state.losses + state.draws > 0;
    next.history = played
      ? [{ season: state.season, final: state.position, peak: state.peak, wins: state.wins, losses: state.losses }, ...state.history]
      : [...state.history];
    next.history = next.history.slice(0, 24);
    next.position = state.peak.tier === "mythic" ? RankPosition.fromPoints(RankLadder.placementWinPips) : RankPosition.start;
    next.peak = next.position;
    next.placementGames = RankLadder.placementMatches;
    return next;
  },

  /** One ranked result. `deckBracket` is your deck's bracket, for the underdog pip. */
  apply(outcome: RankOutcome, state: RankState, deckBracket: number): { state: RankState; change: RankChange } {
    const next: RankState = { ...state };
    if (RankState.isPlacing(state)) {
      const left = RankState.placementLeft(state) - 1;
      if (outcome === "win") { next.wins += 1; next.winStreak += 1; }
      else {
        next.winStreak = 0;
        if (outcome === "loss") next.losses += 1; else next.draws += 1;
      }
      next.position = RankPosition.fromPoints(RankPosition.points(state.position) + (outcome === "win" ? RankLadder.placementWinPips : 0));
      next.peak = RankPosition.max(next.peak, next.position);
      next.placementGames = left;
      return { state: next, change: { outcome, before: state.position, after: next.position, bonuses: [], placementLeft: left } };
    }
    const bonuses: RankBonus[] = [];
    const tier = state.position.tier;
    let delta = 0;
    switch (outcome) {
      case "win":
        next.wins += 1;
        next.winStreak += 1;
        delta = RankTier.winPips(tier);
        if (deckBracket < RankTier.opponentBrackets(tier)[0]) { delta += 1; bonuses.push("underdog"); }
        break;
      case "loss":
        next.losses += 1;
        next.winStreak = 0;
        delta = -RankTier.lossPips(tier);
        break;
      case "draw":
        next.draws += 1;
        next.winStreak = 0;
        break;
    }
    // A loss never takes you out of your tier (Mythic can fall back to Diamond, never below Diamond IV).
    const floor = RankPosition.points(RankPosition.atStep(RankTier.index(RankTier.min(tier, "diamond")) * RankPosition.divisions));
    next.position = RankPosition.fromPoints(Math.max(RankPosition.points(state.position) + delta, floor));
    next.peak = RankPosition.max(next.peak, next.position);
    return { state: next, change: { outcome, before: state.position, after: next.position, bonuses } };
  },
} as const;

/**
 * A season's badge (Caleb, 2026-10-26): the tier the player peaked at that season. Season 1 (October 2026, the first)
 * carries a founder ribbon. The season in play shows too, still being earned (RankLadder.swift's SeasonBadge).
 */
export interface SeasonBadge { season: string; peak: RankPosition; inProgress: boolean }
export const SeasonBadge = {
  foundingSeason: "2026-10",
  founder: (badge: SeasonBadge) => badge.season === SeasonBadge.foundingSeason,
  number: (badge: SeasonBadge) => RankLadder.seasonNumber(badge.season),

  /** Newest first: the season in play when ranked games were played in it, then each finished season at its peak. */
  earned(rank: RankState): SeasonBadge[] {
    const current: SeasonBadge[] = rank.wins + rank.losses + rank.draws > 0 ? [{ season: rank.season, peak: rank.peak, inProgress: true }] : [];
    return [...current, ...rank.history.map((past) => ({ season: past.season, peak: past.peak, inProgress: false }))];
  },

  /** The best finished badge: the highest peak, the newest of equals. */
  best(badges: readonly SeasonBadge[]): SeasonBadge | undefined {
    let best: SeasonBadge | undefined;
    for (const badge of badges) {
      if (badge.inProgress) continue;
      const delta = best === undefined ? 1 : RankPosition.compare(badge.peak, best.peak);
      if (delta > 0 || (delta === 0 && best !== undefined && badge.season > best.season)) best = badge;
    }
    return best;
  },
} as const;
