/**
 * The living world's GLSL (ShaderMaterial compiles as GLSL ES 3.00 under WebGL 2). Colours stay in the plate's own sRGB
 * values from texture to canvas, as iOS draws them: textures are NoColorSpace and no colour-space chunk runs.
 * Every pass writes premultiplied colour (blend ONE, ONE_MINUS_SRC_ALPHA); an alpha of 0 adds light.
 */

/** Board fractions to clip space: the canvas may reach past the board on every side (uView: x0, y0, x1, y1). */
const VIEW = /* glsl */ `
uniform vec4 uView;
vec4 toClip(vec2 b) { return vec4((b.x - uView.x) / (uView.z - uView.x) * 2.0 - 1.0, 1.0 - (b.y - uView.y) / (uView.w - uView.y) * 2.0, 0.0, 1.0); }
`;

/** Plate-space vertices (x across, y down, both 0–1 of the 956 x 440 plate) bent onto the board like layout.ts. */
export const PLATE_VERTEX = /* glsl */ `
uniform vec2 uBend[6];
${VIEW}
varying vec2 vUv;
float bend(float y) {
  for (int i = 1; i < 6; i++) {
    if (y <= uBend[i].x || i == 5) {
      vec2 a = uBend[i - 1], b = uBend[i];
      return a.y + (y - a.x) / max(1e-6, b.x - a.x) * (b.y - a.y);
    }
  }
  return y;
}
void main() {
  vUv = position.xy;
  gl_Position = toClip(vec2(position.x, bend(position.y)));
}`;

/** Board-space vertices (fractions of the board, y down), already bent on the CPU. */
export const BOARD_VERTEX = /* glsl */ `
${VIEW}attribute vec2 aLocal;
attribute vec4 aColour;
attribute float aIndex;
varying vec2 vLocal;
varying vec4 vColour;
varying float vIndex;
varying vec2 vBoard;
void main() {
  vLocal = aLocal; vColour = aColour; vIndex = aIndex; vBoard = position.xy;
  gl_Position = toClip(position.xy);
}`;

export const PLATE_FRAGMENT = /* glsl */ `
uniform sampler2D uPlate;
varying vec2 vUv;
void main() { gl_FragColor = vec4(texture(uPlate, vUv).rgb, 1.0); }`;

const NOISE = /* glsl */ `
float worldHash(vec2 p) {
  p -= 289.0 * floor(p / 289.0);   // Past a few thousand, floats run out and the noise collapses: a long game gets there.
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}
float worldNoise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 w = f * f * (3.0 - 2.0 * f);
  return mix(mix(worldHash(i), worldHash(i + vec2(1, 0)), w.x), mix(worldHash(i + vec2(0, 1)), worldHash(i + vec2(1, 1)), w.x), w.y);
}
float worldFbm(vec2 p) {
  return worldNoise(p) * 0.55 + worldNoise(p * 2.07 + 3.1) * 0.3 + worldNoise(p * 4.3 + 7.7) * 0.15;
}`;

