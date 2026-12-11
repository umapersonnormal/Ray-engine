/*
    REALITY ENGINE SHADERS - composite2: temporal anti-aliasing (TAA)

    - camera-motion reprojection using the closest depth in a 3x3 neighbourhood (sharper edges)
    - history sampled with a 5-tap Catmull-Rom filter (Jimenez 2016) to avoid blur accumulation
    - variance clipping in YCoCg (Salvi 2016) against the current 3x3 neighbourhood
    - blend factor rises with motion; off-screen / disoccluded history is rejected
    The result is the persistent history (colortex5) that also feeds SSGI next frame, bloom and
    auto exposure.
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
uniform sampler2D colortex3;
uniform sampler2D colortex5;

/* RENDERTARGETS: 5 */
layout(location = 0) out vec4 outHistory;

vec3 toYCoCg(vec3 c) {
    return vec3(0.25 * c.r + 0.5 * c.g + 0.25 * c.b, 0.5 * c.r - 0.5 * c.b, -0.25 * c.r + 0.5 * c.g - 0.25 * c.b);
}
vec3 fromYCoCg(vec3 c) {
    return vec3(c.x + c.y - c.z, c.x + c.z, c.x - c.y - c.z);
}
// tonemapped weighting reduces flicker of very bright pixels
vec3 tmap(vec3 c) { return c / (1.0 + luminance(c)); }
vec3 itmap(vec3 c) { return c / max(1.0 - luminance(c), 1e-4); }

vec3 sampleHistoryCatmullRom(vec2 uv) {
    vec2 res = viewSize();
    vec2 samplePos = uv * res;
    vec2 texPos1 = floor(samplePos - 0.5) + 0.5;
    vec2 f = samplePos - texPos1;
    vec2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f));
    vec2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
    vec2 w2 = f * (0.5 + f * (2.0 - 1.5 * f));
    vec2 w3 = f * f * (-0.5 + 0.5 * f);
    vec2 w12 = w1 + w2;
    vec2 offset12 = w2 / w12;
    vec2 texPos0 = (texPos1 - 1.0) / res;
    vec2 texPos3 = (texPos1 + 2.0) / res;
    vec2 texPos12 = (texPos1 + offset12) / res;
    vec3 result = vec3(0.0);
    result += textureLod(colortex5, vec2(texPos12.x, texPos0.y), 0.0).rgb * w12.x * w0.y;
    result += textureLod(colortex5, vec2(texPos0.x, texPos12.y), 0.0).rgb * w0.x * w12.y;
    result += textureLod(colortex5, vec2(texPos12.x, texPos12.y), 0.0).rgb * w12.x * w12.y;
    result += textureLod(colortex5, vec2(texPos3.x, texPos12.y), 0.0).rgb * w3.x * w12.y;
    result += textureLod(colortex5, vec2(texPos12.x, texPos3.y), 0.0).rgb * w12.x * w3.y;
    float wsum = w12.x * w0.y + w0.x * w12.y + w12.x * w12.y + w3.x * w12.y + w12.x * w3.y;
    return max(result / wsum, 0.0);
}

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec3 current = texelFetch(colortex3, px, 0).rgb;
    if (any(isnan(current)) || any(isinf(current))) current = vec3(0.0);

#ifndef TAA
    outHistory = vec4(current, 1.0);
#else
    // neighbourhood statistics + closest depth
    vec3 m1 = vec3(0.0), m2 = vec3(0.0);
    float closest = 1.0;
    ivec2 closestPx = px;
    ivec2 maxPx = ivec2(viewSize()) - 1;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            ivec2 q = clamp(px + ivec2(x, y), ivec2(0), maxPx);
            vec3 c = toYCoCg(tmap(texelFetch(colortex3, q, 0).rgb));
            m1 += c;
            m2 += c * c;
            float d = texelFetch(depthtex0, q, 0).r;
            if (d < closest) { closest = d; closestPx = q; }
        }
    }
    m1 /= 9.0;
    m2 /= 9.0;
    vec3 sigma = sqrt(max(m2 - m1 * m1, 0.0));

    vec2 uv = gl_FragCoord.xy / viewSize();
    vec2 cuv = (vec2(closestPx) + 0.5) / viewSize();
    vec2 prevUV;
    if (closest < 0.56) {
        prevUV = uv; // first-person hand: no camera motion
    } else {
        vec3 playerPos = viewToPlayer(screenToView(vec3(cuv, closest)));
        if (closest >= 1.0) playerPos = mat3(gbufferModelViewInverse) * screenToView(vec3(cuv, 1.0)); // sky: rotation only
        vec3 prev = closest >= 1.0
            ? projectAndDivide(gbufferPreviousProjection, mat3(gbufferPreviousModelView) * playerPos) * 0.5 + 0.5
            : reprojectPlayer(playerPos);
        prevUV = uv + (prev.xy - cuv);
    }

    bool offscreen = prevUV.x < 0.0 || prevUV.x > 1.0 || prevUV.y < 0.0 || prevUV.y > 1.0;
    vec3 history = sampleHistoryCatmullRom(prevUV);
    float velocity = length((prevUV - uv) * viewSize());

    vec3 histY = toYCoCg(tmap(history));
    float gamma = mix(1.25, 0.75, saturate(velocity / 8.0));
    vec3 lo = m1 - sigma * gamma, hi = m1 + sigma * gamma;
    // clip towards the neighbourhood mean (AABB ray clip)
    vec3 center = 0.5 * (hi + lo), extent = 0.5 * (hi - lo) + 1e-5;
    vec3 off = histY - center;
    vec3 ts = abs(extent / max(abs(off), vec3(1e-6)));
    float tClip = saturate(min(ts.x, min(ts.y, ts.z)));
    histY = center + off * tClip;
    history = itmap(fromYCoCg(histY));

    float blend = offscreen ? 1.0 : clamp(TAA_BLEND + velocity * 0.01, TAA_BLEND, 0.5);
    vec3 result = itmap(mix(tmap(history), tmap(current), blend));
    outHistory = vec4(max(result, 0.0), 1.0);
#endif
}
#endif
