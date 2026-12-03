/**
 * The draft's booster packs in real 3D (three.js; Caleb, 2026-12-03: "the same quality as any pack opening game"): a
 * sealed foil pouch with crimped ends, its theme's card art printed under gloss, iridescent metal foil that catches a
 * studio light as it turns toward the pointer, and a rip that follows your drag across the top: the strip peels and curls
 * away, sparks fly from the tear and light spills out, then the pack drops away for the cards. Choose mode stands the
 * offered packs side by side on one canvas. The face is painted on a 2D canvas (colour, plus a second canvas for
 * roughness, metalness and iridescence), so no image assets ship. Frames drop to 30 a second while nothing moves.
 */
import * as THREE from "three";
import { BRAND_MARK } from "../brandMarkPaths";

export interface PackSpec { title: string; count?: string; art?: string; colors: [string, string]; sigil: string; prism?: boolean }
export interface PackSceneEvents { choose?: (index: number) => void; opened?: () => void; rip?: () => void }

const PW = 1, PH = 1.62, CRIMP = 0.068, TEAR = 0.872;
const TEX_W = 768, TEX_H = Math.round(TEX_W * PH / PW);
const COLS = 96, BODY_ROWS = 84, STRIP_ROWS = 10;
const SERIF = "\"Source Serif 4 Variable\", \"Iowan Old Style\", Georgia, serif";

const clamp = (x: number, a: number, b: number) => Math.min(b, Math.max(a, x));
const smooth = (a: number, b: number, x: number) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const ease = (t: number) => 1 - (1 - clamp(t, 0, 1)) ** 3;
/** The jagged line the pack tears along, as v (0 bottom, 1 top) for each u across. */
const tearV = (u: number) => TEAR + 0.0055 * Math.sin(u * 83) + 0.0035 * Math.sin(u * 29 + 1.3);

/** How far the pouch puffs out at (u, v): sealed flat at the crimps and the side seams, full in the middle. */
function bulge(u: number, v: number) {
  const across = Math.max(0, 1 - Math.abs(2 * u - 1) ** 2.4) ** 0.42;
  const along = smooth(CRIMP, CRIMP + 0.09, v) * smooth(CRIMP, CRIMP + 0.09, 1 - v);
  const crimp = v < CRIMP || v > 1 - CRIMP ? 0.0035 * (0.5 + 0.5 * Math.sin(u * Math.PI * 88)) : 0;
  const wrinkle = 0.0012 * Math.sin(u * 37 + v * 11) * Math.sin(v * 23 + u * 5) * along;
  return 0.078 * across * along + crimp + wrinkle;
}

interface Pouch { geometry: THREE.BufferGeometry; base: Float32Array; us: Float32Array; hinge: Float32Array }

