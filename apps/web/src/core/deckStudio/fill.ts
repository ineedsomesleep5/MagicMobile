/**
 * Fill to 100 (Caleb, 2026-12-01; on the recommendations since 2026-12-30): completes a deck from its commander, the plan
 * chosen and the cards already in it. The choosing is DeckRecommender.fill; this reads the draft and counts what a deck needs.
 */
import type { BracketRules, CommanderBracket } from "../brackets";
import type { Catalogue, CatalogueCard } from "./catalogue";
import { type DeckDraft, DraftPresentation } from "./draft";
import type { DeckRecommender, FillAdd } from "./recommend";

/** A curated list: a precon or an AI deck (AIDeck.deckList). */
export interface CuratedList { entries: readonly { name: string; quantity: number; section: string }[] }

/** What the builder's need meters count to: a one-opponent table (docs/DECK_HELPER.md). */
export const FILL_TARGETS = { lands: 37, ramp: 10, cardFlow: 10, interaction: 10, boardWipe: 2 } as const;
const ROLE_ORDER = ["ramp", "cardFlow", "interaction", "boardWipe"] as const;

const isCommanderRow = (section: string, primary: boolean) => primary || ["commander", "commanders"].includes(section.trim().toLowerCase());
const isMain = (section: string) => ["main", "deck", ""].includes(section.trim().toLowerCase());
const isLand = (card?: CatalogueCard) => card?.types?.includes("LAND") === true;

/** How many cards the deck lacks to reach 100 (its commanders and main deck). */
export function fillRoom(draft: DeckDraft) {
  return 100 - draft.rows.filter((row) => isMain(row.section) || isCommanderRow(row.section, row.isPrimaryCommander)).reduce((n, r) => n + r.quantity, 0);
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

/** What to add so the deck reaches 100: nothing without a commander the catalogue knows, or when it is already full. */
export function fillDeck(draft: DeckDraft, catalogue: Catalogue, recommender: DeckRecommender, rules: BracketRules, bracket: CommanderBracket, plan: string[] = []): FillAdd[] {
  const commanders = DraftPresentation.commanders(draft).map((name) => catalogue.card(name)?.name).filter((name): name is string => name !== undefined);
  if (commanders.length === 0 || fillRoom(draft) <= 0) return [];
  const deck = draft.rows.filter((row) => isMain(row.section) && !isCommanderRow(row.section, row.isPrimaryCommander))
    .flatMap((row) => Array<string>(row.quantity).fill(catalogue.card(row.cardName)?.name ?? row.cardName));
  return recommender.fill({ commanders, deck, plan }, rules, bracket);
}
