/**
 * Commander Draft, pack by pack (Caleb, 2026-12-03, after his Manafold screenshots): 13 packs each. Pack 1 holds six
 * commanders and you keep one. Packs 2–13 are boosters: you choose one of three themed boosters (or roll for one), it opens
 * with 12 cards in your commander's colours, and you keep 5. That is 60 picks; the deck is the commander and 59 or more
 * cards, copies allowed and basics free, which the engine checks as the "draft" deck format (commanderDraft.ts has the
 * deck rules and the builder). Nobody passes packs, so every seat drafts on its own: an online draft only shares its seed,
 * house rules and progress, and a seat's packs come from the seed and its seat number alone.
 *
 * Every random choice comes from mulberry32 seeded by `mixSeed(seed, seat, pack, salt)`, so iOS (PackDraft.swift) makes
 * the same packs from the same seed: test/packDraft.test.ts pins both against the same vectors.
 */
import { seededRandom } from "../deckStudio/analysis";
import type { Catalogue, CatalogueCard } from "../deckStudio/catalogue";
import { isCommanderCandidate } from "../deckStudio/search";
import type { DraftPool } from "./commanderDraft";

export const PACKS = 13;
export const COMMANDER_CHOICES = 6;
export const BOOSTER_SIZE = 12;
export const KEEP = 5;
export const OFFERS = 3;

/** Strategies a table can leave out of every pack (the lobby's house rules). */
export type HouseRule = "landDestruction" | "stax" | "extraTurns" | "combos" | "theft" | "chaos";
export const HOUSE_RULES: { id: HouseRule; title: string }[] = [
  { id: "landDestruction", title: "Mass land destruction" }, { id: "stax", title: "Stax & prison" }, { id: "extraTurns", title: "Extra turns" },
  { id: "combos", title: "Two-card combos" }, { id: "theft", title: "Theft" }, { id: "chaos", title: "Chaos" },
];

export type BoosterTheme = "creatures" | "interaction" | "ramp" | "cardDraw" | "voltron" | "graveyard" | "spells" | "artifacts" | "lands" | "everything";
/** In the order offers are drawn from. */
export const THEMES: { id: BoosterTheme; title: string }[] = [
  { id: "creatures", title: "Creatures" }, { id: "interaction", title: "Interaction" }, { id: "ramp", title: "Ramp" },
  { id: "cardDraw", title: "Card Draw" }, { id: "voltron", title: "Voltron" }, { id: "graveyard", title: "Graveyard" },
  { id: "spells", title: "Spells" }, { id: "artifacts", title: "Artifacts" }, { id: "lands", title: "Lands" },
  { id: "everything", title: "A Bit of Everything" },
];
export const themeTitle = (theme: BoosterTheme) => THEMES.find((t) => t.id === theme)?.title ?? theme;

/** How the app's decks rate a card: gold for the most played 6%, blue for the next 19% (the reveal's glow). */
export type CardTier = "gold" | "blue" | "plain";

const has = (text: string | undefined, pattern: RegExp) => pattern.test(text ?? "");

