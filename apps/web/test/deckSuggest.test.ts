import { describe, expect, it } from "vitest";
import { deckNeeds, suggestCards } from "../src/core/deckStudio/fill";
import type { Catalogue, CatalogueCard } from "../src/core/deckStudio/catalogue";
import { EditorOperations, emptyDraft } from "../src/core/deckStudio/draft";

const card = (name: string, fields: Partial<CatalogueCard>): CatalogueCard =>
  ({ name, setCodes: [], roles: [], colorIdentity: [], types: ["CREATURE"], manaValue: 2, ...fields }) as CatalogueCard;
const cards = [
  card("Goblin Boss", { colorIdentity: ["R"], typeLine: "Legendary Creature — Goblin", oracleText: "Goblins you control get +1/+0.", types: ["CREATURE"] }),
  card("Goblin Raider", { colorIdentity: ["R"], typeLine: "Creature — Goblin" }),
  card("Arcane Signet", { types: ["ARTIFACT"], roles: ["ramp"] }),
  card("Lightning Bolt", { colorIdentity: ["R"], types: ["INSTANT"], roles: ["interaction"] }),
  card("Counterspell", { colorIdentity: ["U"], types: ["INSTANT"], roles: ["interaction"] }),
  card("Mountain", { colorIdentity: [], types: ["LAND"], typeLine: "Basic Land — Mountain" }),
  card("Mana Crypt", { types: ["ARTIFACT"], roles: ["ramp"] }),
];
const catalogue = { card: (name: string) => cards.find((c) => c.name === name) } as unknown as Catalogue;
const list = (names: string[]) => ({ entries: names.map((name) => ({ name, quantity: 1, section: "deck" })) });
const curated = [list(["Goblin Raider", "Arcane Signet", "Lightning Bolt", "Counterspell", "Mana Crypt"]), list(["Arcane Signet", "Lightning Bolt"])];

describe("deck suggestions", () => {
  const draft = EditorOperations.startWithCommander(emptyDraft(), "Goblin Boss");

  it("suggests nothing without a commander", () => {
    expect(suggestCards(emptyDraft(), catalogue, curated, new Set())).toEqual([]);
  });

  it("keeps to the commander's colours, skips excluded picks and ranks on-plan, played cards first", () => {
    const names = suggestCards(draft, catalogue, curated, new Set(["Mana Crypt"])).map((c) => c.name);
    expect(names).toEqual(["Goblin Raider", "Arcane Signet", "Lightning Bolt"]);
  });

  it("narrows to one need and leaves out cards already in the deck", () => {
    expect(suggestCards(draft, catalogue, curated, new Set(["Mana Crypt"]), "ramp").map((c) => c.name)).toEqual(["Arcane Signet"]);
    const withSignet = EditorOperations.addOne(draft, "Arcane Signet");
    expect(suggestCards(withSignet, catalogue, curated, new Set(["Mana Crypt"]), "ramp")).toEqual([]);
  });

  it("counts the deck's needs against the template", () => {
    const withSignet = EditorOperations.addOne(draft, "Arcane Signet");
    const needs = Object.fromEntries(deckNeeds(withSignet, catalogue).map((n) => [n.key, `${n.have}/${n.target}`]));
    expect(needs).toEqual({ lands: "0/37", ramp: "1/10", cardFlow: "0/10", interaction: "0/10", boardWipe: "0/2" });
  });
});
