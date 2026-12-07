#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// 창밖 풍경(Cabin.scenePhoto)을 GPU에서 그린다. 좌표는 셋에 걸친 유리 영역의 pt, 색은 0~255.
// u의 자리는 Cabin.skyUniforms와 같다:
// 0 w, 1 h, 2 hy, 3 tilt, 4 별 흐름, 5 side, 6 day, 7 night, 8 low, 9 cloud, 10 e,
// 11 top, 14 midc, 17 hor, 20 해 있음, 21 해 x, 22 해 y, 23 낮은 해, 24 under, 27 lit, 30 구름 그늘, 33~38 구름 줄마다의 흐름

namespace {
float3 c3(device const float *u, int i) { return float3(u[i], u[i + 1], u[i + 2]); }
float wrapf(float v, float s) { return v - s * floor(v / s); }
constant float3 WHITE = float3(255.0);

// 점 하나의 덮임: 반지름이 1pt 안팎인 작은 점이라 가장자리를 1pt에 걸쳐 흐린다
float dotCover(float2 q, float2 c, float r) {
    float d = distance(q, c);
    return clamp(r + 0.5 - d, 0.0, 1.0) * min(1.0, r * 1.6);
}
}

[[ stitchable ]] half4 cabinSky(float2 pos, device const float *u, int un, device const float *stars, int sn,
                                device const float *lights, int ln, texture2d<half> tex) {
    float w = u[0], h = u[1], hy = u[2], tilt = u[3], starOff = u[4];
    float day = u[6], night = u[7], low = u[8], cloud = u[9];
    float3 top = c3(u, 11), midc = c3(u, 14), hor = c3(u, 17);
    float3 under = c3(u, 24), lit = c3(u, 27), shade = c3(u, 30);

    // 기수가 들리고 숙여지면 지평선이 기운다: 그림을 tilt만큼 돌렸으므로 점을 거꾸로 돌려 풍경 좌표를 얻는다
    float2 c = float2(w * 0.5, hy), d = pos - c;
    float cs = cos(-tilt), sn_ = sin(-tilt);
    float2 q = c + float2(d.x * cs - d.y * sn_, d.x * sn_ + d.y * cs);

    float3 col;
    if (q.y < hy) {
        // 하늘
        float t = clamp((q.y + 0.1 * h) / (hy + 0.1 * h), 0.0, 1.0);
        float3 a0 = mix(top, float3(4, 8, 24), 0.25), a2 = mix(top, midc, 0.8), a3 = mix(hor, WHITE, 0.25 * day);
        col = t < 0.45 ? mix(a0, top, t / 0.45) : t < 0.8 ? mix(top, a2, (t - 0.45) / 0.35) : mix(a2, a3, (t - 0.8) / 0.2);
        // 별
        if (night > 0.0) {
            for (int i = 0; i + 3 < sn; i += 4) {
                float sx = wrapf(stars[i] * (w + 60.0) + starOff, w + 60.0) - 30.0, sy = stars[i + 1] * hy;
                if (abs(q.y - sy) > 2.0 || abs(q.x - sx) > 2.0) continue;
                col = mix(col, WHITE, night * stars[i + 3] * dotCover(q, float2(sx, sy), stars[i + 2]));
            }
        }
        // 해와 그 둘레의 빛 번짐
        if (u[20] > 0.5) {
            float3 sc = u[23] > 0.5 ? float3(255, 170, 96) : float3(255, 246, 226);
            float r = distance(q, float2(u[21], u[22])) / (h * 0.75);
            float3 cc; float aa;
            if (r < 0.04) { float k = r / 0.04; cc = mix(float3(255, 255, 250), sc, k); aa = mix(1.0, 0.9, k); }
            else if (r < 0.16) { cc = sc; aa = mix(0.9, 0.32, (r - 0.04) / 0.12); }
            else if (r < 0.5) { cc = sc; aa = mix(0.32, 0.08, (r - 0.16) / 0.34); }
            else { cc = sc; aa = mix(0.08, 0.0, clamp((r - 0.5) / 0.5, 0.0, 1.0)); }
            col = mix(col, cc, aa);
        }
    } else {
        // 지평선 아래: 지상에서는 땅, 올라가면 구름 바다
        float t = clamp((q.y - hy) / (h * 1.05 - hy), 0.0, 1.0);
        float3 b0 = mix(under, hor, 0.7), b1 = mix(under, hor, 0.2), b2 = mix(under, float3(8, 12, 28), 0.45);
        col = t < 0.3 ? mix(b0, b1, t / 0.3) : mix(b1, b2, (t - 0.3) / 0.7);
    }

    // 구름 바다: 같은 무늬를 멀수록 납작하고 촘촘하게, 가까울수록 크게 겹친다. 그늘 여섯 줄을 먼저, 밝은 여섯 줄을 위에
    if (cloud > 0.02) {
        constexpr sampler s(address::repeat, filter::linear);
        for (int pass = 0; pass < 2; pass++) {
            float dy = pass == 0 ? 5.0 : 0.0;
            float3 tint = pass == 0 ? shade : lit;
            for (int k = 0; k < 6; k++) {
                float uu = float(k) / 5.0;
                float rowY = hy + (h - hy) * (0.02 + uu * uu * 0.95), rowH = 14.0 + uu * 70.0, tw = 150.0 + uu * 420.0;
                float ty = (q.y - (rowY - rowH * 0.5 + dy * (0.4 + uu))) / rowH;
                if (ty < 0.0 || ty > 1.0) continue;
                float tx = wrapf(q.x + u[33 + k], tw) / tw;
                float a = float(tex.sample(s, float2(tx, clamp(ty, 0.002, 0.998))).a);
                col = mix(col, tint, a * cloud * (0.55 + 0.4 * uu) * (pass == 0 ? 0.5 : 1.0));
            }
        }
    }

    // 밤의 지상 불빛
    if (low > 0.1 && day < 0.5 && q.y > hy) {
        for (int i = 0; i + 3 < ln; i += 4) {
            float depth = lights[i + 1];
            float2 lc = float2(lights[i], hy + 5.0 + depth * depth * (h - hy));
            if (abs(q.y - lc.y) > 3.0 || abs(q.x - lc.x) > 3.0) continue;
            float3 lcol = lights[i + 2] > 0.5 ? float3(255, 200, 120) : float3(214, 232, 255);
            col = mix(col, lcol, (1.0 - day) * low * lights[i + 3] * dotCover(q, lc, 0.5 + depth * 1.5));
        }
    }

    // 지평선의 옅은 안개
    float ht = (q.y - (hy - 0.1 * h)) / (0.2 * h);
    if (ht > 0.0 && ht < 1.0) {
        float3 mid = mix(hor, WHITE, 0.3 * day);
        float3 hc = ht < 0.5 ? mix(hor, mid, ht / 0.5) : mix(mid, hor, (ht - 0.5) / 0.5);
        float ha = ht < 0.5 ? 0.55 * ht / 0.5 : 0.55 * (1.0 - (ht - 0.5) / 0.5);
        col = mix(col, hc, ha);
    }
    return half4(half3(clamp(col / 255.0, 0.0, 1.0)), 1.0h);
}
