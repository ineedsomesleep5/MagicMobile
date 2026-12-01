/**
 * A living table world's motion (docs/ARENA_WORLDS.md "Motion"), as iOS reads it in ArenaWorldLife.swift: the landscape
 * scene of `Resources/arena-worlds.json`, copied to `/generated/worlds/` by scripts/prepare_data.py with each world's flow
 * mask and light glow map. Rects are fractions of the 956 x 440 plate, y down. Everything here is pure, so it is tested.
 */
import type { ArenaTable } from "../tables";

export type FlowKind = "lava" | "water" | "fall" | "sway" | "haze" | "mist" | "wind";
export type Rect = [number, number, number, number];

export interface Flow { kind: FlowKind; rect: Rect; dir: [number, number]; speed: number; strength: number; seed: number }
export interface Light { rect: Rect; colour: [number, number, number]; style: string; power: number; halo: number }
export interface Emitter { kind: string; rect: Rect; rate: number }
export interface Drifter { kind: string; every?: number; opacity?: number }
export interface WorldScene { flows: Flow[]; lights: Light[]; particles: Emitter[]; drifters: Drifter[]; cracks: boolean; hotspots: Rect[] }

/** The shader's kinds, in ArenaWorldFlow.metal's order. */
export const FLOW_KINDS: Record<FlowKind, number> = { lava: 0, water: 1, fall: 2, sway: 3, haze: 4, mist: 5, wind: 6 };

/** ArenaWorldLife.tint: what light a flow adds, per world. */
export function flowTint(kind: FlowKind, table: ArenaTable): [number, number, number] {
  if (kind === "fall") return table === "volcano" ? [1, 0.72, 0.22] : [0.95, 0.99, 1];
  if (kind === "water") return [0.85, 0.97, 1];
  if (kind === "mist") return table === "volcano" ? [0.09, 0.07, 0.07] : table === "halloween" ? [0.42, 0.36, 0.62] : [0.86, 0.84, 0.9];
  return [1, 1, 1];
}

/** ArenaWorldSprites.tone: the colour the world's edge glows when the game hits hard. */
export function worldTone(table: ArenaTable): [number, number, number] {
  switch (table) {
    case "volcano": return [1, 0.34, 0.08];
    case "halloween": return [0.55, 0.3, 0.9];
    case "utopia": return [1, 0.86, 0.5];
    case "walnut": return [1, 0.72, 0.42];
    default: return [0.6, 0.7, 1];
  }
}

/** ArenaWorldRandom: SplitMix64, so lights flicker in the same pattern as on the phones. */
export class WorldRandom {
  private state: bigint;
  constructor(seed: number) { this.state = BigInt(seed); }
  next(): number {
    const mask = (1n << 64n) - 1n;
    this.state = (this.state + 0x9e3779b97f4a7c15n) & mask;
    let z = this.state;
    z = ((z ^ (z >> 30n)) * 0xbf58476d1ce4e5b9n) & mask;
    z = ((z ^ (z >> 27n)) * 0x94d049bb133111ebn) & mask;
    return Number((z ^ (z >> 31n)) >> 11n) / 2 ** 53;
  }
}

/** One light's loop: opacity keyframes spread evenly over `duration`, started `offset` of the way in (ArenaWorldLife.curve). */
export interface LightCurve { values: number[]; duration: number; offset: number }