/** Two-card combo pieces the house rule leaves out (the well-known ones; the oracle text can't tell). */
const COMBO_PIECES = new Set([
  "Thassa's Oracle", "Demonic Consultation", "Tainted Pact", "Laboratory Maniac", "Jace, Wielder of Mysteries", "Dramatic Reversal",
  "Isochron Scepter", "Kiki-Jiki, Mirror Breaker", "Splinter Twin", "Pestermite", "Deceiver Exarch", "Zealous Conscripts",
  "Exquisite Blood", "Sanguine Bond", "Vito, Thorn of the Dusk Rose", "Basalt Monolith", "Rings of Brighthearth", "Power Artifact",
  "Heliod, Sun-Crowned", "Walking Ballista", "Mikaeus, the Unhallowed", "Triskelion", "Food Chain", "Dualcaster Mage", "Twinflame",
  "Ghostly Flicker", "Dockside Extortionist", "Temur Sabertooth", "Niv-Mizzet, Parun", "Curiosity", "Ophidian Eye", "Tandem Lookout",
  "Worldgorger Dragon", "Animate Dead", "Necrotic Ooze", "Devoted Druid", "Vizier of Remedies", "Underworld Breach", "Brain Freeze",
  "Grim Monolith", "Auriok Salvagers", "Lion's Eye Diamond", "Mindcrank", "Bloodchief Ascension", "Nim Deathmantle", "Ashnod's Altar",
  "Altar of Dementia", "Gravecrawler", "Phyrexian Altar", "Painter's Servant", "Grindstone", "Knowledge Pool", "Teferi, Mage of Zhalfir",
]);
const STAX_PIECES = new Set([
  "Winter Orb", "Static Orb", "Rule of Law", "Deafening Silence", "Archon of Emeria", "Drannith Magistrate", "Grand Abolisher",
  "Smokestack", "Tangle Wire", "Sphere of Resistance", "Thalia, Guardian of Thraben", "Trinisphere", "Blood Moon", "Back to Basics",
  "Stasis", "Hokori, Dust Drinker", "Root Maze", "Kismet", "Thorn of Amethyst", "Lodestone Golem", "Aven Mindcensor", "Linvala, Keeper of Silence",
  "Collector Ouphe", "Stony Silence", "Null Rod", "Cursed Totem", "Torpor Orb", "Hushwing Gryff", "Narset, Parter of Veils", "Notion Thief",
  "Opposition", "Armageddon", "Contamination", "Magus of the Moon", "Ruination", "Overburden", "Mana Breach", "Archon of Valor's Reach",
]);
const LAND_DESTRUCTION = new Set([
  "Armageddon", "Ravages of War", "Jokulhaups", "Obliterate", "Decree of Annihilation", "Ruination", "Catastrophe", "Impending Disaster",
  "Wildfire", "Sunder", "Destructive Force", "Worldfire", "Apocalypse", "Devastation", "Upheaval", "Boom // Bust", "Keldon Firebombers",
  "Burning of Xinye", "Flashfires", "Tsunami", "Acid Rain", "Boil", "Thoughts of Ruin", "Global Ruin", "Wake of Destruction", "Epicenter",
]);

/** Whether a house rule leaves the card out of every pack. */
export function leftOut(card: CatalogueCard, rule: HouseRule): boolean {
  const text = card.oracleText;
  switch (rule) {
    case "landDestruction":
      return LAND_DESTRUCTION.has(card.name) || has(text, /destroy all (nonbasic )?lands|destroy all permanents|sacrifices? (all|each) lands|each player sacrifices [^.]*lands|exile all lands/i);
    case "stax":
      return STAX_PIECES.has(card.name) || has(text, /can't cast more than one spell|don't untap during|doesn't untap during (its|their) controller|spells cost \{\d\} more|nonbasic lands are mountains|players can't search/i);
    case "extraTurns": return has(text, /extra turn/i);
    case "combos": return COMBO_PIECES.has(card.name);
    case "theft": return has(text, /gain control of|exchange control/i);
    case "chaos": return has(text, /at random|flip a coin|flips? a coin|roll a (six-sided die|d\d+|die)|planar die/i);
  }
}

/** The cards packs are made from, after the house rules, and how highly the app's decks rate each. */
export interface PackDraftPool {
  commanders: string[];
  cards: string[];
  played: Map<string, number>;
  gold: Set<string>;
  blue: Set<string>;
  rules: HouseRule[];
}

/** Gold and blue by rank: most played first, then name (code-unit order, as Swift sorts). */
function tiers(names: string[], played: Map<string, number>) {
  const ranked = [...names].sort((a, b) => (played.get(b) ?? 0) - (played.get(a) ?? 0) || (a < b ? -1 : a > b ? 1 : 0));
  const gold = Math.floor(ranked.length * 0.06), blue = Math.floor(ranked.length * 0.25);
  return { gold: ranked.slice(0, gold), blue: ranked.slice(gold, blue) };
}

