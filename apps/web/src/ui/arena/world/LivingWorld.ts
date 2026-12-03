/**
 * A living table world on the web board, in three.js (iOS ArenaWorldLife.swift is the reference; the web aims past it).
 * One WebGL canvas under the cards draws the plate and everything that moves on it: flow patches that move the paint
 * itself (lava, water, falls, sway, haze, mist, wind), painted lights on their flicker curves with soft halos, the volcano's
 * breathing cracks, particles (embers, dust, leaves, petals), drifting cloud shadows and birds, the edge glow when the game
 * hits hard and the dark edge when your life runs low. Taps on a lit corner stir it.
 *
 * It draws only what the board shows: 30 frames a second while the table is alive, 6 while it rests (flows stop, nothing new
 * is born, lights keep breathing), nothing while the page is hidden. A slow machine drops resolution before frames.
 */
import * as THREE from "three";
import { EffectComposer } from "three/addons/postprocessing/EffectComposer.js";
import { OutputPass } from "three/addons/postprocessing/OutputPass.js";
import { RenderPass } from "three/addons/postprocessing/RenderPass.js";
import { UnrealBloomPass } from "three/addons/postprocessing/UnrealBloomPass.js";
import type { ArenaTable } from "../tables";
import {
  BOARD_VERTEX, DRIFTER_FRAGMENT, EDGE_FRAGMENT, EXTEND_FRAGMENT, FLOW_FRAGMENT, GLOW_FRAGMENT, HALO_FRAGMENT, LIGHT_VERTEX, PARTICLE_FRAGMENT,
  PARTICLE_VERTEX, PLATE_FRAGMENT, PLATE_VERTEX,
} from "./shaders";
import {
  bendY, crackCurve, curveAt, cutRows, type Emitter, FLOW_KINDS, flowTint, type LightCurve, lightCurves, plateBend, type Rect,
  type WorldEvent, WorldRandom, type WorldScene, worldTone,
} from "./worldSpec";

/** Every table, the walnut included: it has no painted motion, but its room continues past the board and dust drifts. */
export type WorldTable = ArenaTable;
const WALNUT: WorldScene = { flows: [], lights: [], particles: [{ kind: "dust", rect: [0, 0, 1, 1], rate: 1.2 }], drifters: [], cracks: false, hotspots: [] };
/** `full` moves everything; `light` keeps only the lights breathing (Board Effects: Reduced). */
export type WorldMode = "full" | "light";

const PLATE_W = 956;
const IDLE_AFTER = 20;            // seconds without a touch or a new snapshot before the world rests
const FPS = { live: 30, rest: 6, light: 12 };
const MAX_LIGHTS = 48;
/** Bloom per table (strength, radius, threshold on the plate's own values): the threshold sits above each painting's brightest
 * ground, so only lava, lamps, embers and effects glow. */
/** The light each table spills onto the dark around it, where the window is taller or wider than the board can grow. */
const SPILL: Record<ArenaTable, [number, number, number]> = {
  walnut: [0.3, 0.17, 0.08], volcano: [0.34, 0.11, 0.04], halloween: [0.18, 0.1, 0.24], utopia: [0.3, 0.27, 0.2], "radio-night": [0.12, 0.12, 0.22],
};
const BLOOM: Record<ArenaTable, [number, number, number]> = {
  volcano: [0.62, 0.42, 0.8], "radio-night": [0.7, 0.45, 0.72], halloween: [0.65, 0.45, 0.72], utopia: [0.35, 0.3, 1.02], walnut: [0.4, 0.4, 0.9],
};

let specs: Promise<Record<string, WorldScene>> | undefined;
export const loadWorldSpecs = () =>
  (specs ??= fetch("/generated/worlds/arena-worlds.json").then((r) => (r.ok ? r.json() : Promise.reject(new Error(`worlds ${r.status}`)))));

export { canDrawWorlds } from "./webgl";

/** A one-shot keyframed amount (CAKeyframeAnimation with isAdditive): keyTimes 0–1 over `duration` seconds. */
interface Pop { start: number; duration: number; times: number[]; values: number[]; only?: Set<number> }
function popAt(pop: Pop, t: number): number {
  const p = (t - pop.start) / pop.duration;
  if (p < 0 || p >= 1) return 0;
  for (let i = 1; i < pop.times.length; i++) {
    if (p <= pop.times[i]) {
      const f = (p - pop.times[i - 1]) / Math.max(1e-6, pop.times[i] - pop.times[i - 1]);
      return pop.values[i - 1] + (pop.values[i] - pop.values[i - 1]) * f;
    }
  }
  return 0;
}
const evenTimes = (n: number) => Array.from({ length: n }, (_, i) => i / (n - 1));

/** ArenaWorldSprites.cell: how each kind of particle is born and lives, in board points and seconds. */
interface Cell {
  colour: [number, number, number, number]; lifetime: number; lifetimeRange: number; velocity: number; velocityRange: number;
  longitude: number; range: number; ax: number; ay: number; scale: number; scaleRange: number; scaleSpeed: number;
  alphaSpeed: number; alphaRange: number; spin: number; spinRange: number; redRange: number; greenRange: number; shape: 0 | 1 | 2; additive: boolean;
}
const base: Cell = { colour: [1, 1, 1, 1], lifetime: 5, lifetimeRange: 0, velocity: 10, velocityRange: 0, longitude: 0, range: 0, ax: 0, ay: 0,
  scale: 0.2, scaleRange: 0, scaleSpeed: 0, alphaSpeed: 0, alphaRange: 0, spin: 0, spinRange: 0, redRange: 0, greenRange: 0, shape: 0, additive: false };
