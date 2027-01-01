#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Board FX card shaders (SwiftUI colorEffect). Written for MagicMobile; the
// value-noise approach follows the common public-domain hash/fbm pattern.

static float mmHash(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

static float mmNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float a = mmHash(i);
    float b = mmHash(i + float2(1.0, 0.0));
    float c = mmHash(i + float2(0.0, 1.0));
    float d = mmHash(i + float2(1.0, 1.0));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static float mmFbm(float2 p) {
    float value = 0.0;
    float amplitude = 0.5;
    for (int i = 0; i < 4; i++) {
        value += amplitude * mmNoise(p);
        p *= 2.03;
        amplitude *= 0.5;
    }
    return value;
}

/// Burns a card away: pixels below a rising noise threshold vanish and a glowing
/// edge in `edgeColor` rides the boundary. progress 0 = intact, 1 = gone.
[[ stitchable ]] half4 mmDissolve(float2 position, half4 color, float2 size, float progress, half4 edgeColor) {
    if (color.a == 0.0h) { return color; }
    float2 uv = position / max(size, float2(1.0));
    // Bias toward burning from the bottom edge first.
    float n = mmFbm(uv * 5.0) * 0.8 + (1.0 - uv.y) * 0.2;
    float threshold = progress * 1.15 - 0.08;
    if (n < threshold) { return half4(0.0h); }
    float edge = 1.0 - smoothstep(threshold, threshold + 0.07, n);
    half4 glow = half4(edgeColor.rgb * color.a, color.a);
    return mix(color, glow, half(edge));
}

/// Holographic foil: a soft rainbow wash plus a bright diagonal glint. `phase`
/// moves the glint across the card (any real value; it wraps).
[[ stitchable ]] half4 mmFoil(float2 position, half4 color, float2 size, float phase, float intensity) {
    if (color.a == 0.0h) { return color; }
    float2 uv = position / max(size, float2(1.0));
    float diagonal = uv.x * 0.8 + uv.y * 0.6;
    float t = fract(diagonal * 1.3 - phase * 0.35);
    float3 rainbow = 0.5 + 0.5 * cos(6.28318 * (t + float3(0.0, 0.33, 0.67)));
    float glintPosition = fract(phase) * 1.6 - 0.3;
    float glint = pow(max(0.0, 1.0 - abs(diagonal - glintPosition) * 5.0), 3.0);
    float3 add = (rainbow * 0.16 + glint * 0.5) * intensity;
    half3 rgb = min(color.rgb + half3(add) * color.a, half3(color.a));
    return half4(rgb, color.a);
}

// MARK: Impacts and lines (BoardFXStage)
//
// Both draw light and its dark edge in one layer: colour above its own alpha adds light to what is under it, and `solid`
// (0 on a dark table, 1 on a bright one) turns the light into paint, because light alone disappears on cream stone.

static float mmHash1(float n) { return fract(sin(n * 127.1 + 311.7) * 43758.5453); }
static float mmOut(float t) { float u = 1.0 - saturate(t); return 1.0 - u * u * u; }

static half4 mmPaint(float3 light, float shade, float3 shadeColor, float solid, float edge) {
    float strength = saturate(max(light.r, max(light.g, light.b)));
    float paint = strength * mix(0.35, 0.96, solid);
    float alpha = 1.0 - (1.0 - saturate(shade)) * (1.0 - paint);
    float3 rgb = shadeColor * saturate(shade) * (1.0 - paint) + light;
    return half4(half3(min(rgb, float3(1.0))) * half(edge), half(alpha * edge));
}

/// A hit at the middle of a square: flash, shock ring, sparks thrown along `angle`, dust, and from `force` 2 on cracks of
/// light in the table. `t` is seconds since the hit; everything is gone after 0.75 s.
[[ stitchable ]] half4 mmImpact(float2 position, half4 color, float2 size, float t, float force, float angle, half4 tint,
                               float seed, float solid, float flash) {
    float R = size.x * 0.5;
    float2 p = (position - size * 0.5) / R;
    float r = length(p);
    if (r >= 1.0 || t < 0.0) { return half4(0.0h); }
    float a = atan2(p.y, p.x);
    float3 hue = float3(tint.rgb);
    float3 hot = mix(float3(1.0, 0.97, 0.9), hue, 0.15);
    float3 light = float3(0.0);
    float shade = 0.0;
    float edge = 1.0 - smoothstep(0.82, 1.0, r);

    // Flash: a hard white heart for two or three frames, its colour a little longer.
    light += hot * exp(-r * r * (46.0 - 8.0 * force)) * exp(-t * 20.0) * 1.7 * flash;
    light += hue * exp(-r * r * (13.0 - 2.0 * force)) * exp(-t * 11.0) * 0.75 * mix(0.35, 1.0, flash);

    // Shock ring with a dark rim.
    float q = saturate(t / (0.24 + 0.04 * force));
    float ringAt = 0.1 + (0.5 + 0.08 * force) * mmOut(q);
    float width = 0.012 + 0.07 * (1.0 - q);
    float ring = (1.0 - smoothstep(0.0, width, abs(r - ringAt))) * pow(1.0 - q, 1.3);
    light += mix(hue, hot, 0.35) * ring * 0.85;
    shade = max(shade, (1.0 - smoothstep(0.0, width * 1.5, abs(r - ringAt - width))) * (1.0 - q) * 0.45);

    // Sparks: thin streaks that shoot out and shorten, longer along the way the blow went.
    float count = 15.0 + 7.0 * force;
    float turn = (a - angle) / 6.2831853;
    float s = (turn - floor(turn)) * count;
    float cell = floor(s);
    float h1 = mmHash1(cell + seed), h2 = mmHash1(cell * 3.7 + seed + 9.0), h3 = mmHash1(cell * 7.3 + seed + 21.0);
    float offset = fract(s) - 0.5 - (h1 - 0.5) * 0.7;
    float along = cos((cell + 0.5) / count * 6.2831853);
    float speed = (0.4 + 0.55 * h2) * (0.72 + 0.28 * along);
    float life = 0.24 + 0.16 * h3;
    float head = speed * mmOut(t / life);
    float len = 0.5 * speed * saturate(1.0 - t / life) + 0.015;
    float u = (r - (head - len)) / len;
    if (u > 0.0 && u < 1.0 && t < life) {
        float d = abs(offset) * (6.2831853 / count) * r * R;
        // A needle: thin tail, a head no wider than its own light, cooling to the card's colour.
        float w = (0.7 + 0.9 * h3 + 0.3 * force) * smoothstep(0.0, 0.7, u) * (1.0 - smoothstep(0.9, 1.0, u)) + 0.15;
        float cool = 1.0 - t / life;
        float spark = 1.0 - smoothstep(w * 0.4, w, d);
        light += mix(hue, hot, u * cool) * spark * 1.25 * sqrt(cool);
        shade = max(shade, (1.0 - smoothstep(w, w * 2.4, d)) * 0.4 * u * cool);
    }

    // Cracks of light, then the dark they leave.
    if (force > 1.5) {
        float cracks = force > 2.5 ? 9.0 : 6.0;
        float opened = saturate(t / 0.05), glow = exp(-max(0.0, t - 0.09) * 9.0), scar = 1.0 - smoothstep(0.3, 0.72, t);
        for (float i = 0.0; i < cracks; i += 1.0) {
            float h = mmHash1(i * 5.1 + seed);
            float at = angle + (i + (h - 0.5) * 0.7) / cracks * 6.2831853;
            float reach = opened * (0.42 + 0.3 * mmHash1(i * 2.3 + seed + 4.0)) * (force > 2.5 ? 1.2 : 1.0);
            if (r > reach) { continue; }
            float bend = (mmNoise(float2(r * 9.0 + i * 13.0, seed)) - 0.5) * 0.85;
            float d = a - at - bend;
            d = abs(d - 6.2831853 * round(d / 6.2831853)) * r * R;
            float w = (1.4 + 1.5 * (force - 1.0)) * (1.0 - r / reach) + 0.4;
            light += hot * (1.0 - smoothstep(w * 0.5, w, d)) * glow * 1.3 + hue * exp(-d / (w * 3.0)) * glow * 0.35;
            shade = max(shade, (1.0 - smoothstep(w * 0.9, w * 1.9, d)) * 0.75 * scar);
        }
    }

    // Dust rolling out low over the table.
    float dustLife = saturate(t / 0.7);
    float dustAt = 0.16 + 0.5 * mmOut(dustLife);
    float dust = saturate(1.0 - abs(r - dustAt) / 0.3) * smoothstep(0.35, 0.75, mmFbm(p * 3.2 + seed)) * (1.0 - dustLife)
        * smoothstep(0.02, 0.08, t) * (0.3 + 0.16 * force);
    shade = 1.0 - (1.0 - shade) * (1.0 - dust * 0.8);
    float3 ash = mix(float3(0.30, 0.26, 0.23), float3(0.16, 0.13, 0.11), solid) * step(0.02, dust);
    return mmPaint(light, shade, ash * dust, solid, edge);
}

/// A bolt from `from` to `to` (points in this view), bowed by `bow` points. `head` runs 0 to 1 on the way and on to 1.6
/// while the tail follows it in. A soft one (`gentle` 1) carries a gift, a hard one a blow.
[[ stitchable ]] half4 mmBolt(float2 position, half4 color, float2 from, float2 to, float bow, float head, half4 tint,
                             float seed, float solid, float gentle, float weight) {
    float2 way = to - from;
    float L = max(length(way), 1.0);
    way /= L;
    float2 rel = position - from;
    float x = dot(rel, way) / L;
    float y = dot(rel, float2(-way.y, way.x)) - bow * 4.0 * x * (1.0 - x);
    float3 hue = float3(tint.rgb);
    float3 hot = mix(float3(1.0, 0.98, 0.93), hue, 0.2);
    float3 light = float3(0.0);
    float shade = 0.0;
    float tail = mix(0.5, 0.75, gentle);
    float behind = (head - x) / tail;
    if (x > 0.0 && x < 1.0 && behind > 0.0 && behind < 1.0) {
        float I = 1.0 - behind;
        float sway = gentle > 0.5 ? sin(x * 13.0 + seed) * 5.0 * behind : (mmNoise(float2(x * L * 0.07, seed + floor(head * 14.0))) - 0.5) * 20.0 * behind;
        float d = abs(y + sway);
        float w = weight * (0.7 + 3.0 * I * I);
        // Rounded off at the front, inside the heart's own light.
        I *= smoothstep(0.0, 0.16, behind);
        light += hot * (1.0 - smoothstep(w * 0.35, w * 0.8, d)) * I * 1.25;
        light += hue * exp(-d / (w * 1.5)) * I * 0.85;
        shade = max(shade, exp(-d * d / (w * w * 7.0)) * I * 0.5);
        // Sparks shed along the way.
        float cell = floor(x * L / 9.0);
        float h = mmHash1(cell + seed);
        float2 q = float2((fract(x * L / 9.0) - 0.5) * 9.0, y - (h - 0.5) * 34.0 * behind);
        light += mix(hue, hot, 0.5) * (1.0 - smoothstep(0.6, 2.0, length(q))) * step(0.45, h) * I;
    }
    if (head <= 1.04) {
        float hx = min(head, 1.0);
        float2 heart = from + way * L * hx + float2(-way.y, way.x) * bow * 4.0 * hx * (1.0 - hx);
        float d = length(position - heart), w = weight * 3.4;
        light += hot * exp(-d * d / (w * w * 0.45)) * 1.4 + hue * exp(-d / (w * 1.1)) * 0.7;
        shade = max(shade, exp(-d * d / (w * w * 3.2)) * 0.45);
    }
    return mmPaint(light, shade, float3(0.05, 0.04, 0.05), solid, 1.0);
}

// MARK: Full-screen scenes (BoardFXShowStage)
//
// One function for each colour's picture, drawn once for each thing it happens to and sized by that thing's tile. `t` is
// seconds since the deed (a little before it is negative), `life` how much of the picture there is (0 once the scene is over).

/// Sparks that rise (way -1) or fall in over `reach` points from the middle of `tile` wide columns.
static float3 mmRising(float2 rel, float tile, float reach, float t, float seed, float3 hue, float3 hot) {
    float wide = tile * 0.075;
    float cell = floor(rel.x / wide);
    float h1 = mmHash1(cell + seed), h2 = mmHash1(cell * 3.1 + seed + 7.0), h3 = mmHash1(cell * 5.7 + seed + 19.0);
    if (h1 < 0.35) { return float3(0.0); }
    float age = (t + 0.1 - h3 * 0.3) / (0.35 + 0.3 * h2);
    if (age <= 0.0 || age >= 1.0) { return float3(0.0); }
    float y = rel.y + reach * (0.25 + 0.75 * h2) * mmOut(age);
    float x = rel.x - (cell + 0.5 + (h2 - 0.5) * 0.5) * wide;
    float w = max(0.8, tile * 0.011) * (1.0 - 0.6 * age);
    float d = length(float2(x, y * (y > 0.0 ? 0.22 : 1.0)));
    return mix(hue, hot, 1.0 - age) * (1.0 - smoothstep(w * 0.4, w * 1.5, d)) * (1.0 - age * age) * 1.4;
}

/// What is thrown outward from a middle: one piece in each of `count` sectors. `p` and the result are in radii of the picture,
/// `q` 0 to 1 is how far they have come. x: how much of a piece is here, y: which side of it the light falls on.
static float2 mmThrown(float2 p, float q, float count, float inner, float outer, float size, float seed) {
    if (q <= 0.0 || q >= 1.0) { return float2(0.0); }
    float a = atan2(p.y, p.x) / 6.28318 + 0.5, cell = floor(a * count);
    float h1 = mmHash1(cell * 1.7 + seed), h2 = mmHash1(cell * 4.3 + seed + 11.0), h3 = mmHash1(cell * 7.9 + seed + 3.0);
    float at = ((cell + 0.3 + 0.4 * h1) / count - 0.5) * 6.28318;
    float2 way = float2(cos(at), sin(at));
    float2 d = p - way * mix(inner, outer * (0.55 + 0.45 * h2), mmOut(q));
    float along = dot(d, way), across = dot(d, float2(-way.y, way.x));
    // Long while it is fast, round as it slows.
    float w = size * (0.45 + 0.75 * h3) * (1.0 - 0.55 * q);
    float l = length(float2(along / (1.0 + 2.6 * (1.0 - q)), across)) / w;
    return float2(1.0 - smoothstep(0.72, 1.0, l), 0.5 - 0.5 * (d.x + d.y) / max(w * 1.4, 0.0001));
}

/// White: a column of light from the top of the screen that stands on a tile, soft far out to both sides. `foot` is where it
/// stands, `tile` its width. Where it lands the light opens over the table, and dust goes up in it.
[[ stitchable ]] half4 mmPillar(float2 position, half4 color, float2 foot, float tile, float t, float life, half4 tint, float seed, float solid) {
    float2 rel = position - foot;
    float3 hue = float3(tint.rgb), hot = float3(1.0, 0.985, 0.92);
    // It opens just before it takes the card, then draws together into a thread.
    float open = mix(0.2, 1.0, mmOut((t + 0.2) / 0.24)) * mix(1.0, 0.12, smoothstep(0.3, 0.72, t));
    float on = smoothstep(-0.22, -0.04, t) * life;
    float x = abs(rel.x) / (tile * 0.86 * open);
    float up = -rel.y / tile;
    float3 light = float3(0.0);
    float shade = 0.0;
    float stands = smoothstep(-0.16, 0.04, up);
    // The air around it: broad, with shafts in it that lean apart, darkest against a bright table.
    float fan = rel.x / (tile * (1.0 + 0.10 * max(0.0, 7.0 - up)));
    float shafts = 0.55 + 0.75 * mmNoise(float2(fan * 3.4 + seed, t * 0.9)) * mmNoise(float2(fan * 8.0 - seed, 3.0 - t * 0.7)) * 2.0;
    float air = exp(-pow(abs(rel.x) / (tile * mix(0.5, 1.5, open)), 2.0) * 1.15) * on * smoothstep(-0.5, 0.3, up);
    light += mix(hue, hot, 0.25) * air * shafts * 0.46;
    shade = air * 0.34 * mix(0.6, 1.25, solid);
    if (x < 1.0) {
        float n = mmFbm(float2(rel.x / tile * 5.0 + seed, up * 1.15 - t * 2.9));
        float a = pow(1.0 - x, 1.5) * (0.30 + 0.85 * n) + exp(-x * 13.0) * 1.0;
        light += mix(hue, hot, smoothstep(0.45, 0.0, x)) * a * on * stands;
        shade = max(shade, (1.0 - x) * on * stands * 0.35);
    }
    // It lands: the light opens over the table, flat as the table lies.
    float2 flat = float2(rel.x, rel.y * 1.9) / tile;
    float r = length(flat), land = smoothstep(-0.05, 0.05, t) * exp(-max(0.0, t - 0.05) * 4.2) * life;
    light += mix(hue, hot, exp(-r * 1.6)) * (exp(-r * r * 0.55) * 0.85 + exp(-r * r * 5.0) * 0.9) * land;
    shade = max(shade, exp(-r * r * 0.5) * 0.4 * land);
    // Rings that run out over the table.
    for (float i = 0.0; i < 2.0; i += 1.0) {
        float q = saturate((t - i * 0.13) / 0.5);
        if (q <= 0.0 || q >= 1.0) { continue; }
        float d = abs(r - 0.3 - 2.0 * mmOut(q));
        light += mix(hue, hot, 0.4) * (1.0 - smoothstep(0.0, 0.03 + 0.10 * (1.0 - q), d)) * (1.0 - q) * 0.95 * life;
        shade = max(shade, (1.0 - smoothstep(0.0, 0.18, d)) * (1.0 - q) * 0.34 * life);
    }
    if (abs(rel.x) < tile * 0.95) { light += mmRising(rel, tile, tile * 3.4, t, seed, hue, hot) * life; }
    // Dust: slow round motes, near and far, that the light catches.
    for (float k = 0.0; k < 2.0; k += 1.0) {
        float cell = tile * mix(0.34, 0.22, k);
        float2 g = float2(rel.x + sin(up * 1.3 + k * 2.0 + seed) * tile * 0.10, rel.y + (t + 0.1) * tile * mix(1.5, 2.3, k)) / cell;
        float2 id = floor(g), f = fract(g) - 0.5;
        float h = mmHash(id + seed + k * 31.0), h2 = mmHash(id * 1.7 + seed);
        if (h < 0.55) { continue; }
        float size = mix(0.09, 0.22, h2);
        float mote = 1.0 - smoothstep(size * 0.3, size, length(f - (float2(h2, fract(h * 7.0)) - 0.5) * 0.6));
        float there = smoothstep(0.0, 0.16, t) * exp(-pow(rel.x / (tile * 1.5), 2.0)) * smoothstep(3.2, 0.6, up) * smoothstep(-0.7, -0.1, up) * life;
        light += mix(hue, hot, 0.6) * mote * there * 0.95;
        shade = max(shade, mote * there * 0.5 * solid);
    }
    return mmPaint(light, shade, float3(0.10, 0.07, 0.03), solid, 1.0);
}

/// Blue: a whirl that pulls the table into itself. `size` is a square around the tile, `origin` where that square lies in
/// `picture`, a still of the board taken before (`whole` its size; 0 without one: then it is water alone). `dark` is how far
/// the board around it is dimmed, so its edge can't be seen. When it closes a wet ring runs out and drops fly.
[[ stitchable ]] half4 mmWhirl(float2 position, half4 color, float2 size, float2 origin, float2 whole, float t, float life, float dark, half4 night, half4 tint, half4 deep,
                               float seed, float solid, texture2d<half> picture) {
    float R = size.x * 0.5;
    float2 p = (position - size * 0.5) / R;
    float far = length(p);
    if (far >= 1.0) { return half4(0.0h); }
    float3 hue = float3(tint.rgb), hot = float3(0.9, 0.98, 1.0), rgb = float3(0.0);
    float alpha = 0.0;
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);

    // It opens, pulls harder and harder, and is drawn through its own middle.
    float shut = smoothstep(0.32, 0.5, t), wide = mix(0.45, 1.0, mmOut((t + 0.24) / 0.3)) * mix(1.0, 0.16, shut * shut);
    float there = smoothstep(-0.25, -0.12, t) * (1.0 - smoothstep(0.44, 0.51, t)) * life;
    float r = far / wide;
    if (r < 1.0 && there > 0.0) {
        float pull = smoothstep(-0.22, 0.3, t), in1 = 1.0 - r, angle = atan2(p.y, p.x);
        float turn = pull * (1.6 + 5.2 * in1) * in1 * in1 * 1.9 + max(0.0, t) * 5.0 * in1 * in1;
        // The water's own lines: two torn arms and finer ones between, drawn along the turning.
        float w = angle + 4.2 * log(r + 0.07) - t * 8.5;
        float2 ro = float2(cos(w), sin(w));
        float n = mmFbm(ro * 2.4 + float2(r * 2.0 - t * 1.1 + seed, t * 0.4));
        float fine = mmNoise(float2(r * 24.0 + n * 6.0, seed) + ro * 1.5);
        float arm = 0.5 + 0.5 * sin(w * 2.0 + n * 7.0);
        float body = smoothstep(1.0, 0.62, r + (n - 0.45) * 0.4), hole = 1.0 - smoothstep(0.10, 0.34, r);
        float3 base = float3(deep.rgb) * 1.6;
        if (whole.x > 0.0) {
            // What is here comes from further out and further round, and the waves shift it once more.
            float from = r + pull * 0.58 * in1 * sqrt(in1), ripple = (arm - 0.5) * 0.05 * body;
            float2 way = float2(cos(angle + turn), sin(angle + turn)) * (from + ripple) * wide * R;
            base = float3(picture.sample(smooth, (origin + size * 0.5 + way) / whole).rgb);
            base = mix(mix(base, float3(night.rgb), dark), base * mix(float3(1.0), float3(0.42, 0.72, 1.05), body * 0.75), body);
        }
        // A funnel: the far wall is lit, the near one lies in its own dark.
        float wall = dot(p / max(far, 0.001), normalize(float2(0.45, 0.9))) * 0.5 + 0.5;
        float depth = smoothstep(0.66, 0.16, r);
        rgb = mix(base, hue * mix(0.10, 0.62, wall) * (0.35 + 0.65 * n), depth * 0.62 * body + (whole.x > 0.0 ? 0.0 : 0.5 * body));
        rgb *= 1.0 - 0.55 * body * (1.0 - arm) * (0.4 + 0.6 * depth);
        rgb = mix(rgb, float3(deep.rgb) * 0.5, hole);
        // Crests: wet, sharp on the side of the light.
        float crest = pow(arm, 5.0) * (0.25 + 0.95 * fine) * body * (1.0 - hole);
        rgb += mix(hue, hot, smoothstep(0.35, 0.9, crest)) * crest * 0.95;
        // The rim of the hole.
        float lip = exp(-pow((r - 0.27 - (n - 0.45) * 0.09) / 0.045, 2.0));
        rgb += mix(hue, hot, 0.55 + 0.45 * wall) * lip * (0.35 + 1.05 * wall) * (0.6 + 0.6 * fine);
        float cover = whole.x > 0.0 ? smoothstep(1.0, 0.9, r) : body * 0.94;
        alpha = cover * there;
        rgb = min(rgb, float3(1.0)) * alpha;
    }

    // It closes: one wet ring, lit on its back and dark before it, and drops.
    float q = (t - 0.45) / 0.34;
    if (q > 0.0 && q < 1.0) {
        float d = far - mix(0.10, 0.92, mmOut(q)), thin = mix(0.075, 0.03, q), fade = (1.0 - q * q) * life;
        float back = exp(-pow(d / thin, 2.0)), before = exp(-pow((d - thin * 1.5) / (thin * 1.5), 2.0));
        float torn = 0.55 + 0.9 * mmNoise(float2(atan2(p.y, p.x) * 3.0 + seed, far * 5.0));
        float s = before * 0.5 * fade;
        rgb = mix(rgb, float3(deep.rgb), s); alpha = max(alpha, s);
        if (whole.x > 0.0 && far > 0.3) {
            float2 at = origin + position - p / max(far, 0.001) * back * R * 0.10;
            float k = back * 0.8 * fade;
            rgb = mix(rgb, float3(picture.sample(smooth, at / whole).rgb) * (1.0 - dark) + hue * 0.16, k); alpha = max(alpha, k);
        }
        float crest = exp(-pow((d + thin * 0.35) / (thin * 0.5), 2.0)) * torn * fade;
        rgb += mix(hue, hot, 0.5) * crest * 0.9; alpha = max(alpha, crest * mix(0.5, 0.95, solid));
        float2 drop = mmThrown(p, q, 13.0, 0.26, 1.02, 0.068, seed);
        float2 more = mmThrown(p, saturate(q * 1.1), 21.0, 0.24, 0.80, 0.040, seed + 41.0);
        float c = max(drop.x, more.x) * (1.0 - q * q * q) * smoothstep(0.0, 0.12, q) * life, lit = drop.x > more.x ? drop.y : more.y;
        float3 wet = mix(float3(deep.rgb) + hue * 0.35, hot, smoothstep(0.45, 0.95, lit));
        rgb = mix(rgb, wet, c); alpha = max(alpha, c);
    }
    return half4(half3(min(rgb, float3(1.0))), half(saturate(alpha)));
}

