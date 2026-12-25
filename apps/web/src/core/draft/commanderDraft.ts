/**
 * Commander Draft (Caleb, 2026-12-03, after Manafold's): Commander Legends' limited format against seven AI drafters, with
 * no network. Every drafter opens three 20-card packs, two of them commanders, and takes two cards a pick, passing left,
 * right, left: 60 picks each. Each then builds one commander and at least 59 more cards in its colours, copies allowed and
 * basic lands free; the engine checks that as the "draft" deck format (packages/ondevice-engine DeckLoader.validateDraft).
 * Packs come from the cards the app's own decks play (precons and AI decks), so every card is one the engine supports and
 * worth drafting. The AI drafters rank cards as Fill to 100 does (how many of those decks play it) and settle into their
 * first commander's colours. Seeded, so a draft replays exactly: test/commanderDraft.test.ts.
 */
import { seededRandom } from "../deckStudio/analysis";
import type { Catalogue, CatalogueCard } from "../deckStudio/catalogue";
import type { CuratedList } from "../deckStudio/fill";
import { isCommanderCandidate } from "../deckStudio/search";

export const DRAFTERS = 8;
export const PACKS = 3;
export const PACK_SIZE = 20;
export const COMMANDERS_PER_PACK = 2;
export const PICKS_PER_TURN = 2;
/** The deck: its commander and at least this many more cards (60 in all). */
export const DECK_MAIN = 59;
const BASICS: Record<string, string> = { W: "Plains", U: "Island", B: "Swamp", R: "Mountain", G: "Forest" };

/** The cards packs are made from: what the app's decks play, how many of them, and which can lead a deck. */
export interface DraftPool { cards: string[]; commanders: string[]; played: Map<string, number> }

export function draftPool(catalogue: Catalogue, curated: readonly CuratedList[]): DraftPool {
  const played = new Map<string, number>();
  for (const list of curated) {
    for (const name of new Set(list.entries.map((entry) => entry.name))) {
      const card = catalogue.card(name);
      if (!card || card.types === undefined || card.colorIdentity === undefined || /\bBasic\b/.test(card.typeLine ?? "")) continue;
      played.set(card.name, (played.get(card.name) ?? 0) + 1);
    }
  }
  const names = [...played.keys()].sort();
  const commanders = names.filter((name) => isCommanderCandidate(catalogue.card(name)!));
  return { cards: names.filter((name) => !commanders.includes(name)), commanders, played };
}

export interface DraftState {
  seed: number;
  /** 0 to PACKS; PACKS once the draft is over. */
  round: number;
  /** packs[drafter]: the pack in front of each drafter this round. */
  packs: string[][];
  /** picks[drafter], in pick order; drafter 0 is you. */
  picks: string[][];
  /** Packs not yet opened: unopened[round - 1][drafter]. */
  unopened: string[][][];
}

/** Opens a draft: every pack is made now, from the seed. */
export function startDraft(pool: DraftPool, seed: number): DraftState {
  const random = seededRandom(seed);
  const take = (from: string[], n: number) => {
    const out = new Set<string>();
    while (out.size < Math.min(n, from.length)) out.add(from[Math.floor(random() * from.length)]);
    return [...out];
  };
  const pack = () => [...take(pool.commanders, COMMANDERS_PER_PACK), ...take(pool.cards, PACK_SIZE - COMMANDERS_PER_PACK)];
  const rounds = Array.from({ length: PACKS }, () => Array.from({ length: DRAFTERS }, pack));
  return { seed, round: 0, packs: rounds[0], picks: Array.from({ length: DRAFTERS }, () => []), unopened: rounds.slice(1) };
}

export const draftOver = (state: DraftState) => state.round >= PACKS;
/** "Pack 2 · Pick 3" numbers, from 1. */
export const pickNumber = (state: DraftState) => ({ pack: Math.min(PACKS, state.round + 1), pick: (PACK_SIZE - (state.packs[0]?.length ?? 0)) / PICKS_PER_TURN + 1 });

