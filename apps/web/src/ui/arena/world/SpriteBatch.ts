/**
 * Instanced sprites on a transparent WebGL canvas: the drawing engine of the board's effects (BoardVfx.ts) and the menu
 * room's atmosphere (menus/RoomAtmosphere.ts). Positions are in the caller's own units (board points, screen pixels):
 * `setView` says how many across and down. Each sprite is a shape in the fragment shader. Light only adds (alpha 0);
 * smoke is ordinary alpha, so the canvas composites over the page in either mode. Nothing is allocated per frame.
 */
import * as THREE from "three";

export enum Shape { Glow = 0, Ring = 1, Streak = 2, Ray = 3, Sigil = 4, Smoke = 5, Shard = 6, Mote = 7, Shaft = 8 }
export type RGB = [number, number, number];

const VERTEX = /* glsl */ `
attribute vec2 iPos;
attribute vec2 iSize;
attribute float iRot;
attribute vec4 iColour;
attribute vec2 iShape;     // shape, and a per-shape parameter
uniform vec2 uView;     // the logical width and height positions are given in
varying vec2 vLocal;
varying vec4 vColour;
varying vec2 vShape;
void main() {
  vLocal = position.xy; vColour = iColour; vShape = iShape;
  float c = cos(iRot), s = sin(iRot);
  vec2 p = vec2(position.x * iSize.x, position.y * iSize.y);
  p = vec2(c * p.x - s * p.y, s * p.x + c * p.y) + iPos;
  gl_Position = vec4(p.x / uView.x * 2.0 - 1.0, 1.0 - p.y / uView.y * 2.0, 0.0, 1.0);
}`;

const FRAGMENT = /* glsl */ `
varying vec2 vLocal;
varying vec4 vColour;
varying vec2 vShape;
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p); vec2 w = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), w.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), w.x), w.y);
}
void main() {
  int shape = int(vShape.x + 0.5);
  vec2 q = vLocal;
  float r = length(q);
  float a = 0.0;
  vec3 rgb = vColour.rgb;
  bool additive = true;
  if (shape == 0) {            // A soft glow with a hot core.
    a = exp(-r * r * 5.0) * smoothstep(1.0, 0.7, r);
    rgb = mix(rgb, vec3(1.0), exp(-r * r * 30.0) * 0.7);
  } else if (shape == 1) {     // A ring; the parameter is its thickness.
    float t = max(0.02, vShape.y);
    a = exp(-pow((r - (1.0 - t)) / t, 2.0) * 2.5) * smoothstep(1.0, 0.96, r);
  } else if (shape == 2) {     // A spark: bright head, thinning tail (local x runs tail → head).
    float along = q.x * 0.5 + 0.5;
    a = exp(-q.y * q.y * 18.0) * along * along * smoothstep(1.0, 0.85, q.x) * smoothstep(-1.0, -0.8, q.x);
    rgb = mix(rgb, vec3(1.0), along * along * 0.5);
  } else if (shape == 3) {     // A ray from the centre outward (local x 0 → 1), soft at the sides.
    float along = q.x * 0.5 + 0.5;
    a = exp(-q.y * q.y * 6.0) * (1.0 - along) * smoothstep(0.0, 0.08, along);
  } else if (shape == 4) {     // A sigil: rings, ticks, a six-point star and runes, turning.
    float ang = atan(q.y, q.x);
    float outer = exp(-pow((r - 0.93) / 0.025, 2.0)) + exp(-pow((r - 0.78) / 0.018, 2.0));
    float ticks = step(0.86, r) * step(r, 0.9) * step(0.82, abs(cos(ang * 24.0)));
    float runes = step(0.8, r) * step(r, 0.91) * step(0.62, noise(vec2(ang * 7.0, 3.0))) * 0.55;
    // A hexagram: two triangles.
    float tri1 = 0.0, tri2 = 0.0;
    for (int i = 0; i < 3; i++) {
      float k = float(i) * 2.0944;
      tri1 = max(tri1, exp(-pow((dot(q, vec2(cos(k), sin(k))) - 0.38) / 0.018, 2.0)) * step(r, 0.78));
      tri2 = max(tri2, exp(-pow((dot(q, vec2(cos(k + 1.0472), sin(k + 1.0472))) - 0.38) / 0.018, 2.0)) * step(r, 0.78));
    }
    float inner = exp(-pow((r - 0.42) / 0.015, 2.0));
    float glow = exp(-r * r * 3.0) * 0.18;
    a = clamp(outer + ticks * 0.8 + runes + (tri1 + tri2) * 0.8 + inner * 0.7 + glow, 0.0, 1.0) * smoothstep(1.0, 0.95, r);
  } else if (shape == 5) {     // Smoke: a soft, lumpy puff in ordinary alpha.
    float n = noise(q * 2.6 + vShape.y * 13.0) * 0.6 + noise(q * 5.3 - vShape.y * 7.0) * 0.4;
    a = smoothstep(1.0, 0.2, r) * smoothstep(0.25, 0.7, n) * 0.85;
    additive = false;
  } else if (shape == 7) {     // A mote of dust out of focus: a disc with a brighter rim; the parameter is how soft.
    float soft = 0.12 + 0.6 * vShape.y;
    a = smoothstep(1.0, 1.0 - soft, r) * (0.6 + 0.4 * smoothstep(0.35, 0.95, r) * (1.0 - vShape.y));
  } else if (shape == 8) {     // A shaft of light falling from its source (local y -1 at the source), widening and fading.
    float down = q.y * 0.5 + 0.5;
    float width = mix(0.12, 1.0, down);
    float streaks = 0.7 + 0.3 * noise(vec2(q.x / width * 3.0, down * 0.6 + vShape.y));
    a = exp(-pow(q.x / width, 2.0) * 2.6) * smoothstep(0.0, 0.08, down) * pow(1.0 - down, 1.3) * streaks;
  } else {                     // A shard: a sharp sliver of light.
    float w = 0.55 * (1.0 - abs(q.x));
    a = smoothstep(w, w - 0.12, abs(q.y)) * step(abs(q.x), 1.0);
    rgb = mix(rgb, vec3(1.0), 0.25);
  }
  a *= vColour.a;
  if (a < 0.003) discard;
  gl_FragColor = additive ? vec4(rgb * a, 0.0) : vec4(rgb * a, a);
}`;

