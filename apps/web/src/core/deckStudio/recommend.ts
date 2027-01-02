/**
 * What to put in a deck, best first, worked out on the device from its commanders, the plan chosen and the cards already in
 * it (iOS DeckRecommender.swift, Android DeckRecommender.kt). The reading of rules text is done at build time:
 * scripts/decks/build_recommendations.py writes deck-recommendations.json and explains the scoring; its `Recommender` is
 * the reference, and parity/recommend-cases.json checks every port against it.
 */
import type { CatalogueCard } from "./catalogue";
import type { BracketRules, CommanderBracket } from "../brackets";
import type { ComboIndex } from "./deckData";

type Lead = [themes: number[], asks: [feature: number, weight: number][]];
type LandInfo = [colours: string, tapped: boolean];
type Row = [name: string, features: number[], extra?: Lead | LandInfo];
export interface RecommendationsFile {
  schemaVersion: number; weights: Record<string, number>;
  /** How much a card's colours hold its popularity down: -ln of the share of decks that could play it, by "WUBRG" letters. */
  reach: Record<string, number>;
  /** Rows of cards first printed in the last six months. */
  fresh: number[];
  /** What a filled deck is made of (Fill to 100). */
  fill: FillTemplate; features: [id: string, label: string, rarity: number][]; cards: Row[];
}
type Job = "ramp" | "cardFlow" | "interaction" | "boardWipe";
interface FillTemplate { lands: number; special: number[]; least: Record<Job, number>; most: Record<Job, number>; five: number; six: number; basics: Record<string, string> }
const JOBS: Job[] = ["ramp", "cardFlow", "interaction", "boardWipe"];
export interface FillAdd { name: string; quantity: number }
export interface RecommendInput {
  commanders: string[]; deck?: string[];
  /** Theme ids of the plan chosen ("drain", "counter"). */
  plan?: string[];
  /** Below 1 makes room for what suits this commander over what everyone plays (Top picks: 0.3). */
  popular?: number;
  /** Also scores the cards already in the deck. */
  held?: boolean;
  /** False ranks without combos (Fill, where the bracket has none). */
  combos?: boolean;
  excluded?: ReadonlySet<string>;
}
export interface Recommendation { card: CatalogueCard; score: number }
/** A card in the deck and up to three that do its job and suit the deck better. */
export interface Upgrade { card: CatalogueCard; better: CatalogueCard[] }
/** What the player asks the list for: every part must hold. */
export interface RecommendFilter { text: string; costs: number[]; colours: string[]; wants: string[]; fresh: boolean; gems: boolean }
export const NO_FILTER: RecommendFilter = { text: "", costs: [], colours: [], wants: [], fresh: false, gems: false };
export const filterCount = (filter: RecommendFilter) =>
  (filter.text.trim() ? 1 : 0) + filter.costs.length + filter.colours.length + filter.wants.length + (filter.fresh ? 1 : 0) + (filter.gems ? 1 : 0);
