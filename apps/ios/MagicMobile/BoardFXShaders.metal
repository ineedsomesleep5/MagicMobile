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

/// White: a column of light from the top of the screen that stands on a tile. `foot` is where it stands, `tile` its width.
[[ stitchable ]] half4 mmPillar(float2 position, half4 color, float2 foot, float tile, float t, float life, half4 tint, float seed, float solid) {
    float2 rel = position - foot;
    float3 hue = float3(tint.rgb), hot = float3(1.0, 0.985, 0.92);
    // It opens just before it takes the card, then draws together into a thread.
    float open = mix(0.2, 1.0, mmOut((t + 0.2) / 0.24)) * mix(1.0, 0.12, smoothstep(0.28, 0.72, t));
    float on = smoothstep(-0.22, -0.04, t) * life;
    float x = abs(rel.x) / (tile * 0.72 * open);
    float up = -rel.y / tile;
    float3 light = float3(0.0);
    float shade = 0.0;
    float stands = smoothstep(-0.16, 0.04, up);
    if (x < 1.0) {
        float n = mmFbm(float2(rel.x / tile * 5.0 + seed, up * 1.15 - t * 2.9));
        float a = pow(1.0 - x, 1.7) * (0.42 + 0.9 * n) + exp(-x * 13.0) * 1.15;
        light += mix(hue, hot, smoothstep(0.4, 0.0, x)) * a * on * stands;
        shade = max(shade, (1.0 - x) * on * stands * 0.35);
    }
    // Rings that run out over the table, seen from the side.
    float r = length(float2(rel.x, rel.y * 3.1)) / tile;
    for (float i = 0.0; i < 2.0; i += 1.0) {
        float q = saturate((t - i * 0.13) / 0.45);
        if (q <= 0.0 || q >= 1.0) { continue; }
        float d = abs(r - 0.25 - 1.15 * mmOut(q));
        light += mix(hue, hot, 0.4) * (1.0 - smoothstep(0.0, 0.03 + 0.07 * (1.0 - q), d)) * (1.0 - q) * 0.95 * life;
        shade = max(shade, (1.0 - smoothstep(0.0, 0.13, d)) * (1.0 - q) * 0.3 * life);
    }
    if (abs(rel.x) < tile * 0.8) { light += mmRising(rel, tile, tile * 3.4, t, seed, hue, hot) * life; }
    return mmPaint(light, shade, float3(0.10, 0.07, 0.03), solid, 1.0);
}

