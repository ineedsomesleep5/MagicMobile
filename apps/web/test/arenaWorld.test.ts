import { describe, expect, it } from "vitest";
import { ScheduledBoardFX } from "../src/core/boardEvents";
import { geometry } from "../src/ui/arena/layout";
import { worldMoments } from "../src/ui/arena/world/worldEvents";
import { bendY, crackCurve, curveAt, cutRows, lightCurves, plateBend, WorldRandom } from "../src/ui/arena/world/worldSpec";

describe("living world maths", () => {
  it("draws SplitMix64 exactly as iOS ArenaWorldRandom", () => {
    // SplitMix64 from 0: first output 0xE220A8397B1DCDAF, then >> 11 over 2^53.
    expect(new WorldRandom(0).next()).toBeCloseTo(Number(0xe220a8397b1dcdafn >> 11n) / 2 ** 53, 15);
  });

  it("bends the plate the way the board places its rows", () => {
    for (const height of [440, 490, 538, 598, 717]) {
      const geo = geometry(956, height);
      const bend = plateBend(geo.height);
      expect(bend[0]).toEqual([0, 0]);
      expect(bend[5]).toEqual([1, 1]);
      // The opponent's band follows grow from the top, yours from the bottom, the card rows stretch with ky.
      expect(bendY(bend, 60 / 440) * geo.height).toBeCloseTo(60 * geo.grow, 6);
      expect(bendY(bend, 330 / 440) * geo.height).toBeCloseTo(330 * geo.ky, 6);
      expect(bendY(bend, 380 / 440) * geo.height).toBeCloseTo(geo.height - 60 * geo.grow, 6);
      // Monotonic: nothing folds back.
      for (let y = 0; y < 1; y += 0.01) expect(bendY(bend, y + 0.01)).toBeGreaterThan(bendY(bend, y));
    }
  });

  it("cuts a rect at every bend row inside it", () => {
    const bend = plateBend(717);
    expect(cutRows(0.1, 0.9, bend)).toEqual([0.1, 60 / 440, 120 / 440, 330 / 440, 380 / 440, 0.9]);
    expect(cutRows(0.3, 0.4, bend)).toEqual([0.3, 0.4]);
  });

  it("loops light curves and keeps them deterministic", () => {
    const lights = [{ rect: [0, 0, 0.1, 0.1] as [number, number, number, number], colour: [1, 0.5, 0.1] as [number, number, number], style: "flicker", power: 0.85, halo: 1.2 },
      { rect: [0.5, 0.5, 0.1, 0.1] as [number, number, number, number], colour: [1, 1, 1] as [number, number, number], style: "lamp", power: 1, halo: 0 }];
    const a = lightCurves(lights), b = lightCurves(lights);
    expect(a).toEqual(b);
    for (const curve of [...a, crackCurve()]) {
      expect(curveAt(curve, 0)).toBeCloseTo(curveAt(curve, curve.duration), 9);
      for (let t = 0; t < 20; t += 0.37) expect(curveAt(curve, t)).toBeGreaterThanOrEqual(0);
    }
  });
});

describe("world reactions", () => {
  const fx = (id: number, event: ConstructorParameters<typeof ScheduledBoardFX>[1], delay = 0) => new ScheduledBoardFX(id, event, delay, 1, true, "arena");

  it("turns three departures into one wipe", () => {
    const leaving = [1, 2, 3].map((i) => fx(i, { type: "leftBattlefield", cardID: `c${i}`, playerID: "p", tint: "red" }, i * 0.1));
    expect(worldMoments(leaving, "me")).toEqual([{ at: 0.1, event: { kind: "wipe" } }]);
  });

  it("shakes the world for strikes, big spells and your own hits only", () => {
    const moments = worldMoments([
      fx(1, { type: "spellCast", stackID: "s", name: "Fireball", tint: "red", weight: "big" }),
      fx(2, { type: "spellCast", stackID: "a", name: "Ability", tint: "red", weight: "ability" }),
      fx(3, { type: "combatStrike", attackerID: "x", target: { player: "me" }, tint: "red", firstStrike: false }, 0.5),
      fx(4, { type: "lifeChanged", playerID: "me", delta: -6 }, 0.8),
      fx(5, { type: "lifeChanged", playerID: "them", delta: -6 }, 0.8),
    ], "me");
    expect(moments.map((m) => m.event)).toEqual([{ kind: "spell", big: true }, { kind: "strike" }, { kind: "hit", big: true }]);
  });
});

describe("the opponent's action strip", () => {
  it("shortens the engine's lines and drops the ones that repeat", async () => {
    const { stripText } = await import("../src/ui/arena/Moments");
    expect(stripText("AI 1 casts Mana Vault from hand")).toBe("AI 1 casts Mana Vault");
    expect(stripText("AI 1 puts Mana Vault from stack onto the Battlefield")).toBeUndefined();
    expect(stripText("Attacker: Kinnan, Bonder Prodigy (2/2) unblocked")).toBeUndefined();
    expect(stripText("AI 1 activates: search your library for a Forest or Island card, put it onto the battlefield, then shuffle. from Misty Rainforest")).toBe("AI 1 activates Misty Rainforest");
    expect(stripText("Kinnan, Bonder Prodigy did 2 combat damage to Player during the game.")).toBe("Kinnan, Bonder Prodigy did 2 combat damage to you");
  });
});
