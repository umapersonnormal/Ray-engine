/*
    REALITY ENGINE SHADERS - composite4 / composite5: separable Gaussian blur of the bloom tiles
    (9-tap Gaussian, sigma ~2 texels, computed with 5 bilinear fetches). Reads stay inside the tile.
*/
#include "/lib/settings.glsl"
#include "/lib/buffers.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"

#ifdef VERTEX
void main() { gl_Position = ftransform(); }
#endif

#ifdef FRAGMENT
uniform sampler2D colortex8;

/* RENDERTARGETS: 8 */
layout(location = 0) out vec4 outBloom;

#include "/lib/bloomtiles.glsl"

void main() {
    vec2 fc = gl_FragCoord.xy;
    outBloom = vec4(0.0);
#ifdef BLOOM
    for (int k = 0; k < BLOOM_TILES; k++) {
        vec4 tile = bloomTileRect(k);
        if (fc.x >= tile.x && fc.y >= tile.y && fc.x < tile.x + tile.z && fc.y < tile.y + tile.w) {
        #ifdef BLUR_HORIZONTAL
            vec2 dir = vec2(1.0, 0.0);
        #else
            vec2 dir = vec2(0.0, 1.0);
        #endif
            const float offsets[3] = float[](0.0, 1.3846153846, 3.2307692308);
            const float weights[3] = float[](0.2270270270, 0.3162162162, 0.0702702703);
            vec2 lo = (tile.xy + 0.5) / viewSize();
            vec2 hi = (tile.xy + tile.zw - 0.5) / viewSize();
            vec3 c = texture(colortex8, fc / viewSize()).rgb * weights[0];
            for (int i = 1; i < 3; i++) {
                vec2 o = dir * offsets[i] / viewSize();
                c += texture(colortex8, clamp(fc / viewSize() + o, lo, hi)).rgb * weights[i];
                c += texture(colortex8, clamp(fc / viewSize() - o, lo, hi)).rgb * weights[i];
            }
            outBloom = vec4(c, 1.0);
            break;
        }
    }
#endif
}
#endif