/** ArenaWorldFlow.metal's arenaFlowFragment, line for line: the painted plate itself moves under the mask. */
export const FLOW_FRAGMENT = /* glsl */ `
uniform sampler2D uPlate;
uniform sampler2D uMask;
uniform float uTime, uKind, uSpeed, uStrength, uSeed, uSurge;
uniform vec2 uDir, uScale, uPixel;
uniform vec4 uRect;
uniform vec3 uTint;
varying vec2 vUv;
${NOISE}
// Two phases of the same crawl, crossfaded, so paint keeps moving along its flow without ever stretching far.
vec3 crawl(vec2 uv, vec2 shift, float t, float period, vec2 warp) {
  float a = fract(t / period), b = fract(t / period + 0.5);
  vec3 first = texture(uPlate, uv - (shift * (a - 0.5) + warp) * uPixel).rgb;
  vec3 second = texture(uPlate, uv - (shift * (b - 0.5) + warp) * uPixel).rgb;
  return mix(first, second, abs(2.0 * a - 1.0));
}
void main() {
  vec2 local = (vUv - uRect.xy) / uRect.zw;
  float edge = smoothstep(0.0, 0.07, local.x) * smoothstep(0.0, 0.07, 1.0 - local.x)
             * smoothstep(0.0, 0.07, local.y) * smoothstep(0.0, 0.07, 1.0 - local.y);
  float m = texture(uMask, vUv).r * edge;
  if (m < 0.01) discard;
  vec2 p = vUv * uScale;
  float t = uTime * uSpeed;
  int kind = int(uKind + 0.5);
  vec3 colour = vec3(0.0);
  if (kind == 0) {           // Lava: the paint creeps, a crust shifts over it, and seams glow through.
    vec2 warp = vec2(worldFbm(p * 1.8 + uSeed), worldFbm(p * 1.8 + uSeed + 9.3)) - 0.5;
    colour = crawl(vUv, uDir * 4.5, t, 8.0, warp * 1.8);
    float heat = dot(colour, vec3(0.62, 0.33, 0.05));
    float cell = worldFbm(p * 3.2 - uDir * t * 0.16 + warp * 1.4);
    float crust = smoothstep(0.52, 0.7, cell) * (1.0 - smoothstep(0.55, 0.95, heat));
    colour *= 1.0 - crust * 0.26;
    float seam = clamp(1.0 - abs(cell - 0.5) * 7.0, 0.0, 1.0);
    float pulse = 0.5 + 0.5 * sin(t * 0.8 + cell * 10.0 + uSeed);
    vec3 hot = mix(vec3(1.0, 0.3, 0.04), vec3(1.0, 0.86, 0.4), smoothstep(0.3, 0.9, heat));
    colour += hot * seam * (0.1 + 0.26 * pulse + uSurge * 0.55) * smoothstep(0.12, 0.5, heat) * uStrength;
    colour += hot * uSurge * 0.18 * heat;
  } else if (kind == 1) {    // Water: the paint ripples, and small lights ride it.
    vec2 warp = vec2(worldFbm(p * 3.0 + t * 0.14), worldFbm(p * 3.0 - t * 0.12 + 5.1)) - 0.5;
    colour = crawl(vUv, uDir * 4.0, t, 6.0, warp * 2.4);
    float glint = pow(max(0.0001, worldNoise(p * 16.0 + vec2(t * 0.5, -t * 0.32) + warp * 3.0)), 9.0) * (0.55 + uSurge);
    float ripple = worldFbm(p * 6.0 - uDir * t * 0.3);
    colour += uTint * (glint * 1.8 + smoothstep(0.55, 0.8, ripple) * 0.1) * uStrength;
  } else if (kind == 2) {    // A fall: bright strands rush along the painted fall, with a little wander.
    vec2 along = normalize(uDir + vec2(1e-5));
    vec2 across = vec2(along.y, -along.x);
    vec2 flow = vec2(dot(p, across), dot(p, along));
    float wander = worldNoise(vec2(flow.x * 7.0, flow.y * 1.2 - t * 1.1)) - 0.5;
    vec2 stretched = vec2(flow.x * 26.0 + wander * 2.0, flow.y * 1.7 - t * 3.2);
    float strand = worldNoise(stretched) * 0.65 + worldNoise(stretched * vec2(2.3, 2.1) + 4.0) * 0.35;
    colour = texture(uPlate, vUv + along * (strand - 0.5) * 5.0 * uPixel).rgb;
    float bright = smoothstep(0.54, 0.8, strand);
    colour = mix(colour, min(colour * 1.5 + uTint * 0.14, vec3(1.0)), bright * uStrength);
    colour += uTint * uSurge * 0.3 * bright;
  } else if (kind == 3) {    // Sway: tall things lean from their foot, in slow gusts.
    float height = pow(max(0.0001, 1.0 - local.y), 1.6);
    float gust = sin(t * 1.3 + uSeed) + 0.45 * sin(t * 2.9 + uSeed * 1.7) + uSurge * 2.2;
    colour = texture(uPlate, vUv - vec2(gust * height * 3.4 * uStrength, 0.0) * uPixel).rgb;
  } else if (kind == 4) {    // Heat haze over lava, rising.
    vec2 lift = vec2(worldNoise(vec2(p.x * 8.0, p.y * 5.0 + t * 1.5)), worldNoise(vec2(p.x * 8.0 + 7.0, p.y * 5.0 + t * 1.2))) - 0.5;
    colour = texture(uPlate, vUv + lift * 3.2 * (uStrength + uSurge) * uPixel).rgb;
  } else if (kind == 5) {    // Mist or smoke: no paint of its own, a soft sheet drifting over the ground.
    vec2 slow = p * 0.85 + uDir * t * 0.09 + uSeed;
    float sheet = worldFbm(slow + worldFbm(slow * 1.3 - t * 0.03) * 1.3);
    float amount = smoothstep(0.34, 0.72, sheet) * uStrength * (1.0 + uSurge * 0.8);
    gl_FragColor = vec4(uTint, 1.0) * amount * m;
    return;
  } else {                   // Wind in leaves: slow gusts cross the bed, and the leaves lean together.
    float travel = p.x * 0.9 + p.y * 0.5 - t * 0.55 + uSeed;
    float gust = smoothstep(0.42, 0.78, worldNoise(vec2(travel, uSeed)));
    float rustle = sin(p.x * 5.0 + p.y * 4.0 + t * 2.4) * 0.5 + (worldNoise(p * 5.0 + t * 0.7) - 0.5);
    vec2 shift = vec2(0.55 + rustle * 0.5, 0.2 + rustle * 0.28) * (0.3 + gust * 1.5 + uSurge * 2.4);
    colour = texture(uPlate, vUv + shift * uStrength * uPixel).rgb;
  }
  gl_FragColor = vec4(colour * m, m);
}`;

