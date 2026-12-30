/**
 * Fill to 100 (the deck wizard; Caleb, 2026-12-01, after Manafold's): completes a deck from its commander with rules and
 * the app's own lists, no network and no outside ratings. Cards come from the curated decks the app ships (the precons and
 * the bracket AI decks), ranked by how many of them play the card and by whether it shares the commander's plan; the
 * catalogue's roles fill the template the Deck Helper uses (docs/DECK_HELPER.md, a one-opponent table): 37 lands,
 * 10 ramp, 10 card flow, 10 removal, 2 sweepers, the rest on plan. Game Changers, mass land denial and extra turns are
 * left out, so a filled deck stays Battlecruiser or below. Checked by test/deckFill.test.ts.
 */
import type { Catalogue, CatalogueCard } from "./catalogue";
import { basicLandNames, type DeckDraft } from "./draft";

export type FillReason = "ramp" | "cardFlow" | "interaction" | "boardWipe" | "plan" | "land" | "basic";
export interface FillAdd { name: string; quantity: number; reason: FillReason }

/** A curated list: a precon or an AI deck (AIDeck.deckList). */
export interface CuratedList { entries: readonly { name: string; quantity: number; section: string }[] }

export const FILL_TARGETS = { lands: 37, ramp: 10, cardFlow: 10, interaction: 10, boardWipe: 2 } as const;
const ROLE_ORDER = ["ramp", "cardFlow", "interaction", "boardWipe"] as const;
const BASIC_FOR: Record<string, string> = { W: "Plains", U: "Island", B: "Swamp", R: "Mountain", G: "Forest" };
/** Words a commander's text can share with a card's to say they want the same game. */
const THEMES: [string, RegExp][] = [
  ["tokens", /\btokens?\b/i], ["counters", /\+1\/\+1 counters?|\bproliferate\b|counters? on/i], ["life", /\bgain(s)? .*life|\blifelink\b/i],
  ["sacrifice", /\bsacrifice\b/i], ["graveyard", /\bgraveyard\b/i], ["artifacts", /\bartifacts?\b/i],
  ["enchantments", /\benchantments?\b/i], ["spells", /\binstant or sorcery\b|\bnoncreature spell\b/i], ["attack", /\battacks?\b/i],
  ["draw", /\bdraws? (a|two|three|that many) cards?\b/i], ["flying", /\bflying\b/i], ["landfall", /\blandfall\b|\ba land enters\b/i],
];

const KEYWORDS = "flying|vigilance|deathtouch|lifelink|haste|trample|reach|first strike|double strike|menace|hexproof|indestructible|defender|flash|partner|ward \\S+";
const KEYWORD_LINE = new RegExp(`^(${KEYWORDS})(, (${KEYWORDS}))*\\.?$`, "i");

/** How many cards the deck lacks to reach 100 (its commanders and main deck). */
export function fillRoom(draft: DeckDraft) {
  return 100 - draft.rows.filter((row) => isMain(row.section) || isCommanderRow(row.section, row.isPrimaryCommander)).reduce((n, r) => n + r.quantity, 0);
}

const isCommanderRow = (section: string, primary: boolean) => primary || ["commander", "commanders"].includes(section.trim().toLowerCase());
const isMain = (section: string) => ["main", "deck", ""].includes(section.trim().toLowerCase());
const isLand = (card?: CatalogueCard) => card?.types?.includes("LAND") === true;

/** The commander's creature types and the themes of its text: what "on plan" means for this deck. */
export function commanderPlan(commanders: CatalogueCard[]) {
  const tribes = new Set<string>();
  const themes = new Set<string>();
  for (const card of commanders) {
    const [, sub = ""] = (card.typeLine ?? "").split(" — ");
    if (card.types?.includes("CREATURE")) for (const word of sub.split(/\s+/)) if (word) tribes.add(word);
    // Its own keywords ("Flying, vigilance, lifelink") describe the card, not the deck it wants.
    const text = (card.oracleText ?? "").split("\n").filter((line) => !KEYWORD_LINE.test(line.trim())).join("\n");
    for (const [theme, pattern] of THEMES) if (pattern.test(text)) themes.add(theme);
    // A commander that names a creature type ("Goblins you control") cares about it even when it isn't one.
    for (const match of text.matchAll(/\b([A-Z][a-z]+)s you control\b/g)) tribes.add(match[1]);
  }
  return { tribes, themes };
}

