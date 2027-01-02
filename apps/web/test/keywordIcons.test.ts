import { describe, expect, it } from "vitest";
import { XmageIcons } from "../src/core/models";

const types = (rules: string) => XmageIcons.keywordIcons(rules).map((icon) => icon.iconType.replace("ABILITY_", ""));

describe("keyword signs from the engine's rules text", () => {
  it("reads through the reminder's markup", () => {
    expect(types("Toxic 1 <i>(Players dealt combat damage by this creature also get a poison counter.)</i>\nWhen {this} dies, draw a card.")).toEqual(["TOXIC"]);
    expect(types("Trample, haste\nWard {4}\nToxic 4 <i>(reminder)</i>")).toEqual(["TRAMPLE", "HASTE", "WARD", "TOXIC"]);
  });
  it("knows protection, can't be blocked and keywords without a picture", () => {
    expect(types("First strike, protection from red")).toEqual(["FIRST_STRIKE", "PROTECTION"]);
    expect(types("Infect\n{this} can't be blocked.")).toEqual(["INFECT", "EVASION"]);
    expect(types("Flying, menace")).toEqual(["FLYING"]);
  });
  it("leaves sentences about other creatures alone", () => {
    expect(types("Creatures you control have haste.\nTarget creature gains ward {2} until end of turn.")).toEqual([]);
  });
});
