/*
    REALITY ENGINE SHADERS - deferred: screen-space global illumination + clouds
    (rendered into the reduced-resolution region of colortex10 / colortex14)

    SSGI (Monte-Carlo, screen space):
      - SSGI_RAYS cosine-distributed rays per pixel, rotated every frame with a low-discrepancy
        sequence + interleaved gradient noise.
      - Each ray is traced in screen space against the depth buffer. On a hit, the radiance
        leaving the hit point is read from the *previous frame's* lit HDR image (reprojected),
        which gives one bounce per frame and multiple bounces over time.
      - On a miss, sky radiance in that direction is used, attenuated by the sky-light level
        (off-screen occluders are unknown in screen space; the lightmap prevents leaks in caves).
      - Mean radiance = irradiance/pi, so the deferred lighting multiplies it by albedo only.
      - AO = fraction of rays that hit something within a short radius.
    With SSGI disabled a normal-oriented hemisphere SSAO is used with an analytic sky term.

    Clouds are ray-marched where the sky is visible (see clouds.glsl).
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
uniform sampler2D colortex4;
uniform sampler2D colortex5;
uniform sampler2D colortex13;

#include "/lib/atmosphere.glsl"
#include "/lib/sky.glsl"
#include "/lib/brdf.glsl"
#include "/lib/raytrace.glsl"
#include "/lib/materials.glsl"
#include "/lib/clouds.glsl"

/* RENDERTARGETS: 10,14 */
layout(location = 0) out vec4 outGI;
layout(location = 1) out vec4 outClouds;

vec3 previousRadiance(vec3 hitScreen) {
    vec3 hitView = screenToView(hitScreen);
    vec3 hitPlayer = viewToPlayer(hitView);
    vec3 prev = reprojectPlayer(hitPlayer);
    if (prev.x < 0.0 || prev.x > 1.0 || prev.y < 0.0 || prev.y > 1.0) {
        prev.xy = hitScreen.xy; // fall back to the un-reprojected position
    }
    vec3 c = textureLod(colortex5, prev.xy, 0.0).rgb;
    return min(c, vec3(64.0)); // firefly clamp
}

void main() {
    vec2 region = effectSize();
    if (gl_FragCoord.x > region.x || gl_FragCoord.y > region.y) {
        outGI = vec4(0.0);
        outClouds = vec4(0.0, 0.0, 0.0, 1.0);
        return;
    }
    ivec2 fullPx = ivec2(gl_FragCoord.xy / EFFECT_SCALE);
    fullPx = min(fullPx, ivec2(viewWidth, viewHeight) - 1);
    vec2 uv = (vec2(fullPx) + 0.5) / vec2(viewWidth, viewHeight);
    float depth = texelFetch(depthtex0, fullPx, 0).r;
    float dither = temporalIGN(gl_FragCoord.xy);

    /*---------------- clouds ----------------*/
    outClouds = vec4(0.0, 0.0, 0.0, 1.0);
#if defined VOLUMETRIC_CLOUDS && !defined NETHER && !defined END
    bool anySky = depth >= 1.0;
    #if HALF_RES_EFFECTS == 1
    anySky = anySky || texelFetch(depthtex0, min(fullPx + ivec2(1, 0), ivec2(viewSize()) - 1), 0).r >= 1.0
                    || texelFetch(depthtex0, min(fullPx + ivec2(0, 1), ivec2(viewSize()) - 1), 0).r >= 1.0
                    || texelFetch(depthtex0, min(fullPx + ivec2(1, 1), ivec2(viewSize()) - 1), 0).r >= 1.0;
    #endif
    if (anySky) {
        vec3 dirW = normalize(viewToPlayer(screenToView(vec3(uv, 1.0))) - gbufferModelViewInverse[3].xyz);
        vec3 L = lightDirWorld();
        vec3 illum = directIrradiance();
        vec3 ambTop = skyAmbient() * 1.4;
        vec3 ambBottom = skyAmbient() * 0.5 + illum * 0.02;
        outClouds = marchClouds(cameraPosition, dirW, 1e6, dither, CLOUD_STEPS, L, illum, ambTop, ambBottom);
    }
#endif

    /*---------------- GI / AO ----------------*/
    if (depth >= 1.0) { outGI = vec4(0.0, 0.0, 0.0, 1.0); return; }
    vec4 gb = texelFetch(colortex1, fullPx, 0);
    vec3 N = decodeNormal(gb.rg);
    vec2 lm = unpack2x8(gb.b);
    int id = int(unpack2x8(gb.a).x * 255.0 + 0.5);
    if (id == MAT_HAND) { outGI = vec4(skyAmbient() * skyFactor(lm.y), 1.0); return; }

    vec3 viewPos = screenToView(vec3(uv, depth));
    vec3 Nv = mat3(gbufferModelView) * N;
    // For cross-model plants use the geometric (up) normal stored in colortex4 as well
    float skyLight = skyFactor(lm.y);
    float viewDist = length(viewPos);

#ifdef SSGI
    vec3 radiance = vec3(0.0);
    float occlusion = 0.0;
    vec3 origin = viewPos + Nv * (0.02 + viewDist * 0.002);
    for (int i = 0; i < SSGI_RAYS; i++) {
        vec2 xi = fract(r2Sequence(frameCounter * SSGI_RAYS + i) + vec2(dither, interleavedGradientNoise(gl_FragCoord.yx + 13.0)));
        vec3 dirV = cosineHemisphere(Nv, xi);
        vec3 hit;
        float rayJitter = fract(dither + float(i) * 0.618034);
        if (traceScreenSpace(depthtex0, origin, dirV, SSGI_RADIUS, SSGI_STEPS, 3, rayJitter, 2.5, hit)) {
            vec3 hitView = screenToView(hit);
            float hitDist = length(hitView - origin);
            radiance += previousRadiance(hit) * SSGI_BOUNCE_STRENGTH;
            occlusion += 1.0 - smoothstep(0.5, 2.5, hitDist);
        } else {
            vec3 dirW = mat3(gbufferModelViewInverse) * dirV;
            radiance += skyRadiance(dirW) * skyLight * SKY_LIGHT_STRENGTH;
        }
    }
    radiance /= float(SSGI_RAYS);
    float ao = 1.0 - occlusion / float(SSGI_RAYS);
    outGI = vec4(radiance, ao);
#else
    // Hemisphere SSAO
    float occ = 0.0;
    float radius = 0.6;
    for (int i = 0; i < SSAO_SAMPLES; i++) {
        vec2 xi = fract(r2Sequence(frameCounter * SSAO_SAMPLES + i) + dither);
        vec3 d = cosineHemisphere(Nv, xi) * radius * mix(0.2, 1.0, fract(dither + float(i) * 0.37));
        vec3 sp = viewPos + d;
        vec3 ss = viewToScreen(sp);
        if (ss.x < 0.0 || ss.x > 1.0 || ss.y < 0.0 || ss.y > 1.0) continue;
        float sceneZ = linearDepth(textureLod(depthtex0, ss.xy, 0.0).r);
        float diff = -sp.z - sceneZ;
        occ += step(0.03, diff) * smoothstep(1.5, 0.3, diff);
    }
    float ao = 1.0 - occ / float(SSAO_SAMPLES);
    // Analytic sky irradiance: brighter for upward normals
    vec3 sky = skyAmbient() * (0.6 + 0.4 * N.y) * skyLight * SKY_LIGHT_STRENGTH;
    outGI = vec4(sky * ao, ao);
#endif
}
#endif
