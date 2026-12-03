/**
 * The board's three.js effects, above the cards (the web's own layer; iOS has the 2D painter only). Every effect is drawn
 * from its scheduled times (core/boardEvents.ts), the same clock the card flights and the 2D painter keep, so nothing here
 * keeps state between frames: a frame asks each active effect what it looks like at that instant and draws it.
 *
 * Choreography follows the game-VFX rule of anticipation → impact → aftermath:
 * - a spell gathers light into the stack card, a sigil opens under it, then it flashes with a shockwave and motes rise;
 *   big spells add turning rays, a commander's are gold;
 * - a strike trails sparks to its target, then hits with a flash, a shockwave and a spray of sparks;
 * - a card burning away throws embers and smoke; an exiled one rises in a cold pillar;
 * - a commander lands in a pillar of gold light with a ring across the table;
 * - damage spits sparks, a life loss shatters red shards from the medallion, a gain lifts green motes, counters swirl.
 *
 * One draw call: instanced quads, each a shape in the fragment shader. Light only adds (alpha 0); smoke is ordinary alpha.
 * Two canvases share the work: `under` (sigils, glows and rays) lies beneath the spell card and your hand, so the card
 * stands in its light; `over` (impacts, sparks, embers, shockwaves) is above everything. Each draws only while needed.
 */
import { type ActiveBoardFX, BoardFXScheduler, type BoardFXTint } from "../../../core/boardEvents";
import { Shape, SpriteBatch } from "./SpriteBatch";

interface Point { x: number; y: number }
interface Box { x: number; y: number; w: number; h: number }
export interface VfxResolver {
  rect(id: string): Box | undefined;
  player(id: string): Point;
  stack: Point;
  viewerID?: string;
}

const WIDTH = 956;
const CAPACITY = 2400;
const TINTS: Record<BoardFXTint, [number, number, number]> = {
  white: [1, 0.95, 0.78], blue: [0.36, 0.66, 1], black: [0.72, 0.48, 0.95], red: [1, 0.42, 0.22], green: [0.42, 0.9, 0.45],
  multicolor: [1, 0.8, 0.32], colorless: [0.82, 0.84, 0.9],
};
const GOLD: [number, number, number] = [1, 0.8, 0.36];
const HOT: [number, number, number] = [1, 0.86, 0.6];
const RED: [number, number, number] = [1, 0.25, 0.18];
const CYAN: [number, number, number] = [0.72, 0.9, 1];

const hash = (n: number) => { const s = Math.sin(n * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s); };
const clamp01 = (t: number) => Math.min(1, Math.max(0, t));
const easeOut = (t: number) => 1 - Math.pow(1 - clamp01(t), 3);
const easeIn = (t: number) => Math.pow(clamp01(t), 2.2);
const easeOutBack = (t: number) => { const c = 1.7, x = clamp01(t) - 1; return 1 + (c + 1) * x * x * x + c * x * x; };
/** 0 → 1 → 0 over [start, end] with soft edges `fade` long. */
const window01 = (t: number, start: number, end: number, fade: number) =>
  t < start || t > end ? 0 : Math.min(1, (t - start) / Math.max(1e-3, fade), (end - t) / Math.max(1e-3, fade));

export class BoardVfx {
  private readonly batch: SpriteBatch;
  private active: ActiveBoardFX[] = [];
  /** Effects played by hand (development checks), kept apart from the board's own list. */
  private extra: ActiveBoardFX[] = [];
  private resolver?: VfxResolver;
  private running = false;

  /** Which part of each effect this canvas draws; `drawing` is the part the effect code is emitting right now. */
  private drawing: "under" | "over" = "over";

  constructor(readonly canvas: HTMLCanvasElement, private readonly clock: () => number, readonly layer: "under" | "over") {
    this.batch = new SpriteBatch(canvas, CAPACITY);
  }

  setSize(height: number, cssWidth: number) {
    const dpr = Math.min(2, window.devicePixelRatio || 1);
    const width = Math.round(Math.max(320, Math.min(1600, cssWidth * dpr)));
    this.batch.setView(WIDTH, height, width, width * (height / WIDTH));
  }

  /** The effects now on the board, and where their cards and players are. */
  update(active: ActiveBoardFX[], resolver: VfxResolver) {
    this.active = active;
    this.resolver = resolver;
    if (!this.running && this.busy(this.clock())) { this.running = true; this.batch.loop(this.frame); }
  }