/** Plate-space vertices that carry their light's index. */
export const LIGHT_VERTEX = /* glsl */ `
uniform vec2 uBend[6];
${VIEW}
attribute float aIndex;
varying vec2 vUv;
varying float vIndex;
float bend(float y) {
  for (int i = 1; i < 6; i++) {
    if (y <= uBend[i].x || i == 5) {
      vec2 a = uBend[i - 1], b = uBend[i];
      return a.y + (y - a.x) / max(1e-6, b.x - a.x) * (b.y - a.y);
    }
  }
  return y;
}
void main() {
  vUv = position.xy; vIndex = aIndex;
  gl_Position = toClip(vec2(position.x, bend(position.y)));
}`;

/** A painted light: the glow map over black, its brightest channel as alpha (ArenaWorldSprites.glow), at its curve. */
export const GLOW_FRAGMENT = /* glsl */ `
uniform sampler2D uGlow;
uniform float uOpacity[48];
uniform float uGain;
varying vec2 vUv;
varying float vIndex;
void main() {
  float o = clamp(uOpacity[int(vIndex + 0.5)], 0.0, 1.0);
  vec3 c = texture(uGlow, vUv).rgb;
  float a = max(c.r, max(c.g, c.b));
  // Brighter than the phone: a touch of gain lifts the hot cores toward bloom (the web's own polish).
  gl_FragColor = vec4(c * uGain, a) * o;
}`;

/** A light's halo: a soft radial glow in the light's colour (ArenaWorldSprites.halo), at three-quarters of its curve. */
export const HALO_FRAGMENT = /* glsl */ `
uniform float uOpacity[48];
varying vec2 vLocal;
varying vec4 vColour;
varying float vIndex;
void main() {
  float r = length(vLocal);
  if (r >= 1.0) discard;
  float a = r < 0.45 ? mix(0.55, 0.16, r / 0.45) : mix(0.16, 0.0, (r - 0.45) / 0.55);
  float o = clamp(uOpacity[int(vIndex + 0.5)] * 0.75, 0.0, 1.0) * vColour.a;
  // Light only adds: alpha 0.
  gl_FragColor = vec4(vColour.rgb * a * o, 0.0);
}`;

/** The edge: light or dark around the rim, nothing in the middle (ArenaWorldSprites.vignette, stretched over the board). */
export const EDGE_FRAGMENT = /* glsl */ `
uniform vec3 uTone;
uniform float uAmount;
varying vec2 vLocal;
void main() {
  float r = length(vLocal) * 0.707;
  float a = r < 0.45 ? 0.0 : r < 0.75 ? mix(0.0, 0.12, (r - 0.45) / 0.3) : mix(0.12, 0.8, min(1.0, (r - 0.75) / 0.25));
  a *= clamp(uAmount, 0.0, 1.0);
  gl_FragColor = vec4(uTone * a, a);
}`;

/** Particles: a glowing dot, a leaf or petal, or a flake of ash, turned by its spin (ArenaWorldSprites.shape). */
export const PARTICLE_VERTEX = /* glsl */ `
${VIEW}attribute float aSize;
attribute vec4 aColour;
attribute float aAngle;
uniform float uPixels;
varying vec4 vColour;
varying float vAngle;
void main() {
  vColour = aColour; vAngle = aAngle;
  gl_PointSize = min(aSize * uPixels, 96.0);
  gl_Position = toClip(position.xy);
}`;