export function onPlan(card: CatalogueCard, plan: ReturnType<typeof commanderPlan>) {
  const [, sub = ""] = (card.typeLine ?? "").split(" — ");
  if (sub.split(/\s+/).some((word) => plan.tribes.has(word))) return true;
  const text = card.oracleText ?? "";
  if ([...plan.tribes].some((tribe) => new RegExp(`\\b${tribe}s?\\b`).test(text))) return true;
  return THEMES.some(([theme, pattern]) => plan.themes.has(theme) && pattern.test(text));
}

/** The deck's lands and roles against the template (FILL_TARGETS): what the builder's "needs" meters show. */
export type NeedKey = keyof typeof FILL_TARGETS;
export function deckNeeds(draft: DeckDraft, catalogue: Catalogue): { key: NeedKey; have: number; target: number }[] {
  const have = { lands: 0, ramp: 0, cardFlow: 0, interaction: 0, boardWipe: 0 };
  for (const row of draft.rows) {
    if (!isMain(row.section) || isCommanderRow(row.section, row.isPrimaryCommander)) continue;
    const card = catalogue.card(row.cardName);
    if (isLand(card)) have.lands += row.quantity;
    for (const role of ROLE_ORDER) if (card?.roles.includes(role)) have[role] += row.quantity;
  }
  return (Object.keys(FILL_TARGETS) as NeedKey[]).map((key) => ({ key, have: have[key], target: FILL_TARGETS[key] }));
}

/**
 * Cards to suggest for a deck with a commander, best first: the same ranking Fill to 100 uses (played by the app's decks,
 * on the commander's plan, not too costly), narrowed to one need when asked. Empty without a commander.
 */
export function suggestCards(draft: DeckDraft, catalogue: Catalogue, curated: readonly CuratedList[], excluded: ReadonlySet<string>,
  need?: NeedKey, limit = 60): CatalogueCard[] {
  const commanderRows = draft.rows.filter((row) => isCommanderRow(row.section, row.isPrimaryCommander));
  const commanders = commanderRows.map((row) => catalogue.card(row.cardName)).filter((c): c is CatalogueCard => c !== undefined);
  if (commanders.length === 0) return [];
  const identity = new Set(commanders.flatMap((c) => c.colorIdentity ?? []));
  const inDeck = new Set(draft.rows.map((row) => catalogue.card(row.cardName)?.name ?? row.cardName));
  const played = new Map<string, number>();
  for (const list of curated) {
    for (const name of new Set(list.entries.filter((e) => isMain(e.section) || e.section === "deck").map((e) => e.name))) {
      const card = catalogue.card(name);
      if (card) played.set(card.name, (played.get(card.name) ?? 0) + 1);
    }
  }
  const plan = commanderPlan(commanders);
  const wanted = (card: CatalogueCard) => need === undefined ? !isLand(card) : need === "lands" ? isLand(card) : !isLand(card) && card.roles.includes(need);
  const score = (card: CatalogueCard) => (played.get(card.name) ?? 0) + (onPlan(card, plan) ? 4 : 0) - Math.max(0, (card.manaValue ?? 0) - 4) * 0.5;
  return [...played.keys()].map((name) => catalogue.card(name)!)
    .filter((card) => card.colorIdentity !== undefined && card.colorIdentity.every((c) => identity.has(c)) && !inDeck.has(card.name)
      && !excluded.has(card.name) && !(basicLandNames as readonly string[]).includes(card.name) && card.types !== undefined && wanted(card))
    .sort((a, b) => score(b) - score(a) || a.name.localeCompare(b.name))
    .slice(0, limit);
}

/**
 * What to add so the deck reaches 100: nothing when it has no commander the catalogue knows or is already full. Cards
 * already in the deck count toward every target, so a half-built deck keeps its own choices.
 */