/// Black: smoke that closes in over the whole board from its edges, lit at its rim. `close` 0 is open, 1 shut. Below
/// `foot` lies the hand, which it only veils.
[[ stitchable ]] half4 mmSmoke(float2 position, half4 color, float2 middle, float reach, float t, float close, float foot, half4 rimTint, float seed) {
    float2 p = (position - middle) / reach;
    float d = length(p * float2(1.15, 0.82));
    float e = 1.55 - close * 1.6;
    // Far inside the opening there is nothing to work out.
    if (d < e - 0.62) { return half4(0.0h); }
    float n = mmFbm(p * 2.3 + float2(t * 0.42 + seed, -t * 0.6)) * 0.7 + mmNoise(p * 9.0 - float2(t * 0.8, t * 0.3)) * 0.22;
    float m = smoothstep(e - 0.22, e + 0.26, d + (n - 0.45) * 1.05);
    float rim = smoothstep(0.04, 0.34, m) * smoothstep(0.7, 0.34, m);
    float3 body = mix(float3(0.016, 0.010, 0.026), float3(0.085, 0.055, 0.125), n * n);
    float there = saturate(close * 5.0) * mix(1.0, 0.45, smoothstep(foot - 30.0, foot + 30.0, position.y));
    float a = m * 0.94 * there;
    float3 light = float3(rimTint.rgb) * rim * n * n * 1.9 * there;
    return half4(half3(min(body * a + light, float3(1.0))), half(max(a, rim * 0.3 * there)));
}