function pouch(vFrom: (u: number) => number, vTo: (u: number) => number, rows: number, side: 1 | -1): Pouch {
  const count = (COLS + 1) * (rows + 1);
  const pos = new Float32Array(count * 3), uv = new Float32Array(count * 2), us = new Float32Array(count), hinge = new Float32Array(count);
  let k = 0;
  for (let j = 0; j <= rows; j++) for (let i = 0; i <= COLS; i++, k++) {
    const u = i / COLS; const a = vFrom(u), b = vTo(u); const v = a + (b - a) * (j / rows);
    pos[k * 3] = (u - 0.5) * PW; pos[k * 3 + 1] = (v - 0.5) * PH; pos[k * 3 + 2] = side * bulge(u, v);
    uv[k * 2] = side > 0 ? u : 1 - u; uv[k * 2 + 1] = v;
    us[k] = u; hinge[k] = (tearV(u) - 0.5) * PH;
  }
  const index: number[] = [];
  for (let j = 0; j < rows; j++) for (let i = 0; i < COLS; i++) {
    const a = j * (COLS + 1) + i, b = a + 1, c = a + COLS + 1, d = c + 1;
    if (side > 0) index.push(a, b, d, a, d, c); else index.push(a, d, b, a, c, d);
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute("position", new THREE.BufferAttribute(pos.slice(), 3));
  geometry.setAttribute("uv", new THREE.BufferAttribute(uv, 2));
  geometry.setIndex(index);
  geometry.computeVertexNormals();
  return { geometry, base: pos, us, hinge };
}

// Painting

type Paint = "color" | "pbr";
/** PBR canvas channels: R iridescence, G roughness, B metalness. */
const pbr = (iri: number, rough: number, metal: number) => `rgb(${Math.round(iri * 255)},${Math.round(rough * 255)},${Math.round(metal * 255)})`;

function goldGradient(ctx: CanvasRenderingContext2D, y0: number, y1: number) {
  const g = ctx.createLinearGradient(0, y0, 0, y1);
  g.addColorStop(0, "#fff3c4"); g.addColorStop(0.45, "#f1c766"); g.addColorStop(0.55, "#c98f2e"); g.addColorStop(1, "#ffe39a");
  return g;
}

function crimps(ctx: CanvasRenderingContext2D, paint: Paint, [a, b]: [string, string]) {
  const h = CRIMP * TEX_H;
  for (const y0 of [0, TEX_H - h]) {
    if (paint === "pbr") { ctx.fillStyle = pbr(1, 0.45, 0.8); ctx.fillRect(0, y0, TEX_W, h); continue; }
    const g = ctx.createLinearGradient(0, y0, 0, y0 + h);
    g.addColorStop(0, a); g.addColorStop(0.5, b); g.addColorStop(1, a);
    ctx.fillStyle = g; ctx.fillRect(0, y0, TEX_W, h);
    for (let x = 0; x < TEX_W; x += 7) { ctx.fillStyle = x % 14 ? "rgba(0,0,0,.22)" : "rgba(255,255,255,.28)"; ctx.fillRect(x, y0, 3, h); }
    ctx.fillStyle = "rgba(0,0,0,.35)"; ctx.fillRect(0, y0 === 0 ? h - 3 : y0, TEX_W, 3);
  }
}

function brandMark(ctx: CanvasRenderingContext2D, x: number, y: number, size: number, paint: Paint) {
  ctx.save(); ctx.translate(x, y); ctx.scale(size / 1000, size / 1000);
  ctx.fillStyle = paint === "pbr" ? pbr(0.5, 0.3, 0.4) : "#fd6648";
  ctx.fill(new Path2D(BRAND_MARK.cardFrame)); ctx.fill(new Path2D(BRAND_MARK.sparkle));
  ctx.fillStyle = paint === "pbr" ? pbr(0.6, 0.28, 0.5) : goldGradient(ctx, 300, 850);
  ctx.fill(new Path2D(BRAND_MARK.monogram));
  ctx.restore();
}

function drawFace(ctx: CanvasRenderingContext2D, spec: PackSpec, art: HTMLImageElement | undefined, paint: Paint) {
  const [a, b] = spec.colors;
  ctx.clearRect(0, 0, TEX_W, TEX_H);
  // The foil ground.
  if (paint === "pbr") { ctx.fillStyle = pbr(0.7, 0.3, 0.95); ctx.fillRect(0, 0, TEX_W, TEX_H); } else {
    const g = ctx.createLinearGradient(0, 0, TEX_W, TEX_H);
    g.addColorStop(0, b); g.addColorStop(0.5, a); g.addColorStop(1, "#08070a");
    ctx.fillStyle = g; ctx.fillRect(0, 0, TEX_W, TEX_H);
  }
  // The art, edge to edge between the crimps; a prism pack (roll) is holographic foil instead.
  const top = CRIMP * TEX_H, bottom = TEX_H - CRIMP * TEX_H;
  if (paint === "pbr") {
    ctx.fillStyle = spec.prism ? pbr(1, 0.25, 0.35) : pbr(0.06, 0.62, 0.04); ctx.fillRect(0, top, TEX_W, bottom - top);
  } else if (art && art.naturalWidth > 0) {
    const scale = Math.max(TEX_W / art.naturalWidth, (bottom - top) / art.naturalHeight);
    const w = art.naturalWidth * scale, h = art.naturalHeight * scale;
    ctx.drawImage(art, (TEX_W - w) / 2, top + (bottom - top - h) * 0.35, w, h);
  } else if (spec.prism) {
    const g = ctx.createLinearGradient(0, top, TEX_W, bottom);
    ["#6a3bb0", "#2f8fe8", "#3fd6c0", "#ffd75a", "#ff6f8a", "#6a3bb0"].forEach((c, i, all) => g.addColorStop(i / (all.length - 1), c));
    ctx.fillStyle = g; ctx.fillRect(0, top, TEX_W, bottom - top);
    for (let i = -TEX_H; i < TEX_W; i += 26) { ctx.strokeStyle = "rgba(255,255,255,.16)"; ctx.lineWidth = 9; ctx.beginPath(); ctx.moveTo(i, top); ctx.lineTo(i + TEX_H, bottom); ctx.stroke(); }
  }
  if (paint === "color") {
    // Vignette and a deep fade into the theme colour under the plate.
    const v = ctx.createRadialGradient(TEX_W / 2, TEX_H * 0.42, TEX_W * 0.25, TEX_W / 2, TEX_H * 0.5, TEX_W * 0.95);
    v.addColorStop(0, "rgba(0,0,0,0)"); v.addColorStop(1, "rgba(0,0,0,.62)");
    ctx.fillStyle = v; ctx.fillRect(0, top, TEX_W, bottom - top);
    const f = ctx.createLinearGradient(0, TEX_H * 0.58, 0, bottom);
    f.addColorStop(0, "rgba(0,0,0,0)"); f.addColorStop(0.55, `${a}e6`); f.addColorStop(1, "#050406");
    ctx.fillStyle = f; ctx.fillRect(0, TEX_H * 0.58, TEX_W, bottom - TEX_H * 0.58);
    const t = ctx.createLinearGradient(0, top, 0, TEX_H * 0.26);
    t.addColorStop(0, "rgba(4,3,6,.92)"); t.addColorStop(1, "rgba(4,3,6,0)");
    ctx.fillStyle = t; ctx.fillRect(0, top, TEX_W, TEX_H * 0.26 - top);
  }
  if (paint === "color") {
    const side = ctx.createLinearGradient(0, 0, TEX_W, 0);
    side.addColorStop(0, "rgba(0,0,0,.55)"); side.addColorStop(0.09, "rgba(0,0,0,0)"); side.addColorStop(0.91, "rgba(0,0,0,0)"); side.addColorStop(1, "rgba(0,0,0,.55)");
    ctx.fillStyle = side; ctx.fillRect(0, 0, TEX_W, TEX_H);
  }
  // The gold frame: a double rule with corner jewels.
  const inset = TEX_W * 0.045, fy0 = TEX_H * 0.105, fy1 = TEX_H * 0.895;
  ctx.lineJoin = "miter";
  ctx.strokeStyle = paint === "pbr" ? pbr(0.9, 0.25, 0.6) : goldGradient(ctx, fy0, fy1);
  ctx.lineWidth = 5; ctx.strokeRect(inset, fy0, TEX_W - inset * 2, fy1 - fy0);
  ctx.lineWidth = 2; ctx.strokeRect(inset + 11, fy0 + 11, TEX_W - inset * 2 - 22, fy1 - fy0 - 22);
  for (const [cx, cy] of [[inset, fy0], [TEX_W - inset, fy0], [inset, fy1], [TEX_W - inset, fy1]]) {
    ctx.save(); ctx.translate(cx, cy); ctx.rotate(Math.PI / 4);
    ctx.fillStyle = paint === "pbr" ? pbr(1, 0.15, 1) : goldGradient(ctx, -14, 14); ctx.fillRect(-13, -13, 26, 26);
    ctx.fillStyle = paint === "pbr" ? pbr(0.4, 0.3, 0.2) : b; ctx.fillRect(-6, -6, 12, 12);
    ctx.restore();
  }
  // The mark and the name at the top.
  const brandY = TEX_H * 0.125;
  ctx.font = `700 ${Math.round(TEX_W * 0.062)}px ${SERIF}`;
  (ctx as CanvasRenderingContext2D & { letterSpacing?: string }).letterSpacing = "6px";
  const word = "MAGICMOBILE"; const wordW = ctx.measureText(word).width; const markS = TEX_W * 0.12;
  const startX = (TEX_W - (markS + 14 + wordW)) / 2;
  brandMark(ctx, startX, brandY, markS, paint);
  ctx.textBaseline = "middle"; ctx.textAlign = "left";
  ctx.fillStyle = paint === "pbr" ? pbr(0.5, 0.3, 0.4) : goldGradient(ctx, brandY + markS * 0.3, brandY + markS * 0.8);
  if (paint === "color") { ctx.shadowColor = "rgba(0,0,0,.8)"; ctx.shadowBlur = 10; ctx.shadowOffsetY = 3; }
  ctx.fillText(word, startX + markS + 14, brandY + markS * 0.56);
  ctx.shadowColor = "transparent"; (ctx as CanvasRenderingContext2D & { letterSpacing?: string }).letterSpacing = "0px";
  // The plate with the theme's name, under a medallion with its sigil.
  const px = TEX_W * 0.11, pw = TEX_W - px * 2, py = TEX_H * 0.735, ph = TEX_H * 0.088;
  const plate = new Path2D(); plate.roundRect(px, py, pw, ph, 14);
  if (paint === "pbr") { ctx.fillStyle = pbr(0.15, 0.4, 0.2); ctx.fill(plate); } else {
    const g = ctx.createLinearGradient(0, py, 0, py + ph); g.addColorStop(0, "#1b1512"); g.addColorStop(1, "#070506");
    ctx.fillStyle = g; ctx.fill(plate);
  }
  ctx.lineWidth = 4; ctx.strokeStyle = paint === "pbr" ? pbr(1, 0.18, 1) : goldGradient(ctx, py, py + ph); ctx.stroke(plate);
  let size = Math.round(TEX_W * 0.085);
  ctx.font = `800 ${size}px ${SERIF}`;
  while (ctx.measureText(spec.title).width > pw - 40 && size > 30) { size -= 2; ctx.font = `800 ${size}px ${SERIF}`; }
  ctx.textAlign = "center"; ctx.textBaseline = "middle";
  ctx.fillStyle = paint === "pbr" ? pbr(0.5, 0.32, 0.35) : goldGradient(ctx, py + ph * 0.25, py + ph * 0.8);
  if (paint === "color") { ctx.shadowColor = "rgba(255,200,110,.55)"; ctx.shadowBlur = 14; }
  ctx.fillText(spec.title, TEX_W / 2, py + ph * 0.56);
  ctx.shadowColor = "transparent"; ctx.shadowBlur = 0;
  if (spec.count) {
    ctx.font = `700 ${Math.round(TEX_W * 0.038)}px -apple-system, "Segoe UI", system-ui, sans-serif`;
    (ctx as CanvasRenderingContext2D & { letterSpacing?: string }).letterSpacing = "3px";
    ctx.fillStyle = paint === "pbr" ? pbr(0.2, 0.4, 0.3) : "rgba(255,240,214,.82)";
    ctx.fillText(spec.count.toUpperCase(), TEX_W / 2, py + ph + TEX_H * 0.03);
    (ctx as CanvasRenderingContext2D & { letterSpacing?: string }).letterSpacing = "0px";
  }
  const mx = TEX_W / 2, my = py - TEX_W * 0.02, mr = TEX_W * 0.085;
  ctx.beginPath(); ctx.arc(mx, my, mr, 0, Math.PI * 2);
  if (paint === "pbr") { ctx.fillStyle = pbr(0.4, 0.3, 0.6); ctx.fill(); } else {
    const g = ctx.createRadialGradient(mx, my - mr * 0.4, mr * 0.1, mx, my, mr); g.addColorStop(0, b); g.addColorStop(1, "#0a0709");
    ctx.fillStyle = g; ctx.fill();
  }
  ctx.lineWidth = 5; ctx.strokeStyle = paint === "pbr" ? pbr(1, 0.15, 1) : goldGradient(ctx, my - mr, my + mr); ctx.stroke();
  ctx.save(); ctx.translate(mx - mr * 0.62, my - mr * 0.62); ctx.scale((mr * 1.24) / 24, (mr * 1.24) / 24);
  ctx.lineWidth = 1.5; ctx.lineCap = "round"; ctx.lineJoin = "round";
  ctx.strokeStyle = paint === "pbr" ? pbr(1, 0.15, 1) : "#ffe7a6";
  if (paint === "color") { ctx.shadowColor = "rgba(255,210,120,.9)"; ctx.shadowBlur = 12; }
  ctx.stroke(new Path2D(spec.sigil));
  ctx.restore();
  // A small notch where the tear starts.
  const ny = (1 - TEAR) * TEX_H;
  ctx.fillStyle = paint === "pbr" ? pbr(0, 0.5, 0) : "rgba(0,0,0,.75)";
  ctx.beginPath(); ctx.moveTo(0, ny - 10); ctx.lineTo(16, ny); ctx.lineTo(0, ny + 10); ctx.fill();
  crimps(ctx, paint, spec.colors);
}

function drawBack(ctx: CanvasRenderingContext2D, spec: PackSpec, paint: Paint) {
  const [a, b] = spec.colors;
  if (paint === "pbr") { ctx.fillStyle = pbr(0.8, 0.25, 1); ctx.fillRect(0, 0, TEX_W, TEX_H); } else {
    const g = ctx.createLinearGradient(0, 0, TEX_W, TEX_H); g.addColorStop(0, a); g.addColorStop(0.6, "#0b090c"); g.addColorStop(1, b);
    ctx.fillStyle = g; ctx.fillRect(0, 0, TEX_W, TEX_H);
    ctx.globalAlpha = 0.16;
    for (let y = 0; y < TEX_H; y += 150) for (let x = (y / 150) % 2 ? -40 : 35; x < TEX_W; x += 150) brandMark(ctx, x, y + 40, 80, "color");
    ctx.globalAlpha = 1;
  }
  brandMark(ctx, TEX_W / 2 - 110, TEX_H / 2 - 110, 220, paint);
  crimps(ctx, paint, spec.colors);
}

/** A dark studio with a few soft warm panels off to the sides: the foil catches them as it turns, the art stays readable. */
function studio(): THREE.Scene {
  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x0b0807);
  const panel = (color: number, intensity: number, w: number, h: number, x: number, y: number, z: number) => {
    const mesh = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ color: new THREE.Color(color).multiplyScalar(intensity), side: THREE.DoubleSide }));
    mesh.position.set(x, y, z); mesh.lookAt(0, 0, 0); scene.add(mesh);
  };
  panel(0xffe2b0, 2.2, 3, 6, -6, 2, 3);
  panel(0xffb070, 1.6, 2, 5, 6, -1, 2);
  panel(0xfff4e0, 0.45, 8, 1.2, 0, 6, 1);
  panel(0x8fb4ff, 0.5, 6, 2, 0, -5, -2);
  return scene;
}