  /** Plays effects outside the board's list (development checks). */
  inject(list: ActiveBoardFX[], resolver: VfxResolver) {
    this.extra = list;
    this.update(this.active, resolver);
  }

  private busy(now: number) { return [...this.active, ...this.extra].some((fx) => now < fx.start + fx.scheduled.end + 1.6); }

  private frame = () => {
    const now = this.clock();
    this.batch.begin();
    for (const fx of [...this.active, ...this.extra]) {
      const e = now - fx.start - fx.scheduled.delay;
      // Aftermath (embers, smoke, motes) may run up to 1.6 s past an effect's scheduled end.
      if (e < -0.05 || e > fx.scheduled.duration + 1.6) continue;
      try { this.draw(fx, e); } catch { /* an effect that cannot be drawn is skipped; effects never stop the game */ }
    }
    this.batch.render();
    if (!this.busy(now) && this.batch.count === 0) { this.running = false; this.batch.loop(null); this.batch.clear(); }
  };

  private emit(shape: Shape, x: number, y: number, w: number, h: number, rot: number, c: [number, number, number], alpha: number, param = 0) {
    if (this.drawing === this.layer) this.batch.emit(shape, x, y, w, h, rot, c, alpha, param);
  }

  /** Emits `run`'s shapes on the under-card canvas. */
  private under(run: () => void) {
    const previous = this.drawing;
    this.drawing = "under";
    try { run(); } finally { this.drawing = previous; }
  }

  private centre(id: string): Point | undefined {
    const box = this.resolver?.rect(id);
    return box ? { x: box.x + box.w / 2, y: box.y + box.h / 2 } : undefined;
  }

  private draw(fx: ActiveBoardFX, e: number) {
    const s = fx.scheduled, event = s.event, seed = s.id * 97.13, D = s.duration;
    const resolver = this.resolver!;
    switch (event.type) {
      case "spellCast": this.spell(resolver.stack, e, D, TINTS[event.tint], event.weight, seed); break;
      case "combatStrike": {
        const from = this.centre(event.attackerID);
        const to = "card" in event.target ? this.centre(event.target.card) : resolver.player(event.target.player);
        if (from && to) this.strike(from, to, e, D * BoardFXScheduler.strikeImpactFraction, TINTS[event.tint], seed);
        break;
      }
      case "leftBattlefield": {
        const box = resolver.rect(event.cardID);
        if (box) this.depart(box, e, event.to, TINTS[event.tint], seed);
        break;
      }
      case "enteredBattlefield": {
        const at = this.centre(event.cardID);
        const land = s.landing - s.delay;
        if (at && event.entrance === "commander") this.commander(at, e - land, seed);
        else if (at && event.entrance === "showcase") this.sparkle(at, e - land, TINTS[event.tint], 16, seed);
        break;
      }
      case "damageMarked": { const at = this.centre(event.cardID); if (at) this.sparks(at, e, HOT, 10 + Math.min(10, event.amount * 2), 320, seed); break; }
      case "lifeChanged": {
        const at = resolver.player(event.playerID);
        if (event.delta < 0) this.shatter(at, e, Math.min(26, 8 + -event.delta * 2), seed);
        else if (event.delta > 0) this.motes(at, e, [0.55, 1, 0.6], 18, seed);
        break;
      }
      case "countersChanged": {
        const at = this.centre(event.cardID);
        if (at && event.delta > 0) this.motes(at, e, event.kind === "minusOne" ? [0.78, 0.5, 1] : [0.45, 1, 0.55], 10, seed);
        break;
      }
      default: break;
    }
  }

  /** A spell: light gathers into the stack card, a sigil opens, a flash and a shockwave, then motes rise until it resolves. */
  private spell(at: Point, e: number, D: number, tint: [number, number, number], weight: string, seed: number) {
    const ability = weight === "ability", big = weight === "big" || weight === "commander";
    const colour = weight === "commander" ? GOLD : tint;
    const climax = ability ? 0.12 : 0.42;
    const radius = ability ? 70 : big ? 160 : 125;
    this.under(() => this.spellLight(at, e, D, colour, ability, big, climax, radius, seed));
    const after = e - climax;
    if (ability) {
      this.emit(Shape.Ring, at.x, at.y, 40 + 120 * easeOut(after / 0.45), 40 + 120 * easeOut(after / 0.45), 0, colour, 0.8 * window01(after, 0, 0.45, 0.2), 0.08);
      return;
    }
    const wave = easeOut(after / 0.7);
    this.emit(Shape.Ring, at.x, at.y, 40 + radius * 2.4 * wave, (40 + radius * 2.4 * wave) * 0.78, 0, colour, 0.9 * window01(after, 0, 0.7, 0.3), 0.06);
  }