export function packDraftPool(base: DraftPool, catalogue: Catalogue, rules: readonly HouseRule[]): PackDraftPool {
  const kept = (name: string) => { const card = catalogue.card(name); return card !== undefined && !rules.some((rule) => leftOut(card, rule)); };
  const commanders = base.commanders.filter(kept);
  const cards = base.cards.filter(kept);
  const a = tiers(cards, base.played), b = tiers(commanders, base.played);
  return { commanders, cards, played: base.played, gold: new Set([...a.gold, ...b.gold]), blue: new Set([...a.blue, ...b.blue]), rules: [...rules] };
}

export const cardTier = (pool: PackDraftPool, name: string): CardTier => (pool.gold.has(name) ? "gold" : pool.blue.has(name) ? "blue" : "plain");

/** One seed per seat, pack and use (Swift: the same wrapping multiplies). */
export function mixSeed(seed: number, seat: number, pack: number, salt: number): number {
  let h = (seed ^ Math.imul(seat + 1, 0x9e3779b1)) >>> 0;
  h = (h ^ Math.imul(pack + 1, 0x85ebca6b)) >>> 0;
  h = (h ^ Math.imul(salt + 1, 0xc2b2ae35)) >>> 0;
  h = (h ^ (h >>> 16)) >>> 0;
  return Math.imul(h, 0x7feb352d) >>> 0;
}

