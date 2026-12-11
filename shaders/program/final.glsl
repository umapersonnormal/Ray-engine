/*
    REALITY ENGINE SHADERS - final: bloom composite, exposure, Purkinje shift, sharpening,
    white balance, tone mapping (ACES fitted RRT+ODT by default), grading, vignette, dithering.
*/
#include "/lib/settings.glsl"
#include "/lib/buffers.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"

#ifdef VERTEX
void main() { gl_Position = ftransform(); }
#endif

#ifdef FRAGMENT
uniform sampler2D colortex3;
uniform sampler2D colortex8;
uniform sampler2D colortex9;

layout(location = 0) out vec4 outColor;

#include "/lib/bloomtiles.glsl"

// ACES fitted (Stephen Hill / MJP "BakingLab", MIT licence): sRGB -> AP1-ish -> RRT+ODT fit -> sRGB
const mat3 ACES_INPUT = mat3(0.59719, 0.07600, 0.02840,
                             0.35458, 0.90834, 0.13383,
                             0.04823, 0.01566, 0.83777);
const mat3 ACES_OUTPUT = mat3(1.60475, -0.10208, -0.00327,
                             -0.53108, 1.10813, -0.07276,
                             -0.07367, -0.00605, 1.07602);
vec3 rrtOdtFit(vec3 v) {
    vec3 a = v * (v + 0.0245786) - 0.000090537;
    vec3 b = v * (0.983729 * v + 0.4329510) + 0.238081;
    return a / b;
}
vec3 tonemapACES(vec3 c) { return saturate(ACES_OUTPUT * rrtOdtFit(ACES_INPUT * c)); }

// Hable / Uncharted 2 filmic curve
vec3 hablePartial(vec3 x) {
    const float A = 0.15, B = 0.50, C = 0.10, D = 0.20, E = 0.02, F = 0.30;
    return ((x * (A * x + C * B) + D * E) / (x * (A * x + B) + D * F)) - E / F;
}
vec3 tonemapHable(vec3 c) { return saturate(hablePartial(c * 2.0) / hablePartial(vec3(11.2))); }
vec3 tonemapReinhardJodie(vec3 c) {
    float l = luminance(c);
    vec3 tc = c / (1.0 + c);
    return saturate(mix(c / (1.0 + l), tc, tc));
}

vec3 bloomSample(vec2 uv) {
    vec3 sum = vec3(0.0);
    float wsum = 0.0;
    for (int k = 0; k < BLOOM_TILES; k++) {
        vec4 tile = bloomTileRect(k);
        vec2 p = (tile.xy + clamp(uv * tile.zw, vec2(0.5), tile.zw - 0.5)) / viewSize();
        float w = 1.0 + float(k) * 0.15;
        sum += texture(colortex8, p).rgb * w;
        wsum += w;
    }
    return sum / wsum;
}

void main() {
    vec2 uv = gl_FragCoord.xy / viewSize();
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec3 hdr = texelFetch(colortex3, px, 0).rgb;

    // contrast-adaptive sharpening (Lottes / AMD CAS idea) on the linear image
    if (TAA_SHARPEN > 0.0) {
        ivec2 maxPx = ivec2(viewSize()) - 1;
        vec3 n = texelFetch(colortex3, clamp(px + ivec2(0, 1), ivec2(0), maxPx), 0).rgb;
        vec3 s = texelFetch(colortex3, clamp(px - ivec2(0, 1), ivec2(0), maxPx), 0).rgb;
        vec3 e = texelFetch(colortex3, clamp(px + ivec2(1, 0), ivec2(0), maxPx), 0).rgb;
        vec3 w = texelFetch(colortex3, clamp(px - ivec2(1, 0), ivec2(0), maxPx), 0).rgb;
        vec3 mn = min(hdr, min(min(n, s), min(e, w)));
        vec3 mx = max(hdr, max(max(n, s), max(e, w)));
        vec3 amp = sqrt(saturate(mn / max(mx, 1e-5))); // low local contrast -> more sharpening
        vec3 wgt = -amp * (0.125 * TAA_SHARPEN);
        hdr = max((hdr + (n + s + e + w) * wgt) / (1.0 + 4.0 * wgt), 0.0);
    }

#ifdef BLOOM
    hdr = mix(hdr, bloomSample(uv), BLOOM_STRENGTH * (1.0 + rainStrength * 0.6));
#endif

    float exposure = texelFetch(colortex9, ivec2(0), 0).r;
    if (exposure <= 0.0 || isnan(exposure)) exposure = 0.2;

    // Purkinje shift: in very low light, rods dominate -> desaturated, blue-shifted vision
    float absLum = luminance(hdr);
    float rod = PURKINJE_SHIFT * smoothstep(0.06, 0.002, absLum) * (1.0 - nightVision);
    vec3 scotopic = vec3(dot(hdr, vec3(0.02, 0.53, 0.45))) * vec3(0.62, 0.80, 1.20);
    hdr = mix(hdr, scotopic, rod * 0.75);

    hdr *= exposure;

    // white balance (relative to D65)
    vec3 wb = blackbody(6500.0) / blackbody(float(WHITE_BALANCE));
    hdr *= wb / luminance(wb);

#if TONEMAP == 0
    vec3 ldr = tonemapACES(hdr);
#elif TONEMAP == 1
    vec3 ldr = tonemapHable(hdr);
#else
    vec3 ldr = tonemapReinhardJodie(hdr);
#endif

    // grading in display-linear space
    float l = luminance(ldr);
    ldr = max(mix(vec3(l), ldr, COLOR_SATURATION), 0.0);
    ldr = saturate(pow(ldr / 0.18, vec3(COLOR_CONTRAST)) * 0.18);

    // optical vignette (cos^4 falloff, mild)
    vec2 d = (uv - 0.5) * vec2(aspectRatio, 1.0);
    float vig = pow(1.0 - saturate(dot(d, d) * 0.6), 2.0);
    ldr *= mix(1.0, vig, VIGNETTE);

    vec3 srgb = linearToSrgb(ldr);
    // triangular dither against 8-bit banding
    float n1 = interleavedGradientNoise(gl_FragCoord.xy + float(frameCounter % 16) * 17.0);
    float n2 = interleavedGradientNoise(gl_FragCoord.yx + 31.0 + float(frameCounter % 16) * 7.0);
    srgb += (n1 + n2 - 1.0) / 255.0;
    outColor = vec4(saturate(srgb), 1.0);
}
#endif
