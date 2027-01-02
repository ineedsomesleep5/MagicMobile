#include <metal_stdlib>
using namespace metal;
#include <SceneKit/scn_metal>

// Tavern's flames (Inn3DProp.swift). Everything here adds light and covers nothing: alpha stays 0, so a flame glows over the painting
// behind the view as well.

struct InnFlameIn { float3 place [[attribute(SCNVertexSemanticPosition)]]; float2 uv [[attribute(SCNVertexSemanticTexcoord0)]]; };
struct InnFlameNode { float4x4 modelViewProjectionTransform; };
struct InnFlameOut { float4 place [[position]]; float2 uv; };
/// `strength`: 1 burns bright, less is a flame kept low. `lean`: how far the air bends the tip, in widths.
struct InnFlameState { float time; float seed; float strength; float lean; };

static float innHash(float2 p) { p = fract(p * float2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
static float innNoise(float2 p) {
    float2 i = floor(p), f = fract(p); f = f * f * f * (f * (f * 6 - 15) + 10);
    return mix(mix(innHash(i), innHash(i + float2(1, 0)), f.x), mix(innHash(i + float2(0, 1)), innHash(i + 1), f.x), f.y);
}
static float innCloud(float2 p, int octaves) {
    float sum = 0, size = 0.5; float2x2 turn = float2x2(0.8, 0.6, -0.6, 0.8);
    for (int i = 0; i < octaves; i++) { sum += innNoise(p) * size; p = turn * p * 2.03 + 17.1; size *= 0.5; }
    return sum;
}

vertex InnFlameOut innFlameVertex(InnFlameIn in [[stage_in]], constant SCNSceneBuffer& scn_frame [[buffer(0)]], constant InnFlameNode& scn_node [[buffer(1)]]) {
    return { scn_node.modelViewProjectionTransform * float4(in.place, 1), in.uv };
}

/// A candle's flame. The quad is six flame widths by two heights, a width 0.39 of a height: the wick's tip sits at (0.5, 0.25), the flame is half the quad high.
fragment float4 innCandleFragment(InnFlameOut in [[stage_in]], constant InnFlameState& s [[buffer(2)]]) {
    float2 p = float2((in.uv.x - 0.5) * 12.0, (0.75 - in.uv.y) * 2.0);  // x in half widths, y 0 at the wick to 1 at the tip
    float t = s.time, slow = innNoise(float2(t * 0.9, s.seed)) - 0.5, quick = innNoise(float2(t * 3.7, s.seed + 9)) - 0.5;
    float tall = (0.80 + 0.20 * s.strength) * (1 + 0.10 * slow + 0.07 * quick);
    float y = p.y / tall, up = saturate(y);
    // The air carries every bend upwards, so the tip follows what the root did a moment before.
    float sway = (innNoise(float2(t * 1.15 - up * 0.9, s.seed + 3)) - 0.5) * 1.1 + (innNoise(float2(t * 4.6 - up * 2.6, s.seed + 5)) - 0.5) * 0.45;
    float x = p.x - (sway + s.lean) * up * up * 0.62;
    float bell = pow(saturate(y + 0.05), 0.54) * pow(saturate(1 - y), 1.08) * 2.15;
    float d = abs(x) / max(bell, 1e-3);
    float inside = (y > -0.05 && y < 1) ? saturate(1 - d) : 0;
    float body = smoothstep(0.0, 0.34, inside) * smoothstep(1.0, 0.74, y);
    float heart = smoothstep(0.34, 0.86, inside) * smoothstep(0.02, 0.24, y) * smoothstep(0.96, 0.42, y);
    // Round the wick the gas has not caught yet.
    float cold = exp(-(x * x * 5.0 + (y - 0.05) * (y - 0.05) * 62.0));
    float3 light = float3(1.0, 0.27, 0.012) * smoothstep(0.0, 0.14, inside) * smoothstep(1.02, 0.60, y) * 0.66;
    light += float3(0.72, 0.50, 0.045) * body * 0.78;
    light += float3(0.60, 0.66, 0.50) * heart * 0.98;
    light *= 1 - 0.62 * cold;
    float root = exp(-pow((y - 0.02) / 0.085, 2.0)) * smoothstep(0.0, 0.3, inside) * smoothstep(0.85, 0.2, inside);
    light += float3(0.02, 0.12, 0.70) * root * 0.55;
    // The air around it.
    float2 q = float2(x * 0.196, (p.y - 0.40) * (p.y > 0.40 ? 0.92 : 1.1));
    float halo = exp(-dot(q, q) * 5.2) * 0.15 + exp(-dot(q, q) * 17.0) * 0.20;
    float2 edge = smoothstep(0.0, 0.3, in.uv) * smoothstep(0.0, 0.3, 1 - in.uv);
    light += float3(1.0, 0.42, 0.09) * halo * edge.x * edge.y;
    return float4(light * (0.55 + 0.45 * s.strength) * (1 + 0.16 * quick), 0);
}

// MARK: The hearth

/// What a flame looks like at a heat of 0 to 1: dull red, orange, yellow, never quite white.
static float3 innHeat(float h) { h = saturate(h); return float3(1.25 * smoothstep(0.0, 0.42, h), 0.92 * pow(h, 1.28) * smoothstep(-0.12, 0.55, h), 0.46 * pow(h, 4.2)); }

/// One sheet of fire; `lean` picks it: 0 behind the logs, 1 among them, 2 before them with the sparks. The quad is 3.6 wide and 2.4 high, the
/// fire's bed at its lower edge. Tongues climb at their own pace, tear and go out; nothing in it repeats.
fragment float4 innHearthFragment(InnFlameOut in [[stage_in]], constant InnFlameState& s [[buffer(2)]]) {
    float x = (in.uv.x - 0.5) * 2, y = 1 - in.uv.y, t = s.time, sheet = s.lean, seed = s.seed + sheet * 31.7;
    float pace = 1.0 + sheet * 0.18, reach = sheet < 0.5 ? 0.90 : sheet < 1.5 ? 0.74 : 0.30;
    // The air: slow rolls below, quicker ones inside them, both carried up.
    float2 roll = float2(innCloud(float2(x * 1.5, y * 1.3 - t * 0.62 * pace) + seed, 3), innCloud(float2(x * 1.7 + 9, y * 1.5 - t * 0.74 * pace) + seed, 3)) - 0.44;
    float bend = x + roll.x * (0.20 + 0.62 * y);
    // Where tongues stand, and how tall each is now.
    float stand = innNoise(float2(bend * 2.3 + seed, t * 0.42 * pace)) * 0.62 + innNoise(float2(bend * 5.3 - seed, t * 0.9 * pace)) * 0.38;
    float bed = smoothstep(1.02, 0.30, abs(x + 0.06)) * (0.82 + 0.18 * sin(t * 0.31 + seed));
    float tall = reach * bed * (0.22 + 1.02 * stand);
    float h = y / max(tall, 0.02);
    // Threads in the flame, drawn out upwards.
    float threads = innCloud(float2(bend * 7.5 + roll.y * 2.2, y * 2.1 - t * 2.1 * pace) + seed * 1.3, 4);
    float torn = innCloud(float2(bend * 4.2, y * 3.4 - t * 2.7 * pace) + seed * 2.1, 4);
    float body = saturate(1.10 - h + (torn - 0.47) * (0.55 + 1.9 * saturate(h)));
    body *= smoothstep(0.0, 0.10, tall) * smoothstep(0.0, 0.11, y);
    float heat = body * (0.56 + 0.86 * (threads - 0.18)) * (1.08 - 0.34 * saturate(h));
    // The sheet before the logs is thin, so it is cooler fire and not dimmed white, which would lie over them as grey.
    float3 light = innHeat(heat * (sheet < 1.5 ? 1.42 : 0.62)) * smoothstep(0.03, 0.30, body) * (sheet < 0.5 ? 0.78 : sheet < 1.5 ? 0.80 : 0.62);
    if (sheet > 1.5) {
        for (int i = 0; i < 9; i++) {
            float own = innHash(float2(i * 3.7, 1.3 + s.seed)), life = t * (0.20 + 0.22 * own) + own * 7, turn = floor(life), now = life - turn;
            float2 dice = float2(innHash(float2(turn, i + 0.5)), innHash(float2(i + 9.5, turn)));
            if (dice.y > 0.62) continue;
            float2 at = float2((dice.x - 0.5) * 1.3 + (innNoise(float2(now * 3.2, i * 5.0 + turn)) - 0.5) * 0.55 * now, 0.10 + now * (0.62 + 0.34 * dice.y));
            float2 far = float2((x - at.x) * 1.5, y - at.y);
            float size = 0.0058 * (1 - 0.5 * now);
            light += float3(1.0, 0.42, 0.08) * exp(-dot(far, far) / (size * size)) * smoothstep(0.0, 0.08, now) * smoothstep(1.0, 0.45, now) * 1.5;
        }
    }
    float edge = smoothstep(0.0, 0.10, in.uv.x) * smoothstep(1.0, 0.90, in.uv.x) * smoothstep(0.84, 0.50, y);
    return float4(light * edge * s.strength, 0);
}

/// The painted back of the fireplace, lit by the fire before it and shivering in its heat. It lies on the same spot of the painting and
/// fades out to its edges, so there is no seam.
fragment float4 innWallFragment(InnFlameOut in [[stage_in]], constant InnFlameState& s [[buffer(2)]], texture2d<float> wall [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    float2 uv = in.uv; float t = s.time, y = 1 - uv.y;
    float rising = smoothstep(0.15, 0.5, y) * smoothstep(1.0, 0.7, y) * smoothstep(0.05, 0.3, uv.x) * smoothstep(0.95, 0.7, uv.x);
    float2 shiver = float2(innCloud(float2(uv.x * 9, uv.y * 6 + t * 1.9) + s.seed, 2), innCloud(float2(uv.x * 8 + 4, uv.y * 7 + t * 2.2) - s.seed, 2)) - 0.37;
    float3 stone = wall.sample(smooth, uv + shiver * rising * float2(0.020, 0.026)).rgb;
    float2 p = float2(uv.x - 0.47 - 0.05 * (innNoise(float2(t * 1.3, s.seed)) - 0.5), (uv.y - 0.72) * 0.8);
    float fall = exp(-dot(p, p) * 9.0) * (0.72 + 0.5 * innNoise(float2(uv.x * 2.2 + 3, t * 2.3))) * s.strength;
    float3 lit = stone * (1 + 5.0 * fall * float3(1.0, 0.62, 0.30)) + float3(0.11, 0.022, 0.002) * fall;
    float fade = smoothstep(0.0, 0.10, uv.x) * smoothstep(1.0, 0.90, uv.x) * smoothstep(0.0, 0.12, uv.y) * smoothstep(1.0, 0.95, uv.y);
    return float4(lit * fade, fade);
}