/** Fisher–Yates with mulberry32: the same order on every platform. */
export function shuffled<T>(items: readonly T[], random: () => number): T[] {
  const out = [...items];
  for (let i = out.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

export function themeFits(card: CatalogueCard, theme: BoosterTheme): boolean {
  const types = card.types ?? [];
  switch (theme) {
    case "creatures": return types.includes("CREATURE");
    case "interaction": return card.roles.includes("interaction") || card.roles.includes("boardWipe");
    case "ramp": return card.roles.includes("ramp") && !types.includes("LAND");
    case "cardDraw": return card.roles.includes("cardFlow");
    case "voltron": return has(card.typeLine, /\b(Equipment|Aura)\b/) || card.roles.includes("protection");
    case "graveyard": return card.roles.includes("recursion") || card.roles.includes("graveyardHate") || has(card.oracleText, /graveyard/i);
    case "spells": return types.includes("INSTANT") || types.includes("SORCERY");
    case "artifacts": return types.includes("ARTIFACT");
    case "lands": return types.includes("LAND");
    case "everything": return true;
  }
}

const within = (card: CatalogueCard | undefined, identity: readonly string[]) => card !== undefined && (card.colorIdentity ?? ["?"]).every((c) => identity.includes(c));

/** A booster's choice: one of the offered themes, or a roll for a random one with a gold card in it. */
export type BoosterChoice = BoosterTheme | "roll";

export type DraftStep = { kind: "commander"; name: string } | { kind: "booster"; choice: BoosterChoice } | { kind: "keep"; names: string[] };

export interface PackDraftState {
  seed: number;
  seat: number;
  /** Pack 1's six commanders. */
  commanderPack: string[];
  commander?: string;
  /** 1 is the commander pack; PACKS + 1 once the draft is over. */
  pack: number;
  /** The booster themes on offer for this pack, before one is chosen. */
  offers?: BoosterTheme[];
  /** The booster this pack opened: its theme and 12 cards, best last. */
  opened?: { theme: BoosterTheme; rolled: boolean; cards: string[] };
  /** Kept cards (the commander apart), in pick order. */
  picks: string[];
  steps: DraftStep[];
}

export const packDraftOver = (state: PackDraftState) => state.pack > PACKS;
/** What this pack asks for: a commander, a booster, or five cards to keep. */
export const packStage = (state: PackDraftState): "commander" | "booster" | "keep" | "done" =>
  packDraftOver(state) ? "done" : state.pack === 1 ? "commander" : state.opened ? "keep" : "booster";

/** Pack 1: six commanders, as many colour identities as the pool allows. */
export function commanderPack(pool: PackDraftPool, catalogue: Catalogue, seed: number, seat: number): string[] {
  const order = shuffled(pool.commanders, seededRandom(mixSeed(seed, seat, 1, 0)));
  const out: string[] = [], identities = new Set<string>();
  for (const name of order) {
    if (out.length >= COMMANDER_CHOICES) break;
    const key = (catalogue.card(name)?.colorIdentity ?? []).join("");
    if (identities.has(key)) continue;
    identities.add(key); out.push(name);
  }
  for (const name of order) if (out.length < COMMANDER_CHOICES && !out.includes(name)) out.push(name);
  return out;
}

export function startPackDraft(pool: PackDraftPool, catalogue: Catalogue, seed: number, seat: number): PackDraftState {
  return { seed, seat, commanderPack: commanderPack(pool, catalogue, seed, seat), pack: 1, picks: [], steps: [] };
}

/** Cards a booster can hold for this commander: in its colours and not kept yet (copies come only by choice). */
function eligible(state: PackDraftState, pool: PackDraftPool, catalogue: Catalogue): CatalogueCard[] {
  const identity = catalogue.card(state.commander ?? "")?.colorIdentity ?? [];
  const kept = new Set(state.picks);
  return pool.cards.filter((name) => !kept.has(name)).map((name) => catalogue.card(name)).filter((card): card is CatalogueCard => within(card, identity));
}

/** The themes this pack offers: three with a full booster's worth of cards, drawn from the seed. */
export function boosterOffers(state: PackDraftState, pool: PackDraftPool, catalogue: Catalogue): BoosterTheme[] {
  const cards = eligible(state, pool, catalogue);
  const open = THEMES.filter((t) => t.id !== "everything" && cards.filter((card) => themeFits(card, t.id)).length >= BOOSTER_SIZE).map((t) => t.id);
  const offers = shuffled(open, seededRandom(mixSeed(state.seed, state.seat, state.pack, 1))).slice(0, OFFERS);
  return offers.length < OFFERS ? [...offers, "everything"] : offers;
}

/**
 * A booster: 12 cards in the commander's colours, eight of them on its theme. One slot leans gold, two blue; a rolled
 * booster's best slot is always gold. Shown plain first and the best card last.
 */
export function openBoosterCards(state: PackDraftState, pool: PackDraftPool, catalogue: Catalogue, choice: BoosterChoice): { theme: BoosterTheme; cards: string[] } {
  const random = seededRandom(mixSeed(state.seed, state.seat, state.pack, choice === "roll" ? 3 : 2));
  const cards = eligible(state, pool, catalogue);
  let theme: BoosterTheme;
  if (choice === "roll") {
    const open = THEMES.filter((t) => cards.filter((card) => themeFits(card, t.id)).length >= BOOSTER_SIZE).map((t) => t.id);
    theme = open[Math.floor(random() * open.length)] ?? "everything";
  } else theme = choice;
  const themed = cards.filter((card) => themeFits(card, theme)).map((card) => card.name);
  const any = cards.map((card) => card.name);
  const chosen: string[] = [];
  const draw = (from: string[], n: number) => {
    for (const name of shuffled(from.filter((x) => !chosen.includes(x)), random)) { if (n <= 0) break; chosen.push(name); n--; }
    return n;
  };
  const golds = (from: string[]) => from.filter((name) => pool.gold.has(name));
  const blues = (from: string[]) => from.filter((name) => pool.blue.has(name));
  if (choice === "roll") { if (draw(golds(themed), 1) > 0) draw(golds(any), 1); } else if (draw(golds(themed), 1) > 0) draw(blues(themed), 1);
  draw(blues(themed), 2);
  draw(themed, 8 - chosen.length);
  draw(any, BOOSTER_SIZE - chosen.length);
  const rank = (name: string) => (pool.gold.has(name) ? 2 : pool.blue.has(name) ? 1 : 0);
  // Stable: equal ranks keep their drawn order.
  const ordered = chosen.map((name, i) => ({ name, i })).sort((a, b) => rank(a.name) - rank(b.name) || a.i - b.i).map((x) => x.name);
  return { theme, cards: ordered };
}

export function chooseCommander(state: PackDraftState, name: string, pool: PackDraftPool, catalogue: Catalogue): PackDraftState {
  if (packStage(state) !== "commander" || !state.commanderPack.includes(name)) throw new Error("Choose one of the six commanders");
  const next: PackDraftState = { ...state, commander: name, pack: 2, steps: [...state.steps, { kind: "commander", name }] };
  return { ...next, offers: boosterOffers(next, pool, catalogue) };
}

export function openBooster(state: PackDraftState, choice: BoosterChoice, pool: PackDraftPool, catalogue: Catalogue): PackDraftState {
  if (packStage(state) !== "booster" || (choice !== "roll" && !(state.offers ?? []).includes(choice))) throw new Error("Choose one of the boosters");
  const { theme, cards } = openBoosterCards(state, pool, catalogue, choice);
  return { ...state, opened: { theme, rolled: choice === "roll", cards }, steps: [...state.steps, { kind: "booster", choice }] };
}

/** How many to keep from the open booster (fewer only when a booster came up short). */
export const keepCount = (state: PackDraftState) => Math.min(KEEP, state.opened?.cards.length ?? 0);

export function keepCards(state: PackDraftState, names: string[], pool: PackDraftPool, catalogue: Catalogue): PackDraftState {
  const need = keepCount(state);
  if (packStage(state) !== "keep" || names.length !== need || new Set(names).size !== need || !names.every((n) => state.opened!.cards.includes(n))) {
    throw new Error(`Keep ${need} cards`);
  }
  const next: PackDraftState = { ...state, opened: undefined, offers: undefined, picks: [...state.picks, ...names], pack: state.pack + 1,
    steps: [...state.steps, { kind: "keep", names: [...names] }] };
  return packDraftOver(next) ? next : { ...next, offers: boosterOffers(next, pool, catalogue) };
}

/** Plays saved steps back; undefined when one no longer fits (the cards changed since). */
export function replayPackDraft(pool: PackDraftPool, catalogue: Catalogue, seed: number, seat: number, steps: readonly DraftStep[]): PackDraftState | undefined {
  let state = startPackDraft(pool, catalogue, seed, seat);
  try {
    for (const step of steps) {
      state = step.kind === "commander" ? chooseCommander(state, step.name, pool, catalogue)
        : step.kind === "booster" ? openBooster(state, step.choice, pool, catalogue) : keepCards(state, step.names, pool, catalogue);
    }
  } catch { return undefined; }
  return state;
}

/** The AI's (and a timed-out player's) taste: how many of the app's decks play the card. */
export const playScore = (pool: PackDraftPool, name: string) => pool.played.get(name) ?? 0;
const byScore = (pool: PackDraftPool) => (a: string, b: string) => playScore(pool, b) - playScore(pool, a) || (a < b ? -1 : a > b ? 1 : 0);

/** The best cards to keep from the open booster: what a timer that runs out keeps for you. */
export const bestKeep = (state: PackDraftState, pool: PackDraftPool) => [...(state.opened?.cards ?? [])].sort(byScore(pool)).slice(0, keepCount(state));
export const bestCommander = (state: PackDraftState, pool: PackDraftPool) => [...state.commanderPack].sort(byScore(pool))[0];

/** One more step the way an AI drafter takes it: the most played commander, a booster from the seed, the five best. */
export function autoStep(state: PackDraftState, pool: PackDraftPool, catalogue: Catalogue): PackDraftState {
  switch (packStage(state)) {
    case "commander": return chooseCommander(state, bestCommander(state, pool), pool, catalogue);
    case "booster": {
      const offers = state.offers ?? ["everything"];
      return openBooster(state, offers[Math.floor(seededRandom(mixSeed(state.seed, state.seat, state.pack, 4))() * offers.length)], pool, catalogue);
    }
    case "keep": return keepCards(state, bestKeep(state, pool), pool, catalogue);
    case "done": return state;
  }
}

/** An AI drafter's whole draft for its seat. */
export function aiPackDraft(pool: PackDraftPool, catalogue: Catalogue, seed: number, seat: number): PackDraftState {
  let state = startPackDraft(pool, catalogue, seed, seat);
  while (!packDraftOver(state)) state = autoStep(state, pool, catalogue);
  return state;
}

/** Your commander first, then everything kept: what buildDeck takes. */
export const draftedCards = (state: PackDraftState) => (state.commander ? [state.commander, ...state.picks] : [...state.picks]);

export const isCommander = (card: CatalogueCard | undefined) => card !== undefined && isCommanderCandidate(card);