  /** The part of a spell that lies under its card: gathering motes, the sigil, its glow and flash, rays, rising motes. */
  private spellLight(at: Point, e: number, D: number, colour: [number, number, number], ability: boolean, big: boolean, climax: number, radius: number, seed: number) {
    // Anticipation: motes spiral in.
    const motes = ability ? 10 : big ? 42 : 28;
    for (let i = 0; i < motes; i++) {
      const start = hash(seed + i) * climax * 0.6;
      const p = clamp01((e - start) / Math.max(0.05, climax - start));
      if (p <= 0 || p >= 1) continue;
      const angle = hash(seed + i * 3.1) * Math.PI * 2 + p * 2.4;
      const dist = (1 - easeIn(p)) * (radius * 1.8 + hash(seed + i * 7.7) * 120);
      this.emit(Shape.Glow, at.x + Math.cos(angle) * dist, at.y + Math.sin(angle) * dist * 0.8, 9, 9, 0, colour, 0.9 * Math.min(1, p * 4));
    }
    if (ability) {
      this.emit(Shape.Glow, at.x, at.y, 90, 90, 0, colour, 0.75 * window01(e, climax, climax + 0.45, 0.12));
      return;
    }
    // The sigil under the card, opening with a little overshoot, turning, fading before the spell resolves.
    const open = easeOutBack((e - climax * 0.4) / 0.5);
    const sigilAlpha = window01(e, climax * 0.4, D - 0.1, 0.35);
    this.emit(Shape.Sigil, at.x, at.y, radius * open, radius * open * 0.82, e * 0.45, colour, 0.72 * sigilAlpha);
    this.emit(Shape.Sigil, at.x, at.y, radius * 0.62 * open, radius * 0.62 * open * 0.82, -e * 0.8 + 1, colour, 0.48 * sigilAlpha);
    this.emit(Shape.Glow, at.x, at.y, radius * 1.6, radius * 1.3, 0, colour, 0.28 * sigilAlpha);
    // Climax: a flash behind the card.
    const after = e - climax;
    // Bloom lifts it further: kept under full strength so the card stays readable through it (2026-12-01, a recorded game).
    this.emit(Shape.Glow, at.x, at.y, radius * 2, radius * 2, 0, colour, 0.6 * window01(after, 0, 0.38, 0.06));
    this.emit(Shape.Glow, at.x, at.y, radius * 0.8, radius * 0.8, 0, [1, 1, 1], 0.42 * window01(after, 0, 0.2, 0.04));
    // Big spells: rays turning behind the card.
    if (big) {
      const rays = 12;
      const alpha = 0.32 * window01(e, climax, D - 0.15, 0.35);
      for (let i = 0; i < rays; i++) {
        const angle = (i / rays) * Math.PI * 2 + e * 0.18;
        const length = radius * (2.4 + 0.8 * hash(seed + i));
        this.emit(Shape.Ray, at.x + Math.cos(angle) * length / 2, at.y + Math.sin(angle) * length / 2, length / 2, 14 + 10 * hash(seed + i * 2), angle, colour, alpha);
      }
    }
    // Sustain: motes rise around the card.
    for (let i = 0; i < (big ? 30 : 18); i++) {
      const cycle = 1.4, offset = hash(seed + i * 5.3) * cycle;
      const local = after - offset;
      if (local < 0 || e > D) continue;
      const p = (local % cycle) / cycle;
      const x = at.x + (hash(seed + i * 9.1) - 0.5) * radius * 1.9 + Math.sin(p * 6 + i) * 6;
      const y = at.y + radius * 0.5 - p * radius * 1.6;
      this.emit(Shape.Glow, x, y, 6, 6, 0, colour, 0.8 * Math.sin(p * Math.PI) * window01(e, climax, D, 0.3));
    }
  }