function cell(kind: string): Cell {
  switch (kind) {
    case "ember": return { ...base, colour: [1, 0.55, 0.16, 1], lifetime: 4.2, lifetimeRange: 1.8, velocity: 30, velocityRange: 16, longitude: -Math.PI / 2,
      range: 0.7, ay: -9, ax: 3, scale: 0.3, scaleRange: 0.16, scaleSpeed: -0.04, alphaSpeed: -0.17, redRange: 0.1, greenRange: 0.2, additive: true };
    case "ash": return { ...base, colour: [0.385, 0.385, 0.385, 0.55], lifetime: 9, lifetimeRange: 3, velocity: 7, velocityRange: 5, range: Math.PI * 2,
      ay: 2.4, ax: 1.6, scale: 0.26, scaleRange: 0.16, spin: 0.5, spinRange: 1.6, alphaSpeed: -0.05, shape: 2 };
    case "leaf": return { ...base, colour: [0.78, 0.36, 0.1, 1], lifetime: 11, lifetimeRange: 3, velocity: 34, velocityRange: 18, longitude: 0.35, range: 0.5,
      ay: 2, ax: -1.5, scale: 0.36, scaleRange: 0.16, spin: 1.1, spinRange: 2.2, redRange: 0.12, greenRange: 0.16, alphaSpeed: -0.06, shape: 1 };
    case "petal": return { ...base, colour: [0.98, 0.72, 0.82, 1], lifetime: 11, lifetimeRange: 3, velocity: 22, velocityRange: 12, longitude: 0.5, range: 0.7,
      ay: 3, ax: 1, scale: 0.24, scaleRange: 0.1, spin: 1.3, spinRange: 2.6, alphaSpeed: -0.05, shape: 1 };
    case "firefly": return { ...base, colour: [0.5, 1, 0.6, 0.9], lifetime: 5, lifetimeRange: 2, velocity: 9, velocityRange: 7, range: Math.PI * 2,
      scale: 0.14, scaleRange: 0.07, alphaRange: 0.4, alphaSpeed: -0.16, additive: true };
    case "moth": return { ...base, colour: [1, 0.9, 0.72, 1], lifetime: 2.6, lifetimeRange: 1, velocity: 26, velocityRange: 18, range: Math.PI * 2,
      scale: 0.11, scaleRange: 0.05, alphaSpeed: -0.3 };
    default: return { ...base, colour: [0.85, 0.8, 0.9, 0.2], lifetime: 9, lifetimeRange: 3, velocity: 12, velocityRange: 7, longitude: 0.1, range: 0.9,
      scale: 0.12, scaleRange: 0.08, alphaSpeed: -0.02 };
  }
}

/** One emitter's particles: fixed buffers, recycled slots, integrated on the CPU (a few hundred at most). */
class Particles {
  readonly points: THREE.Points;
  private readonly cell: Cell;
  private readonly capacity: number;
  private readonly pos: Float32Array; private readonly size: Float32Array; private readonly colour: Float32Array; private readonly angle: Float32Array;
  private readonly sim: Float32Array;   // per slot: x y vx vy age life size0 sizeSpeed alpha0 spin (10)
  private owed = 0;
  private live = 0;
  constructor(private readonly spec: Emitter, private readonly random: WorldRandom, material: THREE.ShaderMaterial) {
    this.cell = cell(spec.kind);
    this.capacity = Math.min(400, Math.ceil(spec.rate * (this.cell.lifetime + this.cell.lifetimeRange) * 6) + 8);
    this.pos = new Float32Array(this.capacity * 3);
    this.size = new Float32Array(this.capacity);
    this.colour = new Float32Array(this.capacity * 4);
    this.angle = new Float32Array(this.capacity);
    this.sim = new Float32Array(this.capacity * 10);
    for (let i = 0; i < this.capacity; i++) this.sim[i * 10 + 5] = -1;   // empty slot
    const geometry = new THREE.BufferGeometry();
    geometry.setAttribute("position", new THREE.BufferAttribute(this.pos, 3).setUsage(THREE.DynamicDrawUsage));
    geometry.setAttribute("aSize", new THREE.BufferAttribute(this.size, 1).setUsage(THREE.DynamicDrawUsage));
    geometry.setAttribute("aColour", new THREE.BufferAttribute(this.colour, 4).setUsage(THREE.DynamicDrawUsage));
    geometry.setAttribute("aAngle", new THREE.BufferAttribute(this.angle, 1).setUsage(THREE.DynamicDrawUsage));
    const own = material.clone();
    own.uniforms = { uView: material.uniforms.uView, uPixels: material.uniforms.uPixels, uShape: { value: this.cell.shape }, uAdditive: { value: this.cell.additive ? 1 : 0 } };
    this.points = new THREE.Points(geometry, own);
    this.points.frustumCulled = false;
  }

  get alive() { return this.live > 0; }

  /** Births at `rate` × `multiplier` a second inside the emitter's rect, then every live particle moves. */
  step(dt: number, multiplier: number, height: number, bend: [number, number][]) {
    const c = this.cell, r = () => this.random.next(), sim = this.sim;
    this.owed += this.spec.rate * multiplier * dt;
    const [rx, ry, rw, rh] = this.spec.rect;
    for (let i = 0; i < this.capacity && this.owed >= 1; i++) {
      if (sim[i * 10 + 5] >= 0) continue;
      this.owed -= 1;
      const o = i * 10;
      const angle = c.longitude + (r() - 0.5) * c.range;
      const speed = c.velocity + (r() * 2 - 1) * c.velocityRange;
      sim[o] = (rx + r() * rw) * PLATE_W;
      sim[o + 1] = bendY(bend, ry + r() * rh) * height;
      sim[o + 2] = Math.cos(angle) * speed; sim[o + 3] = Math.sin(angle) * speed;
      sim[o + 4] = 0; sim[o + 5] = Math.max(0.3, c.lifetime + (r() * 2 - 1) * c.lifetimeRange);
      sim[o + 6] = Math.max(0.02, c.scale + (r() * 2 - 1) * c.scaleRange); sim[o + 7] = c.scaleSpeed;
      sim[o + 8] = Math.min(1, Math.max(0, c.colour[3] + (r() * 2 - 1) * c.alphaRange));
      sim[o + 9] = c.spin + (r() * 2 - 1) * c.spinRange;
      this.angle[i] = r() * Math.PI * 2;
      this.colour[i * 4] = Math.min(1, Math.max(0, c.colour[0] + (r() * 2 - 1) * c.redRange));
      this.colour[i * 4 + 1] = Math.min(1, Math.max(0, c.colour[1] + (r() * 2 - 1) * c.greenRange));
      this.colour[i * 4 + 2] = c.colour[2];
    }
    this.owed = Math.min(this.owed, 4);
    let live = 0;
    for (let i = 0; i < this.capacity; i++) {
      const o = i * 10;
      if (sim[o + 5] < 0) { this.colour[i * 4 + 3] = 0; this.size[i] = 0; continue; }
      sim[o + 4] += dt;
      const age = sim[o + 4];
      const alpha = sim[o + 8] + c.alphaSpeed * age;
      if (age >= sim[o + 5] || alpha <= 0) { sim[o + 5] = -1; this.colour[i * 4 + 3] = 0; this.size[i] = 0; continue; }
      sim[o + 2] += c.ax * dt; sim[o + 3] += c.ay * dt;
      sim[o] += sim[o + 2] * dt; sim[o + 1] += sim[o + 3] * dt;
      this.angle[i] += sim[o + 9] * dt;
      this.pos[i * 3] = sim[o] / PLATE_W; this.pos[i * 3 + 1] = sim[o + 1] / height;
      this.size[i] = 32 * Math.max(0, sim[o + 6] + sim[o + 7] * age);
      // A soft fade in over the first quarter second, so nothing pops into being.
      this.colour[i * 4 + 3] = alpha * Math.min(1, age * 4);
      live++;
    }
    this.live = live;
    const g = this.points.geometry;
    for (const name of ["position", "aSize", "aColour", "aAngle"]) (g.getAttribute(name) as THREE.BufferAttribute).needsUpdate = true;
  }

