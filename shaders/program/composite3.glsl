/*
    REALITY ENGINE SHADERS - composite3: bloom down-sampling + auto exposure

    Bloom: physically motivated (no threshold) - a small fraction of all light is spread by a
    wide multi-scale kernel, like veiling glare in a lens. Six tiles (1/4 ... 1/128 resolution)
    are built from the mip chain of the HDR history and packed in one atlas (colortex8).

    Exposure: log-average luminance (centre weighted) of a low mip, adapted over time with an
    exponential response, clamped so that nights stay dark (scotopic limit).
*/
#include "/lib/settings.glsl"
#include "/lib/buffers.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"

#ifdef VERTEX
void main() { gl_Position = ftransform(); }
#endif

#ifdef FRAGMENT
uniform sampler2D colortex5;
uniform sampler2D colortex9;

const bool colortex5MipmapEnabled = true;

/* RENDERTARGETS: 8,9 */
layout(location = 0) out vec4 outBloom;
layout(location = 1) out vec4 outExposure;

#include "/lib/bloomtiles.glsl"

void main() {
    vec2 fc = gl_FragCoord.xy;

    /*------------- bloom tiles -------------*/
    outBloom = vec4(0.0);
#ifdef BLOOM
    for (int k = 0; k < BLOOM_TILES; k++) {
        vec4 tile = bloomTileRect(k);
        if (fc.x >= tile.x && fc.y >= tile.y && fc.x < tile.x + tile.z && fc.y < tile.y + tile.w) {
            vec2 uv = (fc - tile.xy) / tile.zw;
            float lod = float(k + 2);
            vec2 t = 1.0 / tile.zw;
            // 4 bilinear taps on the mip level = smooth 2x down-filter
            vec3 c = textureLod(colortex5, uv + vec2(-0.5, -0.5) * t, lod).rgb
                   + textureLod(colortex5, uv + vec2( 0.5, -0.5) * t, lod).rgb
                   + textureLod(colortex5, uv + vec2(-0.5,  0.5) * t, lod).rgb
                   + textureLod(colortex5, uv + vec2( 0.5,  0.5) * t, lod).rgb;
            outBloom = vec4(min(c * 0.25, vec3(5000.0)), 1.0);
            break;
        }
    }
#endif

    /*------------- exposure -------------*/
    outExposure = vec4(0.0);
    if (fc.x < 1.0 && fc.y < 1.0) {
        float prev = texelFetch(colortex9, ivec2(0), 0).r;
        float lod = max(log2(viewHeight) - 5.0, 0.0);
        float sumLog = 0.0, sumW = 0.0;
        for (int y = 0; y < 9; y++) {
            for (int x = 0; x < 16; x++) {
                vec2 uv = (vec2(x, y) + 0.5) / vec2(16.0, 9.0);
                float w = exp(-dot(uv - 0.5, uv - 0.5) * 6.0);
                float l = luminance(textureLod(colortex5, uv, lod).rgb);
                sumLog += log(max(l, 1e-5)) * w;
                sumW += w;
            }
        }
        float avgLum = exp(sumLog / sumW);
        float adapted = clamp(avgLum, 0.0035, 6.0);
    #ifdef AUTO_EXPOSURE
        float target = 0.16 / adapted * exp2(EXPOSURE_BIAS);
    #else
        float target = 0.16 / 0.8 * exp2(MANUAL_EXPOSURE);
    #endif
        float speed = 1.0 - exp(-frameTime * EXPOSURE_SPEED);
        float exposure = (prev <= 0.0 || isnan(prev) || isinf(prev)) ? target : exp(mix(log(prev), log(target), speed));
        outExposure = vec4(exposure, avgLum, 0.0, 1.0);
    }
}
#endif
