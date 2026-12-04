/**
 * The draft's booster packs in real 3D (three.js; Caleb, 2026-12-03: "the same quality as any pack opening game"): a
 * sealed foil pouch, puffed in the middle and pinched where it meets the heat seals, whose ends are ribbed and cut in a
 * zigzag, like a real booster. The foil is the pack's own colour with marbled light and a thin-film sheen; the frame,
 * lettering, emblem and mark are pressed into it (a bump map), not printed art. The back has the fin seal down the middle.
 * A dotted line under the top seal shows where to tear: the rip follows your drag with light along the seam, the strip
 * curls away, warm light pours up out of the opening, the cards slide up out of the pack as it drops away, and the stack
 * comes forward for the screen to deal them out (`opened` gives its box). Choose mode stands the offered packs side by side
 * on one canvas. Everything is painted on 2D canvases (colour; roughness, metalness and iridescence; height), so no
 * image assets ship. Frames drop to 30 a second while nothing moves.
 */
import * as THREE from "three";
import { BRAND_MARK } from "../brandMarkPaths";
import { PACK_EMBLEM_BOX } from "./packEmblems";

export interface PackSpec {
  title: string; count?: string; colors: [string, string]; emblem: string; prism?: boolean; gold?: boolean;
  /** The card back picture. Given, a torn pack's cards slide up out of it. */
  back?: string;
}
/** A box on screen in CSS pixels, relative to the viewport. */
export interface PackRect { left: number; top: number; width: number; height: number }
export interface PackSceneEvents {
  choose?: (index: number) => void;
  /** The pack is open; `from` is where its card stack stands, for the screen to deal the cards from. */
  opened?: (from?: PackRect) => void;
  rip?: () => void;
}

/** The pouch in pack units; SEAL is each heat seal's share of the height, TEAR the line the top tears along (v, 0 bottom). */
const PW = 1, PH = 1.62, SEAL = 0.056, TEAR = 0.905;
const TEX_W = 640, TEX_H = Math.round(TEX_W * PH / PW);
const COLS = 96, BODY_ROWS = 96, STRIP_ROWS = 12;
/** The cards inside: a real card's shape, as wide as fits the pouch with room to spare; STACK of them are drawn. */
const CW = 0.8, CH = CW * 680 / 488, STACK = 5;
const SERIF = "\"Source Serif 4 Variable\", \"Iowan Old Style\", Georgia, serif";
const SANS = "-apple-system, \"Segoe UI\", system-ui, sans-serif";

const clamp = (x: number, a: number, b: number) => Math.min(b, Math.max(a, x));
const smooth = (a: number, b: number, x: number) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const ease = (t: number) => 1 - (1 - clamp(t, 0, 1)) ** 3;
/** The jagged line the pack tears along, as v (0 bottom, 1 top) for each u across. */
const tearV = (u: number) => TEAR + 0.004 * Math.sin(u * 83) + 0.0025 * Math.sin(u * 29 + 1.3);
/** 1 in the puffed body, 0 on the flat seals. */
const filled = (v: number) => smooth(SEAL, SEAL + 0.1, v) * smooth(SEAL, SEAL + 0.1, 1 - v);

/** How far the pouch puffs out at (u, v): flat at the seals and the side edges, full in the middle, with soft crinkles. */
function bulge(u: number, v: number) {
  const across = Math.max(0, 1 - Math.abs(2 * u - 1) ** 2.6) ** 0.45;
  const body = filled(v);
  const wrinkle = 0.0016 * Math.sin(u * 31 + v * 9) * Math.sin(v * 21 + u * 4) * body;
  const seal = v < SEAL || v > 1 - SEAL ? 0.0016 * Math.sin(u * 11 + (v > 0.5 ? 1.7 : 0)) : 0;
  return 0.072 * across * body + wrinkle + seal;
}
/** The puffed body draws its sides in a little; the flat seals keep their full width. */
const pinch = (v: number) => 1 - 0.034 * filled(v);

interface Pouch { geometry: THREE.BufferGeometry; base: Float32Array; us: Float32Array; hinge: Float32Array }

