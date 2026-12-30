/**
 * What to put in a deck, best first, worked out on the device from its commanders, the plan chosen and the cards already in
 * it (iOS DeckRecommender.swift, Android DeckRecommender.kt). The reading of rules text is done at build time:
 * scripts/decks/build_recommendations.py writes deck-recommendations.json and explains the scoring; its `Recommender` is
 * the reference, and parity/recommend-cases.json checks every port against it.
 */
import type { CatalogueCard } from "./catalogue";
import type { ComboIndex } from "./deckData";

type Lead = [themes: number[], asks: [feature: number, weight: number][]];
type LandInfo = [colours: string, tapped: boolean];
type Row = [name: string, features: number[], extra?: Lead | LandInfo];
export interface RecommendationsFile {
  schemaVersion: number; weights: Record<string, number>; features: [id: string, label: string, rarity: number][]; cards: Row[];
}
export interface RecommendInput {
  commanders: string[]; deck?: string[];
  /** Theme ids of the plan chosen ("drain", "counter"). */
  plan?: string[];
  /** Below 1 makes room for what suits this commander over what everyone plays (Top picks: 0.3). */
  popular?: number;
  excluded?: ReadonlySet<string>;
}
export interface Recommendation { card: CatalogueCard; score: number }

const front = (name: string) => name.split(" // ")[0];
const isLand = (card: CatalogueCard) => card.types?.includes("LAND") === true;
const landInfo = (row: Row): LandInfo | undefined => (row[2] && typeof row[2][0] === "string" ? (row[2] as LandInfo) : undefined);
const lead = (row?: Row): Lead | undefined => (row?.[2] && typeof row[2][0] !== "string" ? (row[2] as Lead) : undefined);
const round = (value: number) => Math.round(value * 1e6) / 1e6;
const ROLE_REASONS: [string, string][] = [["boardWipe", "Clears the table"], ["interaction", "Answers a threat"],
  ["ramp", "Gets you mana sooner"], ["cardFlow", "Finds more cards"], ["protection", "Keeps your team safe"]];

export class DeckRecommender {
  private readonly rows = new Map<string, { place: number; row: Row }>();
  private readonly usual: number[];
  private readonly w: Record<string, number>;
  private readonly features: [string, string, number][];

  constructor(file: RecommendationsFile, private readonly card: (name: string) => CatalogueCard | undefined, private readonly combos: ComboIndex) {
    if (file.schemaVersion !== 1 || !Array.isArray(file.cards)) throw new Error("Invalid deck-recommendations.json");
    this.w = file.weights;
    this.features = file.features;
    this.usual = file.features.map(() => 0);
    file.cards.forEach((row, index) => {
      this.rows.set(front(row[0]), { place: index + 1, row });
      for (const feature of row[1]) this.usual[feature] += 1;
    });
  }

  /** The commander's own themes, most telling first: what its plans are made from. */
  themes(commanders: string[]): { id: string; label: string }[] {
    const found = new Set(commanders.flatMap((name) => lead(this.rows.get(front(name))?.row)?.[0] ?? []));
    return [...found].sort((a, b) => this.features[b][2] - this.features[a][2] || a - b).map((i) => ({ id: this.features[i][0], label: this.features[i][1] }));
  }

  private planFeatures(plan: string[] = []) { return plan.map((id) => this.features.findIndex((f) => f[0] === id)).filter((i) => i >= 0); }

  /** What the deck so far does more than most cards do, once it has ten nonland cards. */
  private lean(deck: string[]): Map<number, number> {
    const rows = deck.map((name) => this.rows.get(front(name))?.row).filter((row): row is Row => row !== undefined && !isLand(this.card(row[0])!));
    const lifts = new Map<number, number>();
    if (rows.length < 10) return lifts;
    const count = new Map<number, number>();
    for (const row of rows) for (const feature of row[1]) count.set(feature, (count.get(feature) ?? 0) + 1);
    for (const [feature, n] of count) {
      const lift = Math.log((n + 1) / ((rows.length * this.usual[feature]) / this.rows.size + 1));
      if (lift > 0.4) lifts.set(feature, lift);
    }
    return lifts;
  }