export function lightCurve(style: string, random: WorldRandom, power: number): Omit<LightCurve, "offset"> {
  switch (style) {
    case "breathe": {
      const steps = 14, phase = random.next() * 6.28;
      return { values: Array.from({ length: steps }, (_, i) => 0.42 * power * (1 + Math.sin((i / steps) * 6.283 + phase))), duration: 5 + random.next() * 4 };
    }
    case "blink": return { values: [1, 1, 0.1, 0.05, 0.05, 0.05].map((v) => v * power), duration: 2.4 };
    case "lamp": {
      // An old bulb: a slow hum, with a stutter now and then.
      const values = Array.from({ length: 30 }, (_, i) => 0.5 * power * (1 + 0.28 * Math.sin(i * 0.9) + 0.12 * random.next()));
      for (let n = 0; n < 2; n++) {
        const at = Math.floor(random.next() * 24);
        values[at] = 0.04; values[at + 1] = 0.85 * power; values[at + 2] = 0.12; values[at + 3] = 0.72 * power;
      }
      return { values, duration: 9 + random.next() * 4 };
    }
    default: {
      // A flame: restless, with a dip now and then.
      const values = Array.from({ length: 36 }, () => {
        const wobble = 0.35 + random.next() * 0.65;
        return (random.next() < 0.1 ? wobble * 0.3 : wobble) * power;
      });
      return { values, duration: 4.5 + random.next() * 2.5 };
    }
  }
}

/** Every light's curve, in the spec's order, seeded as iOS seeds them (ArenaWorldLife.addLights). */
export function lightCurves(lights: Light[]): LightCurve[] {
  const random = new WorldRandom(41);
  return lights.map((light) => {
    const curve = lightCurve(light.style, random, light.power);
    return { ...curve, offset: random.next() };
  });
}

/** The cracks' slow breath (ArenaWorldLife.addCracks). */
export function crackCurve(): LightCurve {
  const random = new WorldRandom(7);
  return { values: Array.from({ length: 12 }, (_, i) => 0.32 + 0.3 * Math.sin((i / 12) * 6.283) * (0.7 + random.next() * 0.3)), duration: 7.5, offset: 0 };
}

/** A looping curve's value at `t` seconds: linear between keyframes, wrapping back to the first (CAKeyframeAnimation). */
export function curveAt(curve: LightCurve, t: number): number {
  const n = curve.values.length;
  const phase = ((t / curve.duration + curve.offset) % 1 + 1) % 1;
  const at = phase * n;
  const i = Math.floor(at) % n;
  const next = (i + 1) % n;
  const f = at - Math.floor(at);
  return curve.values[i] * (1 - f) + curve.values[next] * f;
}

/**
 * How the 440-point plate bends onto a board `height` points tall, as layout.ts places things and
 * scripts/world_plates.py bends the still plates: (plate row, board row) pairs, both as fractions. The opponent's band
 * follows `grow` from the top, yours from the bottom, and the card rows stretch with `ky` between them.
 */
export function plateBend(height: number): [number, number][] {
  const ky = height / 440;
  const grow = Math.min(1.35, 1 + (ky - 1) * 0.7);
  const rows: [number, number][] = [[0, 0], [60, 60 * grow], [120, 120 * ky], [330, 330 * ky], [380, height - 60 * grow], [440, height]];
  return rows.map(([plate, board]) => [plate / 440, board / height]);
}

/** Where a plate row (fraction) lands on the board (fraction): piecewise linear through `bend`. */
export function bendY(bend: [number, number][], y: number): number {
  for (let i = 1; i < bend.length; i++) {
    const [p0, b0] = bend[i - 1], [p1, b1] = bend[i];
    if (y <= p1 || i === bend.length - 1) return b0 + ((y - p0) / Math.max(1e-6, p1 - p0)) * (b1 - b0);
  }
  return y;
}

/** The plate rows a rect must be cut at, so a piecewise-linear bend stays exact across it. */
export function cutRows(top: number, bottom: number, bend: [number, number][]): number[] {
  return [top, ...bend.map(([p]) => p).filter((p) => p > top + 1e-6 && p < bottom - 1e-6), bottom];
}

/** The world reactions iOS plays (ArenaWorldEvent). */
export type WorldEvent =
  | { kind: "strike" } | { kind: "hit"; big: boolean } | { kind: "spell"; big: boolean } | { kind: "death" } | { kind: "wipe" }
  | { kind: "poke"; x: number; y: number };