  /** A strike: sparks trail the attacker, then the hit — flash, shockwave, a spray of sparks. */
  private strike(from: Point, to: Point, e: number, impact: number, tint: [number, number, number], seed: number) {
    const colour: [number, number, number] = [(tint[0] + HOT[0]) / 2, (tint[1] + HOT[1]) / 2, (tint[2] + HOT[2]) / 2];
    if (e < impact) {
      const p = easeIn(e / impact);
      for (let i = 0; i < 8; i++) {
        const lag = clamp01(p - i * 0.035);
        const x = from.x + (to.x - from.x) * lag, y = from.y + (to.y - from.y) * lag;
        this.emit(Shape.Glow, x + (hash(seed + i) - 0.5) * 18, y + (hash(seed + i * 2) - 0.5) * 18, 10 - i * 0.8, 10 - i * 0.8, 0, colour, 0.7 * p * (1 - i / 9));
      }
      return;
    }
    const after = e - impact;
    this.emit(Shape.Glow, to.x, to.y, 150, 150, 0, colour, 0.95 * window01(after, 0, 0.32, 0.03));
    this.emit(Shape.Glow, to.x, to.y, 60, 60, 0, [1, 1, 1], 0.9 * window01(after, 0, 0.14, 0.02));
    const wave = easeOut(after / 0.45);
    this.emit(Shape.Ring, to.x, to.y, 20 + 150 * wave, 20 + 150 * wave, 0, colour, 0.85 * window01(after, 0, 0.45, 0.25), 0.1);
    this.sparks(to, after, colour, 22, 520, seed, Math.atan2(to.y - from.y, to.x - from.x));
  }

  /** Sparks thrown out from a point, falling, each a streak along its flight. `bias` leans them along a direction. */
  private sparks(at: Point, e: number, colour: [number, number, number], count: number, speed: number, seed: number, bias?: number) {
    const life = 0.55;
    if (e < 0 || e > life) return;
    for (let i = 0; i < count; i++) {
      const spread = bias === undefined ? Math.PI * 2 : 2.2;
      const angle = (bias ?? 0) + (hash(seed + i * 1.7) - 0.5) * spread;
      const v = speed * (0.35 + 0.65 * hash(seed + i * 4.3));
      const vx = Math.cos(angle) * v, vy = Math.sin(angle) * v;
      const x = at.x + vx * e, y = at.y + vy * e + 0.5 * 900 * e * e;
      const dir = Math.atan2(vy + 900 * e, vx);
      const fade = 1 - e / life;
      this.emit(Shape.Streak, x, y, 7 + v * 0.03, 1.6, dir, colour, fade);
    }
  }

  /** A card leaving: embers and smoke where it burns; an exiled card rises in a cold pillar; a bounced card glints. */
  private depart(box: Box, e: number, to: string | undefined, tint: [number, number, number], seed: number) {
    const c = { x: box.x + box.w / 2, y: box.y + box.h / 2 };
    if (to === "exile") {
      const alpha = window01(e, 0, 1.1, 0.25);
      this.emit(Shape.Ray, c.x, c.y - 140, 150, box.w * 0.55, -Math.PI / 2, CYAN, 0.5 * alpha);
      this.emit(Shape.Glow, c.x, c.y, box.w * 1.1, box.h * 0.9, 0, CYAN, 0.5 * alpha);
      this.motes(c, e, CYAN, 18, seed, box.w * 0.5);
      return;
    }
    if (to === "hand" || to === "library") { this.sparkle(c, e, tint, 10, seed); return; }
    // Graveyard (or unknown): embers rise from the burning edge, smoke curls up.
    for (let i = 0; i < 34; i++) {
      const born = hash(seed + i) * 0.7;
      const local = e - born;
      if (local < 0 || local > 1.3) continue;
      const x = box.x + hash(seed + i * 3.3) * box.w + Math.sin(local * 5 + i) * 8;
      const y = box.y + box.h * (1 - Math.min(1, born / 0.7)) - local * (60 + 70 * hash(seed + i * 5.1));
      const alpha = Math.sin(clamp01(local / 1.3) * Math.PI);
      this.emit(Shape.Glow, x, y, 5 + 3 * hash(seed + i), 5 + 3 * hash(seed + i), 0, [1, 0.5 + 0.25 * hash(seed + i * 2), 0.15], alpha);
    }
    for (let i = 0; i < 6; i++) {
      const born = 0.15 + i * 0.12, local = e - born;
      if (local < 0 || local > 1.4) continue;
      const grow = 0.5 + local * 0.9;
      this.emit(Shape.Smoke, c.x + (hash(seed + i) - 0.5) * box.w * 0.8, c.y - local * 55, box.w * 0.55 * grow, box.w * 0.5 * grow, hash(seed + i * 2) * 6,
        [0.09, 0.07, 0.06], 0.55 * Math.sin(clamp01(local / 1.4) * Math.PI), i * 0.37);
    }
    this.emit(Shape.Glow, c.x, box.y + box.h, box.w * 1.2, 40, 0, [1, 0.45, 0.12], 0.5 * window01(e, 0, 0.9, 0.2));
  }

