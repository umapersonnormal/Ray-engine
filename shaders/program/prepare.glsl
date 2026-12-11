/*
    REALITY ENGINE SHADERS - prepare pass: sky-view LUT and light colours (colortex13)

    [0,256)x[0,128): sky radiance LUT (see atmosphere.glsl)
    row 130: x=0 sun irradiance, x=1 moon irradiance, x=2 mean sky radiance over the upper
             hemisphere (cosine weighted, i.e. irradiance/pi), x=3 mean horizon radiance.
    Weather (rain/thunder) desaturates and darkens the sky and dims direct light here, so every
    later pass inherits a consistent overcast look.
*/
#include "/lib/settings.glsl"
#include "/lib/buffers.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"

#ifdef VERTEX
void main() {
    gl_Position = ftransform();
}
#endif

#ifdef FRAGMENT
#include "/lib/atmosphere.glsl"

/* RENDERTARGETS: 13 */
layout(location = 0) out vec4 outSky;

float weatherDim() { return 1.0 - rainStrength * 0.82 - thunderStrength * 0.1; }

vec3 sunIllum() { return SUN_COLOR * SUN_ILLUMINANCE; }
vec3 moonIllum() {
    // Lunar phase brightness (full = 1, new = ~0.05)
    float phase = abs(float(moonPhase) - 4.0) / 4.0;
    return MOON_COLOR * MOON_ILLUMINANCE * mix(0.05, 1.0, phase * phase);
}

vec3 weatherSky(vec3 sky) {
    float rain = rainStrength;
    float grey = luminance(sky);
    return mix(sky, vec3(grey) * vec3(0.92, 0.96, 1.04), rain * 0.85) * (1.0 - rain * 0.55);
}

vec3 skyAt(vec3 dir, int steps) {
    vec3 trans;
    vec3 ro = atmosphereOrigin();
    vec3 s = sunDirWorld();
    vec3 m = moonDirWorld();
    vec3 col = atmosphereScatter(ro, dir, s, sunIllum(), m, moonIllum(), steps, 4, trans);
    return weatherSky(col);
}

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
#if defined NETHER || defined END
    outSky = vec4(0.0);
    if (px.y == SKY_DATA_ROW && px.x <= 3) {
    #ifdef NETHER
        vec3 amb = srgbToLinear(fogColor) * 0.5;
    #else
        vec3 amb = vec3(0.05, 0.035, 0.08);
    #endif
        outSky = vec4(px.x >= 2 ? amb : vec3(0.0), 1.0);
    }
#else
    if (px.x < SKY_LUT_W && px.y < SKY_LUT_H) {
        vec2 uv = (vec2(px) + 0.5) / vec2(SKY_LUT_W, SKY_LUT_H);
        vec3 dir = skyViewDir(uv, sunDirWorld());
        outSky = vec4(skyAt(dir, 24), 1.0);
    } else if (px.y == SKY_DATA_ROW && px.x <= 3) {
        vec3 ro = atmosphereOrigin();
        vec3 value = vec3(0.0);
        if (px.x == SKY_TEXEL_SUN) {
            value = sunIllum() * atmosphereTransmittance(ro, sunDirWorld(), 16) * weatherDim();
        } else if (px.x == SKY_TEXEL_MOON) {
            value = moonIllum() * atmosphereTransmittance(ro, moonDirWorld(), 16) * weatherDim();
        } else if (px.x == SKY_TEXEL_AMBIENT) {
            // cosine-weighted average over the upper hemisphere (Fibonacci directions)
            const int N = 24;
            for (int i = 0; i < N; i++) {
                float u = (float(i) + 0.5) / float(N);
                float r = sqrt(u);
                float phi = float(i) * 2.39996323;
                vec3 d = vec3(r * cos(phi), sqrt(1.0 - u), r * sin(phi));
                value += skyAt(d, 10);
            }
            value /= float(N);
        } else {
            const int N = 12;
            for (int i = 0; i < N; i++) {
                float phi = (float(i) + 0.5) / float(N) * TAU;
                value += skyAt(normalize(vec3(cos(phi), 0.06, sin(phi))), 10);
            }
            value /= float(N);
        }
        outSky = vec4(value, 1.0);
    } else {
        outSky = vec4(0.0);
    }
#endif
}
#endif