  recommend({ commanders, deck = [], plan, popular = 1, excluded }: RecommendInput): Recommendation[] {
    const w = this.w;
    const identity = new Set(commanders.flatMap((name) => this.card(name)?.colorIdentity ?? []));
    const themes = new Set(this.planFeatures(plan));
    const asks = new Map<number, number>();
    for (const name of commanders) {
      const wants = lead(this.rows.get(front(name))?.row);
      for (const feature of wants?.[0] ?? []) themes.add(feature);
      for (const [feature, weight] of wants?.[1] ?? []) asks.set(feature, Math.max(asks.get(feature) ?? 0, weight));
    }
    const leads = new Set(commanders.map(front));
    const have = new Set([...deck.map(front), ...leads]);
    const lean = this.lean(deck);
    const combo = new Map<string, number>(), near = new Map<string, number>();
    for (const name of have) {
      const into = leads.has(name) ? combo : near;
      for (const [other, value] of this.combos.partners(name)) into.set(other, (into.get(other) ?? 0) + value);
    }
    const out: Recommendation[] = [];
    for (const [name, { place, row }] of this.rows) {
      const card = this.card(row[0]);
      if (!card?.colorIdentity || have.has(name) || excluded?.has(row[0]) || excluded?.has(name) || !card.colorIdentity.every((c) => identity.has(c))) continue;
      let shared = 0, themed = 0, asked = 0, leaning = 0;
      for (const feature of row[1]) {
        const rarity = this.features[feature][2];
        if (rarity) themed += 1;
        if (themes.has(feature)) shared += rarity;
        asked += asks.get(feature) ?? 0;
        leaning += lean.get(feature) ?? 0;
      }
      let score = -Math.log(place) * popular + (w.theme * shared) / Math.sqrt(4 + themed) + Math.min(5, asked);
      if (isLand(card)) {
        const [colours, tapped] = landInfo(row) ?? ["", false];
        const made = [...colours].filter((c) => identity.has(c)).length;
        if (colours && made === 0) score += w.oneColour;
        else if (identity.size > 1) score += made > 1 ? (w.fixing * made) / identity.size : w.oneColour;
        if (tapped) score += w.tapped;
      } else if (card.colorIdentity.length > 1) score += (w.colours * card.colorIdentity.length) / identity.size;
      score += w.combo * Math.log1p(combo.get(name) ?? 0) + w.deckCombo * Math.log1p(near.get(name) ?? 0);
      if (lean.size > 0) score += (w.deck * leaning) / Math.sqrt(4 + row[1].length);
      out.push({ card, score: round(score) });
    }
    return out.sort((a, b) => b.score - a.score || (a.card.name < b.card.name ? -1 : 1));
  }

  /** The best cards for one theme of the plan: its cover. */
  showing(theme: string, input: RecommendInput): Recommendation[] {
    const [feature] = this.planFeatures([theme]);
    return this.recommend({ ...input, plan: [theme], popular: 0.3 })
      .filter(({ card }) => !isLand(card) && this.rows.get(front(card.name))?.row[1].includes(feature) === true);
  }

  /** One short line on why a card is here: a combo first, then what the commander wants, then its job. */
  reason(card: CatalogueCard, { commanders, deck = [], plan }: RecommendInput): string {
    const near = new Set([...commanders, ...deck].map(front));
    const partner = [...this.combos.partners(front(card.name))].filter(([name, value]) => near.has(name) && value >= 0.4)
      .sort((a, b) => b[1] - a[1] || (a[0] < b[0] ? -1 : 1))[0];
    if (partner) return `Combos with ${partner[0].split(",")[0]}`;
    const row = this.rows.get(front(card.name))?.row;
    if (isLand(card)) {
      const identity = new Set(commanders.flatMap((name) => this.card(name)?.colorIdentity ?? []));
      const made = row ? [...(landInfo(row)?.[0] ?? "")].filter((c) => identity.has(c)).length : 0;
      return identity.size > 1 && made === identity.size ? "Makes all your colors" : made > 1 ? "Makes two of your colors" : "A land that does more";
    }
    const wants = new Map<number, number>();
    for (const name of commanders) {
      const lines = lead(this.rows.get(front(name))?.row);
      for (const feature of lines?.[0] ?? []) wants.set(feature, Math.max(wants.get(feature) ?? 0, this.features[feature][2]));
      for (const [feature, weight] of lines?.[1] ?? []) wants.set(feature, (wants.get(feature) ?? 0) + 3 * weight);
    }
    for (const feature of this.planFeatures(plan)) wants.set(feature, (wants.get(feature) ?? 0) + 6);
    const said = (row?.[1] ?? []).filter((i) => wants.has(i) && (this.features[i][1] || this.features[i][0].startsWith("type:")))
      .sort((a, b) => wants.get(b)! - wants.get(a)! || a - b)[0];
    const say = () => this.features[said][1] || `On theme: ${this.features[said][0].slice(5)}`;
    if (said !== undefined && wants.get(said)! >= 3) return say();
    const role = ROLE_REASONS.find(([key]) => card.roles.includes(key));
    if (role) return role[1];
    return said !== undefined && wants.get(said)! >= 1 ? say() : "Fits your colors";
  }
}
