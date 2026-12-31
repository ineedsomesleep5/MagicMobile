/**
 * Port of CommanderBrackets.swift (Android CommanderBrackets.kt): Wizards' Commander Brackets, as updated on December 14, 2026. A decklist
 * shows the lowest bracket a deck can be in; the player's intent (1 vs 2, 4 vs 5) is their call. The card lists
 * are commander-brackets.json (scripts/ranked/build_bracket_rules.py), passed in parsed. Checked by
 * test/brackets.test.ts against parity/ranked-cases.json.
 */
import type { DeckList } from "./deckResolver";
import type { KeyValueStore } from "./playerRecord";

/** 1 Exhibition … 5 Unlimited (Swift's raw values). */
export type CommanderBracket = 1 | 2 | 3 | 4 | 5;
export const CommanderBracket = {
  exhibition: 1, battlecruiser: 2, clash: 3, highPower: 4, unlimited: 5,
  all: [1, 2, 3, 4, 5] as CommanderBracket[],
  name(bracket: CommanderBracket): string {
    return ["Exhibition", "Battlecruiser", "Clash", "High-Power", "Unlimited"][bracket - 1];
  },
  /** "Bracket 3 · Clash" */
  title: (bracket: CommanderBracket) => `Bracket ${bracket} · ${CommanderBracket.name(bracket)}`,
  /** Wizards' guide to how long a game lasts here. */
  blurb(bracket: CommanderBracket): string {
    return [
      "About nine turns before anyone loses",
      "About eight turns before anyone loses",
      "About seven turns before anyone loses",
      "About five turns before anyone loses",
      "Play to win, cEDH included",
    ][bracket - 1];
  },
  /** `init(clamping:)`: 1–5, Battlecruiser for anything that isn't a whole number. */
  clamping: (value: number): CommanderBracket =>
    Number.isInteger(value) ? (Math.min(5, Math.max(1, value)) as CommanderBracket) : 2,
  from: (value: unknown): CommanderBracket | undefined =>
    typeof value === "number" && Number.isInteger(value) && value >= 1 && value <= 5 ? (value as CommanderBracket) : undefined,
} as const;

/** What one bracket allows; null is no limit (BracketLimits). */
export interface BracketLimits {
  level: number; maxGameChangers: number | null; maxFastMana: number | null; maxExtraTurns: number | null; combos: boolean; massLandDenial: boolean;
}

/** What a decklist shows about its bracket, with the cards behind it. */
export interface BracketReport {
  minimum: CommanderBracket;
  gameChangers: string[];
  fastMana: string[];
  massLandDenial: string[];
  extraTurns: string[];
  combos: string[][];
}

/** One line per reason the deck sits above Battlecruiser, for the bracket sheet (BracketReport.reasons). */
export function bracketReasons(report: BracketReport): string[] {
  const lines: string[] = [];
  if (report.gameChangers.length > 0) lines.push(`${report.gameChangers.length} Game Changers: ${report.gameChangers.join(", ")}`);
  if (report.fastMana.length > 0) lines.push(`Fast mana: ${report.fastMana.join(", ")}`);
  if (report.massLandDenial.length > 0) lines.push(`Mass land denial: ${report.massLandDenial.join(", ")}`);
  if (report.extraTurns.length > 1) lines.push(`Extra turns: ${report.extraTurns.join(", ")}`);
  for (const combo of report.combos) lines.push(`Two-card combo: ${combo.join(" + ")}`);
  return lines;
}

/** commander-brackets.json as BracketRules reads it. */
export interface BracketRulesFile {
  brackets: BracketLimits[]; gameChangers: string[]; fastMana: string[]; massLandDenial: string[]; extraTurns: string[]; combos: string[][];
}

const within = (count: number, most: number | null) => most === null || count <= most;

/** The card lists the bracket check reads (BracketRules). */
export class BracketRules {
  readonly brackets: BracketLimits[];
  readonly gameChangers: Set<string>;
  /** The Game Changers that are Permanent Fast Mana. */
  readonly fastMana: Set<string>;
  readonly massLandDenial: Set<string>;
  readonly extraTurns: Set<string>;
  readonly combos: string[][];

  constructor(file: BracketRulesFile) {
    const list = (value: unknown, key: string): string[] => {
      if (!Array.isArray(value) || !value.every((x) => typeof x === "string")) throw new Error(`commander-brackets.json: bad ${key}`);
      return value;
    };
    if (!Array.isArray(file.brackets)) throw new Error("commander-brackets.json: bad brackets");
    this.brackets = file.brackets;
    this.gameChangers = new Set(list(file.gameChangers, "gameChangers"));
    this.fastMana = new Set(list(file.fastMana, "fastMana"));
    this.massLandDenial = new Set(list(file.massLandDenial, "massLandDenial"));
    this.extraTurns = new Set(list(file.extraTurns, "extraTurns"));
    if (!Array.isArray(file.combos)) throw new Error("commander-brackets.json: bad combos");
    this.combos = file.combos.map((combo) => list(combo, "combo"));
  }

  /** No lists: checks nothing (Swift's fallback when the bundled file is missing). */
  static readonly empty = new BracketRules({ brackets: [], gameChangers: [], fastMana: [], massLandDenial: [], extraTurns: [], combos: [] });

  limits(bracket: CommanderBracket): BracketLimits | undefined { return this.brackets.find((row) => row.level === bracket); }

  /** A card as the lists name it: double-faced and split cards are matched by their front face too. */
  private static names(cards: string[]): Set<string> {
    const set = new Set<string>();
    for (const card of cards) {
      set.add(card);
      const front = card.split(" // ")[0];
      if (front !== card) set.add(front);
    }
    return set;
  }