/** Colours a drafter is in: its first commander's identity, else none yet. */
function drafterColors(picks: string[], catalogue: Catalogue): Set<string> | undefined {
  const lead = picks.map((name) => catalogue.card(name)).find((card) => card && isCommanderCandidate(card));
  return lead ? new Set(lead.colorIdentity ?? []) : undefined;
}

/** How much an AI drafter wants a card: how often the app's decks play it, and whether it fits the colours it's in. */
export function cardScore(name: string, picks: string[], pool: DraftPool, catalogue: Catalogue): number {
  const card = catalogue.card(name);
  if (!card) return 0;
  const colors = drafterColors(picks, catalogue);
  const identity = card.colorIdentity ?? [];
  const base = Math.log2(1 + (pool.played.get(name) ?? 0));
  if (isCommanderCandidate(card)) {
    // The first commander sets the plan; another is worth taking only in the same colours.
    if (!colors) return base + 6;
    return identity.every((c) => colors.has(c)) ? base + 1 : base * 0.3;
  }
  if (!colors) return base + (identity.length <= 1 ? 0.5 : 0);
  return identity.every((c) => colors.has(c)) ? base + 2 : base * 0.25;
}

/**
 * One turn: you take `mine` (two cards from your pack), each AI drafter takes its best two, and the packs pass (left on
 * packs 1 and 3, right on 2). An empty pack opens the next round.
 */
export function pick(state: DraftState, mine: string[], pool: DraftPool, catalogue: Catalogue): DraftState {
  if (draftOver(state)) throw new Error("The draft is over");
  const need = Math.min(PICKS_PER_TURN, state.packs[0].length);
  if (mine.length !== need || new Set(mine).size !== need || !mine.every((name) => state.packs[0].includes(name))) {
    throw new Error(`Pick ${need} ${need === 1 ? "card" : "cards"} from your pack`);
  }
  const picks = state.picks.map((list) => [...list]);
  const packs = state.packs.map((pack, drafter) => {
    const chosen = drafter === 0 ? mine : [...pack]
      .sort((a, b) => cardScore(b, picks[drafter], pool, catalogue) - cardScore(a, picks[drafter], pool, catalogue) || a.localeCompare(b))
      .slice(0, need);
    picks[drafter].push(...chosen);
    return pack.filter((name) => !chosen.includes(name));
  });
  const direction = state.round === 1 ? -1 : 1;
  const passed = packs.map((_, drafter) => packs[(drafter - direction + DRAFTERS) % DRAFTERS]);
  if (passed[0].length > 0) return { ...state, packs: passed, picks };
  const [next, ...rest] = state.unopened;
  return { ...state, round: state.round + 1, packs: next ?? [], picks, unopened: rest };
}

/** A drafted deck: its commander, the drafted cards it plays (with copies) and its basic lands. */
export interface DraftDeck { commander: string; cards: string[]; basics: Record<string, number> }

export const deckSize = (deck: DraftDeck) => 1 + deck.cards.length + Object.values(deck.basics).reduce((a, b) => a + b, 0);

/** What keeps a deck from the table, or nothing: the same three rules the engine checks. */
export function deckProblems(deck: DraftDeck, catalogue: Catalogue): string[] {
  const problems: string[] = [];
  const lead = catalogue.card(deck.commander);
  if (!lead || !isCommanderCandidate(lead)) problems.push("Choose a commander");
  const identity = new Set(lead?.colorIdentity ?? []);
  const outside = [...new Set(deck.cards)].filter((name) => !(catalogue.card(name)?.colorIdentity ?? ["?"]).every((c) => identity.has(c)));
  if (outside.length > 0) problems.push(`Outside your colors: ${outside.join(", ")}`);
  for (const [basic, count] of Object.entries(deck.basics)) {
    const color = Object.keys(BASICS).find((c) => BASICS[c] === basic);
    if (count > 0 && basic !== "Wastes" && (!color || !identity.has(color))) problems.push(`${basic} is outside your colors`);
  }
  const size = deckSize(deck);
  if (size < DECK_MAIN + 1) problems.push(`${DECK_MAIN + 1 - size} more ${DECK_MAIN + 1 - size === 1 ? "card" : "cards"} to 60`);
  return problems;
}