export class SpriteBatch {
  private readonly renderer: THREE.WebGLRenderer;
  private readonly scene = new THREE.Scene();
  private readonly camera = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);
  private readonly geometry = new THREE.InstancedBufferGeometry();
  private readonly material: THREE.ShaderMaterial;
  private readonly pos: Float32Array; private readonly size: Float32Array; private readonly rot: Float32Array;
  private readonly colour: Float32Array; private readonly shape: Float32Array;
  count = 0;

  constructor(readonly canvas: HTMLCanvasElement, readonly capacity = 2400) {
    this.renderer = new THREE.WebGLRenderer({ canvas, alpha: true, premultipliedAlpha: true, antialias: false, powerPreference: "low-power" });
    this.renderer.setClearColor(0x000000, 0);
    this.renderer.outputColorSpace = THREE.LinearSRGBColorSpace;
    this.pos = new Float32Array(capacity * 2); this.size = new Float32Array(capacity * 2); this.rot = new Float32Array(capacity);
    this.colour = new Float32Array(capacity * 4); this.shape = new Float32Array(capacity * 2);
    const quad = new THREE.PlaneGeometry(2, 2);
    this.geometry.index = quad.index;
    this.geometry.setAttribute("position", quad.getAttribute("position"));
    const attribute = (name: string, array: Float32Array, size: number) =>
      this.geometry.setAttribute(name, new THREE.InstancedBufferAttribute(array, size).setUsage(THREE.DynamicDrawUsage));
    attribute("iPos", this.pos, 2); attribute("iSize", this.size, 2); attribute("iRot", this.rot, 1);
    attribute("iColour", this.colour, 4); attribute("iShape", this.shape, 2);
    this.geometry.instanceCount = 0;
    this.material = new THREE.ShaderMaterial({ vertexShader: VERTEX, fragmentShader: FRAGMENT, transparent: true, depthTest: false, depthWrite: false,
      side: THREE.DoubleSide, blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneMinusSrcAlphaFactor,
      blendSrcAlpha: THREE.OneFactor, blendDstAlpha: THREE.OneMinusSrcAlphaFactor, uniforms: { uView: { value: new THREE.Vector2(956, 440) } } });
    const mesh = new THREE.Mesh(this.geometry, this.material);
    mesh.frustumCulled = false;
    this.scene.add(mesh);
  }

  /** The logical units across and down, and the canvas's pixels (resized only when they change: a resize clears it). */
  setView(width: number, height: number, pixelWidth: number, pixelHeight: number) {
    (this.material.uniforms.uView.value as THREE.Vector2).set(width, height);
    const w = Math.round(pixelWidth), h = Math.round(pixelHeight);
    if (this.canvas.width !== w || this.canvas.height !== h) this.renderer.setSize(w, h, false);
  }

  begin() { this.count = 0; }

  emit(shape: Shape, x: number, y: number, w: number, h: number, rot: number, c: RGB, alpha: number, param = 0) {
    if (this.count >= this.capacity || alpha <= 0.002 || w <= 0 || h <= 0) return;
    const i = this.count++;
    this.pos[i * 2] = x; this.pos[i * 2 + 1] = y;
    this.size[i * 2] = w; this.size[i * 2 + 1] = h;
    this.rot[i] = rot;
    this.colour[i * 4] = c[0]; this.colour[i * 4 + 1] = c[1]; this.colour[i * 4 + 2] = c[2]; this.colour[i * 4 + 3] = alpha;
    this.shape[i * 2] = shape; this.shape[i * 2 + 1] = param;
  }

  /** Uploads what was emitted since `begin` and draws it. */
  render() {
    this.geometry.instanceCount = this.count;
    for (const name of ["iPos", "iSize", "iRot", "iColour", "iShape"]) {
      const attribute = this.geometry.getAttribute(name) as THREE.InstancedBufferAttribute;
      attribute.clearUpdateRanges();
      attribute.addUpdateRange(0, this.count * attribute.itemSize);
      attribute.needsUpdate = true;
    }
    this.renderer.render(this.scene, this.camera);
  }

  clear() { this.renderer.clear(); }

  loop(callback: (() => void) | null) { this.renderer.setAnimationLoop(callback); }

  dispose() {
    this.renderer.setAnimationLoop(null);
    this.geometry.dispose();
    this.material.dispose();
    this.renderer.dispose();
  }
}
