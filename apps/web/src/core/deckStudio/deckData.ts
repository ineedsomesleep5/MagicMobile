/**
 * The deck builder's offline data (scripts/decks/build_deck_data.py; iOS DeckCombos.swift / CardPrices.swift, Android
 * DeckData.kt): the combos a deck holds, the ones it is one card away from, and what it costs. Both files are built from
 * bulk downloads at release time, so nothing is looked up while you build.
 * - deck-combos.json: Commander Spellbook's combos of named cards only (2 to 4), legal in Commander, most played first.
 * - card-prices.json: one USD price per card from Scryfall, in cents, dated.
 */

import type { RecommendationsFile } from "./recommend";

/** A combo the deck can put together: its cards, what it does (best first) and its page on Commander Spellbook. */
export interface DeckCombo {
  id: string;
  cards: string[];
  results: string[];
  /** Mana it needs once the pieces are out. */
  manaValue: number;
}

/** A combo missing one card the deck could add. */
export interface NearCombo { combo: DeckCombo; missing: string }

interface CombosWire { schemaVersion: number; cards: string[]; results: string[]; combos: [string, number[], number[], number][] }
interface PricesWire { schemaVersion: number; currency: string; pricesAsOf: string; cents: Record<string, number> }

/** "Prepare // Fight" and its front face both find a card. */
const frontOf = (name: string) => name.split(" // ")[0];

export class ComboIndex {
  private readonly byCard = new Map<string, number[]>();
  private readonly combos: DeckCombo[];
  private readonly partnersOf = new Map<string, Map<string, number>>();

  constructor(wire: CombosWire) {
    if (wire.schemaVersion !== 1 || !Array.isArray(wire.combos)) throw new Error("Invalid deck-combos.json");
    this.combos = wire.combos.map(([id, cards, results, manaValue]) => ({
      id, cards: cards.map((i) => wire.cards[i]), results: results.map((i) => wire.results[i]), manaValue,
    }));
    this.combos.forEach((combo, index) => {
      for (const card of combo.cards) {
        const key = frontOf(card);
        if (!this.byCard.has(key)) this.byCard.set(key, []);
        this.byCard.get(key)!.push(index);
      }
    });
  }

  /** Each card this one combos with, and how much: combos more decks play count for more (recommend.ts). */
  partners(name: string): Map<string, number> {
    const known = this.partnersOf.get(name);
    if (known) return known;
    const out = new Map<string, number>();
    for (const index of this.byCard.get(name) ?? []) {
      for (const card of this.combos[index].cards) {
        const other = frontOf(card);
        if (other !== name) out.set(other, (out.get(other) ?? 0) + 1 / (1 + index / 3000));
      }
    }
    this.partnersOf.set(name, out);
    return out;
  }

  /**
   * The combos in a deck (every card present) and the ones one card short, most played first. `allowed` keeps the
   * missing card to ones the deck may add (its commander's colours); `limit` caps the near list.
   */
  find(names: Iterable<string>, allowed: (name: string) => boolean = () => true, limit = 12): { complete: DeckCombo[]; near: NearCombo[] } {
    const have = new Set([...names].map(frontOf));
    const touched = new Set<number>();
    for (const name of have) for (const index of this.byCard.get(name) ?? []) touched.add(index);
    const complete: DeckCombo[] = [];
    const near: NearCombo[] = [];
    // Indexes are in popularity order, so sorting them keeps the most played first.
    for (const index of [...touched].sort((a, b) => a - b)) {
      const combo = this.combos[index];
      const missing = combo.cards.filter((card) => !have.has(frontOf(card)));
      if (missing.length === 0) complete.push(combo);
      else if (missing.length === 1 && near.length < limit && allowed(missing[0])) near.push({ combo, missing: missing[0] });
    }
    // A bigger combo that only repeats a smaller one's cards adds nothing to the list.
    const shown = complete.filter((combo) => !complete.some((other) => other !== combo && other.cards.length < combo.cards.length
      && other.cards.every((card) => combo.cards.includes(card)) && other.results[0] === combo.results[0]));
    return { complete: shown, near };
  }

  static link(combo: DeckCombo): string { return `https://commanderspellbook.com/combo/${encodeURIComponent(combo.id)}/`; }
}

export class CardPrices {
  readonly asOf: string;
  private readonly cents: Map<string, number>;

  constructor(wire: PricesWire) {
    if (wire.schemaVersion !== 1 || wire.currency !== "USD" || typeof wire.cents !== "object") throw new Error("Invalid card-prices.json");
    this.asOf = wire.pricesAsOf;
    this.cents = new Map(Object.entries(wire.cents));
  }

  /** One copy's price in cents, or undefined when Scryfall had none. Basic lands count as free. */
  card(name: string): number | undefined { return this.cents.get(name) ?? this.cents.get(frontOf(name)); }

  /** A deck's estimate: the cards with a price, and how many copies had none. */
  deck(entries: Iterable<{ name: string; quantity: number }>): { cents: number; unpriced: number } {
    let cents = 0, unpriced = 0;
    for (const entry of entries) {
      const price = this.card(entry.name);
      if (price === undefined) { if (!/^(Snow-Covered )?(Plains|Island|Swamp|Mountain|Forest|Wastes)$/.test(entry.name)) unpriced += entry.quantity; }
      else cents += price * entry.quantity;
    }
    return { cents, unpriced };
  }
}

/** "$1,234" (whole dollars, as an estimate reads). */
export const dollars = (cents: number) => `$${Math.round(cents / 100).toLocaleString("en-US")}`;

/** The Decks page's budget steps, in cents. */
export const BUDGETS = [5000, 10000, 25000, 50000, 100000] as const;

/** Short date for "prices from Dec 2": the file's own date, read in UTC. */
export const priceDate = (iso: string) => new Date(`${iso}T12:00:00Z`).toLocaleDateString("en-US", { month: "short", day: "numeric", timeZone: "UTC" });

function loader<W, T>(path: string, decode: (raw: W) => T): () => Promise<T> {
  let loading: Promise<T> | undefined;
  return () => (loading ??= fetch(path)
    .then((response) => { if (!response.ok) throw new Error(`Missing ${path}`); return response.json() as Promise<W>; })
    .then(decode)
    .catch((error: unknown) => { loading = undefined; throw error; }));
}

export const loadCombos = loader("/generated/deck-combos.json", (raw: CombosWire) => new ComboIndex(raw));
interface FacesWire { schemaVersion: number; artists: string[]; cards: Record<string, [artist: number, stats: string]> }
/** card-faces.json (scripts/decks/build_card_faces.py): power and toughness (or loyalty) and the artist, for the showcase card look. */
export class CardFaces {
  constructor(private readonly wire: FacesWire) { if (wire.schemaVersion !== 1) throw new Error("Invalid card-faces.json"); }
  stats(name: string): string | undefined { return this.wire.cards[name]?.[1] || undefined; }
  artist(name: string): string | undefined { const row = this.wire.cards[name]; return row && (this.wire.artists[row[0]] || undefined); }
}
export const loadFaces = loader("/generated/card-faces.json", (raw: FacesWire) => new CardFaces(raw));
export const loadRecommendations = loader("/generated/deck-recommendations.json", (raw: RecommendationsFile) => raw);
export const loadPrices = loader("/generated/card-prices.json", (raw: PricesWire) => new CardPrices(raw));