  dispose() { this.points.geometry.dispose(); (this.points.material as THREE.Material).dispose(); }
}

/** A plate-space rect as a strip cut at the bend's rows, so the bend stays exact across it. */
function plateRect(rect: Rect, bend: [number, number][], index?: number): THREE.BufferGeometry {
  const [x, y, w, h] = rect;
  const rows = cutRows(y, y + h, bend);
  const positions: number[] = [], indices: number[] = [], ids: number[] = [];
  rows.forEach((row, i) => {
    positions.push(x, row, 0, x + w, row, 0);
    ids.push(index ?? 0, index ?? 0);
    if (i > 0) { const a = (i - 1) * 2; indices.push(a, a + 1, a + 2, a + 1, a + 3, a + 2); }
  });
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute("position", new THREE.Float32BufferAttribute(positions, 3));
  geometry.setAttribute("aIndex", new THREE.Float32BufferAttribute(ids, 1));
  geometry.setIndex(indices);
  return geometry;
}

function merge(parts: THREE.BufferGeometry[]): THREE.BufferGeometry {
  const positions: number[] = [], ids: number[] = [], indices: number[] = [];
  let offset = 0;
  for (const part of parts) {
    const p = part.getAttribute("position").array, a = part.getAttribute("aIndex").array, idx = part.getIndex()!.array;
    positions.push(...p); ids.push(...a);
    for (const i of idx) indices.push(i + offset);
    offset += p.length / 3;
    part.dispose();
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute("position", new THREE.Float32BufferAttribute(positions, 3));
  geometry.setAttribute("aIndex", new THREE.Float32BufferAttribute(ids, 1));
  geometry.setIndex(indices);
  return geometry;
}

/** Board-space quads (fractions of the board), each with a local -1..1 frame, a colour and an index. */
function boardQuads(quads: { cx: number; cy: number; hw: number; hh: number; colour: [number, number, number, number]; index: number }[]): THREE.BufferGeometry {
  const positions: number[] = [], local: number[] = [], colours: number[] = [], ids: number[] = [], indices: number[] = [];
  quads.forEach((q, n) => {
    for (const [lx, ly] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) {
      positions.push(q.cx + lx * q.hw, q.cy + ly * q.hh, 0);
      local.push(lx, ly); colours.push(...q.colour); ids.push(q.index);
    }
    const a = n * 4;
    indices.push(a, a + 1, a + 2, a + 1, a + 3, a + 2);
  });
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute("position", new THREE.Float32BufferAttribute(positions, 3).setUsage(THREE.DynamicDrawUsage));
  geometry.setAttribute("aLocal", new THREE.Float32BufferAttribute(local, 2));
  geometry.setAttribute("aColour", new THREE.Float32BufferAttribute(colours, 4).setUsage(THREE.DynamicDrawUsage));
  geometry.setAttribute("aIndex", new THREE.Float32BufferAttribute(ids, 1));
  geometry.setIndex(indices);
  return geometry;
}

/** Board-space quads rewritten every frame into fixed buffers (drifters, tap blooms): nothing is allocated per frame. */
type Quad = { cx: number; cy: number; hw: number; hh: number; colour: [number, number, number, number]; index: number };
class QuadBatch {
  readonly geometry: THREE.BufferGeometry;
  private readonly pos: Float32Array; private readonly colour: Float32Array; private readonly ids: Float32Array;
  constructor(readonly capacity: number) {
    this.geometry = boardQuads(Array.from({ length: capacity }, () => ({ cx: 0, cy: 0, hw: 0, hh: 0, colour: [0, 0, 0, 0] as [number, number, number, number], index: 0 })));
    this.pos = this.geometry.getAttribute("position").array as Float32Array;
    this.colour = this.geometry.getAttribute("aColour").array as Float32Array;
    this.ids = this.geometry.getAttribute("aIndex").array as Float32Array;
    (this.geometry.getAttribute("aIndex") as THREE.BufferAttribute).setUsage(THREE.DynamicDrawUsage);
    this.geometry.setDrawRange(0, 0);
  }
  write(quads: Quad[]) {
    const n = Math.min(quads.length, this.capacity);
    for (let q = 0; q < n; q++) {
      const quad = quads[q];
      [[-1, -1], [1, -1], [-1, 1], [1, 1]].forEach(([lx, ly], corner) => {
        const v = q * 4 + corner;
        this.pos[v * 3] = quad.cx + lx * quad.hw; this.pos[v * 3 + 1] = quad.cy + ly * quad.hh;
        this.colour.set(quad.colour, v * 4); this.ids[v] = quad.index;
      });
    }
    for (const name of ["position", "aColour", "aIndex"]) (this.geometry.getAttribute(name) as THREE.BufferAttribute).needsUpdate = true;
    this.geometry.setDrawRange(0, n * 6);
  }
}

// Quads are wound for y down, which three.js would cull as back faces: every pass draws both sides.
const premultiplied = { transparent: true, depthTest: false, depthWrite: false, side: THREE.DoubleSide, blending: THREE.CustomBlending,
  blendSrc: THREE.OneFactor, blendDst: THREE.OneMinusSrcAlphaFactor, blendSrcAlpha: THREE.OneFactor, blendDstAlpha: THREE.OneMinusSrcAlphaFactor } as const;

interface Bird { start: number; duration: number; from: [number, number]; to: [number, number]; via?: [number, number]; loop?: number; slot: number; shadow: boolean }

export class LivingWorld {
  private readonly renderer: THREE.WebGLRenderer;
  private readonly scene = new THREE.Scene();
  private readonly camera = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);
  private readonly timer = new THREE.Timer();
  private readonly textures: THREE.Texture[] = [];
  private scene_: WorldScene | undefined;
  private height = 440;
  private bend = plateBend(440);
  private readonly bendUniform = { value: plateBend(440).map(([a, b]) => new THREE.Vector2(a, b)) };
  /** What the canvas shows, in board fractions (x0, y0, x1, y1): the board plus the bands around it. */
  private readonly viewUniform = { value: new THREE.Vector4(0, 0, 1, 1) };
  private readonly heightUniform = { value: 440 };
  private readonly timeUniform = { value: 0 };
  /** How far past the board the window reaches on each side, in board points. */
  private margin = { x: 0, y: 0 };
  private edgeMeshes: THREE.Mesh[] = [];
  private edgeStale = true;
  private plateMat?: THREE.ShaderMaterial;
  private flows: THREE.Mesh<THREE.BufferGeometry, THREE.ShaderMaterial>[] = [];
  private lightsMesh?: THREE.Mesh<THREE.BufferGeometry, THREE.ShaderMaterial>;
  private halosMesh?: THREE.Mesh<THREE.BufferGeometry, THREE.ShaderMaterial>;
  private driftMesh?: THREE.Mesh<THREE.BufferGeometry, THREE.ShaderMaterial>;
  private readonly drift = new QuadBatch(40);
  private readonly bloomQuads = new QuadBatch(8);
  private plateMesh?: THREE.Mesh;
  private surgeMat?: THREE.ShaderMaterial;
  private dreadMat?: THREE.ShaderMaterial;
  private bloomMesh?: THREE.Mesh<THREE.BufferGeometry, THREE.ShaderMaterial>;
  private emitters: Particles[] = [];
  private particleMat?: THREE.ShaderMaterial;
  private curves: LightCurve[] = [];
  private opacity = new Float32Array(MAX_LIGHTS);
  private crackIndex = -1;
  private pops: Pop[] = [];
  private edgePops: Pop[] = [];
  private dreadPops: Pop[] = [];
  private birds: Bird[] = [];
  private blooms: { start: number; x: number; y: number }[] = [];
  private clock = 0;          // the flows' own time: it eases to a stop at rest
  private pace = 1;
  private surge = 0;
  private burstUntil = 0;
  private burstAmount = 1;
  private dread = 0;
  private lastActivity = 0;
  private lastFrame = 0;
  private running = false;
  private particlesAlive = false;
  private hidden = false;
  private quality = 1;        // resolution scale; drops on a slow machine
  private slowFrames = 0;
  private cssWidth = PLATE_W;
  private readonly random = new WorldRandom(5);
  onReady?: () => void;
  private ready = false;
  /** Bloom (Full only): the hottest lava, lights and embers glow past their edges. The first thing a slow machine loses. */
  private composer?: EffectComposer;
  private bloom?: UnrealBloomPass;

  constructor(readonly canvas: HTMLCanvasElement, readonly table: WorldTable, private mode: WorldMode) {
    this.renderer = new THREE.WebGLRenderer({ canvas, antialias: false, alpha: false, powerPreference: "low-power", premultipliedAlpha: true });
    this.renderer.autoClear = true;
    this.renderer.setClearColor(0x120c08, 1);
    this.renderer.outputColorSpace = THREE.LinearSRGBColorSpace;   // the shaders write the plate's own values
    this.timer.connect(document);
    canvas.addEventListener("webglcontextlost", this.lost);
  }

  private lost = (event: Event) => { event.preventDefault(); this.stop(); this.canvas.style.opacity = "0"; };

  async load(): Promise<void> {
    const loader = new THREE.TextureLoader();
    const texture = async (url: string) => {
      const t = await loader.loadAsync(url);
      t.colorSpace = THREE.NoColorSpace; t.flipY = false; t.generateMipmaps = false;
      t.minFilter = THREE.LinearFilter; t.magFilter = THREE.LinearFilter; t.wrapS = t.wrapT = THREE.ClampToEdgeWrapping;
      this.textures.push(t);
      return t;
    };
    const blank = () => { const t = new THREE.DataTexture(new Uint8Array([0, 0, 0, 255]), 1, 1); t.needsUpdate = true; this.textures.push(t); return t; };
    const walnut = this.table === "walnut";
    const [all, plate, mask, glow] = await Promise.all([walnut ? Promise.resolve({}) : loadWorldSpecs(),
      texture(walnut ? "/arena/table.jpg" : `/arena/world-${this.table}.jpg`),
      walnut ? blank() : texture(`/generated/worlds/${this.table}-mask.jpg`), walnut ? blank() : texture(`/generated/worlds/${this.table}-glow.jpg`)]);
    const spec = walnut ? WALNUT : (all as Record<string, WorldScene>)[this.table];
    if (!spec) throw new Error(`no world ${this.table}`);
    this.scene_ = spec;
    this.build(plate, mask, glow);
    this.ready = true;
    this.applyResolution();
  }

  private build(plate: THREE.Texture, mask: THREE.Texture, glow: THREE.Texture) {
    const spec = this.scene_!;
    const full = this.mode === "full";
    // The plate.
    this.plateMat = new THREE.ShaderMaterial({ vertexShader: PLATE_VERTEX, fragmentShader: PLATE_FRAGMENT, depthTest: false, depthWrite: false, side: THREE.DoubleSide,
      uniforms: { uBend: this.bendUniform, uView: this.viewUniform, uPlate: { value: plate } } });
    this.plateMesh = new THREE.Mesh(plateRect([0, 0, 1, 1], this.bend), this.plateMat);
    this.plateMesh.renderOrder = 0;
    this.scene.add(this.plateMesh);
    // Past the board: the painting mirrored outward, sinking into haze (EXTEND_FRAGMENT).
    const haze = { volcano: [0.09, 0.04, 0.03], halloween: [0.05, 0.04, 0.08], utopia: [0.12, 0.12, 0.1], "radio-night": [0.04, 0.04, 0.07], walnut: [0.03, 0.02, 0.014] }[this.table];
    const extend = new THREE.ShaderMaterial({ vertexShader: BOARD_VERTEX, fragmentShader: EXTEND_FRAGMENT, depthTest: false, depthWrite: false, side: THREE.DoubleSide,
      uniforms: { uView: this.viewUniform, uBend: this.bendUniform, uPlate: { value: plate }, uHeight: this.heightUniform, uTime: this.timeUniform,
        uHaze: { value: new THREE.Vector3(...(haze ?? [0.06, 0.05, 0.05])) },
        // The board fills the window up to 3:4 (layout.ts TALL_BOARD); past that, the table sits in the dark of its world, its
        // light spilling a little past the edge. No mirrored copy: it read as a second table (Caleb, 2026-12-01).
        uFade: { value: 10 },
        uSpill: { value: new THREE.Vector3(...SPILL[this.table]) } } });
    const extendMesh = new THREE.Mesh(boardQuads([{ cx: 0.5, cy: 0.5, hw: 0.5, hh: 0.5, colour: [1, 1, 1, 1], index: 0 }]), extend);
    extendMesh.renderOrder = -1; extendMesh.frustumCulled = false;
    this.scene.add(extendMesh);
    this.edgeMeshes.push(extendMesh);
    // The edges: the world's tone when the game hits hard, dark when your life runs low.
    const edge = (tone: [number, number, number], order: number) => {
      const material = new THREE.ShaderMaterial({ vertexShader: BOARD_VERTEX, fragmentShader: EDGE_FRAGMENT, ...premultiplied,
        uniforms: { uView: this.viewUniform, uTone: { value: new THREE.Vector3(...tone) }, uAmount: { value: 0 } } });
      const mesh = new THREE.Mesh(boardQuads([{ cx: 0.5, cy: 0.5, hw: 0.5, hh: 0.5, colour: [1, 1, 1, 1], index: 0 }]), material);
      mesh.renderOrder = order; mesh.frustumCulled = false;
      this.scene.add(mesh);
      this.edgeMeshes.push(mesh);
      return material;
    };
    this.surgeMat = edge(worldTone(this.table), 1);
    this.dreadMat = edge([0, 0, 0], 2);
    // Lights (and the volcano's cracks) in one draw, halos in another.
    this.curves = lightCurves(spec.lights).slice(0, MAX_LIGHTS - 1);
    const parts = this.curves.map((_, i) => plateRect(spec.lights[i].rect, this.bend, i));
    if (spec.cracks) { this.crackIndex = this.curves.length; this.curves.push(crackCurve()); parts.unshift(plateRect([0, 0, 1, 1], this.bend, this.crackIndex)); }
    const lightUniforms = { uBend: this.bendUniform, uView: this.viewUniform, uGlow: { value: glow }, uOpacity: { value: this.opacity }, uGain: { value: 1.12 } };
    if (parts.length > 0) {
      this.lightsMesh = new THREE.Mesh(merge(parts), new THREE.ShaderMaterial({ vertexShader: LIGHT_VERTEX, fragmentShader: GLOW_FRAGMENT, ...premultiplied, uniforms: lightUniforms }));
      this.lightsMesh.renderOrder = 3; this.lightsMesh.frustumCulled = false;
      this.scene.add(this.lightsMesh);
    }
    this.halosMesh = new THREE.Mesh(boardQuads(this.haloQuads()), new THREE.ShaderMaterial({ vertexShader: BOARD_VERTEX, fragmentShader: HALO_FRAGMENT,
      ...premultiplied, uniforms: { uView: this.viewUniform, uOpacity: { value: this.opacity } } }));
    this.halosMesh.renderOrder = 4; this.halosMesh.frustumCulled = false;
    this.scene.add(this.halosMesh);
    if (full) {
      // Flows: each patch moves its own piece of the paint.
      for (const flow of spec.flows) {
        const material = new THREE.ShaderMaterial({ vertexShader: PLATE_VERTEX, fragmentShader: FLOW_FRAGMENT, ...premultiplied, uniforms: {
          uBend: this.bendUniform, uView: this.viewUniform, uPlate: { value: plate }, uMask: { value: mask }, uTime: { value: 0 }, uKind: { value: FLOW_KINDS[flow.kind] ?? 6 },
          uSpeed: { value: flow.speed }, uStrength: { value: flow.strength }, uSeed: { value: flow.seed }, uSurge: { value: 0 },
          uDir: { value: new THREE.Vector2(flow.dir[0], flow.dir[1]) }, uScale: { value: new THREE.Vector2(9.56, 4.4) },
          uPixel: { value: new THREE.Vector2(1 / PLATE_W, 1 / 440) }, uRect: { value: new THREE.Vector4(...flow.rect) },
          uTint: { value: new THREE.Vector3(...flowTint(flow.kind, this.table)) } } });
        const mesh = new THREE.Mesh(plateRect(flow.rect, this.bend), material);
        mesh.renderOrder = 5; mesh.frustumCulled = false;
        this.flows.push(mesh);
        this.scene.add(mesh);
      }
      // Particles.
      this.particleMat = new THREE.ShaderMaterial({ vertexShader: PARTICLE_VERTEX, fragmentShader: PARTICLE_FRAGMENT, ...premultiplied,
        uniforms: { uView: this.viewUniform, uPixels: { value: 1 }, uShape: { value: 0 }, uAdditive: { value: 0 } } });
      for (const emitter of spec.particles) {
        const particles = new Particles(emitter, this.random, this.particleMat);
        particles.points.renderOrder = 6;
        this.emitters.push(particles);
        this.scene.add(particles.points);
      }
      // Drifters: two cloud shadows, and birds on their rounds.
      let slot = 0;
      for (const drifter of spec.drifters) {
        const every = drifter.every ?? 30;
        if (drifter.kind === "cloud") continue;
        const shadow = drifter.kind === "birdshadow";
        for (let i = 0; i < (shadow ? 3 : 4); i++) {
          const gap = i * 26;
          const from: [number, number] = [-40 - gap, this.height * (0.12 + this.random.next() * 0.2 + i * 0.03) + gap * 0.4];
          const to: [number, number] = [PLATE_W + 40 - gap, this.height * (0.04 + this.random.next() * 0.25) + gap * 0.4];
          this.birds.push({ start: -every * 0.8, duration: Math.min(every * 0.5, shadow ? 9 : 7), from, to, loop: every, slot: slot++, shadow });
        }
      }
    }
    this.driftMesh = new THREE.Mesh(this.drift.geometry, new THREE.ShaderMaterial({ vertexShader: BOARD_VERTEX, fragmentShader: DRIFTER_FRAGMENT,
      ...premultiplied, uniforms: { uView: this.viewUniform, uTime: { value: 0 } } }));
    this.driftMesh.renderOrder = 7; this.driftMesh.frustumCulled = false;
    this.scene.add(this.driftMesh);
    this.bloomMesh = new THREE.Mesh(this.bloomQuads.geometry, new THREE.ShaderMaterial({ vertexShader: BOARD_VERTEX, fragmentShader: HALO_FRAGMENT, ...premultiplied,
      uniforms: { uView: this.viewUniform, uOpacity: { value: new Float32Array(MAX_LIGHTS) } } }));
    this.bloomMesh.renderOrder = 8; this.bloomMesh.frustumCulled = false;
    this.scene.add(this.bloomMesh);
  }

  /** Each light's halo: a circle in board space around the light, reaching past it (ArenaWorldLife.addLights). */
  private haloQuads() {
    const spec = this.scene_!;
    return spec.lights.slice(0, MAX_LIGHTS - 1).flatMap((light, index) => {
      if (light.halo <= 0) return [];
      const [x, y, w, h] = light.rect;
      const top = bendY(this.bend, y) * this.height, bottom = bendY(this.bend, y + h) * this.height;
      const reach = Math.max(w * PLATE_W, bottom - top) * 1.25 * light.halo + 10;
      return [{ cx: x + w / 2, cy: (top + bottom) / 2 / this.height, hw: reach / PLATE_W, hh: reach / this.height, colour: [...light.colour, 1] as [number, number, number, number], index }];
    });
  }

  /** The drifters' quads at time `t`: cloud shadows sliding across, then birds (index 1+, so they flap). */
  private driftQuads(t: number) {
    const spec = this.scene_!;
    const quads: Quad[] = [];
    if (this.mode !== "full") return quads;
    for (const drifter of spec.drifters) {
      if (drifter.kind !== "cloud") continue;
      const every = drifter.every ?? 30;
      for (let i = 0; i < 2; i++) {
        const w = PLATE_W * 1.1, h = this.height * 1.1;
        const p = ((t / every + 0.3 + 0.5 * i) % 1 + 1) % 1;
        const x = -w * 0.6 + (PLATE_W + w * 1.2) * p;
        const y = this.height * (0.2 + 0.6 * i) + 40 * p;
        quads.push({ cx: x / PLATE_W, cy: y / this.height, hw: w / 2 / PLATE_W, hh: h / 2 / this.height, colour: [0.02, 0.03, 0.08, (drifter.opacity ?? 0.2) * 0.5], index: 0 });
      }
    }
    for (const bird of this.birds) {
      let local = t - bird.start;
      if (bird.loop) local = ((local % bird.loop) + bird.loop) % bird.loop;
      if (local < 0 || local > bird.duration) continue;
      const p = local / bird.duration;
      const via = bird.via;
      const x = via ? (1 - p) ** 2 * bird.from[0] + 2 * (1 - p) * p * via[0] + p * p * bird.to[0] : bird.from[0] + (bird.to[0] - bird.from[0]) * p;
      const y = via ? (1 - p) ** 2 * bird.from[1] + 2 * (1 - p) * p * via[1] + p * p * bird.to[1] : bird.from[1] + (bird.to[1] - bird.from[1]) * p;
      const size = bird.shadow ? 17 : 13;
      quads.push({ cx: x / PLATE_W, cy: y / this.height, hw: size / PLATE_W, hh: size / this.height,
        colour: bird.shadow ? [0.2, 0.12, 0.08, 0.3] : [0.03, 0.02, 0.05, 0.92], index: 1 + bird.slot });
    }
    return quads;
  }

  /** The board's height in points (a taller window bends the plate further) and its on-screen width in CSS pixels. */
  setSize(height: number, cssWidth: number, margin = { x: 0, y: 0 }) {
    const changed = Math.abs(height - this.height) > 0.5;
    this.height = height;
    this.cssWidth = cssWidth;
    const moved = changed || Math.abs(margin.x - this.margin.x) > 0.5 || Math.abs(margin.y - this.margin.y) > 0.5 || this.edgeStale;
    this.margin = margin;
    this.heightUniform.value = height;
    this.viewUniform.value.set(-margin.x / PLATE_W, -margin.y / height, 1 + margin.x / PLATE_W, 1 + margin.y / height);
    // The extension and the edge glows span the whole window.
    const v = this.viewUniform.value;
    this.edgeStale = this.edgeMeshes.length === 0;
    for (const mesh of moved ? this.edgeMeshes : []) {
      mesh.geometry.dispose();
      mesh.geometry = boardQuads([{ cx: (v.x + v.z) / 2, cy: (v.y + v.w) / 2, hw: (v.z - v.x) / 2, hh: (v.w - v.y) / 2, colour: [1, 1, 1, 1], index: 0 }]);
    }
    if (changed) {
      this.bend = plateBend(height);
      this.bendUniform.value = this.bend.map(([a, b]) => new THREE.Vector2(a, b));
      if (this.ready) this.rebuildBent();
    }
    this.applyResolution();
  }

  private rebuildBent() {
    const spec = this.scene_!;
    for (const mesh of this.flows) {
      const rect = (mesh.material.uniforms.uRect.value as THREE.Vector4).toArray() as Rect;
      mesh.geometry.dispose(); mesh.geometry = plateRect(rect, this.bend);
    }
    if (this.plateMesh) { this.plateMesh.geometry.dispose(); this.plateMesh.geometry = plateRect([0, 0, 1, 1], this.bend); }
    if (this.lightsMesh) {
      const parts = spec.lights.slice(0, MAX_LIGHTS - 1).map((light, i) => plateRect(light.rect, this.bend, i));
      if (this.crackIndex >= 0) parts.unshift(plateRect([0, 0, 1, 1], this.bend, this.crackIndex));
      this.lightsMesh.geometry.dispose(); this.lightsMesh.geometry = merge(parts);
    }
    if (this.halosMesh) { this.halosMesh.geometry.dispose(); this.halosMesh.geometry = boardQuads(this.haloQuads()); }
  }

  private applyResolution() {
    const dpr = Math.min(2, window.devicePixelRatio || 1);
    // No finer than the plate itself (two pixels a point): past that a sharper canvas adds nothing but heat.
    const spanX = PLATE_W + 2 * this.margin.x, spanY = this.height + 2 * this.margin.y;
    const width = Math.max(320, Math.min(spanX * 2, 2600, (this.cssWidth / PLATE_W) * spanX * dpr) * this.quality);
    const height = width * (spanY / spanX);
    // Setting a canvas's size, even to the same numbers, clears it: only when it really changes.
    if (this.canvas.width !== Math.round(width) || this.canvas.height !== Math.round(height)) {
      this.renderer.setPixelRatio(1);
      this.renderer.setSize(Math.round(width), Math.round(height), false);
    }
    if (this.particleMat) this.particleMat.uniforms.uPixels.value = width / spanX;
    if (this.mode === "full" && this.ready && this.quality >= 1) {
      if (!this.composer) {
        const target = new THREE.WebGLRenderTarget(Math.round(width), Math.round(height), { type: THREE.HalfFloatType });
        this.composer = new EffectComposer(this.renderer, target);
        this.composer.addPass(new RenderPass(this.scene, this.camera));
        // Per table: a bright world (Utopia) must bloom only its lights, or the whole pale painting glows white.
        const [strength, radius, threshold] = BLOOM[this.table];
        this.bloom = new UnrealBloomPass(new THREE.Vector2(Math.round(width), Math.round(height)), strength, radius, threshold);
        this.composer.addPass(this.bloom);
        this.composer.addPass(new OutputPass());
      }
      this.composer.setSize(Math.round(width), Math.round(height));
    } else if (this.composer) {
      this.composer.dispose(); this.bloom?.dispose();
      this.composer = undefined; this.bloom = undefined;
    }
  }

  /** Something happened on the table: wake the world if it was resting. */
  wake() {
    this.lastActivity = this.timer.getElapsed();
    if (!this.running && !this.hidden && this.ready) this.start();
  }

  setDread(amount: number) { this.dread = amount; }

  setHidden(hidden: boolean) {
    this.hidden = hidden;
    if (hidden) this.stop(); else if (this.ready) this.start();
  }

  start() {
    if (this.running || !this.ready) return;
    this.running = true;
    this.renderer.setAnimationLoop(this.frame);
  }

  stop() {
    this.running = false;
    this.renderer.setAnimationLoop(null);
  }

  /** A reaction (ArenaWorldLife.react). */
  react(event: WorldEvent) {
    if (!this.ready) return;
    this.wake();
    const t = this.timer.getElapsed();
    const flash = (lift: number, edge: number) => {
      this.pops.push({ start: t, duration: 0.9, times: [0, 0.1, 0.4, 1], values: [0, lift, lift * 0.5, 0] });
      this.edgePops.push({ start: t, duration: 1.2, times: [0, 0.08, 0.35, 1], values: [0, edge, edge * 0.55, 0] });
    };
    const kick = (amount: number) => { this.surge = Math.max(this.surge, amount); };
    const burst = (amount: number, seconds: number) => { this.burstAmount = amount; this.burstUntil = t + seconds; };
    switch (event.kind) {
      case "strike": flash(0.55, 0.3); kick(0.5); burst(2.5, 0.3); break;
      case "hit": flash(event.big ? 0.9 : 0.5, event.big ? 0.6 : 0.32); kick(event.big ? 1 : 0.5); burst(event.big ? 4 : 2.5, 0.4); break;
      case "spell": flash(event.big ? 0.9 : 0.35, event.big ? 0.45 : 0.14); kick(event.big ? 0.9 : 0.3); if (event.big) burst(3, 0.5); break;
      case "death": this.scatter(t); flash(0.3, 0.12); burst(2, 0.25); break;
      case "wipe":
        if (this.table === "radio-night") {
          // The power fails for a moment, then stutters back.
          const times = [0, 0.1, 0.45, 0.55, 0.7, 1];
          this.pops.push({ start: t, duration: 1.4, times, values: [0, -1, -1, -0.2, -1, 0] });
          this.dreadPops.push({ start: t, duration: 1.4, times, values: [0, 0.7, 0.7, 0.3, 0.6, 0] });
        } else flash(1.2, 0.85);
        kick(1.6); burst(6, 0.9); this.scatter(t);
        break;
      case "poke": this.poke(event.x, event.y, t); break;
    }
  }

  /** Halloween's crows lift off together when something dies or falls. */
  private scatter(t: number) {
    if (this.table !== "halloween" || this.mode !== "full") return;
    const random = new WorldRandom(Math.floor(t * 1000) + 3);
    this.birds = this.birds.filter((b) => b.loop !== undefined || t - b.start < b.duration);
    for (let i = 0; i < 5; i++) {
      const from: [number, number] = [PLATE_W * (0.86 + random.next() * 0.1), this.height * (0.1 + random.next() * 0.2)];
      const to: [number, number] = [PLATE_W * random.next(), -60];
      this.birds.push({ start: t + random.next() * 0.3, duration: 2.2 + random.next(), from, to, via: [(from[0] + to[0]) / 2, from[1] + 20], slot: 20 + i, shadow: false });
    }
  }

  /** A tap on a lit thing in a corner: light opens under the finger, what's near flares, and the corner stirs. */
  private poke(x: number, y: number, t: number) {
    const spec = this.scene_!;
    // x, y: board fractions. Hotspots are plate rects: test in plate space.
    const plateY = (() => { for (let i = 1; i < this.bend.length; i++) { const [p0, b0] = this.bend[i - 1], [p1, b1] = this.bend[i]; if (y <= b1) return p0 + ((y - b0) / Math.max(1e-6, b1 - b0)) * (p1 - p0); } return y; })();
    if (!spec.hotspots.some(([hx, hy, hw, hh]) => x >= hx && x <= hx + hw && plateY >= hy && plateY <= hy + hh)) return;
    this.blooms.push({ start: t, x, y });
    const reach = Math.min(PLATE_W, this.height) * 0.22;
    const near = new Set<number>();
    spec.lights.forEach((light, i) => {
      const [lx, ly, lw, lh] = light.rect;
      const cx = (lx + lw / 2) * PLATE_W, cy = bendY(this.bend, ly + lh / 2) * this.height;
      if (Math.hypot(cx - x * PLATE_W, cy - y * this.height) < reach) near.add(i);
    });
    this.pops.push({ start: t, duration: 1, times: evenTimes(5), values: [0, 1.4, 0.3, 0.9, 0], only: near });
    this.surge = Math.max(this.surge, 0.8);
    this.burstAmount = 3; this.burstUntil = t + 0.3;
    this.scatter(t);
  }

  private frame = (now: number) => {
    this.timer.update(now);
    const t = this.timer.getElapsed();
    const resting = t - this.lastActivity > IDLE_AFTER;
    const fps = this.mode === "light" ? FPS.light : resting && this.pace < 0.02 && !this.particlesAlive ? FPS.rest : FPS.live;
    if (now - this.lastFrame < 1000 / fps - 2) return;
    const dt = this.lastFrame === 0 ? 0 : Math.min((now - this.lastFrame) / 1000, 0.1);
    this.lastFrame = now;
    // Flows ease to a stop on the way to rest, and ease back, so the world never halts mid-stride.
    this.pace += ((resting ? 0 : 1) - this.pace) * Math.min(dt / 1.2, 1);
    this.clock = (this.clock + dt * this.pace) % 3600;
    this.timeUniform.value = t % 3600;
    this.surge *= Math.exp(-dt / 0.7);
    // Lights on their curves, plus any flash; a poke lifts only the lights near it.
    this.pops = this.pops.filter((p) => t - p.start < p.duration);
    for (let i = 0; i < this.curves.length; i++) {
      let o = curveAt(this.curves[i], t);
      for (const pop of this.pops) if (!pop.only || pop.only.has(i)) o += popAt(pop, t);
      this.opacity[i] = o;
    }
    this.edgePops = this.edgePops.filter((p) => t - p.start < p.duration);
    this.dreadPops = this.dreadPops.filter((p) => t - p.start < p.duration);
    if (this.surgeMat) this.surgeMat.uniforms.uAmount.value = this.edgePops.reduce((sum, p) => sum + popAt(p, t), 0);
    if (this.dreadMat) this.dreadMat.uniforms.uAmount.value = this.dread + this.dreadPops.reduce((sum, p) => sum + popAt(p, t), 0);
    for (const mesh of this.flows) { const u = mesh.material.uniforms; u.uTime.value = this.clock; u.uSurge.value = this.surge; }
    const multiplier = resting ? 0 : t < this.burstUntil ? this.burstAmount : 1;
    this.particlesAlive = false;
    for (const emitter of this.emitters) { emitter.step(dt, multiplier, this.height, this.bend); this.particlesAlive ||= emitter.alive; }
    // Drifters and poke blooms.
    if (this.driftMesh) {
      this.drift.write(this.driftQuads(this.clock));
      this.driftMesh.material.uniforms.uTime.value = t;
    }
    if (this.bloomMesh) {
      this.blooms = this.blooms.filter((b) => t - b.start < 0.9);
      const tone = worldTone(this.table);
      const size = Math.min(PLATE_W, this.height) * 0.46 / 2;
      const opacity = this.bloomMesh.material.uniforms.uOpacity.value as Float32Array;
      const quads = this.blooms.slice(0, MAX_LIGHTS).map((b, i) => {
        const p = (t - b.start) / 0.9;
        opacity[i] = popAt({ start: 0, duration: 1, times: [0, 0.12, 0.4, 1], values: [0, 1, 0.45, 0] }, p) / 0.75;
        const grow = 0.55 + 0.65 * (1 - (1 - p) ** 2);
        return { cx: b.x, cy: b.y, hw: (size * grow) / PLATE_W, hh: (size * grow) / this.height, colour: [...tone, 1] as [number, number, number, number], index: i };
      });
      this.bloomQuads.write(quads);
    }
    const started = performance.now();
    if (this.composer) this.composer.render(dt); else this.renderer.render(this.scene, this.camera);
    // A machine that can't keep up gets fewer pixels before it gets fewer frames.
    const cost = performance.now() - started;
    if (cost > 14 && fps === FPS.live) {
      if (++this.slowFrames > 45 && this.quality > 0.5) { this.quality = Math.max(0.5, this.quality - 0.25); this.slowFrames = 0; this.applyResolution(); }
    } else this.slowFrames = Math.max(0, this.slowFrames - 1);
    if (!this.ready) return;
    if (this.canvas.style.opacity !== "1") { this.canvas.style.opacity = "1"; this.onReady?.(); }
  };

  dispose() {
    this.stop();
    this.canvas.removeEventListener("webglcontextlost", this.lost);
    this.scene.traverse((object) => {
      const mesh = object as THREE.Mesh;
      mesh.geometry?.dispose();
      const material = mesh.material as THREE.Material | undefined;
      material?.dispose();
    });
    this.emitters.forEach((e) => e.dispose());
    this.composer?.dispose(); this.bloom?.dispose();
    this.textures.forEach((t) => t.dispose());
    this.timer.dispose();
    this.renderer.dispose();
  }
}
