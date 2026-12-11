/*
    REALITY ENGINE SHADERS - deferred1: GI denoising (spatial + temporal accumulation)

    1. Edge-aware 3x3 (a-trous style, step 2) spatial filter of this frame's raw GI, weighted by
       depth and normal similarity.
    2. The pixel is reprojected to the previous frame; the accumulated history (colortex6) is
       accepted if the stored view distance (colortex11.r) matches, giving an exponential moving
       average over up to GI_TEMPORAL_FRAMES frames. Disocclusions restart the history.
*/
#include "/lib/settings.glsl"
#include "/lib/buffers.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"

#ifdef VERTEX
void main() { gl_Position = ftransform(); }
#endif

#ifdef FRAGMENT
uniform sampler2D depthtex0;
uniform sampler2D colortex1;
uniform sampler2D colortex6;
uniform sampler2D colortex10;
uniform sampler2D colortex11;

/* RENDERTARGETS: 6,11 */
layout(location = 0) out vec4 outGI;
layout(location = 1) out vec4 outHistory;

ivec2 fullPixel(ivec2 effectPx) {
    return min(ivec2(vec2(effectPx) / EFFECT_SCALE), ivec2(viewWidth, viewHeight) - 1);
}

void main() {
    vec2 region = effectSize();
    if (gl_FragCoord.x > region.x || gl_FragCoord.y > region.y) {
        outGI = vec4(0.0);
        outHistory = vec4(0.0);
        return;
    }
    ivec2 px = ivec2(gl_FragCoord.xy);
    ivec2 fpx = fullPixel(px);
    float depth = texelFetch(depthtex0, fpx, 0).r;
    if (depth >= 1.0) {
        outGI = vec4(0.0, 0.0, 0.0, 1.0);
        outHistory = vec4(0.0);
        return;
    }
    vec2 uv = (vec2(fpx) + 0.5) / viewSize();
    vec3 viewPos = screenToView(vec3(uv, depth));
    float dist = length(viewPos);
    vec3 N = decodeNormal(texelFetch(colortex1, fpx, 0).rg);

    // ---- spatial filter ----
    vec4 sum = vec4(0.0);
    float wsum = 0.0;
    ivec2 maxPx = ivec2(region) - 1;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            ivec2 q = clamp(px + ivec2(x, y) * 2, ivec2(0), maxPx);
            ivec2 fq = fullPixel(q);
            float dq = texelFetch(depthtex0, fq, 0).r;
            if (dq >= 1.0) continue;
            float distQ = length(screenToView(vec3((vec2(fq) + 0.5) / viewSize(), dq)));
            vec3 Nq = decodeNormal(texelFetch(colortex1, fq, 0).rg);
            float wd = exp(-abs(distQ - dist) / (dist * 0.03 + 0.05));
            float wn = pow(saturate(dot(N, Nq)), 16.0);
            float wk = (x == 0 && y == 0) ? 1.0 : (abs(x) + abs(y) == 1 ? 0.6 : 0.4);
            float w = wd * wn * wk;
            sum += texelFetch(colortex10, q, 0) * w;
            wsum += w;
        }
    }
    vec4 current = wsum > 1e-4 ? sum / wsum : texelFetch(colortex10, px, 0);

    // ---- temporal accumulation ----
    vec3 playerPos = viewToPlayer(viewPos);
    vec3 prev = reprojectPlayer(playerPos);
    float historyLen = 0.0;
    vec4 history = current;
    if (prev.x > 0.0 && prev.x < 1.0 && prev.y > 0.0 && prev.y < 1.0) {
        vec2 prevPx = prev.xy * region - 0.5;
        // bilinear with per-tap depth validation
        ivec2 base = ivec2(floor(prevPx));
        vec2 f = fract(prevPx);
        vec3 prevPlayer = playerPos + cameraPosition - previousCameraPosition;
        float expectedDist = length((gbufferPreviousModelView * vec4(prevPlayer, 1.0)).xyz);
        vec4 hsum = vec4(0.0);
        float hw = 0.0;
        float lenSum = 0.0;
        for (int i = 0; i < 4; i++) {
            ivec2 o = ivec2(i & 1, i >> 1);
            ivec2 q = clamp(base + o, ivec2(0), maxPx);
            vec4 h = texelFetch(colortex11, q, 0);
            float bw = (o.x == 1 ? f.x : 1.0 - f.x) * (o.y == 1 ? f.y : 1.0 - f.y);
            float valid = step(abs(h.r - expectedDist), expectedDist * 0.04 + 0.08);
            float w = bw * valid;
            hsum += texelFetch(colortex6, q, 0) * w;
            lenSum += h.g * w;
            hw += w;
        }
        if (hw > 0.05) {
            history = hsum / hw;
            historyLen = lenSum / hw;
        }
    }
    historyLen = min(historyLen + 1.0, float(GI_TEMPORAL_FRAMES));
    float alpha = 1.0 / historyLen;
    vec4 result = mix(history, current, alpha);
    result = max(result, vec4(0.0));

    outGI = result;
    outHistory = vec4(dist, historyLen, 0.0, 1.0);
}
#endif