/** The commanders a drafter could lead with, best first: the one most of its picks can join. */
export function commanderOptions(picks: string[], catalogue: Catalogue): string[] {
  const fits = (lead: CatalogueCard) => picks.filter((name) => (catalogue.card(name)?.colorIdentity ?? ["?"]).every((c) => lead.colorIdentity?.includes(c))).length;
  return [...new Set(picks)].map((name) => catalogue.card(name)).filter((card): card is CatalogueCard => card !== undefined && isCommanderCandidate(card))
    .sort((a, b) => fits(b) - fits(a) || a.name.localeCompare(b.name)).map((card) => card.name);
}

/**
 * Builds a 60-card deck from picks: the best commander, its on-colour drafted cards (17 lands' room kept, the cheapest
 * and most played first once there are too many), then basics split by the colours' mana symbols.
 */
export function buildDeck(picks: string[], pool: DraftPool, catalogue: Catalogue, commander = commanderOptions(picks, catalogue)[0]): DraftDeck | undefined {
  const lead = commander ? catalogue.card(commander) : undefined;
  if (!lead) return undefined;
  const identity = lead.colorIdentity ?? [];
  const rest = [...picks];
  rest.splice(rest.indexOf(lead.name), 1);
  const fit = rest.filter((name) => (catalogue.card(name)?.colorIdentity ?? ["?"]).every((c) => identity.includes(c)));
  const isLand = (name: string) => catalogue.card(name)?.types?.includes("LAND") === true;
  const lands = fit.filter(isLand);
  const spells = fit.filter((name) => !isLand(name))
    .sort((a, b) => (pool.played.get(b) ?? 0) - (pool.played.get(a) ?? 0) - ((catalogue.card(b)?.manaValue ?? 0) > 5 ? 1 : 0) + ((catalogue.card(a)?.manaValue ?? 0) > 5 ? 1 : 0) || a.localeCompare(b))
    .slice(0, DECK_MAIN - 17);
  const cards = [...spells, ...lands.slice(0, Math.max(0, DECK_MAIN - spells.length))];
  const basics = splitBasics(DECK_MAIN - cards.length, identity, cards, catalogue);
  return { commander: lead.name, cards, basics };
}

/** Basic lands for the room left, shared by how many of each colour's symbols the cards show; colourless gets Wastes. */
export function splitBasics(room: number, identity: readonly string[], cards: string[], catalogue: Catalogue): Record<string, number> {
  const colors = identity.filter((c) => BASICS[c]);
  if (room <= 0) return {};
  if (colors.length === 0) return { Wastes: room };
  const weight = Object.fromEntries(colors.map((c) => [c, 1]));
  for (const name of cards) for (const symbol of catalogue.card(name)?.manaCost?.match(/[WUBRG]/g) ?? []) if (symbol in weight) weight[symbol] += 1;
  const total = colors.reduce((sum, c) => sum + weight[c], 0);
  const out: Record<string, number> = {};
  let given = 0;
  colors.forEach((c, i) => {
    const n = i === colors.length - 1 ? room - given : Math.round((room * weight[c]) / total);
    out[BASICS[c]] = n; given += n;
  });
  return out;
}

/** The deck as a DeckList for DeckResolver.resolve (its result goes to the engine with format "draft"). */
export function draftDeckList(deck: DraftDeck, name: string) {
  const counts = new Map<string, number>();
  for (const card of deck.cards) counts.set(card, (counts.get(card) ?? 0) + 1);
  for (const [basic, n] of Object.entries(deck.basics)) if (n > 0) counts.set(basic, (counts.get(basic) ?? 0) + n);
  return {
    id: `draft-${name}`, name,
    entries: [{ name: deck.commander, quantity: 1, section: "commanders" }, ...[...counts].map(([card, quantity]) => ({ name: card, quantity, section: "deck" }))],
  };
}

/** A commander for a drafter that took none: one nobody drafted, picked from the seed. */
export function spareCommander(state: DraftState, pool: DraftPool): string | undefined {
  const taken = new Set(state.picks.flat());
  const free = pool.commanders.filter((name) => !taken.has(name));
  return free.length > 0 ? free[Math.floor(seededRandom(state.seed + 7)() * free.length)] : undefined;
}