/// Red: fire that stands up out of a tile (`tile` wide and high, its middle at `middle`), a flash, and embers.
[[ stitchable ]] half4 mmBlaze(float2 position, half4 color, float2 middle, float2 tile, float t, float life, float seed, float solid, float flash) {
    if (t < 0.0) { return half4(0.0h); }
    float2 rel = position - middle;
    float2 p = float2(rel.x / (tile.x * 1.05), (rel.y - tile.y * 0.02) / (tile.y * 0.7));
    float burn = smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.26, 0.7, t)) * life;
    float3 light = float3(0.0);
    float shade = 0.0;
    if (abs(p.x) < 1.0 && p.y < 1.0 && p.y > -2.4) {
        float high = (1.0 - p.y) * 0.5;
        float n = mmFbm(float2(p.x * 3.2 + seed, p.y * 1.9 + t * 4.4));
        float f = n * 1.95 - high * 1.02 - 0.12 - (1.0 - burn) * 0.9;
        float a = smoothstep(0.0, 0.3, f) * smoothstep(1.0, 0.5, abs(p.x)) * smoothstep(1.0, 0.6, p.y + p.x * p.x * 0.5);
        light += mix(float3(1.0, 0.2, 0.02), float3(1.0, 0.88, 0.46), smoothstep(0.12, 0.75, f)) * a * 1.2;
        shade = a * 0.5;
    }
    float r = length(rel) / tile.y;
    light += float3(1.0, 0.95, 0.84) * exp(-r * r * 7.0) * exp(-t * 17.0) * 1.5 * flash;
    light += float3(1.0, 0.42, 0.12) * exp(-r * r * 1.9) * exp(-t * 6.0) * 0.6;
    light += mmRising(rel - float2(0.0, tile.y * 0.3), tile.x, tile.y * 2.3, t * 0.9, seed, float3(1.0, 0.36, 0.06), float3(1.0, 0.9, 0.55)) * life;
    return mmPaint(light, shade, float3(0.16, 0.03, 0.01), solid, 1.0);
}