/** Light rays fanning up from the bottom middle, for the burst out of the opened pack. */
function raysTexture() {
  const c = document.createElement("canvas"); c.width = 512; c.height = 512;
  const ctx = c.getContext("2d")!;
  ctx.filter = "blur(7px)";
  const g = ctx.createRadialGradient(256, 512, 0, 256, 512, 500);
  g.addColorStop(0, "rgba(255,248,220,1)"); g.addColorStop(0.35, "rgba(255,214,140,.55)"); g.addColorStop(1, "rgba(255,180,90,0)");
  ctx.fillStyle = g;
  for (let i = 0; i < 11; i++) {
    const a = -Math.PI / 2 + (i - 5) * 0.19 + (i % 2 ? 0.03 : -0.02), w = 0.025 + (i % 3) * 0.018;
    ctx.beginPath(); ctx.moveTo(256, 512);
    ctx.lineTo(256 + Math.cos(a - w) * 700, 512 + Math.sin(a - w) * 700); ctx.lineTo(256 + Math.cos(a + w) * 700, 512 + Math.sin(a + w) * 700);
    ctx.fill();
  }
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

function glowTexture() {
  const c = document.createElement("canvas"); c.width = c.height = 128;
  const ctx = c.getContext("2d")!;
  const g = ctx.createRadialGradient(64, 64, 0, 64, 64, 64);
  g.addColorStop(0, "rgba(255,255,255,1)"); g.addColorStop(0.25, "rgba(255,236,190,.8)"); g.addColorStop(1, "rgba(255,200,120,0)");
  ctx.fillStyle = g; ctx.fillRect(0, 0, 128, 128);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

// One pack

interface PaintSet { color: HTMLCanvasElement; pbr: HTMLCanvasElement; texture: THREE.CanvasTexture; maps: THREE.CanvasTexture;
  draw: (ctx: CanvasRenderingContext2D, paint: Paint) => void }

class Pack {
  readonly group = new THREE.Group();
  readonly turn = new THREE.Group();
  readonly strip = new THREE.Group();
  readonly materials: THREE.MeshPhysicalMaterial[] = [];
  readonly hits: THREE.Mesh[] = [];
  private readonly strips: Pouch[];
  private readonly canvases: PaintSet[] = [];
  art?: HTMLImageElement;
  // Motion state
  rx = 0; ry = 0; lift = 0; tx = 0; ty = 0; tlift = 0; phase = Math.random() * 6;
  tear = 0; torn = false;

  constructor(readonly spec: PackSpec, readonly index: number, env: THREE.Texture) {
    const face = this.paintSet((ctx, paint) => drawFace(ctx, spec, this.art, paint));
    const back = this.paintSet((ctx, paint) => drawBack(ctx, spec, paint));
    const make = (set: typeof face) => {
      const m = new THREE.MeshPhysicalMaterial({
        map: set.texture, roughnessMap: set.maps, metalnessMap: set.maps, iridescenceMap: set.maps, clearcoatMap: set.maps, roughness: 1, metalness: 1,
        iridescence: 0.9, iridescenceIOR: 1.6, iridescenceThicknessRange: [220, 640], clearcoat: 0.6, clearcoatRoughness: 0.18,
        envMap: env, envMapIntensity: 1.25, side: THREE.FrontSide,
      });
      this.materials.push(m);
      return m;
    };
    const faceM = make(face), backM = make(back);
    const body = [pouch(() => 0, tearV, BODY_ROWS, 1), pouch(() => 0, tearV, BODY_ROWS, -1)];
    this.strips = [pouch(tearV, () => 1, STRIP_ROWS, 1), pouch(tearV, () => 1, STRIP_ROWS, -1)];
    body.forEach((p, i) => { const mesh = new THREE.Mesh(p.geometry, i ? backM : faceM); mesh.userData.pack = index; this.turn.add(mesh); this.hits.push(mesh); });
    this.strips.forEach((p, i) => { const mesh = new THREE.Mesh(p.geometry, i ? backM : faceM); mesh.userData.pack = index; this.strip.add(mesh); this.hits.push(mesh); });
    this.turn.add(this.strip);
    this.group.add(this.turn);
    if (spec.art) {
      const img = new Image(); img.crossOrigin = "anonymous"; img.decoding = "async";
      img.onload = () => { this.art = img; this.repaint(); };
      img.src = spec.art;
    }
  }

  private paintSet(draw: PaintSet["draw"]): PaintSet {
    const color = document.createElement("canvas"), maps = document.createElement("canvas");
    color.width = maps.width = TEX_W; color.height = maps.height = TEX_H;
    const texture = new THREE.CanvasTexture(color); texture.colorSpace = THREE.SRGBColorSpace; texture.anisotropy = 8;
    const set: PaintSet = { color, pbr: maps, texture, maps: new THREE.CanvasTexture(maps), draw };
    this.canvases.push(set);
    this.paint(set);
    return set;
  }

  private paint(set: PaintSet) {
    set.draw(set.color.getContext("2d")!, "color"); set.draw(set.pbr.getContext("2d")!, "pbr");
    set.texture.needsUpdate = true; set.maps.needsUpdate = true;
  }

  repaint() { this.canvases.forEach((set) => this.paint(set)); }

  /** Peels the strip back from the left as far as `p` (0–1): the torn part swings up around the tear front and curls toward you. */
  peel(p: number) {
    const front = Math.min(1, p * 1.3);
    const fx = (front - 0.5) * PW, fy = (tearV(front) - 0.5) * PH;
    for (const s of this.strips) {
      const attr = s.geometry.getAttribute("position") as THREE.BufferAttribute;
      const out = attr.array as Float32Array;
      for (let k = 0; k < s.us.length; k++) {
        const x0 = s.base[k * 3]!, y0 = s.base[k * 3 + 1]!, z0 = s.base[k * 3 + 2]!;
        const lead = front - s.us[k]!;
        if (lead <= 0) { out[k * 3] = x0; out[k * 3 + 1] = y0; out[k * 3 + 2] = z0; continue; }
        const a = Math.min(1, lead * 2.2);
        // Toward you around the tear line, a little.
        const ry = y0 - s.hinge[k]!;
        const th = a * 0.45 + ry * 0.8 * a;
        const y1 = s.hinge[k]! + ry * Math.cos(th) - z0 * Math.sin(th);
        const z1 = ry * Math.sin(th) + z0 * Math.cos(th);
        // Up and away around the tear front: further from the front, further it has swung.
        const phi = -a * 0.2;
        const dx = x0 - fx, dy = y1 - fy;
        out[k * 3] = fx + dx * Math.cos(phi) - dy * Math.sin(phi);
        out[k * 3 + 1] = fy + dx * Math.sin(phi) + dy * Math.cos(phi) + a * 0.06;
        out[k * 3 + 2] = z1 + a * 0.04;
      }
      attr.needsUpdate = true;
      s.geometry.computeVertexNormals();
    }
  }

  fade(opacity: number) {
    for (const m of this.materials) { m.transparent = opacity < 1; m.opacity = opacity; }
  }

  dispose() {
    this.hits.forEach((m) => m.geometry.dispose());
    this.materials.forEach((m) => m.dispose());
    this.canvases.forEach((c) => { c.texture.dispose(); c.maps.dispose(); });
  }
}

// The scene

export class PackScene {
  private readonly renderer: THREE.WebGLRenderer;
  private readonly scene = new THREE.Scene();
  private readonly camera = new THREE.PerspectiveCamera(26, 1, 0.1, 50);
  private readonly packs: Pack[];
  private readonly env: THREE.Texture;
  private readonly key = new THREE.DirectionalLight(0xfff1dc, 2.4);
  private readonly rim = new THREE.PointLight(0xff9a4a, 6, 6);
  private readonly glow: THREE.Sprite;
  private readonly front: THREE.Sprite;
  private readonly rays: THREE.Sprite;
  private readonly raysTex = raysTexture();
  private readonly sparks: THREE.Points;
  private readonly sparkVel: Float32Array;
  private readonly sparkLife: Float32Array;
  private readonly glowTex = glowTexture();
  private readonly raycaster = new THREE.Raycaster();
  private readonly observer: ResizeObserver;
  private frame = 0;
  private last = performance.now();
  private lastActive = performance.now();
  private pointer?: THREE.Vector2;
  private world = new THREE.Vector3();
  private hover?: number;
  private chosen?: number;
  private chosenAt = 0;
  private drag?: { x: number; sx: number; sy: number; rip: boolean; moved: boolean };
  private auto = false;
  private ripStarted = false;
  private openedAt?: number;
  /** Seconds of scene time; `timeScale` below 1 plays the opening in slow motion (for checking it). */
  private clock = 0;
  timeScale = 1;
  private openedSent = false;
  private disposed = false;
  private hintAt = performance.now() + 900;

  constructor(private readonly host: HTMLElement, specs: PackSpec[], private readonly mode: "choose" | "tear", private readonly still: boolean,
    private readonly events: PackSceneEvents) {
    this.renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true, powerPreference: "high-performance" });
    this.renderer.setPixelRatio(Math.min(devicePixelRatio || 1, 2));
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping; this.renderer.toneMappingExposure = 1.08;
    this.renderer.outputColorSpace = THREE.SRGBColorSpace;
    const canvas = this.renderer.domElement;
    canvas.className = "p3dcanvas";
    host.prepend(canvas);
    const pmrem = new THREE.PMREMGenerator(this.renderer);
    this.env = pmrem.fromScene(studio(), 0.02).texture;
    pmrem.dispose();
    this.scene.add(new THREE.AmbientLight(0xffffff, 0.15));
    this.key.position.set(1.5, 2, 4); this.scene.add(this.key);
    this.rim.position.set(-1.6, 1.2, -1.2); this.scene.add(this.rim);
    this.packs = specs.map((spec, i) => new Pack(spec, i, this.env));
    this.packs.forEach((p) => this.scene.add(p.group));
    const glowMaterial = (color: number) => new THREE.SpriteMaterial({ map: this.glowTex, color, blending: THREE.AdditiveBlending, depthWrite: false, transparent: true, opacity: 0 });
    this.glow = new THREE.Sprite(glowMaterial(0xffd890)); this.front = new THREE.Sprite(glowMaterial(0xfff4d6));
    this.rays = new THREE.Sprite(new THREE.SpriteMaterial({ map: this.raysTex, color: 0xffe6b0, blending: THREE.AdditiveBlending, depthWrite: false, transparent: true, opacity: 0 }));
    this.rays.center.set(0.5, 0);
    this.scene.add(this.glow, this.front, this.rays);
    const N = 140;
    const sparkGeo = new THREE.BufferGeometry();
    sparkGeo.setAttribute("position", new THREE.BufferAttribute(new Float32Array(N * 3).fill(-99), 3));
    this.sparks = new THREE.Points(sparkGeo, new THREE.PointsMaterial({ map: this.glowTex, size: 0.05, color: 0xffe2a0, blending: THREE.AdditiveBlending,
      depthWrite: false, transparent: true }));
    this.sparkVel = new Float32Array(N * 3); this.sparkLife = new Float32Array(N);
    this.scene.add(this.sparks);
    this.layout();
    this.observer = new ResizeObserver(() => this.layout());
    this.observer.observe(host);
    canvas.addEventListener("pointermove", this.onMove);
    canvas.addEventListener("pointerdown", this.onDown);
    canvas.addEventListener("pointerup", this.onUp);
    canvas.addEventListener("pointercancel", this.onUp);
    canvas.addEventListener("pointerleave", this.onLeave);
    if (mode === "tear" && still) this.openNow();
    this.frame = requestAnimationFrame(this.tick);
  }

  /** Opens the sealed pack as if torn (keyboard, the hidden button, or a tap). */
  rip() { if (this.mode === "tear" && !this.packs[0]!.torn) { this.auto = true; this.startRip(); } }
  choose(index: number) { if (this.mode === "choose" && this.chosen === undefined) this.pick(index); }

  /** A pack's box on screen, in CSS pixels relative to the canvas. */
  packRect(index: number) {
    const pack = this.packs[index];
    if (!pack) return undefined;
    const box = this.renderer.domElement.getBoundingClientRect();
    const pts = [[-PW / 2, -PH / 2], [PW / 2, PH / 2]].map(([x, y]) => new THREE.Vector3(x, y, 0).add(pack.group.position).project(this.camera));
    const sx = (v: THREE.Vector3) => ((v.x + 1) / 2) * box.width, sy = (v: THREE.Vector3) => ((1 - v.y) / 2) * box.height;
    return { left: sx(pts[0]!), top: sy(pts[1]!), width: sx(pts[1]!) - sx(pts[0]!), height: sy(pts[0]!) - sy(pts[1]!) };
  }

  private layout() {
    const w = Math.max(1, this.host.clientWidth), h = Math.max(1, this.host.clientHeight);
    this.renderer.setSize(w, h, false);
    this.camera.aspect = w / h;
    const n = this.packs.length;
    const cols = this.mode === "tear" ? 1 : w / h >= 1.25 || n <= 2 ? n : 2;
    const rows = Math.ceil(n / cols);
    const gap = 0.3;
    this.packs.forEach((p, i) => {
      const c = i % cols, r = Math.floor(i / cols);
      const inRow = Math.min(cols, n - r * cols);
      p.group.position.set((c - (inRow - 1) / 2) * (PW + gap), ((rows - 1) / 2 - r) * (PH + gap), 0);
    });
    const cw = cols * PW + (cols - 1) * gap + 0.25, ch = rows * PH + (rows - 1) * gap + 0.35;
    const tan = Math.tan(THREE.MathUtils.degToRad(this.camera.fov / 2));
    const d = Math.max(ch / 2 / tan, cw / 2 / (tan * this.camera.aspect)) * (this.mode === "tear" ? 0.98 : 1.04);
    this.camera.position.set(0, 0, d);
    this.camera.lookAt(0, 0, 0);
    this.camera.updateProjectionMatrix();
    this.wake();
  }

  private wake() { this.lastActive = performance.now(); }

  private setPointer(e: PointerEvent) {
    const box = this.renderer.domElement.getBoundingClientRect();
    this.pointer = new THREE.Vector2(((e.clientX - box.left) / box.width) * 2 - 1, -((e.clientY - box.top) / box.height) * 2 + 1);
    this.raycaster.setFromCamera(this.pointer, this.camera);
    this.raycaster.ray.intersectPlane(new THREE.Plane(new THREE.Vector3(0, 0, 1), 0), this.world);
    return this.raycaster.intersectObjects(this.packs.flatMap((p) => p.hits), false)[0];
  }

  private onMove = (e: PointerEvent) => {
    const hit = this.setPointer(e);
    this.wake();
    if (this.mode === "choose") {
      this.hover = hit ? (hit.object.userData.pack as number) : undefined;
      this.renderer.domElement.style.cursor = this.hover !== undefined && this.chosen === undefined ? "pointer" : "";
    }
    const d = this.drag;
    if (!d) return;
    if (Math.hypot(e.clientX - d.sx, e.clientY - d.sy) > 6) d.moved = true;
    if (d.rip && d.moved && !this.auto) {
      const p = clamp(Math.abs(this.world.x - d.x) / (PW * 0.8), 0, 1);
      if (!this.ripStarted && p > 0.04) { this.ripStarted = true; this.events.rip?.(); }
      const pack = this.packs[0]!;
      pack.tear = Math.max(pack.tear, p);
      if (pack.tear >= 0.6) { this.auto = true; this.startRip(); }
    }
  };

  private onDown = (e: PointerEvent) => {
    const hit = this.setPointer(e);
    this.wake();
    const rip = this.mode === "tear" && hit !== undefined && (hit.uv?.y ?? 0) > 0.68;
    this.drag = { x: this.world.x, sx: e.clientX, sy: e.clientY, rip, moved: false };
    try { this.renderer.domElement.setPointerCapture(e.pointerId); } catch { /* not every pointer */ }
  };

  private onUp = (e: PointerEvent) => {
    const d = this.drag; this.drag = undefined;
    if (!d) return;
    if (this.mode === "choose") {
      if (!d.moved) { const hit = this.setPointer(e); if (hit) this.pick(hit.object.userData.pack as number); }
      return;
    }
    if (!d.moved) this.rip();
  };

  private onLeave = () => { if (!this.drag) { this.pointer = undefined; this.hover = undefined; } };

  private pick(index: number) {
    if (this.chosen !== undefined) return;
    this.chosen = index; this.chosenAt = performance.now();
    window.setTimeout(() => { if (!this.disposed) this.events.choose?.(index); }, this.still ? 0 : 420);
  }

  private startRip() {
    if (!this.ripStarted) { this.ripStarted = true; this.events.rip?.(); }
  }

  private openNow() {
    const pack = this.packs[0]!;
    pack.tear = 1; pack.torn = true; pack.group.visible = false;
    this.openedSent = true;
    window.setTimeout(() => { if (!this.disposed) this.events.opened?.(); }, 0);
  }

  private spawnSpark(x: number, y: number, z: number, burst = false) {
    const pos = this.sparks.geometry.getAttribute("position") as THREE.BufferAttribute;
    const arr = pos.array as Float32Array;
    const i = this.sparkLife.findIndex((l) => l <= 0);
    if (i < 0) return;
    arr[i * 3] = x; arr[i * 3 + 1] = y; arr[i * 3 + 2] = z;
    const speed = burst ? 1.6 : 0.9;
    this.sparkVel[i * 3] = (Math.random() - 0.3) * speed; this.sparkVel[i * 3 + 1] = (0.5 + Math.random()) * speed; this.sparkVel[i * 3 + 2] = Math.random() * speed * 0.8;
    this.sparkLife[i] = 0.5 + Math.random() * 0.6;
  }

  private tick = (now: number) => {
    if (this.disposed) return;
    this.frame = requestAnimationFrame(this.tick);
    const idle = now - this.lastActive > 2500 && !this.drag && this.openedAt === undefined && this.packs.every((p) => !p.tear || p.torn);
    if (idle && now - this.last < 32) return; // 30 a second at rest
    const dt = Math.min(0.05, (now - this.last) / 1000) * this.timeScale;
    this.last = now;
    this.clock += dt;
    const t = now / 1000;
    const moving = !this.still;

    // The key light follows the pointer, so the foil flashes as you move.
    const lx = this.pointer ? this.pointer.x * 3 : Math.sin(t * 0.4) * 1.5, ly = this.pointer ? this.pointer.y * 2.5 + 1 : 1.6;
    this.key.position.lerp(new THREE.Vector3(lx, ly, 4), 1 - Math.exp(-dt * 6));

    this.packs.forEach((pack, i) => {
      const at = pack.group.position;
      let tx = 0, ty = 0, lift = 0;
      if (this.pointer && this.chosen === undefined) {
        const mine = this.mode === "tear" || this.hover === i;
        if (mine) { tx = clamp(-(this.world.y - at.y) * 0.28, -0.3, 0.3); ty = clamp((this.world.x - at.x) * 0.5, -0.42, 0.42); }
        if (this.mode === "choose" && this.hover === i) lift = 1;
      }
      if (moving && this.chosen === undefined) { tx += Math.sin(t * 0.9 + pack.phase) * 0.035; ty += Math.sin(t * 0.7 + pack.phase * 1.3) * 0.06; }
      const k = 1 - Math.exp(-dt * 8);
      pack.rx += (tx - pack.rx) * k; pack.ry += (ty - pack.ry) * k; pack.lift += (lift - pack.lift) * k;
      let y = pack.lift * 0.1 + (moving ? Math.sin(t * 1.1 + pack.phase) * 0.018 : 0), z = pack.lift * 0.18, scale = 1 + pack.lift * 0.03;
      // Choosing: the chosen pack comes forward, the others sink and fade.
      if (this.chosen !== undefined) {
        const c = ease((now - this.chosenAt) / 420);
        if (i === this.chosen) { z += c * 0.9; scale += c * 0.06; } else { y -= c * 0.6; pack.fade(1 - c); }
      }
      pack.turn.position.set(0, y, z); pack.turn.scale.setScalar(scale);
      pack.turn.rotation.set(pack.rx, pack.ry, 0);
    });

    if (this.mode === "tear") this.tearFrame(now, dt);
    this.updateSparks(dt);
    this.renderer.render(this.scene, this.camera);
  };

  private tearFrame(now: number, dt: number) {
    const pack = this.packs[0]!;
    const turn = pack.turn;
    if (!pack.torn) {
      if (this.auto) pack.tear = Math.min(1, pack.tear + dt * 2.4);
      else if (!this.drag && pack.tear > 0) pack.tear = Math.max(0, pack.tear - dt * 2.5);
      pack.peel(pack.tear);
      const u = Math.min(1, pack.tear * 1.3);
      const local = new THREE.Vector3((u - 0.5) * PW, (tearV(u) - 0.5) * PH, 0.06);
      if (pack.tear > 0.01) {
        const world = turn.localToWorld(local.clone());
        this.front.position.copy(world); this.front.scale.setScalar(0.22 + Math.random() * 0.05);
        (this.front.material as THREE.SpriteMaterial).opacity = 0.9;
        if (Math.random() < 0.9) this.spawnSpark(world.x, world.y, world.z);
        this.glow.position.copy(turn.localToWorld(new THREE.Vector3((u / 2 - 0.5) * PW, (TEAR - 0.5) * PH, 0)));
        this.glow.scale.set(PW * 1.3 * u + 0.1, 0.32, 1);
        (this.glow.material as THREE.SpriteMaterial).opacity = Math.min(0.85, pack.tear);
        this.hintAt = now + 3500;
      } else if (now > this.hintAt) {
        // An idle pack shows where to tear: a light runs along the line.
        const h = (now - this.hintAt) / 1100;
        if (h > 1) this.hintAt = now + 2200;
        const world = turn.localToWorld(new THREE.Vector3((ease(h) - 0.5) * PW, (tearV(ease(h)) - 0.5) * PH, 0.07));
        this.front.position.copy(world); this.front.scale.setScalar(0.18);
        (this.front.material as THREE.SpriteMaterial).opacity = Math.sin(Math.PI * clamp(h, 0, 1)) * 0.8;
        this.wake();
      } else (this.front.material as THREE.SpriteMaterial).opacity = 0;
      if (pack.tear >= 1) {
        pack.torn = true; this.openedAt = this.clock;
        const at = turn.localToWorld(new THREE.Vector3(0, (TEAR - 0.5) * PH, 0.05));
        for (let i = 0; i < 46; i++) this.spawnSpark(at.x + (Math.random() - 0.5) * PW, at.y, at.z, true);
      }
      return;
    }
    if (this.openedAt === undefined) return;
    const s = this.clock - this.openedAt;
    // The strip flies off, light bursts from the opening, the pack drops away.
    const f = ease(s / 0.7);
    pack.strip.position.set(f * 0.9, f * 1.3, f * 0.5); pack.strip.rotation.set(0, 0, -f * 1.1);
    pack.strip.visible = s < 0.75;
    // A flash at the opening, then rays rise out of it while the pack holds still; then it drops away.
    const glow = this.glow.material as THREE.SpriteMaterial;
    glow.opacity = s < 0.12 ? 1 : Math.max(0, 1 - (s - 0.12) / 0.5);
    this.glow.scale.set(PW * 1.25, 0.28 + ease(s / 0.3) * 0.25, 1);
    if (s < 0.05) this.rays.position.copy(pack.turn.localToWorld(new THREE.Vector3(0, (TEAR - 0.5) * PH, 0)));
    const r = ease(s / 0.45);
    this.rays.scale.set(PW * (0.8 + r * 0.9), PH * (0.15 + r * 0.6), 1);
    (this.rays.material as THREE.SpriteMaterial).opacity = (s < 0.45 ? r : Math.max(0, 1 - (s - 0.45) / 0.4)) * 0.75;
    (this.front.material as THREE.SpriteMaterial).opacity = Math.max(0, 0.9 - s * 3);
    const drop = ease((s - 0.5) / 0.7);
    pack.group.position.y = -drop * 2.6; pack.group.rotation.x = drop * 0.35;
    if (s > 0.75) pack.fade(Math.max(0, 1 - (s - 0.75) / 0.45));
    if (s > 1.0 && !this.openedSent) { this.openedSent = true; this.events.opened?.(); }
    if (s > 1.4) { pack.group.visible = false; this.openedAt = undefined; }
    this.wake();
  }

  private updateSparks(dt: number) {
    const pos = this.sparks.geometry.getAttribute("position") as THREE.BufferAttribute;
    const arr = pos.array as Float32Array;
    let any = false;
    for (let i = 0; i < this.sparkLife.length; i++) {
      if (this.sparkLife[i]! <= 0) continue;
      any = true;
      this.sparkLife[i]! -= dt;
      if (this.sparkLife[i]! <= 0) { arr[i * 3 + 1] = -99; continue; }
      this.sparkVel[i * 3 + 1]! -= dt * 2.2;
      arr[i * 3] += this.sparkVel[i * 3]! * dt; arr[i * 3 + 1] += this.sparkVel[i * 3 + 1]! * dt; arr[i * 3 + 2] += this.sparkVel[i * 3 + 2]! * dt;
    }
    if (any) { pos.needsUpdate = true; this.wake(); }
  }

  dispose() {
    this.disposed = true;
    cancelAnimationFrame(this.frame);
    this.observer.disconnect();
    const canvas = this.renderer.domElement;
    canvas.removeEventListener("pointermove", this.onMove); canvas.removeEventListener("pointerdown", this.onDown);
    canvas.removeEventListener("pointerup", this.onUp); canvas.removeEventListener("pointercancel", this.onUp); canvas.removeEventListener("pointerleave", this.onLeave);
    this.packs.forEach((p) => p.dispose());
    this.sparks.geometry.dispose(); (this.sparks.material as THREE.Material).dispose();
    (this.glow.material as THREE.Material).dispose(); (this.front.material as THREE.Material).dispose();
    (this.rays.material as THREE.Material).dispose(); this.raysTex.dispose();
    this.glowTex.dispose(); this.env.dispose();
    this.renderer.dispose();
    this.renderer.forceContextLoss();
    canvas.remove();
  }
}
