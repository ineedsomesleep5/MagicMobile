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