/// Green: the bark of one root, a fill for the root's own outline. `line` is its middle: x, y, half width and length so far for each
/// point. A round back lit from above left, grain that winds along it, and sap that runs to its head in the furrows.
[[ stitchable ]] half4 mmBark(float2 position, device const float *line, int count, float head, float t, half4 tint, float seed) {
    float best = 1e6, off = 0.0, w = 1.0, s = 0.0;
    float2 side = float2(1.0, 0.0);
    for (int i = 0; i + 7 < count; i += 4) {
        float2 a = float2(line[i], line[i + 1]), b = float2(line[i + 4], line[i + 5]), ab = b - a, ap = position - a;
        float k = saturate(dot(ap, ab) / max(dot(ab, ab), 0.001));
        float2 d = ap - ab * k;
        float half1 = max(mix(line[i + 2], line[i + 6], k), 0.3), l = length(d) / half1;
        if (l < best) {
            best = l; w = half1; s = mix(line[i + 3], line[i + 7], k);
            float2 way = ab / max(length(ab), 0.001);
            side = float2(-way.y, way.x); off = dot(d, side) / half1;
        }
    }
    float n = clamp(off, -1.0, 1.0), nz = sqrt(saturate(1.0 - n * n));
    float wind = n * 2.6 + s * 0.022 + 0.9 * mmNoise(float2(s * 0.035, seed));
    float furrow = mmFbm(float2(wind * 2.2 + seed, s * 0.03)) * 0.65 + 0.35 * mmNoise(float2(wind * 7.0, s * 0.12 + seed));
    float3 normal = normalize(float3(side * (n + (furrow - 0.5) * 0.9), nz + 0.12));
    float lit = saturate(dot(normal, normalize(float3(-0.52, -0.74, 0.62))));
    float3 hue = float3(tint.rgb);
    float3 rgb = mix(float3(0.055, 0.035, 0.02), float3(0.74, 0.53, 0.28), lit * (0.35 + 1.15 * furrow));
    // Green wood toward its young end.
    rgb = mix(rgb, rgb * float3(0.75, 1.35, 0.55), smoothstep(0.35, 1.0, s / max(head, 1.0)) * 0.7);
    // The bright edge.
    rgb += mix(hue, float3(1.0, 0.98, 0.72), 0.55) * pow(saturate(dot(normalize(float3(side * n, nz * 0.55)), normalize(float3(-0.55, -0.80, 0.10)))), 3.6) * 1.35;
    // Sap.
    float run = exp(-pow((s - head * 1.15 * smoothstep(-0.25, 0.25, t)) / 46.0, 2.0)) + 0.28;
    rgb += hue * smoothstep(0.42, 0.24, furrow) * nz * run * 1.15;
    rgb *= 1.0 - 0.6 * smoothstep(0.80, 1.0, abs(n)) * step(lit, 0.55);
    return half4(half3(min(rgb, float3(1.0))), 1.0h);
}

