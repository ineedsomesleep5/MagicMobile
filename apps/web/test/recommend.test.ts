/** parity/recommend-cases.json: the same picks, order and reasons on every platform (iOS DeckRecommenderTests, Android DeckRecommenderTest). */
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { Catalogue } from "../src/core/deckStudio/catalogue";
import { ComboIndex } from "../src/core/deckStudio/deckData";
import { DeckRecommender } from "../src/core/deckStudio/recommend";

const root = join(__dirname, "..", "..", "..");
const read = (path: string) => JSON.parse(readFileSync(join(root, path), "utf8"));
const resource = (name: string) => read(`apps/ios/MagicMobile/Resources/${name}`);
const catalogue = Catalogue.fromJSON(read("apps/web/public/generated/catalogue.json"));
const recommender = new DeckRecommender(resource("deck-recommendations.json"), (name) => catalogue.card(name), new ComboIndex(resource("deck-combos.json")));

describe("deck recommendations", () => {
  for (const item of read("apps/android/core/src/test/resources/parity/recommend-cases.json")) {
    it(`${item.commanders.join(" and ")}${item.deck.length ? `, ${item.deck.length} cards in` : ""}`, () => {
      const input = { commanders: item.commanders, deck: item.deck, plan: item.plan };
      const all = recommender.recommend(input);
      expect(all.slice(0, 40).map((r) => r.card.name)).toEqual(item.top);
      expect(all[0].score).toBeCloseTo(item.score, 3);
      expect(all.filter((r) => r.card.types?.includes("LAND")).slice(0, 12).map((r) => r.card.name)).toEqual(item.lands);
      expect(recommender.recommend({ ...input, popular: 0.3 }).slice(0, 24).map((r) => r.card.name)).toEqual(item.picks);
      expect(all.slice(0, 40).map((r) => recommender.reason(r.card, input))).toEqual(item.reasons);
    });
  }

  it("leaves out what it is told to, and has nothing to say without a commander", () => {
    const krenko = { commanders: ["Krenko, Mob Boss"] };
    expect(recommender.recommend({ ...krenko, excluded: new Set(["Sol Ring"]) }).some((r) => r.card.name === "Sol Ring")).toBe(false);
    expect(recommender.recommend({ commanders: [] }).every((r) => r.card.colorIdentity!.length === 0)).toBe(true);
    expect(recommender.themes(krenko.commanders).map((t) => t.id)).toContain("token");
  });
});