/** "Hidden gems" are past this many places in the popularity order. */
const GEMS_AFTER = 1500;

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
  private readonly reach: Record<string, number>;
  private readonly fresh: ReadonlySet<number>;
  private readonly template: FillTemplate;
  private readonly features: [string, string, number][];

  constructor(file: RecommendationsFile, private readonly card: (name: string) => CatalogueCard | undefined, private readonly combos: ComboIndex) {
    if (file.schemaVersion !== 2 || !Array.isArray(file.cards)) throw new Error("Invalid deck-recommendations.json");
    this.w = file.weights;
    this.reach = file.reach;
    this.fresh = new Set(file.fresh);
    this.template = file.fill;
    this.features = file.features;
    this.usual = file.features.map(() => 0);
    file.cards.forEach((row, index) => {
      this.rows.set(front(row[0]), { place: index + 1, row });
      for (const feature of row[1]) this.usual[feature] += 1;
    });
  }

  /** How much sharing a feature makes two cards alike. */
  private heft(feature: number): number {
    const [name, , rarity] = this.features[feature];
    return rarity || (/^(type|is):/.test(name) ? 0.8 : name.startsWith("kw:") ? 0.6 : 0);
  }

  /** What a filter can ask for: every theme with a name, the commander's own first. */
  wants(commanders: string[]): { id: string; label: string }[] {
    const own = this.themes(commanders), known = new Set(own.map((theme) => theme.id));
    return [...own, ...this.features.filter(([id, label]) => label && !id.startsWith("stat:") && !known.has(id)).map(([id, label]) => ({ id, label }))];
  }

  /** Whether a card is what the player asked for. Typed words must all be in its name, type or text. */
  allows(card: CatalogueCard, filter: RecommendFilter): boolean {
    const entry = this.rows.get(front(card.name));
    if (filter.costs.length > 0 && (isLand(card) || !filter.costs.includes(Math.min(7, Math.floor(card.manaValue ?? 0))))) return false;
    if (filter.colours.length > 0 && !filter.colours.some((c) => (c === "C" ? (card.colorIdentity ?? []).length === 0 : card.colorIdentity?.includes(c)))) return false;
    if (filter.fresh && !(entry && this.fresh.has(entry.place - 1))) return false;
    if (filter.gems && !(entry && entry.place > GEMS_AFTER)) return false;
    if (filter.wants.length > 0 && !this.planFeatures(filter.wants).every((feature) => entry?.row[1].includes(feature))) return false;
    const words = filter.text.toLowerCase().split(/\s+/).filter(Boolean);
    if (words.length === 0) return true;
    const all = `${card.name} ${card.typeLine ?? ""} ${card.oracleText ?? ""}`.toLowerCase();
    return words.every((word) => all.includes(word));
  }

  /**
   * For each card in the deck, up to three that do the same job and suit this deck better, the clearest gain first: same
   * first job, both creatures or neither, at most one mana dearer, and alike in what they do. Being played more is never enough
   * by itself: the new card must suit the commander at least as well, do every job the old one does, and something it doesn't
   * or for less mana.
   */
  upgrades(input: RecommendInput): Upgrade[] {
    const deck = input.deck ?? [], kept = new Set([...deck, ...input.commanders].map(front));
    const kind = (card: CatalogueCard) => `${ROLE_REASONS.find(([key]) => card.roles.includes(key))?.[0] ?? (card.roles.includes("tutor") ? "cardFlow" : "")}|${card.types?.includes("CREATURE")}`;
    // How well each card suits the commander and the plan alone, whatever the deck holds and however many people play it.
    const bond = new Map(this.recommend({ ...input, deck: [], popular: 0, held: false, excluded: undefined }).map((r) => [front(r.card.name), r.score]));
    const coloured = (card: CatalogueCard) => card.roles.includes("ramp") && /\badds? [^.]*(?:\{[WUBRG]\}|any (?:one )?color|any type)/i.test(card.oracleText ?? "");
    const score = new Map(this.recommend({ ...input, popular: 1, held: true, excluded: undefined }).filter(({ card }) => !isLand(card)).map((r) => [front(r.card.name), r]));
    const byKind = new Map<string, Recommendation[]>();
    for (const [name, r] of score) {
      if (kept.has(name) || input.excluded?.has(r.card.name) || input.excluded?.has(name)) continue;
      const key = kind(r.card), list = byKind.get(key);
      if (list) list.push(r); else byKind.set(key, [r]);
    }
    const size = (features: number[]) => Math.sqrt(features.reduce((sum, i) => sum + this.heft(i) ** 2, 0)) || 1;
    const out: { worth: number; upgrade: Upgrade }[] = [];
    for (const name of new Set(deck.map(front))) {
      const old = score.get(name);
      if (!old) continue;
      const own = this.rows.get(name)!.row[1], mine = new Set(own), length = size(own), found: { worth: number; card: CatalogueCard }[] = [];
      for (const r of byKind.get(kind(old.card)) ?? []) {
        const gain = r.score - old.score;
        if (gain < this.w.swapGain) break; // best first, so nothing after this gains enough
        const price = r.card.manaValue ?? 0, cost = old.card.manaValue ?? 0;
        if (price > cost + 1 || (bond.get(front(r.card.name)) ?? 0) < (bond.get(name) ?? 0) || !old.card.roles.every((role) => r.card.roles.includes(role)) || (coloured(old.card) && !coloured(r.card))) continue;
        const theirs = this.rows.get(front(r.card.name))!.row[1];
        if (price >= cost && theirs.every((i) => mine.has(i) || !this.features[i][2])) continue;
        const alike = theirs.reduce((sum, i) => sum + (mine.has(i) ? this.heft(i) ** 2 : 0), 0) / length / size(theirs);
        if (alike >= this.w.swapAlike) found.push({ worth: round(gain * alike), card: r.card });
      }
      found.sort((a, b) => b.worth - a.worth || (a.card.name < b.card.name ? -1 : 1));
      if (found.length > 0) out.push({ worth: found[0].worth, upgrade: { card: old.card, better: found.slice(0, 3).map((f) => f.card) } });
    }
    return out.sort((a, b) => b.worth - a.worth || (a.upgrade.card.name < b.upgrade.card.name ? -1 : 1)).map((o) => o.upgrade);
  }

  /**
   * Fill to 100: the rest of the deck (`input.deck` names every copy it holds). The cards are ranked once, from the commander
   * and what the player chose: ranking again after each pick lets Fill learn from itself, and it runs away. They are taken best
   * first inside the template: at least so many of each job, never too many, not too many costly ones, and within the bracket.
   */
  fill(input: RecommendInput, rules: BracketRules, bracket: CommanderBracket): FillAdd[] {
    const t = this.template, basics = new Set([...Object.values(t.basics), "Wastes"]), deck = input.deck ?? [], held = [...input.commanders, ...deck];
    const landed = (name: string) => basics.has(name) || this.card(name)?.types?.includes("LAND") === true;
    const identity = [..."WUBRG"].filter((c) => input.commanders.some((name) => this.card(name)?.colorIdentity?.includes(c)));
    const have = { lands: 0, special: 0, five: 0, six: 0, ramp: 0, cardFlow: 0, interaction: 0, boardWipe: 0 };
    const count = (name: string) => {
      if (landed(name)) { have.lands += 1; if (!basics.has(name)) have.special += 1; return; }
      const card = this.card(name), mana = card?.manaValue ?? 0;
      for (const job of JOBS) if (card?.roles.includes(job)) have[job] += 1;
      if (mana === 5) have.five += 1;
      if (mana >= 6) have.six += 1;
    };
    deck.forEach(count);
    const wanted = new Set(input.plan ?? []);
    for (const name of input.commanders) {
      const wants = lead(this.rows.get(front(name))?.row);
      for (const i of [...(wants?.[0] ?? []), ...(wants?.[1] ?? []).map(([feature]) => feature)]) wanted.add(this.features[i][0]);
    }
    const big = [...wanted].some((id) => id === "cheat" || /^stat:(mv|cmv|pow)>=/.test(id)), walkers = wanted.has("pw") || wanted.has("is:PLANESWALKER");
    // Where the bracket has no two-card combos, a deck that chases longer ones isn't in its spirit either.
    const ranked = this.recommend({ ...input, popular: 1, held: false, excluded: undefined, combos: rules.limits(bracket)?.combos !== false }).map((r) => r.card), out: FillAdd[] = [];
    let stop = rules.blocked(bracket, rules.evaluate(held), held);
    const stopped = (name: string) => stop.has(name) || stop.has(front(name));
    const take = (name: string) => { out.push({ name, quantity: 1 }); held.push(name); count(name); stop = rules.blocked(bracket, rules.evaluate(held), held); };
    let room = 100 - held.length, spells = room - Math.max(0, t.lands - have.lands);
    for (const card of ranked) {
      if (spells <= 0) break;
      if (landed(card.name) || stopped(card.name) || (card.types?.includes("PLANESWALKER") && !walkers)) continue;
      const jobs = JOBS.filter((job) => card.roles.includes(job)), mana = card.manaValue ?? 0;
      const short = JOBS.filter((job) => have[job] < t.least[job]);
      if (spells <= short.reduce((sum, job) => sum + t.least[job] - have[job], 0) && !jobs.some((job) => short.includes(job))) continue;
      if (jobs.some((job) => have[job] >= t.most[job])) continue;
      if (!big && ((mana >= 6 && have.six >= t.six) || (mana === 5 && have.five >= t.five))) continue;
      take(card.name); spells -= 1;
    }
    room -= out.length;
    for (const card of ranked) {
      if (room <= 0 || have.lands >= t.lands || have.special >= t.special[identity.length]) break;
      if (landed(card.name) && !basics.has(card.name) && !stopped(card.name)) { take(card.name); room -= 1; }
    }
    if (room <= 0) return out;
    if (identity.length === 0) return [...out, { name: "Wastes", quantity: room }];
    // The rest are basics, split by the coloured pips of every card in the deck; the largest remainders take what rounding left.
    const weight = identity.map((c) => Math.max(1, held.reduce((sum, name) => sum + [...(this.card(name)?.manaCost ?? "")].filter((x) => x === c).length, 0)));
    const total = weight.reduce((a, b) => a + b, 0), counts = weight.map((w) => Math.floor((room * w) / total));
    const order = weight.map((w, i) => [(room * w) / total - counts[i], i] as const).sort((a, b) => b[0] - a[0] || a[1] - b[1]);
    for (let left = room - counts.reduce((a, b) => a + b, 0), k = 0; left > 0; left--, k++) counts[order[k % order.length][1]] += 1;
    return [...out, ...identity.map((c, i) => ({ name: t.basics[c], quantity: counts[i] })).filter((add) => add.quantity > 0)];
  }

  /** The commander's own themes, most telling first: what its plans are made from. */
  themes(commanders: string[]): { id: string; label: string }[] {
    const found = new Set(commanders.flatMap((name) => lead(this.rows.get(front(name))?.row)?.[0] ?? []));
    // A community tag counts towards the score but has no name to show, so it is never a plan.
    return [...found].filter((i) => this.features[i][1]).sort((a, b) => this.features[b][2] - this.features[a][2] || a - b).map((i) => ({ id: this.features[i][0], label: this.features[i][1] }));
  }

  private planFeatures(plan: string[] = []) { return plan.map((id) => this.features.findIndex((f) => f[0] === id)).filter((i) => i >= 0); }

  /** What the deck so far does more than most cards do, once it has ten nonland cards. */
  private lean(deck: string[]): { lifts: Map<number, number>; played: number } {
    const rows = deck.map((name) => this.rows.get(front(name))?.row).filter((row): row is Row => row !== undefined && !isLand(this.card(row[0])!));
    const lifts = new Map<number, number>();
    if (rows.length < 10) return { lifts, played: 0 };
    const count = new Map<number, number>();
    for (const row of rows) for (const feature of row[1]) count.set(feature, (count.get(feature) ?? 0) + 1);
    for (const [feature, n] of count) {
      const lift = Math.log((n + 1) / ((rows.length * this.usual[feature]) / this.rows.size + 1));
      if (lift > 0.4) lifts.set(feature, lift);
    }
    return { lifts, played: rows.length };
  }

  recommend({ commanders, deck = [], plan, popular = 1, excluded, held, combos = true }: RecommendInput): Recommendation[] {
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
    const { lifts: lean, played } = this.lean(deck);
    // The fuller the deck, the more it speaks for itself: a deck may ignore what its commander usually does.
    const voice = 1 - w.handover * Math.min(1, played / 60);
    const combo = new Map<string, number>(), near = new Map<string, number>();
    for (const name of have) {
      const into = leads.has(name) ? combo : near, partners = [...this.combos.partners(name)];
      // A card in hundreds of combos says little about any one partner, so each deck card has one vote to share out.
      const share = leads.has(name) ? 1 : 1 / (1 + partners.reduce((sum, [, value]) => sum + value, 0));
      for (const [other, value] of partners) into.set(other, (into.get(other) ?? 0) + value * share);
    }
    const out: Recommendation[] = [];
    for (const [name, { place, row }] of this.rows) {
      const card = this.card(row[0]);
      if (!card?.colorIdentity || (have.has(name) && !(held && !leads.has(name))) || excluded?.has(row[0]) || excluded?.has(name) || !card.colorIdentity.every((c) => identity.has(c))) continue;
      let shared = 0, themed = 0, asked = 0, leaning = 0;
      for (const feature of row[1]) {
        const rarity = this.features[feature][2];
        if (rarity) themed += 1;
        if (themes.has(feature)) shared += rarity;
        asked += asks.get(feature) ?? 0;
        leaning += lean.get(feature) ?? 0;
      }
      const seen = this.reach[[..."WUBRG"].filter((c) => card.colorIdentity!.includes(c)).join("")] ?? 0;
      let score = (seen - Math.log(place)) * popular + voice * ((w.theme * shared) / Math.sqrt(4 + themed) + Math.min(asked, w.enough) + w.beyond * Math.max(0, asked - w.enough));
      if (isLand(card)) {
        const [colours, tapped] = landInfo(row) ?? ["", false];
        const made = [...colours].filter((c) => identity.has(c)).length;
        if (colours && made === 0) score += w.oneColour;
        else if (identity.size > 1) score += made > 1 ? (w.fixing * made) / identity.size : w.oneColour;
        // A land for several colours is only a plain land in a deck of one.
        if (identity.size === 1 && colours.length > 1) score += w.spare;
        if (tapped) score += w.tapped;
      }
      if (combos) score += voice * w.combo * Math.log1p(combo.get(name) ?? 0) + w.deckCombo * Math.log1p(near.get(name) ?? 0);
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