/// Broken stone on its way out: how much of a piece is here, and how light the face is that looks at us. Every piece turns and has its own corners.
static float2 mmStones(float2 p, float q, float count, float inner, float outer, float size, float seed) {
    if (q <= 0.0 || q >= 1.0) { return float2(0.0); }
    float cell = floor((atan2(p.y, p.x) / 6.28318 + 0.5) * count);
    float h1 = mmHash1(cell * 1.7 + seed), h2 = mmHash1(cell * 4.3 + seed + 11.0), h3 = mmHash1(cell * 7.9 + seed + 3.0);
    float at = ((cell + 0.25 + 0.5 * h1) / count - 0.5) * 6.28318, spin = h2 * 6.28318 + q * (h3 - 0.5) * 14.0;
    float2 d = p - float2(cos(at), sin(at)) * mix(inner, outer * (0.35 + 0.65 * h2), mmOut(q));
    float2 e = float2(d.x * cos(spin) - d.y * sin(spin), d.x * sin(spin) + d.y * cos(spin)) / (size * (0.28 + 0.9 * h3 * h3));
    // Cut by five edges, each at a distance of its own.
    float out1 = -1.0, face = 0.0;
    for (int i = 0; i < 5; i++) {
        float turn = (float(i) + 0.55 * mmHash1(cell * 3.1 + float(i) * 9.7 + seed)) * 1.25664;
        float edge = dot(e, float2(cos(turn), sin(turn))) / (0.5 + 0.5 * mmHash1(cell + float(i) * 5.3 + seed));
        if (edge > out1) { out1 = edge; face = 0.5 - 0.5 * sin(turn - spin); }
    }
    return float2(1.0 - smoothstep(0.86, 1.0, out1), face * smoothstep(0.1, 0.5, out1) + 0.55 * (1.0 - smoothstep(0.1, 0.5, out1)));
}

