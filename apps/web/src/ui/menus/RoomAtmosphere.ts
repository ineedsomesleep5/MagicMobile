/**
 * The air of the tavern room behind the menus, in three.js (RoomBackdrop.tsx draws the room; this draws its light): shafts
 * falling from the lanterns, candle and hearth glows with hot cores that flicker, sparks streaming up from the hearth, dust
 * motes drifting through the light at three depths (the near ones large and out of focus) and a warm haze along the floor.
 * Everything rides the room's parallax by depth. Screen pixels; one draw call (SpriteBatch). It replaces the 2D canvas when
 * WebGL 2 is there.
 */
import { type RGB, Shape, SpriteBatch } from "../arena/world/SpriteBatch";

export interface RoomLight { x: number; y: number; layer: "back" | "mid" | "front"; kind: string; radius: number }
export interface RoomShot { width: number; height: number; lights: RoomLight[] }

const DEPTH = { back: 0.3, mid: 0.65, front: 1 };
const OVERSCAN = 1.08;
const WARM: RGB = [1, 0.62, 0.3];
const HEARTH: RGB = [1, 0.45, 0.14];
const SHAFT: RGB = [1, 0.74, 0.45];
const DUST: RGB = [1, 0.86, 0.66];

const hash = (n: number) => { const s = Math.sin(n * 127.1 + 311.7) * 43758.5453; return s - Math.floor(s); };

export class RoomAtmosphere {
  private readonly batch: SpriteBatch;
  constructor(readonly canvas: HTMLCanvasElement) { this.batch = new SpriteBatch(canvas, 600); }

  /** One frame: `t` seconds, the room's parallax offset in pixels (scaled by each layer's depth). */
  draw(width: number, height: number, shot: RoomShot | undefined, t: number, offset: { x: number; y: number }) {
    const ratio = Math.min(2, window.devicePixelRatio || 1);
    this.batch.setView(width, height, width * ratio, height * ratio);
    this.batch.begin();
    const b = this.batch;
    const lights: { x: number; y: number; r: number; kind: string; flicker: number }[] = [];
    if (shot) {
      const scale = Math.max((width * OVERSCAN) / shot.width, (height * OVERSCAN) / shot.height);
      const drawnWidth = shot.width * scale, drawnHeight = shot.height * scale;
      shot.lights.forEach((light, index) => {
        const depth = DEPTH[light.layer] ?? 0.3;
        const x = (width - drawnWidth) / 2 + light.x * drawnWidth + offset.x * depth;
        const y = (height - drawnHeight) / 2 + light.y * drawnHeight + offset.y * depth;
        const seed = index * 1.618;
        const flicker = 0.8 + 0.12 * Math.sin(t * (7.1 + seed) + seed) + 0.08 * Math.sin(t * (13.3 + seed * 0.7));
        const r = light.radius * scale * shot.height;
        lights.push({ x, y, r, kind: light.kind, flicker });
      });
    }
    // Haze along the floor, warm where the hearth lights it.
    for (let i = 0; i < 4; i++) {
      const x = width * (0.1 + 0.27 * i) + Math.sin(t * 0.05 + i) * 40;
      b.emit(Shape.Smoke, x + offset.x * 0.8, height * 0.9 + offset.y * 0.8, width * 0.32, height * 0.16, t * 0.02 + i, [0.42, 0.26, 0.15], 0.16, i * 0.61);
    }
    // Light shafts from the lanterns, then every flame's glow.
    for (const light of lights) {
      if (light.kind === "lantern") {
        const length = height * 0.62;
        b.emit(Shape.Shaft, light.x, light.y + length / 2, light.r * 2.8, length / 2, 0, SHAFT, 0.15 * light.flicker, t * 0.04);
      }
    }
    for (const light of lights) {
      const hearth = light.kind === "hearth";
      const radius = Math.max(10, light.r * (hearth ? 1.3 : 1.7)) * (0.94 + 0.06 * light.flicker);
      b.emit(Shape.Glow, light.x, light.y, radius, radius * (hearth ? 0.75 : 1), 0, hearth ? HEARTH : WARM, (hearth ? 0.5 : 0.42) * light.flicker);
      b.emit(Shape.Glow, light.x, light.y, radius * 0.22, radius * 0.22, 0, [1, 0.9, 0.7], 0.55 * light.flicker);
    }
    // Sparks streaming up from the hearth.
    const hearth = lights.find((l) => l.kind === "hearth");
    if (hearth) {
      for (let i = 0; i < 34; i++) {
        const life = ((t * (0.18 + 0.2 * hash(i)) + hash(i * 3.1)) % 1);
        const x = hearth.x + (hash(i * 7.3) - 0.5) * hearth.r * 1.6 + Math.sin(t * (1.2 + hash(i)) + i) * 14 * life;
        const y = hearth.y - life * height * (0.35 + 0.3 * hash(i * 5.7));
        const alpha = Math.sin(Math.PI * life) * (0.55 + 0.45 * Math.sin(t * 6 + i));
        b.emit(i % 3 === 0 ? Shape.Streak : Shape.Glow, x, y, i % 3 === 0 ? 5 : 2.6, i % 3 === 0 ? 1.1 : 2.6, -Math.PI / 2, HEARTH, alpha);
      }
    }
    // Dust drifting through the light: far motes small and sharp, near ones large and soft; brighter inside a light's reach.
    for (let i = 0; i < 70; i++) {
      const depth = hash(i * 2.17);
      const speed = 0.006 + 0.01 * hash(i * 4.4);
      const x = (((hash(i * 9.1) + t * speed * (hash(i) - 0.5)) % 1) + 1) % 1 * width + Math.sin(t * 0.3 + i) * 18 + offset.x * (0.3 + depth);
      const y = (((hash(i * 6.3) - t * speed * 0.5) % 1) + 1) % 1 * height + Math.cos(t * 0.25 + i * 1.3) * 12 + offset.y * (0.3 + depth);
      let lit = 0.25;
      for (const light of lights) {
        const reach = light.kind === "lantern" ? light.r * 3 : light.r * 2.2;
        const inShaft = light.kind === "lantern" && y > light.y && Math.abs(x - light.x) < light.r * 2.8 * ((y - light.y) / (height * 1.24) + 0.12);
        lit = Math.max(lit, inShaft ? 0.9 : Math.max(0, 1 - Math.hypot(x - light.x, y - light.y) / reach));
      }
      const size = 1.2 + 11 * depth * depth;
      b.emit(Shape.Mote, x, y, size, size, 0, DUST, (0.08 + 0.3 * lit) * (1 - depth * 0.45) * (0.75 + 0.25 * Math.sin(t * 1.3 + i)), depth);
    }
    b.render();
  }

  dispose() { this.batch.dispose(); }
}