function pouch(vFrom: (u: number) => number, vTo: (u: number) => number, rows: number, side: 1 | -1): Pouch {
  const count = (COLS + 1) * (rows + 1);
  const pos = new Float32Array(count * 3), uv = new Float32Array(count * 2), us = new Float32Array(count), hinge = new Float32Array(count);
  let k = 0;
  for (let j = 0; j <= rows; j++) for (let i = 0; i <= COLS; i++, k++) {
    const u = i / COLS; const a = vFrom(u), b = vTo(u); const v = a + (b - a) * (j / rows);
    pos[k * 3] = (u - 0.5) * PW * pinch(v); pos[k * 3 + 1] = (v - 0.5) * PH; pos[k * 3 + 2] = side * bulge(u, v);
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

// Painting. Each face is painted three times: "color", "pbr" (R iridescence, G roughness, B metalness) and "bump"
// (height: 128 flat, lighter raised), so the pressed lettering and the seal ribs catch the light.

type Paint = "color" | "pbr" | "bump";
type Ctx = CanvasRenderingContext2D & { letterSpacing?: string };
const pbr = (iri: number, rough: number, metal: number) => `rgb(${Math.round(iri * 255)},${Math.round(rough * 255)},${Math.round(metal * 255)})`;
const grey = (h: number, a = 1) => `rgba(${h},${h},${h},${a})`;
const rgbOf = (hex: string) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
const mix = (a: string, b: string, t: number) => {
  const x = rgbOf(a), y = rgbOf(b);
  return `#${x.map((c, i) => Math.round(c + (y[i]! - c) * t).toString(16).padStart(2, "0")).join("")}`;
};
/** A small seeded random, so a pack's marbling and crinkles come out the same every time. */
function seeded(text: string) {
  let s = 2166136261;
  for (const ch of text) s = Math.imul(s ^ ch.charCodeAt(0), 16777619);
  return () => { s = Math.imul(s ^ (s >>> 15), 2246822507); s = Math.imul(s ^ (s >>> 13), 3266489909); s ^= s >>> 16; return (s >>> 0) / 4294967296; };
}

const sealTop = SEAL * TEX_H, sealBottom = TEX_H - SEAL * TEX_H;
const ink = (spec: PackSpec) => (spec.gold ? "#fff3d2" : "#f4e8d0");

/** The foil: the pack's colour with broad marbled light wandering down it (a prism pack runs through the rainbow). */
function foil(ctx: Ctx, spec: PackSpec, paint: Paint, w: number, h: number, rand: () => number) {
  const [a, b] = spec.colors;
  if (paint === "pbr") {
    ctx.fillStyle = spec.prism ? pbr(1, 0.2, 0.9) : pbr(0.55, 0.3, 0.86); ctx.fillRect(0, 0, w, h);
    // Rougher and smoother patches, so the highlights break up like real foil.
    ctx.save(); ctx.filter = `blur(${Math.round(w * 0.04)}px)`;
    for (let i = 0; i < 14; i++) {
      ctx.fillStyle = spec.prism ? pbr(1, 0.14 + rand() * 0.16, 0.9) : pbr(0.55, 0.2 + rand() * 0.2, 0.86);
      ctx.beginPath(); ctx.ellipse(rand() * w, rand() * h, w * (0.08 + rand() * 0.18), w * (0.05 + rand() * 0.12), rand() * 3, 0, Math.PI * 2); ctx.fill();
    }
    ctx.restore();
    return;
  }
  if (paint === "bump") {
    ctx.fillStyle = grey(128); ctx.fillRect(0, 0, w, h);
    // Soft crinkles all over, and the creases a puffed pouch makes where it is pinched into its seals.
    ctx.save(); ctx.filter = `blur(${Math.round(w * 0.022)}px)`; ctx.lineCap = "round";
    for (let i = 0; i < 26; i++) {
      ctx.strokeStyle = grey(rand() < 0.5 ? 255 : 0, 0.07 + rand() * 0.05); ctx.lineWidth = w * (0.03 + rand() * 0.06);
      const x = rand() * w, y = rand() * h, len = w * (0.15 + rand() * 0.35), ang = rand() * Math.PI;
      ctx.beginPath(); ctx.moveTo(x, y); ctx.lineTo(x + Math.cos(ang) * len, y + Math.sin(ang) * len); ctx.stroke();
    }
    ctx.restore();
    ctx.save(); ctx.filter = `blur(${Math.max(1, Math.round(w * 0.004))}px)`; ctx.lineCap = "round";
    const sy = SEAL * h;
    for (const [cx, cy, dir, down] of [[0, sy, 1, 1], [w, sy, -1, 1], [0, h - sy, 1, -1], [w, h - sy, -1, -1]] as const) {
      for (let i = 0; i < 4; i++) {
        const ang = (0.25 + i * 0.22 + rand() * 0.1) * down, len = w * (0.08 + rand() * 0.14);
        const x1 = cx + dir * Math.cos(ang) * len, y1 = cy + Math.sin(ang) * len;
        ctx.lineWidth = w * 0.008; ctx.strokeStyle = grey(255, 0.32); ctx.beginPath(); ctx.moveTo(cx, cy); ctx.lineTo(x1, y1); ctx.stroke();
        ctx.lineWidth = w * 0.006; ctx.strokeStyle = grey(0, 0.28); ctx.beginPath(); ctx.moveTo(cx, cy + 3 * down); ctx.lineTo(x1, y1 + 3 * down); ctx.stroke();
      }
    }
    // Short wrinkles running in from the side edges.
    for (let y = sy + h * 0.05; y < h - sy - h * 0.03; y += h * (0.05 + rand() * 0.05)) for (const [cx, dir] of [[0, 1], [w, -1]] as const) {
      const len = w * (0.03 + rand() * 0.06);
      ctx.lineWidth = w * 0.006; ctx.strokeStyle = grey(rand() < 0.5 ? 255 : 0, 0.22);
      ctx.beginPath(); ctx.moveTo(cx, y); ctx.lineTo(cx + dir * len, y + (rand() - 0.5) * h * 0.02); ctx.stroke();
    }
    ctx.restore();
    return;
  }
  const g = ctx.createLinearGradient(0, 0, w * 0.45, h);
  g.addColorStop(0, mix(a, b, 0.5)); g.addColorStop(0.55, a); g.addColorStop(1, mix(a, "#000000", 0.3));
  ctx.fillStyle = g; ctx.fillRect(0, 0, w, h);
  // Broad ribbons of light that swing across the pack as they fall, blurred into a soft marble.
  ctx.save(); ctx.filter = `blur(${Math.round(w * 0.07)}px)`; ctx.lineCap = "round";
  const bands = spec.prism ? ["#7ad8ff", "#ff9ad5", "#ffe58a", "#9affc8", "#b69cff", "#7ad8ff"] : [b, mix(a, "#000000", 0.4), mix(a, b, 0.55), mix(a, "#000000", 0.3), mix(b, "#ffffff", 0.25)];
  for (let i = 0; i < (spec.prism ? 8 : 5); i++) {
    ctx.strokeStyle = bands[i % bands.length]!; ctx.globalAlpha = spec.prism ? 0.75 : 0.35 + rand() * 0.25;
    ctx.lineWidth = w * (0.16 + rand() * 0.18);
    const x0 = (i / 5 + rand() * 0.2) * w, swing = w * (0.35 + rand() * 0.3) * (rand() < 0.5 ? -1 : 1);
    ctx.beginPath(); ctx.moveTo(x0, -h * 0.08);
    ctx.bezierCurveTo(x0 + swing, h * 0.3, x0 - swing, h * 0.7, x0 + swing * 0.4, h * 1.08);
    ctx.stroke();
  }
  ctx.restore();
}

/** A heat seal across the pouch: ribbed metal-bright foil with a flat band where it meets the body, cut in a zigzag. */
function seal(ctx: Ctx, spec: PackSpec, paint: Paint, w: number, y0: number, y1: number, outerTop: boolean) {
  const h = y1 - y0, band = Math.max(3, h * 0.16), inner = outerTop ? y1 - band : y0;
  if (paint === "pbr") { ctx.fillStyle = pbr(0, 0.4, 1); ctx.fillRect(0, y0, w, h); return; }
  if (paint === "bump") {
    ctx.fillStyle = grey(128); ctx.fillRect(0, y0, w, h);
    const step = Math.max(4, w / 100);
    ctx.save(); ctx.filter = "blur(0.8px)";
    for (let x = 0; x < w; x += step) { ctx.fillStyle = grey(176); ctx.fillRect(x, y0, step * 0.45, h); ctx.fillStyle = grey(84); ctx.fillRect(x + step * 0.5, y0, step * 0.45, h); }
    ctx.restore();
    ctx.fillStyle = grey(150); ctx.fillRect(0, inner, w, band);
    return;
  }
  const metal = spec.gold ? "#d9b062" : mix("#c9ccd3", spec.colors[0], 0.14);
  const g = ctx.createLinearGradient(0, y0, 0, y1);
  g.addColorStop(0, mix(metal, "#ffffff", 0.35)); g.addColorStop(0.4, metal); g.addColorStop(0.7, mix(metal, "#000000", 0.25)); g.addColorStop(1, mix(metal, "#ffffff", 0.2));
  ctx.fillStyle = g; ctx.fillRect(0, y0, w, h);
  const step = Math.max(4, w / 100);
  for (let x = 0; x < w; x += step) { ctx.fillStyle = "rgba(255,255,255,.12)"; ctx.fillRect(x, y0, step * 0.4, h); ctx.fillStyle = "rgba(0,0,0,.1)"; ctx.fillRect(x + step * 0.5, y0, step * 0.4, h); }
  ctx.fillStyle = "rgba(0,0,0,.22)"; ctx.fillRect(0, inner, w, band);
  ctx.fillStyle = "rgba(255,255,255,.35)"; ctx.fillRect(0, outerTop ? inner : inner + band - 1.5, w, 1.5);
  // The zigzag cut along the outer edge.
  ctx.save(); ctx.globalCompositeOperation = "destination-out"; ctx.fillStyle = "#000";
  const tooth = Math.max(4, w / 90), depth = Math.max(3, h * 0.12), edge = outerTop ? y0 : y1, sign = outerTop ? 1 : -1;
  ctx.beginPath(); ctx.moveTo(0, edge);
  for (let x = 0; x <= w + tooth; x += tooth) { ctx.lineTo(x + tooth / 2, edge + sign * depth); ctx.lineTo(x + tooth, edge); }
  ctx.lineTo(w + tooth, edge - sign * 4); ctx.lineTo(0, edge - sign * 4); ctx.fill();
  ctx.restore();
}

/** Raised work: ink colour, a satin finish, and height. */
function pressed(ctx: Ctx, spec: PackSpec, paint: Paint, alpha = 1) {
  const style = paint === "color" ? ink(spec) : paint === "pbr" ? pbr(0.25, 0.32, 0.55) : grey(240);
  ctx.fillStyle = style; ctx.strokeStyle = style; ctx.globalAlpha = paint === "color" ? alpha : 1;
  if (paint === "color") { ctx.shadowColor = "rgba(0,0,0,.35)"; ctx.shadowBlur = 3; ctx.shadowOffsetY = 1.5; }
  if (paint === "bump") ctx.filter = "blur(1.2px)";
}
function plain(ctx: Ctx) { ctx.globalAlpha = 1; ctx.shadowColor = "transparent"; ctx.shadowBlur = 0; ctx.shadowOffsetY = 0; ctx.filter = "none"; ctx.letterSpacing = "0px"; }

function sparkle(ctx: Ctx, x: number, y: number, r: number) {
  ctx.beginPath(); ctx.moveTo(x, y - r);
  ctx.quadraticCurveTo(x, y, x + r, y); ctx.quadraticCurveTo(x, y, x, y + r); ctx.quadraticCurveTo(x, y, x - r, y); ctx.quadraticCurveTo(x, y, x, y - r);
  ctx.fill();
}

function brandMark(ctx: Ctx, x: number, y: number, size: number) {
  ctx.save(); ctx.translate(x, y); ctx.scale(size / 1000, size / 1000);
  ctx.fill(new Path2D(BRAND_MARK.cardFrame)); ctx.fill(new Path2D(BRAND_MARK.sparkle)); ctx.fill(new Path2D(BRAND_MARK.monogram));
  ctx.restore();
}

function spaced(ctx: Ctx, text: string, x: number, y: number, font: string, spacing: number, maxW?: number) {
  ctx.font = font; ctx.letterSpacing = `${spacing}px`; ctx.textAlign = "center"; ctx.textBaseline = "middle";
  // letterSpacing adds space after the last letter too; shift by half of it to stay centred.
  ctx.fillText(text, x + spacing / 2, y, maxW);
}

function drawFace(ctx: Ctx, spec: PackSpec, paint: Paint) {
  const W = TEX_W, H = TEX_H, rand = seeded(`${spec.title}|front`);
  ctx.clearRect(0, 0, W, H);
  foil(ctx, spec, paint, W, H, rand);
  // The frame, pressed in, with a small sparkle at each corner.
  const x0 = W * 0.065, x1 = W - x0, y0 = (1 - TEAR) * H + H * 0.035, y1 = sealBottom - H * 0.03;
  ctx.save(); pressed(ctx, spec, paint, 0.75);
  ctx.lineWidth = W * 0.0045; ctx.beginPath(); ctx.roundRect(x0, y0, x1 - x0, y1 - y0, W * 0.014); ctx.stroke();
  ctx.lineWidth = W * 0.0018; ctx.beginPath(); ctx.roundRect(x0 + W * 0.016, y0 + W * 0.016, x1 - x0 - W * 0.032, y1 - y0 - W * 0.032, W * 0.008); ctx.stroke();
  for (const [x, y] of [[x0, y0], [x1, y0], [x0, y1], [x1, y1]] as const) sparkle(ctx, x, y, W * 0.022);
  ctx.restore(); plain(ctx);
  // The name of the game at the top.
  ctx.save(); pressed(ctx, spec, paint);
  spaced(ctx, "MAGICMOBILE", W / 2, y0 + H * 0.05, `600 ${Math.round(W * 0.064)}px ${SERIF}`, W * 0.016);
  ctx.globalAlpha = paint === "color" ? 0.72 : 1;
  spaced(ctx, "COMMANDER DRAFT", W / 2, y0 + H * 0.085, `600 ${Math.round(W * 0.024)}px ${SANS}`, W * 0.011);
  ctx.restore(); plain(ctx);
  // The theme's emblem, raised on a coin sunk into the foil inside a pressed ring.
  const mx = W / 2, my = H * 0.47, mr = W * 0.19, coin = mr - W * 0.028;
  if (paint !== "pbr") {
    ctx.save();
    if (paint === "bump") { ctx.fillStyle = grey(70); ctx.filter = "blur(2px)"; } else ctx.fillStyle = "rgba(0,0,0,.2)";
    ctx.beginPath(); ctx.arc(mx, my, coin, 0, Math.PI * 2); ctx.fill();
    ctx.restore(); plain(ctx);
  }
  ctx.save(); pressed(ctx, spec, paint, 0.85);
  ctx.lineWidth = W * 0.005; ctx.beginPath(); ctx.arc(mx, my, mr, 0, Math.PI * 2); ctx.stroke();
  ctx.lineWidth = W * 0.002; ctx.beginPath(); ctx.arc(mx, my, mr - W * 0.018, 0, Math.PI * 2); ctx.stroke();
  for (const a of [0, Math.PI / 2, Math.PI, Math.PI * 1.5]) sparkle(ctx, mx + Math.cos(a) * mr, my + Math.sin(a) * mr, W * 0.014);
  const es = coin * 1.5;
  ctx.translate(mx - es / 2, my - es / 2); ctx.scale(es / PACK_EMBLEM_BOX, es / PACK_EMBLEM_BOX);
  ctx.fill(new Path2D(spec.emblem));
  ctx.restore(); plain(ctx);
  // The pack's name and what is inside.
  ctx.save(); pressed(ctx, spec, paint);
  spaced(ctx, spec.title.toUpperCase(), W / 2, H * 0.715, `700 ${Math.round(W * 0.084)}px ${SERIF}`, W * 0.008, W * 0.76);
  if (spec.count) { ctx.globalAlpha = paint === "color" ? 0.7 : 1; spaced(ctx, spec.count.toUpperCase(), W / 2, H * 0.762, `600 ${Math.round(W * 0.027)}px ${SANS}`, W * 0.009); }
  ctx.restore(); plain(ctx);
  ctx.save(); pressed(ctx, spec, paint, 0.8);
  const ms = W * 0.1; brandMark(ctx, W / 2 - ms / 2, y1 - H * 0.02 - ms * 0.86, ms);
  ctx.restore(); plain(ctx);
  // Where to tear: a dotted line under the top seal, and a notch cut into each side.
  ctx.save();
  ctx.setLineDash([W * 0.014, W * 0.011]); ctx.lineWidth = W * 0.0035;
  ctx.strokeStyle = paint === "color" ? "rgba(255,248,232,.5)" : paint === "pbr" ? pbr(0.1, 0.5, 0.5) : grey(70);
  ctx.beginPath();
  for (let i = 0; i <= 64; i++) { const u = i / 64, y = (1 - tearV(u)) * H; if (i) ctx.lineTo(u * W, y); else ctx.moveTo(u * W, y); }
  ctx.stroke(); ctx.restore();
  seal(ctx, spec, paint, W, 0, sealTop, true);
  seal(ctx, spec, paint, W, sealBottom, H, false);
  if (paint === "color") {
    ctx.save(); ctx.globalCompositeOperation = "destination-out"; ctx.fillStyle = "#000";
    const ny = (1 - TEAR) * H, n = W * 0.022;
    ctx.beginPath(); ctx.moveTo(0, ny - n); ctx.lineTo(n * 1.1, ny); ctx.lineTo(0, ny + n); ctx.fill();
    ctx.beginPath(); ctx.moveTo(W, ny - n); ctx.lineTo(W - n * 1.1, ny); ctx.lineTo(W, ny + n); ctx.fill();
    ctx.restore();
  }
}

/** The back: the same foil, the fin seal down the middle, and the mark. Painted at half size; it is seen only in passing. */
function drawBack(ctx: Ctx, spec: PackSpec, paint: Paint) {
  const W = TEX_W / 2, H = TEX_H / 2, rand = seeded(`${spec.title}|back`);
  ctx.clearRect(0, 0, W, H);
  foil(ctx, spec, paint, W, H, rand);
  const fx = W * 0.47, fw = W * 0.075;
  if (paint === "color") {
    const g = ctx.createLinearGradient(fx, 0, fx + fw, 0);
    g.addColorStop(0, "rgba(0,0,0,.3)"); g.addColorStop(0.2, "rgba(255,255,255,.18)"); g.addColorStop(0.8, "rgba(255,255,255,.05)"); g.addColorStop(1, "rgba(0,0,0,.35)");
    ctx.fillStyle = g; ctx.fillRect(fx, 0, fw, H);
  } else if (paint === "bump") {
    ctx.fillStyle = grey(175); ctx.fillRect(fx, 0, fw, H); ctx.fillStyle = grey(60); ctx.fillRect(fx + fw, 0, 2, H);
  }
  ctx.save(); pressed(ctx, spec, paint, 0.8);
  const ms = W * 0.3; brandMark(ctx, W / 2 - ms / 2, H * 0.36, ms);
  spaced(ctx, "MAGICMOBILE", W / 2, H * 0.36 + ms * 1.02, `600 ${Math.round(W * 0.05)}px ${SERIF}`, W * 0.014);
  ctx.restore(); plain(ctx);
  seal(ctx, spec, paint, W, 0, SEAL * H, true);
  seal(ctx, spec, paint, W, H - SEAL * H, H, false);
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

/** Light pouring up out of the opening: brightest at the lip, a column that widens a little and fades as it rises. */
function spillTexture() {
  const c = document.createElement("canvas"); c.width = 256; c.height = 512;
  const ctx = c.getContext("2d")!;
  const up = ctx.createLinearGradient(0, 512, 0, 0);
  up.addColorStop(0, "rgba(255,247,226,1)"); up.addColorStop(0.16, "rgba(255,224,168,.6)"); up.addColorStop(0.5, "rgba(255,196,120,.18)");
  up.addColorStop(1, "rgba(255,176,96,0)");
  ctx.fillStyle = up;
  ctx.filter = "blur(12px)";
  ctx.beginPath(); ctx.moveTo(44, 530); ctx.lineTo(212, 530); ctx.lineTo(246, -10); ctx.lineTo(10, -10); ctx.closePath(); ctx.fill();
  // Faint shafts through it, so it reads as light and not a smear.
  ctx.filter = "blur(5px)"; ctx.globalAlpha = 0.4;
  for (let i = 0; i < 7; i++) { const x = 52 + i * 25 + (i % 2) * 7; ctx.fillRect(x, 0, 5 + (i % 3) * 3, 512); }
  // Feathered sides, so the column has no edge.
  ctx.filter = "none"; ctx.globalAlpha = 1; ctx.globalCompositeOperation = "destination-in";
  const across = ctx.createLinearGradient(0, 0, 256, 0);
  across.addColorStop(0, "rgba(0,0,0,0)"); across.addColorStop(0.3, "#000"); across.addColorStop(0.7, "#000"); across.addColorStop(1, "rgba(0,0,0,0)");
  ctx.fillStyle = across; ctx.fillRect(0, 0, 256, 512);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

/** A thin line of light along the torn seam: a white core in a warm halo, soft at both ends. The line sits a quarter up. */
function slitTexture() {
  const c = document.createElement("canvas"); c.width = 512; c.height = 64;
  const ctx = c.getContext("2d")!;
  ctx.filter = "blur(7px)"; ctx.fillStyle = "rgba(255,206,130,.75)"; ctx.fillRect(14, 36, 484, 14);
  ctx.filter = "blur(1.5px)"; ctx.fillStyle = "#fffaf0"; ctx.fillRect(10, 46, 492, 3);
  ctx.filter = "none"; ctx.globalCompositeOperation = "destination-in";
  const across = ctx.createLinearGradient(0, 0, 512, 0);
  across.addColorStop(0, "rgba(0,0,0,0)"); across.addColorStop(0.05, "#000"); across.addColorStop(0.95, "#000"); across.addColorStop(1, "rgba(0,0,0,0)");
  ctx.fillStyle = across; ctx.fillRect(0, 0, 512, 64);
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

/** The card back with a card's rounded corners (cut by alpha); dark until the picture loads. */
function cardBackTexture(url: string) {
  const c = document.createElement("canvas"); c.width = 488; c.height = 680;
  const ctx = c.getContext("2d")!;
  const shape = () => { ctx.beginPath(); ctx.roundRect(0, 0, 488, 680, 23); };
  shape(); ctx.fillStyle = "#1c1511"; ctx.fill();
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8;
  const img = new Image();
  img.onload = () => { ctx.save(); shape(); ctx.clip(); ctx.drawImage(img, 0, 0, 488, 680); ctx.restore(); t.needsUpdate = true; };
  img.src = url;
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

interface PaintSet { canvases: HTMLCanvasElement[]; color: THREE.CanvasTexture; maps: THREE.CanvasTexture; bump: THREE.CanvasTexture }

/** Paints a face three ways (colour, surface, height) onto canvases of the given size. */
function paintSet(width: number, height: number, draw: (ctx: Ctx, paint: Paint) => void): PaintSet {
  const canvases = (["color", "pbr", "bump"] as const).map((paint) => {
    const canvas = document.createElement("canvas"); canvas.width = width; canvas.height = height;
    draw(canvas.getContext("2d")! as Ctx, paint);
    return canvas;
  });
  const color = new THREE.CanvasTexture(canvases[0]!); color.colorSpace = THREE.SRGBColorSpace; color.anisotropy = 8;
  const maps = new THREE.CanvasTexture(canvases[1]!), bump = new THREE.CanvasTexture(canvases[2]!);
  maps.anisotropy = bump.anisotropy = 8;
  return { canvases, color, maps, bump };
}

class Pack {
  readonly group = new THREE.Group();
  readonly turn = new THREE.Group();
  /** The pouch itself, inside `turn`: it drops away on its own while the cards (also in `turn`) rise out of it. */
  readonly shell = new THREE.Group();
  readonly strip = new THREE.Group();
  readonly materials: THREE.MeshPhysicalMaterial[] = [];
  readonly hits: THREE.Mesh[] = [];
  private readonly strips: Pouch[];
  private readonly sets: PaintSet[];
  // Motion state
  rx = 0; ry = 0; lift = 0; tx = 0; ty = 0; tlift = 0; phase = Math.random() * 6;
  tear = 0; torn = false; bob = 0;

  constructor(readonly spec: PackSpec, readonly index: number, env: THREE.Texture) {
    const face = paintSet(TEX_W, TEX_H, (ctx, paint) => drawFace(ctx, spec, paint));
    const back = paintSet(TEX_W / 2, TEX_H / 2, (ctx, paint) => drawBack(ctx, spec, paint));
    this.sets = [face, back];
    const make = (set: PaintSet, bumpScale: number) => {
      const m = new THREE.MeshPhysicalMaterial({
        map: set.color, roughnessMap: set.maps, metalnessMap: set.maps, iridescenceMap: set.maps, clearcoatMap: set.maps, bumpMap: set.bump, bumpScale,
        roughness: 1, metalness: 1, iridescence: spec.prism ? 1 : 0.75, iridescenceIOR: 1.5, iridescenceThicknessRange: spec.prism ? [180, 720] : [260, 520],
        clearcoat: 0.55, clearcoatRoughness: 0.16, envMap: env, envMapIntensity: 1.15, alphaTest: 0.5, side: THREE.FrontSide,
      });
      this.materials.push(m);
      return m;
    };
    const faceM = make(face, 3), backM = make(back, 1.5);
    const body = [pouch(() => 0, tearV, BODY_ROWS, 1), pouch(() => 0, tearV, BODY_ROWS, -1)];
    this.strips = [pouch(tearV, () => 1, STRIP_ROWS, 1), pouch(tearV, () => 1, STRIP_ROWS, -1)];
    body.forEach((p, i) => { const mesh = new THREE.Mesh(p.geometry, i ? backM : faceM); mesh.userData.pack = index; this.shell.add(mesh); this.hits.push(mesh); });
    this.strips.forEach((p, i) => { const mesh = new THREE.Mesh(p.geometry, i ? backM : faceM); mesh.userData.pack = index; this.strip.add(mesh); this.hits.push(mesh); });
    this.shell.add(this.strip);
    this.turn.add(this.shell);
    this.group.add(this.turn);
  }

  /** Sends the painted faces to the GPU and lets the canvases go: nothing repaints them. */
  upload(renderer: THREE.WebGLRenderer) {
    for (const set of this.sets) {
      for (const texture of [set.color, set.maps, set.bump]) renderer.initTexture(texture);
      for (const canvas of set.canvases) { canvas.width = 1; canvas.height = 1; }
    }
  }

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
    this.sets.forEach((set) => { set.color.dispose(); set.maps.dispose(); set.bump.dispose(); });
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
  /** Light along the seam as it tears, anchored at the seam's left end. */
  private readonly slit: THREE.Sprite;
  private readonly slitTex = slitTexture();
  /** The hot point at the tear's front. */
  private readonly front: THREE.Sprite;
  /** Light pouring up out of the opening, behind the cards. */
  private readonly spill: THREE.Sprite;
  private readonly spillTex = spillTexture();
  /** The opened pack's cards, front card first, in the pack's `turn`. */
  private readonly stack: THREE.Mesh[] = [];
  private readonly stackGeo = new THREE.PlaneGeometry(CW, CH);
  private stackMat?: THREE.MeshBasicMaterial;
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
    this.packs.forEach((p) => { this.scene.add(p.group); p.upload(this.renderer); });
    const light = (map: THREE.Texture, color: number, depthTest = true) =>
      new THREE.SpriteMaterial({ map, color, blending: THREE.AdditiveBlending, depthWrite: false, depthTest, transparent: true, opacity: 0 });
    this.slit = new THREE.Sprite(light(this.slitTex, 0xffe6bc, false)); this.slit.center.set(0, 0.25);
    this.front = new THREE.Sprite(light(this.glowTex, 0xfff4d6));
    // Behind the cards (depth-tested), so they stand dark against it with light around their edges.
    this.spill = new THREE.Sprite(light(this.spillTex, 0xffe2b0)); this.spill.center.set(0.5, 0);
    this.slit.renderOrder = 2;
    this.scene.add(this.slit, this.front, this.spill);
    const back = mode === "tear" ? specs[0]?.back : undefined;
    if (back) {
      // Colours as the picture is (no tone mapping), so the stack matches the screen's cards when they take over.
      this.stackMat = new THREE.MeshBasicMaterial({ map: cardBackTexture(back), alphaTest: 0.5, toneMapped: false });
      for (let k = 0; k < STACK; k++) {
        const card = new THREE.Mesh(this.stackGeo, this.stackMat);
        card.visible = false;
        this.stack.push(card); this.packs[0]!.turn.add(card);
      }
    }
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
      if (this.pointer && this.chosen === undefined && !pack.torn) {
        const mine = this.mode === "tear" || this.hover === i;
        if (mine) { tx = clamp(-(this.world.y - at.y) * 0.28, -0.3, 0.3); ty = clamp((this.world.x - at.x) * 0.5, -0.42, 0.42); }
        if (this.mode === "choose" && this.hover === i) lift = 1;
      }
      if (moving && this.chosen === undefined && !pack.torn) { tx += Math.sin(t * 0.9 + pack.phase) * 0.035; ty += Math.sin(t * 0.7 + pack.phase * 1.3) * 0.06; }
      const k = 1 - Math.exp(-dt * 8);
      pack.rx += (tx - pack.rx) * k; pack.ry += (ty - pack.ry) * k; pack.lift += (lift - pack.lift) * k;
      // Once torn the pack settles square to the screen, so the card stack ends flat where the screen's cards take over.
      pack.bob += ((moving && !pack.torn ? 1 : 0) - pack.bob) * (1 - Math.exp(-dt * 5));
      let y = pack.lift * 0.1 + Math.sin(t * 1.1 + pack.phase) * 0.018 * pack.bob, z = pack.lift * 0.18, scale = 1 + pack.lift * 0.03;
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
    const shell = pack.shell;
    const lip = (TEAR - 0.5) * PH;
    const slit = this.slit.material as THREE.SpriteMaterial, front = this.front.material as THREE.SpriteMaterial;
    if (!pack.torn) {
      if (this.auto) pack.tear = Math.min(1, pack.tear + dt * 2.4);
      else if (!this.drag && pack.tear > 0) pack.tear = Math.max(0, pack.tear - dt * 2.5);
      pack.peel(pack.tear);
      const u = Math.min(1, pack.tear * 1.3);
      if (pack.tear > 0.01) {
        const world = shell.localToWorld(new THREE.Vector3((u - 0.5) * PW, (tearV(u) - 0.5) * PH, 0.06));
        this.front.position.copy(world); this.front.scale.setScalar(0.2 + Math.random() * 0.05);
        front.opacity = 0.9;
        if (Math.random() < 0.9) this.spawnSpark(world.x, world.y, world.z);
        // Light leaks out of the seam as far as it has torn.
        this.slit.position.copy(shell.localToWorld(new THREE.Vector3(-PW / 2, lip, 0.04)));
        this.slit.scale.set(Math.max(0.02, u * PW), 0.1, 1);
        slit.opacity = Math.min(0.9, pack.tear * 3);
        this.hintAt = now + 3500;
      } else if (now > this.hintAt) {
        // An idle pack shows where to tear: a light runs along the line.
        const h = (now - this.hintAt) / 1100;
        if (h > 1) this.hintAt = now + 2200;
        const world = shell.localToWorld(new THREE.Vector3((ease(h) - 0.5) * PW, (tearV(ease(h)) - 0.5) * PH, 0.07));
        this.front.position.copy(world); this.front.scale.setScalar(0.18);
        front.opacity = Math.sin(Math.PI * clamp(h, 0, 1)) * 0.8;
        slit.opacity = 0;
        this.wake();
      } else { front.opacity = 0; slit.opacity = 0; }
      if (pack.tear >= 1) {
        pack.torn = true; this.openedAt = this.clock;
        const at = shell.localToWorld(new THREE.Vector3(0, lip, 0.05));
        for (let i = 0; i < 46; i++) this.spawnSpark(at.x + (Math.random() - 0.5) * PW, at.y, at.z, true);
      }
      return;
    }
    if (this.openedAt === undefined) return;
    const s = this.clock - this.openedAt;
    // The strip flies off.
    const f = ease(s / 0.7);
    pack.strip.position.set(f * 0.9, f * 1.3, f * 0.5); pack.strip.rotation.set(0, 0, -f * 1.1);
    pack.strip.visible = s < 0.75;
    front.opacity = Math.max(0, 0.9 - s * 6);
    // The seam flashes its whole length and fades; light pours up out of the opening and goes with the pack.
    this.slit.position.copy(shell.localToWorld(new THREE.Vector3(-PW / 2, lip, 0.04)));
    this.slit.scale.set(PW, 0.1 + ease(s / 0.2) * 0.04, 1);
    slit.opacity = Math.max(0, 1 - s / 0.4);
    // The pouch slides down and away (slow, then quicker) and fades.
    const drop = smooth(0.22, 1.05, s);
    shell.position.y = -drop * 2.7; shell.rotation.x = drop * 0.4;
    if (s > 0.65) pack.fade(Math.max(0, 1 - (s - 0.65) / 0.4));
    let handoff = 1.0;
    if (this.stack.length) {
      handoff = 1.15;
      // The cards slide up out of it, the back ones a beat behind, then the stack comes forward, squared up.
      const start = lip - 0.035 - CH / 2;
      const present = smooth(0.55, 1.1, s);
      this.stack.forEach((card, k) => {
        card.visible = true;
        const rise = ease((s - 0.06 - k * 0.035) / 0.5);
        const y = start + rise * 0.22;
        const loose = 1 - present;
        card.position.set(loose * (k % 2 ? -1 : 1) * k * 0.006, y + (0.03 - y) * present - k * 0.004 * loose,
          (STACK / 2 - k) * 0.004 + present * 0.4 - k * present * 0.002);
        card.rotation.set(0, 0, loose * (k % 2 ? 1 : -1) * k * 0.012);
      });
    }
    // Behind the back card, whatever the falling pouch's tilt, so the cards stand against the light.
    const r = ease(s / 0.35);
    const spillAt = shell.localToWorld(new THREE.Vector3(0, lip - 0.01, -0.012));
    if (this.stack.length) spillAt.z = Math.min(spillAt.z, this.stack[STACK - 1]!.getWorldPosition(new THREE.Vector3()).z - 0.03);
    this.spill.position.copy(spillAt);
    this.spill.scale.set(PW * (1.1 + r * 0.3), PH * (0.15 + r * 0.7), 1);
    (this.spill.material as THREE.SpriteMaterial).opacity = r * (1 - smooth(0.35, 0.8, s));
    if (s > handoff && !this.openedSent) { this.openedSent = true; this.events.opened?.(this.stack.length ? this.stackRect() : undefined); }
    if (s > handoff + 0.4) { shell.visible = false; if (!this.stack.length) pack.group.visible = false; this.openedAt = undefined; }
    this.wake();
  }

  /** The front card's box on screen, in viewport CSS pixels. */
  private stackRect(): PackRect {
    const card = this.stack[0]!;
    card.updateWorldMatrix(true, false);
    const box = this.renderer.domElement.getBoundingClientRect();
    const xs: number[] = [], ys: number[] = [];
    for (const [x, y] of [[-CW / 2, -CH / 2], [CW / 2, -CH / 2], [CW / 2, CH / 2], [-CW / 2, CH / 2]] as const) {
      const v = new THREE.Vector3(x, y, 0).applyMatrix4(card.matrixWorld).project(this.camera);
      xs.push(box.left + ((v.x + 1) / 2) * box.width); ys.push(box.top + ((1 - v.y) / 2) * box.height);
    }
    const left = Math.min(...xs), top = Math.min(...ys);
    return { left, top, width: Math.max(...xs) - left, height: Math.max(...ys) - top };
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
    (this.slit.material as THREE.Material).dispose(); this.slitTex.dispose(); (this.front.material as THREE.Material).dispose();
    (this.spill.material as THREE.Material).dispose(); this.spillTex.dispose();
    this.stackGeo.dispose(); this.stackMat?.map?.dispose(); this.stackMat?.dispose();
    this.glowTex.dispose(); this.env.dispose();
    this.renderer.dispose();
    this.renderer.forceContextLoss();
    canvas.remove();
  }
}