/// A heavy thing lands: the table gives under it, a wall of dust runs out and chips fly. `size` is a square around the tile,
/// `tile` the tile's height in radii of that square.
[[ stitchable ]] half4 mmQuake(float2 position, half4 color, float2 size, float tile, float t, float life, half4 tint, float seed, float solid) {
    if (t < 0.0) { return half4(0.0h); }
    float2 p = (position - size * 0.5) / (size.x * 0.5);
    float r = length(p);
    if (r >= 1.0) { return half4(0.0h); }
    float3 hue = float3(tint.rgb), hot = float3(1.0, 0.95, 0.84), light = float3(0.0);
    float shade = 0.0, a = atan2(p.y, p.x);
    // Cracks in the table, jagged, lit from under it while they are new.
    float burn = exp(-t * 5.5) * life, open = mmOut(t / 0.09);
    float ray = (a / 6.28318 + 0.5) * 11.0, cell = floor(ray);
    float h = mmHash1(cell + seed), bend = (mmNoise(float2(r * 13.0 + cell * 5.0, seed)) - 0.5) * 0.5;
    float long1 = tile * (1.5 + 1.9 * h) * open;
    float off = abs(fract(ray) - 0.5 - bend) * r * 0.57, half1 = 0.016 * (1.0 - r / max(long1, 0.01));
    if (r < long1 && r > tile * 0.8) {
        float crack = 1.0 - smoothstep(half1 * 0.5, half1, off);
        shade = crack * 0.85 * life * (1.0 - smoothstep(0.25, 0.45, t));
        light += mix(hue, hot, 0.5) * (1.0 - smoothstep(0.0, half1 * 2.6, off)) * burn * 1.25;
    }
    // The blow runs out over the table, torn, with the dark of its trough before it.
    float q = saturate(t / 0.46), at = mix(tile * 0.5, 0.90, mmOut(q));
    float n = mmFbm(float2(cos(a), sin(a)) * (2.2 + r * 2.0) + float2(seed, -t * 1.5)), fine = mmNoise(p * 17.0 + float2(seed, t * 3.0));
    float d = r - at - (n - 0.47) * 0.16;
    light += mix(hue, hot, 0.4) * (exp(-pow(d / mix(0.045, 0.02, q), 2.0)) + 0.35 * exp(-abs(d) / 0.07)) * (1.0 - q) * (0.35 + 1.2 * n) * 1.1 * life;
    shade = max(shade, exp(-pow((d - 0.07) / 0.07, 2.0)) * (1.0 - q) * 0.6 * life);
    // Dust: a rolling wall behind it, thick at its foot, thin where it has spread.
    if (d < 0.06) {
        float back = max(0.0, -d), roll = mmFbm(p * 5.2 / (0.55 + at) + float2(seed, t * 0.9)) * 0.72 + fine * 0.28;
        float wall = smoothstep(0.06, -0.03, d) * exp(-back * back * 7.0) * smoothstep(tile * 0.25, tile * 0.75, r);
        float dust = smoothstep(0.20, 0.50, roll) * wall * (1.0 - smoothstep(0.55, 1.05, t / 0.5)) * life;
        float3 grit = mix(float3(0.10, 0.08, 0.065), float3(0.80, 0.71, 0.58), saturate((roll - 0.30) * 2.5 - p.y * 0.25));
        grit = mix(grit, hue, 0.35 * exp(-back * 9.0));
        light = mix(light, grit * dust, saturate(dust * 1.1)); shade = max(shade, dust * 0.95);
    }
    float2 chip = mmStones(p, t / 0.46, 17.0, tile * 0.5, 0.95, 0.052, seed + 5.0), small = mmStones(p, t / 0.42, 31.0, tile * 0.5, 0.8, 0.024, seed + 23.0);
    if (small.x > chip.x) { chip = small; }
    float stone = chip.x * life * (1.0 - smoothstep(0.3, 0.46, t));
    light = mix(light, mix(float3(0.10, 0.08, 0.07), float3(0.78, 0.69, 0.57), chip.y), stone);
    shade = max(shade, stone);
    light += hot * exp(-pow(r / (tile * 0.9), 2.0)) * exp(-t * 15.0) * 0.8;
    return mmPaint(light, shade, float3(0.06, 0.045, 0.035), solid, 1.0);
}