export function fillDeck(draft: DeckDraft, catalogue: Catalogue, curated: readonly CuratedList[], excluded: ReadonlySet<string>): FillAdd[] {
  const commanderRows = draft.rows.filter((row) => isCommanderRow(row.section, row.isPrimaryCommander));
  const commanders = commanderRows.map((row) => catalogue.card(row.cardName)).filter((c): c is CatalogueCard => c !== undefined);
  if (commanders.length === 0) return [];
  const identity = new Set(commanders.flatMap((c) => c.colorIdentity ?? []));
  const mainRows = draft.rows.filter((row) => isMain(row.section) && !isCommanderRow(row.section, row.isPrimaryCommander));
  const total = commanderRows.reduce((n, r) => n + r.quantity, 0) + mainRows.reduce((n, r) => n + r.quantity, 0);
  let room = 100 - total;
  if (room <= 0) return [];

  const inDeck = new Set([...commanderRows, ...mainRows].map((row) => catalogue.card(row.cardName)?.name ?? row.cardName));
  const have = { lands: 0, ramp: 0, cardFlow: 0, interaction: 0, boardWipe: 0 };
  for (const row of mainRows) {
    const card = catalogue.card(row.cardName);
    if (isLand(card)) have.lands += row.quantity;
    for (const role of ROLE_ORDER) if (card?.roles.includes(role)) have[role] += row.quantity;
  }

  // How many curated decks play each card: the app's own measure of a proven card.
  const played = new Map<string, number>();
  for (const list of curated) {
    for (const name of new Set(list.entries.filter((e) => isMain(e.section) || e.section === "deck").map((e) => e.name))) {
      const card = catalogue.card(name);
      if (card) played.set(card.name, (played.get(card.name) ?? 0) + 1);
    }
  }
  const plan = commanderPlan(commanders);
  const fits = (card: CatalogueCard) => card.colorIdentity !== undefined && card.colorIdentity.every((c) => identity.has(c))
    && !inDeck.has(card.name) && !excluded.has(card.name) && !(basicLandNames as readonly string[]).includes(card.name)
    && !(card.typeLine ?? "").startsWith("Legendary Planeswalker") && card.types !== undefined;
  const score = (card: CatalogueCard) => (played.get(card.name) ?? 0) + (onPlan(card, plan) ? 4 : 0) - Math.max(0, (card.manaValue ?? 0) - 4) * 0.5;
  const candidates = [...played.keys()].map((name) => catalogue.card(name)!).filter(fits).sort((a, b) => score(b) - score(a) || a.name.localeCompare(b.name));

  const adds: FillAdd[] = [];
  const take = (card: CatalogueCard, reason: FillReason) => {
    adds.push({ name: card.name, quantity: 1, reason });
    inDeck.add(card.name);
    room -= 1;
    if (isLand(card)) have.lands += 1;
    for (const role of ROLE_ORDER) if (card.roles.includes(role)) have[role] += 1;
  };
  const nonlandRoom = () => room - Math.max(0, FILL_TARGETS.lands - have.lands);

  // The template's short roles first, cheapest proven cards that fill them (on-plan ones win ties by score).
  for (const role of ROLE_ORDER) {
    for (const card of candidates) {
      if (have[role] >= FILL_TARGETS[role] || nonlandRoom() <= 0) break;
      if (!isLand(card) && card.roles.includes(role) && !inDeck.has(card.name)) take(card, role);
    }
  }
  // Then the plan: what the commander wants, then the best proven cards left.
  for (const card of candidates) {
    if (nonlandRoom() <= 0) break;
    if (!isLand(card) && !inDeck.has(card.name) && onPlan(card, plan)) take(card, "plan");
  }
  for (const card of candidates) {
    if (nonlandRoom() <= 0) break;
    if (!isLand(card) && !inDeck.has(card.name)) take(card, "plan");
  }
  // Lands: up to a quarter of the slots as proven nonbasic lands in the colours (a mono-coloured deck takes fewer).
  const nonbasicCap = identity.size <= 1 ? 4 : 10;
  for (const card of candidates) {
    if (room <= 0 || have.lands >= FILL_TARGETS.lands || adds.filter((a) => a.reason === "land").length >= nonbasicCap) break;
    if (isLand(card) && !inDeck.has(card.name)) take(card, "land");
  }
  // The rest are basics, split by the coloured pips of every card in the deck.
  if (room > 0) {
    const pips = new Map<string, number>();
    const names = [...mainRows.map((r) => r.cardName), ...adds.map((a) => a.name), ...commanders.map((c) => c.name)];
    for (const name of names) for (const symbol of (catalogue.card(name)?.manaCost ?? "").match(/[WUBRG]/g) ?? []) if (identity.has(symbol)) pips.set(symbol, (pips.get(symbol) ?? 0) + 1);
    const colours = [...identity].filter((c) => BASIC_FOR[c]);
    if (colours.length === 0) adds.push({ name: "Wastes", quantity: room, reason: "basic" });
    else {
      const weight = colours.map((c) => Math.max(1, pips.get(c) ?? 0));
      const sum = weight.reduce((a, b) => a + b, 0);
      const counts = weight.map((w) => Math.floor((room * w) / sum));
      // Largest remainders take what rounding left.
      const order = weight.map((w, i) => [(room * w) / sum - counts[i], i] as const).sort((a, b) => b[0] - a[0]);
      for (let left = room - counts.reduce((a, b) => a + b, 0), k = 0; left > 0; left--, k++) counts[order[k % order.length][1]] += 1;
      colours.forEach((c, i) => { if (counts[i] > 0) adds.push({ name: BASIC_FOR[c], quantity: counts[i], reason: "basic" }); });
    }
  }
  return adds;
}