/// Blue: water that turns into its own middle. `size` is a square around the tile.
[[ stitchable ]] half4 mmWhirl(float2 position, half4 color, float2 size, float t, float life, half4 tint, half4 deep, float seed, float solid) {
    float2 p = (position - size * 0.5) / (size.x * 0.5);
    float r = length(p);
    if (r >= 1.0) { return half4(0.0h); }
    // It gathers on its way in and is drawn through its middle at the end.
    float grown = mix(0.35, 1.0, mmOut((t + 0.22) / 0.34)) * mix(1.0, 0.3, smoothstep(0.38, 0.75, t));
    r /= grown;
    if (r >= 1.0) { return half4(0.0h); }
    float turn = atan2(p.y, p.x) + 4.6 * log(r + 0.05) - t * 9.0;
    float2 ro = float2(cos(turn), sin(turn));
    // Streaks drawn out along the turning, torn by a coarser wave, so no two arms are alike.
    float n = mmFbm(ro * 2.6 + float2(r * 2.2 - t * 1.1 + seed, t * 0.4));
    float fine = mmNoise(float2(r * 26.0 + n * 7.0, seed) + ro * 1.6);
    float arms = pow(0.5 + 0.5 * sin(turn * 2.0 + n * 9.0), 1.7) * (0.35 + 0.95 * fine);
    float hole = smoothstep(0.05, 0.3, r), edge = smoothstep(1.0, 0.5, r + (n - 0.45) * 0.55);
    float a = (arms * 0.85 + n * 0.28) * hole * edge;
    float3 hue = float3(tint.rgb), hot = float3(0.9, 0.97, 1.0);
    float foam = smoothstep(0.5, 0.95, arms * (0.7 + n));
    float3 light = mix(hue * mix(0.55, 1.0, n), hot, foam) * a * 1.2;
    // The edge of the hole catches the light; the water between the arms is dark.
    light += mix(hue, hot, 0.5) * exp(-pow((r - 0.2) / 0.06, 2.0)) * (0.25 + 0.6 * fine);
    float shade = edge * (0.86 - 0.3 * arms);
    return mmPaint(light * life, shade * life, float3(deep.rgb), solid, 1.0);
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

/// Green: one root from `from` to `to`, a lit ribbon with a round back, and the leaves it puts out. `head` 0 to 1 is how far it has
/// grown, `thick` its half width where it starts.
[[ stitchable ]] half4 mmRoot(float2 position, half4 color, float2 from, float2 to, float bow, float head, float thick, float life, half4 tint, float seed) {
    float2 way = to - from;
    float L = max(length(way), 1.0);
    way /= L;
    float2 side = float2(-way.y, way.x), rel = position - from;
    float x = dot(rel, way) / L;
    if (x < -0.06 || x > head + 0.08) { return half4(0.0h); }
    float xc = clamp(x, 0.0, head);
    float mid = bow * 4.0 * xc * (1.0 - xc) + sin(xc * 8.5 + seed) * thick * 1.5 * sin(xc * 3.1416);
    float slope = bow * 4.0 * (1.0 - 2.0 * xc) / L;
    float off = (dot(rel, side) - mid) / sqrt(1.0 + slope * slope);
    float w = thick * (1.0 - 0.72 * xc) * smoothstep(0.0, 0.16, head - xc + 0.015) * life;
    float beyond = (x - xc) * L;
    float d = length(float2(off, beyond));
    float3 hue = float3(tint.rgb), rgb = float3(0.0);
    float alpha = 0.0;
    // Light that follows it over the table.
    float glow = exp(-max(0.0, d - w) / (thick * 1.1)) * 0.2 * life;
    rgb += hue * glow; alpha = glow * 0.5;
    if (d < w + 1.0 && w > 0.3) {
        float n = off / max(w, 0.5), back = sqrt(saturate(1.0 - n * n));
        float grain = mmNoise(float2(x * L * 0.06 + seed, off * 0.45 + seed));
        // Lit from above left, as everything on the table is.
        float2 up = side * n;
        float lit = saturate(0.32 + 0.62 * (back * 0.75 + dot(up, normalize(float2(-0.5, -0.85))) * 0.6));
        float3 bark = mix(float3(0.10, 0.065, 0.035), float3(0.58, 0.44, 0.22), lit * (0.5 + 0.7 * grain));
        bark += hue * pow(back, 9.0) * smoothstep(0.55, 0.8, grain + 0.35 * smoothstep(0.35, 0.0, head - x)) * 0.5;
        float cover = 1.0 - smoothstep(w - 0.6, w + 0.6, d);
        rgb = mix(rgb, bark, cover); alpha = mix(alpha, 1.0, cover);
        rgb *= mix(1.0, 0.55, smoothstep(0.72, 1.0, abs(n)) * cover);
    }
    // Leaves, left and right by turns, each opening as the root passes.
    float place = x * 6.0, i = clamp(floor(place), 0.0, 5.0);
    for (float k = max(0.0, i - 1.0); k <= min(5.0, i + 1.0); k += 1.0) {
        float at = (k + 0.55) / 6.0, open = saturate((head - at) * 5.0) * life;
        if (open <= 0.0) { continue; }
        float hand = fmod(k, 2.0) < 0.5 ? 1.0 : -1.0, h = mmHash1(k * 3.3 + seed);
        float root = bow * 4.0 * at * (1.0 - at) + sin(at * 8.5 + seed) * thick * 1.5 * sin(at * 3.1416);
        float2 q = float2((x - at) * L, dot(rel, side) - root);
        float size = thick * (1.25 + 0.8 * h) * mmOut(open), a = hand * (0.75 + 0.5 * h);
        q = float2(q.x * cos(a) + q.y * sin(a), -q.x * sin(a) + q.y * cos(a)) / max(size, 0.5);
        q.x -= 1.0;
        float edge = 0.48 * (1.0 - q.x * q.x) * (1.0 - 0.25 * q.x);
        if (abs(q.x) >= 1.0 || abs(q.y) >= edge) { continue; }
        float vein = smoothstep(0.07, 0.0, abs(q.y)) * 0.45;
        float3 leaf = mix(hue * 0.16, hue * 0.78, saturate(0.45 + q.y * hand * 1.3 + q.x * 0.15)) + vein * hue * 0.7;
        float cover = smoothstep(0.0, 0.1, edge - abs(q.y));
        rgb = mix(rgb, leaf, cover); alpha = mix(alpha, 1.0, cover);
    }
    // It comes out of the ground: no cut end.
    float ground = smoothstep(0.0, 0.1, x);
    return half4(half3(min(rgb, float3(1.0)) * ground), half(saturate(alpha) * ground));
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