/// A wipe: one torn front that goes over the whole table, and what it leaves hanging in the air. `front` is where it is now, `way`
/// 1 down the screen or -1 up, `tile` the height of a card.
[[ stitchable ]] half4 mmWave(float2 position, half4 color, float2 size, float front, float way, float tile, float t, float life, half4 tint, float seed, float solid) {
    float x = position.x / tile, lean = sin(position.x / size.x * 3.1416) * 0.55;
    float torn = (mmFbm(float2(x * 1.15 + seed, t * 2.2)) - 0.47) * 1.15 + (mmNoise(float2(x * 6.5, t * 7.0 + seed)) - 0.5) * 0.24;
    // Ahead of it is more than 0. It bulges in the middle, as a thing with weight does.
    float base = (position.y - front) * way / tile - lean;
    if (base > 2.0 || base < -4.4) { return half4(0.0h); }
    float curl = mmFbm(float2(x * 1.5 + seed + base * 0.35, base * 1.25 + t * 3.0)), fine = mmNoise(float2(x * 7.0 + curl * 3.0, base * 3.2 + t * 7.0));
    float u = base - torn * 0.55 - (curl - 0.47) * 1.5 - (fine - 0.5) * 0.32;
    float3 hue = float3(tint.rgb), hot = mix(hue, float3(1.0, 0.98, 0.93), 0.72), light = float3(0.0);
    // The table goes dark just before it.
    float shade = smoothstep(1.3, 0.0, u) * 0.55 * step(0.0, u);
    float back = max(0.0, -u), body = smoothstep(0.05, -0.05, u) * smoothstep(3.8, 0.6, back);
    if (body > 0.0) {
        float smoke = mmFbm(float2(x * 1.05 - seed, base * 0.7 + t * 1.8)) * 0.7 + curl * 0.45;
        float burn = exp(-back * 2.1);
        // Dark smoke with the fire's light in its folds, and the fire itself only along its front.
        float fold = smoothstep(0.34, 0.72, smoke);
        float3 cloud = mix(float3(0.035, 0.03, 0.035) + hue * 0.03, hue * 0.26 + 0.07, fold * fold);
        float vein = exp(-abs(smoke - 0.54 - 0.10 * back) * 16.0);
        cloud += hue * vein * burn * 0.95;
        cloud = mix(cloud, hue, saturate(exp(-back * 3.6) * (0.55 + 1.0 * fine)));
        cloud = mix(cloud, hot, saturate(exp(-back * 9.0) * (0.75 + 0.9 * fine)));
        float thick = body * saturate(0.45 + 1.0 * smoke + exp(-back * 5.0)) * mix(1.0, 0.45, smoothstep(0.6, 2.8, back));
        light = cloud * thick; shade = max(shade, thick * 0.96);
    }
    // Scraps torn up, tumbling after it.
    float2 g = float2(x * 1.9, (position.y * way / tile + t * 3.4) * 1.5), id = floor(g), f = fract(g) - 0.5;
    float h = mmHash(id + seed);
    if (h > 0.58 && u < 0.5) {
        float spin = t * 14.0 * (h - 0.8) * 5.0 + h * 40.0;
        float2 c = f - (float2(mmHash(id * 2.3), mmHash(id * 3.1)) - 0.5) * 0.5;
        c = float2(c.x * cos(spin) + c.y * sin(spin), -c.x * sin(spin) + c.y * cos(spin));
        float scrap = (1.0 - smoothstep(0.11, 0.15, abs(c.x) + abs(c.y) * 2.1)) * smoothstep(-2.8, -0.4, u);
        light = mix(light, mix(hue, hot, fract(h * 9.0)), scrap); shade = max(shade, scrap);
    }
    return mmPaint(light * life, shade * life, mix(hue * 0.10, float3(0.03), 0.5), solid, 1.0);
}

/// A ring of light: a white core, its colour around it, and a soft edge. `d` from its middle line, `w` its width.
static float3 mmGlowRing(float d, float w, float3 hue) {
    float l = abs(d) / w;
    return float3(1.0, 0.99, 0.95) * exp(-l * l * 5.0) + hue * (exp(-l * l * 0.9) * 0.75 + exp(-l * 0.55) * 0.22);
}

/// A planeswalker: a line of light stands up, opens into a way with depth in it, and closes to a line again. `tile` is the half
/// size of the card in front of it, `tall` the way's half height (both in radii of the square), `open` 0 a line, 1 wide open.
[[ stitchable ]] half4 mmGate(float2 position, half4 color, float2 size, float2 tile, float tall, float open, float there, float star, float t, float life, half4 tint, float seed, float solid) {
    float2 p = (position - size * 0.5) / (size.x * 0.5);
    float r = length(p);
    if (r >= 1.0 || there <= 0.0) { return half4(0.0h); }
    float3 hue = float3(tint.rgb), hot = float3(1.0, 0.99, 0.95), light = float3(0.0);
    float a = atan2(p.x, -p.y), shade = 0.0;
    // Pointed above and below, as a flame is: how far inside its edge this is, torn a little by what blows out of it.
    float y = p.y / tall, half1 = tall * 0.66 * open * pow(saturate(1.0 - y * y), 0.85);
    float n = mmFbm(float2(p.y * 4.5 - t * 1.6, seed + sign(p.x) * 3.0 + abs(p.x) * 2.0));
    float d = abs(p.x) - half1 - (n - 0.47) * 0.07 * open;
    float ends = smoothstep(1.06, 0.94, abs(y));
    if (d < 0.0 && open > 0.02) {
        // Inside: dark, with light streaming out of its far end past the card.
        float2 dir = p / max(r, 0.001);
        float stream = mmNoise(dir * 7.0 + seed) * mmNoise(float2(a * 9.0, r * 5.0 - t * 6.5));
        float deep1 = smoothstep(0.0, -0.16, d);
        light += hue * (0.20 + 1.9 * stream * stream * 2.0) * smoothstep(-0.02, -0.12, d) * 0.9;
        light += mix(hue, hot, 0.5) * exp(-pow(r / (tall * 0.55), 2.0) * 1.6) * 0.75;
        shade = mix(0.9, 0.62, deep1) * ends;
    }
    // Its edge burns, white where it is torn and its colour far out.
    float burn = exp(-pow(d / 0.018, 2.0)) * (0.65 + 0.9 * n) + exp(-abs(d) / 0.055) * 0.42;
    light += mix(hue, hot, exp(-abs(d) / 0.02) * 0.8) * burn * ends * 1.15;
    // Shafts over the table, longest along the line it stands on.
    float shaft = pow(mmNoise(float2(a * 6.5 + seed, t * 0.8)), 2.0) * 1.3 + 0.25;
    float out1 = smoothstep(1.0, 0.25, r) * step(0.0, d);
    light += hue * shaft * out1 * exp(-max(0.0, d) * 3.6) * 0.75 * mix(0.5, 1.0, open);
    shade = max(shade, out1 * 0.5 * exp(-max(0.0, d) * 4.0));
    // While it is a line it is thin light standing up; in a comic's look a star, longer still across.
    float thin = 1.0 - open;
    light += mix(hue, hot, 0.75) * (exp(-abs(p.x) * 75.0 - abs(p.y) * 2.2) + star * exp(-abs(p.y) * 110.0 - abs(p.x) * 2.6) * 0.9 + exp(-r * 9.0)) * thin * smoothstep(1.0, 0.8, r) * 1.3;
    // The card stands in front of it.
    float2 q = abs(p) - tile;
    float card = smoothstep(0.02, -0.01, max(q.x, q.y)) * smoothstep(-0.05, 0.05, t - 0.25);
    light *= 1.0 - card * 0.9; shade *= 1.0 - card;
    return mmPaint(light * life * there, shade * life * there, hue * 0.05, solid, 1.0);
}