export const PARTICLE_FRAGMENT = /* glsl */ `
uniform float uShape;      // 0 dot, 1 leaf or petal, 2 ash
uniform float uAdditive;   // embers and fireflies only add light
varying vec4 vColour;
varying float vAngle;
void main() {
  vec2 q = gl_PointCoord * 2.0 - 1.0;
  float c = cos(vAngle), s = sin(vAngle);
  q = vec2(c * q.x - s * q.y, s * q.x + c * q.y);
  float a;
  vec3 rgb = vColour.rgb;
  if (uShape < 0.5) {
    float r = length(q);
    a = r < 0.3 ? mix(1.0, 0.35, r / 0.3) : mix(0.35, 0.0, min(1.0, (r - 0.3) / 0.7));
    // A hot white core, the colour around it.
    rgb = mix(rgb, vec3(1.0), smoothstep(0.25, 0.0, r) * 0.6);
  } else if (uShape < 1.5) {
    float w = 0.62 * (1.0 - q.y * q.y);
    a = smoothstep(w, w - 0.12, abs(q.x)) * step(abs(q.y), 0.94);
    rgb *= 1.0 - 0.35 * smoothstep(0.08, 0.0, abs(q.x));   // the vein
  } else {
    float r = length(q / vec2(0.38, 0.22));
    a = smoothstep(1.0, 0.8, r);
  }
  a *= vColour.a;
  if (a < 0.004) discard;
  gl_FragColor = vec4(rgb * a, uAdditive > 0.5 ? 0.0 : a);
}`;

/** A cloud's shadow drifting over the table, or a crow: soft procedural shapes on board-space quads. */
export const DRIFTER_FRAGMENT = /* glsl */ `
uniform float uTime;
varying vec2 vLocal;
varying vec4 vColour;
varying float vIndex;
${NOISE}
void main() {
  if (vIndex < 0.5) {        // Cloud: lumpy, soft at its rim.
    float r = length(vLocal);
    float body = worldFbm(vLocal * 2.3 + 11.0) + worldFbm(vLocal * 5.1 - 3.0) * 0.35;
    float a = smoothstep(1.0, 0.25, r) * smoothstep(0.42, 0.75, body);
    a *= vColour.a;
    gl_FragColor = vec4(vColour.rgb * a, a);
    return;
  }
  // A bird, wings beating: two arcs that rise and fall about the body.
  float flap = sin(uTime * 15.0 + vIndex * 2.1);
  vec2 q = vLocal;
  float wing = abs(q.x);
  float lift = flap * 0.55 * wing - 0.15 * wing * wing;
  float d = abs(q.y + lift) - (0.13 * (1.0 - wing) + 0.03);
  float a = smoothstep(0.06, -0.02, d) * step(wing, 0.95);
  float body = smoothstep(0.2, 0.12, length(q / vec2(1.0, 1.6)));
  a = max(a, body) * vColour.a;
  if (a < 0.004) discard;
  gl_FragColor = vec4(vColour.rgb * a, a);
}`;

/**
 * Past the board's edges (a window taller or wider than the table): the painting mirrored outward from each edge, sinking
 * into a dark, slowly drifting haze, so the world goes on instead of stopping at a band.
 */
export const EXTEND_FRAGMENT = /* glsl */ `
uniform sampler2D uPlate;
uniform vec2 uBend[6];
uniform float uHeight;
uniform float uTime;
uniform vec3 uHaze;
uniform float uFade;       // points over which the mirrored painting sinks into haze
uniform vec3 uSpill;       // warm light spilling past the board's edge onto the dark around it (the walnut's lamp)
varying vec2 vBoard;
${NOISE}
float unbend(float b) {
  for (int i = 1; i < 6; i++) {
    if (b <= uBend[i].y || i == 5) {
      vec2 a = uBend[i - 1], c = uBend[i];
      return a.x + (b - a.y) / max(1e-6, c.y - a.y) * (c.x - a.x);
    }
  }
  return b;
}
void main() {
  vec2 p = vBoard;
  vec2 outside = max(vec2(0.0), max(-p, p - 1.0));
  if (outside.x <= 0.0 && outside.y <= 0.0) discard;
  vec2 m = vec2(p.x < 0.0 ? -p.x : p.x > 1.0 ? 2.0 - p.x : p.x, p.y < 0.0 ? -p.y : p.y > 1.0 ? 2.0 - p.y : p.y);
  m = clamp(m, 0.001, 0.999);
  vec3 colour = texture(uPlate, vec2(m.x, unbend(m.y))).rgb;
  float d = length(outside * vec2(956.0, uHeight));          // points past the edge
  vec2 q = p * vec2(9.56, uHeight / 100.0);
  float haze = worldFbm(q * 0.45 + vec2(uTime * 0.015, -uTime * 0.01)) ;
  float keep = exp(-d / uFade);
  vec3 dark = uHaze * (0.55 + 0.9 * haze);
  vec3 around = dark + uSpill * exp(-d / 260.0) * (0.75 + 0.5 * haze);
  gl_FragColor = vec4(mix(around, colour * 0.82, keep), 1.0);
}`;