  /** A commander lands: a pillar of gold light, a ring across the table, rays and a burst of motes. */
  private commander(at: Point, e: number, seed: number) {
    if (e < -0.35 || e > 1.8) return;
    const pillar = window01(e, -0.35, 0.9, 0.3);
    this.under(() => {
      this.emit(Shape.Ray, at.x, at.y - 260, 300, 70, -Math.PI / 2, GOLD, 0.7 * pillar);
      this.emit(Shape.Glow, at.x, at.y, 170, 120, 0, GOLD, 0.8 * pillar);
      for (let i = 0; i < 14 && e >= 0; i++) {
        const angle = (i / 14) * Math.PI * 2 + e * 0.3;
        const length = 240 + 120 * hash(seed + i);
        this.emit(Shape.Ray, at.x + Math.cos(angle) * length / 2, at.y + Math.sin(angle) * length / 2, length / 2, 16, angle, GOLD, 0.35 * window01(e, 0, 1.6, 0.4));
      }
    });
    if (e < 0) return;
    const wave = easeOut(e / 0.9);
    this.emit(Shape.Ring, at.x, at.y, 40 + 420 * wave, (40 + 420 * wave) * 0.6, 0, GOLD, 0.9 * window01(e, 0, 0.9, 0.5), 0.05);
    this.emit(Shape.Glow, at.x, at.y, 260, 260, 0, [1, 1, 1], 0.6 * window01(e, 0, 0.25, 0.04));
    this.sparkle(at, e, GOLD, 30, seed);
  }

  /** A burst of motes from a point, slowing as they spread. */
  private sparkle(at: Point, e: number, colour: [number, number, number], count: number, seed: number) {
    const life = 0.9;
    if (e < 0 || e > life) return;
    for (let i = 0; i < count; i++) {
      const angle = hash(seed + i * 2.9) * Math.PI * 2;
      const dist = easeOut(e / life) * (50 + 90 * hash(seed + i * 6.1));
      this.emit(Shape.Glow, at.x + Math.cos(angle) * dist, at.y + Math.sin(angle) * dist, 6, 6, 0, colour, 1 - e / life);
    }
  }

  /** Motes rising and turning about a point (life gain, counters, exile). */
  private motes(at: Point, e: number, colour: [number, number, number], count: number, seed: number, spread = 40) {
    const life = 1.2;
    for (let i = 0; i < count; i++) {
      const born = hash(seed + i) * 0.4, local = e - born;
      if (local < 0 || local > life) continue;
      const p = local / life;
      const angle = hash(seed + i * 3.7) * Math.PI * 2 + p * 3;
      this.emit(Shape.Glow, at.x + Math.cos(angle) * spread * (0.4 + 0.6 * hash(seed + i * 2)), at.y + 10 - p * 90, 7, 7, 0, colour, Math.sin(p * Math.PI));
    }
  }

  /** Life lost: red shards burst from the medallion and fall, with a hot flash. */
  private shatter(at: Point, e: number, count: number, seed: number) {
    const life = 0.8;
    if (e < 0 || e > life) return;
    this.emit(Shape.Glow, at.x, at.y, 110, 110, 0, RED, 0.8 * window01(e, 0, 0.3, 0.03));
    for (let i = 0; i < count; i++) {
      const angle = hash(seed + i * 1.3) * Math.PI * 2;
      const v = 160 + 260 * hash(seed + i * 8.1);
      const x = at.x + Math.cos(angle) * v * e, y = at.y + Math.sin(angle) * v * e + 420 * e * e;
      this.emit(Shape.Shard, x, y, 9, 4, angle + e * 9 * (hash(seed + i) - 0.5), RED, 1 - e / life);
    }
  }

  dispose() { this.batch.dispose(); }
}