/// An extra turn: a hand of light goes once round and the hours it has passed shine; then it strikes. `round` 0 to 1 is how far
/// it has come, `strike` seconds since it closed.
[[ stitchable ]] half4 mmDial(float2 position, half4 color, float2 size, float round1, float strike, float bursts, float life, half4 tint, float seed, float solid) {
    float2 p = (position - size * 0.5) / (size.x * 0.5) * 1.75;
    float r = length(p);
    if (r >= 1.75) { return half4(0.0h); }
    float3 hue = float3(tint.rgb), hot = float3(1.0, 0.985, 0.92), light = float3(0.0);
    float turn = fract(atan2(p.x, -p.y) / 6.28318 + 1.0), behind = round1 - turn, passed = step(0.0, behind);
    float done = smoothstep(0.0, 0.08, strike);
    float shade = smoothstep(1.28, 0.95, r) * 0.72;
    if (r < 1.0) {
        // What it has passed: brightest right behind the hand, in fine rays from the middle.
        float ray = 0.55 + 0.75 * mmNoise(float2(turn * 70.0, seed + r * 1.5));
        float trail = exp(-behind * 5.5) * passed * (1.0 - done);
        light += mix(hue, hot, trail * 0.55) * trail * ray * (0.25 + 0.75 * r) * 0.95;
        light += hue * passed * (0.10 + 0.16 * r * r) * ray;
        light += mix(hue, hot, 0.5) * exp(-max(0.0, strike) * 6.0) * step(0.0, strike) * (0.25 + 0.5 * ray * r);
    }
    // The hours, each flaring as the hand goes over it.
    float hour = round(turn * 12.0) / 12.0, off = (turn - hour) * 6.28318 * r, big = fmod(round(turn * 12.0), 3.0) < 0.5 ? 1.0 : 0.0;
    float since = round1 - hour + (hour >= 0.999 ? 1.0 : 0.0), lit = step(0.0, since), flare1 = exp(-max(0.0, since) * 9.0) * lit * (1.0 - done);
    float in1 = mix(0.80, 0.70, big) - 0.10 * flare1, wide = mix(0.016, 0.028, big) * (1.0 + 1.4 * flare1);
    float bar = (1.0 - smoothstep(wide * 0.6, wide, abs(off))) * smoothstep(in1 - 0.015, in1 + 0.015, r) * smoothstep(0.945, 0.925, r);
    light += mix(mix(float3(0.5), hue, lit), hot, lit * (0.35 + 0.65 * flare1)) * bar * mix(0.45, 1.25, lit);
    light += hue * exp(-abs(off) / (wide * 3.0)) * smoothstep(in1 - 0.2, in1, r) * smoothstep(1.1, 0.9, r) * flare1 * 0.9;
    // The rim closes behind the hand.
    light += mmGlowRing(r - 1.03, 0.030, hue) * max(passed, done);
    light += hue * 0.35 * exp(-pow((r - 1.03) / 0.010, 2.0));
    // The hand, and the star at its tip.
    float ha = round1 * 6.28318;
    float2 way = float2(sin(ha), -cos(ha));
    float along = dot(p, way), across = dot(p, float2(-way.y, way.x));
    float half1 = 0.034 * saturate(1.0 - along / 1.03) + 0.006;
    if (along > -0.16 && along < 1.03) { light += hot * (1.0 - smoothstep(half1 * 0.6, half1, abs(across))) * 1.2 + hue * exp(-abs(across) / 0.05) * 0.5; }
    float2 tip = p - way * 1.03;
    float star = exp(-length(tip) * 9.0) + bursts * (exp(-abs(tip.x) * 60.0 - abs(tip.y) * 5.0) + exp(-abs(tip.y) * 60.0 - abs(tip.x) * 5.0));
    light += mix(hue, hot, 0.7) * star * 0.9 * (1.0 - done * 0.75);
    // It strikes: in a comic's look two rings, the second after the first; in the others light that spreads.
    light += hue * (1.0 - bursts) * exp(-max(0.0, r - 1.0) * 4.5) * exp(-max(0.0, strike) * 5.0) * step(0.0, strike) * 0.55;
    for (float i = 0.0; i < 2.0 * bursts; i += 1.0) {
        float q = (strike - i * 0.09) / 0.34;
        if (q <= 0.0 || q >= 1.0) { continue; }
        float d = r - mix(1.03, 1.68, mmOut(q));
        light += mmGlowRing(d, mix(0.06, 0.02, q), hue) * (1.0 - q);
        shade = max(shade, exp(-pow(d / 0.08, 2.0)) * 0.4 * (1.0 - q));
    }
    light *= smoothstep(1.75, 1.6, r);
    return mmPaint(light * life, shade * life, float3(0.02, 0.02, 0.03), solid, 1.0);
}

// MARK: The picture of the board (BoardFXLens)

/// A ring that bends what it passes over, with a little colour at its edge. Only the ring is drawn, out of a still picture of the
/// screen; everywhere else the board itself shows. `origin` is where this view lies in the picture, `whole` the picture's size.
[[ stitchable ]] half4 mmBend(float2 position, half4 color, float2 origin, float2 whole, float2 middle, float radius, float wide, float push, half4 tint,
                              texture2d<half> picture) {
    float2 d = position - middle;
    float l = max(length(d), 1.0);
    float k = exp(-pow((l - radius) / wide, 2.0));
    if (k < 0.03) { return half4(0.0h); }
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    float2 off = -d / l * k * push;
    float2 at = position + origin;
    half r = picture.sample(smooth, (at + off * 1.28) / whole).r;
    half g = picture.sample(smooth, (at + off) / whole).g;
    half b = picture.sample(smooth, (at + off * 0.72) / whole).b;
    half3 rgb = half3(r, g, b) + tint.rgb * half(pow(k, 3.0) * 0.16);
    half a = half(smoothstep(0.03, 0.2, k));
    return half4(min(rgb, half3(1.0h)) * a, a);
}

/// The still picture in two colours of the look.
[[ stitchable ]] half4 mmTwoTone(float2 position, half4 color, float2 origin, float2 whole, half4 dark, half4 light, texture2d<half> picture) {
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    half3 c = picture.sample(smooth, (position + origin) / whole).rgb;
    half y = dot(c, half3(0.3h, 0.55h, 0.15h));
    half a = smoothstep(0.34h, 0.44h, y);
    return half4(mix(dark.rgb, light.rgb, a), 1.0h);
}