  private static allows(limits: BracketLimits, report: BracketReport): boolean {
    return within(report.gameChangers.length, limits.maxGameChangers) && within(report.fastMana.length, limits.maxFastMana)
      && within(report.extraTurns.length, limits.maxExtraTurns) && (limits.combos || report.combos.length === 0)
      && (limits.massLandDenial || report.massLandDenial.length === 0);
  }

  evaluate(cardNames: string[]): BracketReport {
    const cards = BracketRules.names(cardNames);
    const among = (list: Set<string>) => [...cards].filter((card) => list.has(card)).sort();
    const report: BracketReport = {
      minimum: CommanderBracket.battlecruiser, gameChangers: among(this.gameChangers), fastMana: among(this.fastMana),
      massLandDenial: among(this.massLandDenial), extraTurns: among(this.extraTurns),
      combos: this.combos.filter((combo) => combo.every((card) => cards.has(card))),
    };
    const fit = this.brackets.find((row) => row.level > 1 && BracketRules.allows(row, report));
    return fit ? { ...report, minimum: CommanderBracket.clamping(fit.level) } : report;
  }

  /** The deck as played: commander plus main deck (sideboard and maybeboard stay out). */
  evaluateDeck(deck: DeckList): BracketReport {
    const played = deck.entries.filter((entry) => ["deck", "main", "commander", "commanders"].includes(entry.section.trim().toLowerCase()));
    return this.evaluate(played.map((entry) => entry.name));
  }

  /** Cards that would push a deck holding `report` past `bracket`: what suggestions leave out. */
  blocked(bracket: CommanderBracket, report: BracketReport, deck: string[]): Set<string> {
    const limits = this.limits(bracket), out = new Set<string>();
    if (!limits) return out;
    const full = (count: number, most: number | null) => most !== null && count >= most;
    const block = (names: Iterable<string>) => { for (const name of names) out.add(name); };
    if (!limits.massLandDenial) block(this.massLandDenial);
    if (full(report.gameChangers.length, limits.maxGameChangers)) block(this.gameChangers);
    if (full(report.fastMana.length, limits.maxFastMana)) block(this.fastMana);
    if (full(report.extraTurns.length, limits.maxExtraTurns)) block(this.extraTurns);
    if (!limits.combos) {
      const have = BracketRules.names(deck);
      for (const combo of this.combos) {
        const missing = combo.filter((card) => !have.has(card));
        if (missing.length === 1) out.add(missing[0]);
      }
    }
    return out;
  }

  /** The fewest cards to take out so the deck fits `bracket`, never one of `keeping` (its commanders) unless a combo is made only of them. */
  cardsOver(bracket: CommanderBracket, report: BracketReport, keeping: ReadonlySet<string> = new Set()): string[] {
    const limits = this.limits(bracket);
    if (!limits) return [];
    const out: string[] = [];
    const trim = (cards: string[], most: number | null) => {
      if (most === null) return;
      const left = cards.filter((card) => !out.includes(card));
      const over = Math.max(0, left.length - most), free = left.filter((card) => !keeping.has(card));
      out.push(...free.slice(Math.max(0, free.length - over)));
    };
    if (!limits.massLandDenial) trim(report.massLandDenial, 0);
    trim(report.fastMana, limits.maxFastMana);
    if (!limits.combos) {
      for (const combo of report.combos) {
        const card = combo.some((name) => out.includes(name)) ? undefined : combo.filter((name) => !keeping.has(name)).at(-1);
        if (card !== undefined) out.push(card);
      }
    }
    trim(report.gameChangers, limits.maxGameChangers);
    trim(report.extraTurns, limits.maxExtraTurns);
    return out;
  }
}

/**
 * The player's own label for a deck, kept per deck ID (DeckBracketPreference). It may raise the bracket (intent),
 * or lower a Battlecruiser list to Exhibition; never below what the list shows. Stored as one JSON object `{deckID: bracket}`.
 */
export const DeckBracketPreference = {
  key: "mm.web.deckBrackets",

  all(store: KeyValueStore): Record<string, number> {
    try {
      const parsed: unknown = JSON.parse(store.get(DeckBracketPreference.key) ?? "{}");
      return typeof parsed === "object" && parsed !== null && !Array.isArray(parsed) ? (parsed as Record<string, number>) : {};
    } catch { return {}; }
  },

  declared: (deckID: string, store: KeyValueStore): CommanderBracket | undefined =>
    CommanderBracket.from(DeckBracketPreference.all(store)[deckID]),

  setDeclared(bracket: CommanderBracket | undefined, deckID: string, store: KeyValueStore): void {
    const all = DeckBracketPreference.all(store);
    if (bracket === undefined) delete all[deckID]; else all[deckID] = bracket;
    store.set(DeckBracketPreference.key, JSON.stringify(all));
  },

  effective(minimum: CommanderBracket, declared: CommanderBracket | undefined): CommanderBracket {
    if (declared === undefined) return minimum;
    if (declared === CommanderBracket.exhibition && minimum === CommanderBracket.battlecruiser) return CommanderBracket.exhibition;
    return Math.max(declared, minimum) as CommanderBracket;
  },

  /** The labels a player may choose for a deck whose list shows `minimum`. */
  choices: (minimum: CommanderBracket): CommanderBracket[] =>
    CommanderBracket.all.filter((bracket) => bracket >= minimum || (bracket === CommanderBracket.exhibition && minimum === CommanderBracket.battlecruiser)),
} as const;
