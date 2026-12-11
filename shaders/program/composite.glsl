/*
    REALITY ENGINE SHADERS - composite: volumetric light (god rays) and volumetric fog
    (reduced-resolution region of colortex7: rgb = in-scattered radiance, a = transmittance)

    The view ray is ray-marched from the camera to the first surface (or a max distance for the
    sky). At each sample:
      - participating medium density: exponential height fog + morning mist + rain + optional
        3D noise wisps (air above water level), or water when the camera is under water;
      - sun/moon visibility from the shadow map (opaque casters, tinted by stained glass), so
        light shafts appear through leaves, windows and cave openings;
      - anisotropic scattering with a Henyey-Greenstein phase (forward peak towards the sun) plus
        an isotropic sky-light term reduced indoors/underground (eye sky-light level).
    Energy-conserving integration per step (Hillaire 2015). Rays start at a per-pixel dither;
    TAA resolves the remaining noise.
*/
#include "/lib/settings.glsl"
#include "/lib/buffers.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"

#ifdef VERTEX
void main() { gl_Position = ftransform(); }
#endif

#ifdef FRAGMENT
#define SHADOW_SAMPLERS_AVAILABLE
uniform sampler2D depthtex0;
uniform sampler2D colortex13;
uniform sampler2D shadowtex0;
uniform sampler2D shadowtex1;
uniform sampler2D shadowcolor0;

#include "/lib/atmosphere.glsl"
#include "/lib/sky.glsl"
#include "/lib/shadows.glsl"
#include "/lib/clouds.glsl"
#include "/lib/waves.glsl"

/* RENDERTARGETS: 7 */
layout(location = 0) out vec4 outVL;

const float SEA_LEVEL = 63.0;

// Density of the air medium (scattering coefficient per block) at a world height.
float fogDensity(vec3 worldPos, float timeFog) {
    float h = worldPos.y - SEA_LEVEL;
    float base = 0.0011 * exp(-max(h, 0.0) / 40.0) + 0.0003;
    float mist = timeFog * 0.03 * exp(-max(h + 4.0, 0.0) / 10.0);
    float rain = rainStrength * RAIN_FOG * 0.012 * exp(-max(h, 0.0) / 90.0);
    float d = base + mist + rain;
#ifdef VL_NOISE
    vec3 q = worldPos * 0.06 + vec3(frameTimeCounter * 0.25, 0.0, frameTimeCounter * 0.1);
    float n = valueNoise3(q) * 0.6 + valueNoise3(q * 2.9) * 0.4;
    d *= 0.35 + 1.3 * n;
#endif
    return d * VL_DENSITY;
}

void main() {
    vec2 region = effectSize();
    if (gl_FragCoord.x > region.x || gl_FragCoord.y > region.y) {
        outVL = vec4(0.0, 0.0, 0.0, 1.0);
        return;
    }
    ivec2 fullPx = min(ivec2(gl_FragCoord.xy / EFFECT_SCALE), ivec2(viewSize()) - 1);
    vec2 uv = (vec2(fullPx) + 0.5) / viewSize();

#if !defined VOLUMETRIC_LIGHT || defined NETHER || defined END
    outVL = vec4(0.0, 0.0, 0.0, 1.0);
#else
    float depth = texelFetch(depthtex0, fullPx, 0).r;
    vec3 viewPos = screenToView(vec3(uv, depth));
    vec3 playerEnd = viewToPlayer(viewPos);
    vec3 camPlayer = gbufferModelViewInverse[3].xyz;
    float rayLen = length(playerEnd - camPlayer);
    vec3 dir = (playerEnd - camPlayer) / max(rayLen, 1e-4);
    bool underwater = isEyeInWater == 1;
    float maxLen = underwater ? 64.0 : min(shadowDistance, 256.0);
    if (depth >= 1.0) rayLen = maxLen;
    rayLen = min(rayLen, maxLen);

    vec3 L = lightDirWorld();
    vec3 lightIrr = directIrradiance();
    float VdotL = dot(dir, L);
    float g = underwater ? 0.6 : VL_ANISOTROPY;
    // Dual-lobe phase: anisotropic forward lobe + gentle back lobe
    float phase = mix(phaseHG(VdotL, g), phaseHG(VdotL, -0.25), 0.18);

    float eyeSky = float(eyeBrightnessSmooth.y) / 240.0;
    vec3 ambient = skyAmbient() * eyeSky * eyeSky * SKY_LIGHT_STRENGTH;

    // Time of day mist: strongest around sunrise
    vec3 sd = sunDirWorld();
    float morning = exp(-sqr((sunAngle - 0.0) * 14.0)) + exp(-sqr((sunAngle - 1.0) * 14.0));
    float timeFog = morning * MORNING_FOG;

    int steps = VL_STEPS;
    float stepLen = rayLen / float(steps);
    float dither = temporalIGN(gl_FragCoord.xy);

    // Shadow clip coordinates are affine in position: interpolate start/end once.
    vec3 shadowStart = playerToShadowClip(camPlayer);
    vec3 shadowEnd = playerToShadowClip(camPlayer + dir * rayLen);

    // Water medium (eye under water)
    const vec3 waterAbsorb = vec3(0.30, 0.07, 0.045);
    const vec3 waterScatter = vec3(0.012, 0.022, 0.026);

    vec3 inscatter = vec3(0.0);
    vec3 transmittance = vec3(1.0);
    float cloudT = cloudShadow(cameraPosition + dir * rayLen * 0.5, L);
    for (int i = 0; i < steps; i++) {
        float f = (float(i) + dither) / float(steps);
        vec3 p = camPlayer + dir * (rayLen * f);
        vec3 worldPos = p + cameraPosition;

        vec3 sigmaS, sigmaT;
        if (underwater) {
            sigmaS = waterScatter * WATER_SCATTERING;
            sigmaT = waterAbsorb * WATER_ABSORPTION + sigmaS;
        } else {
            float d = fogDensity(worldPos, timeFog);
            sigmaS = vec3(d);
            sigmaT = vec3(d * 1.05);
        }

        vec3 vis = shadowVisibilityFast(mix(shadowStart, shadowEnd, f));
        if (vis.x < 0.0) vis = vec3(eyeSky); // outside the shadow map
        if (underwater && vis.x > 0.0) {
            // light shafts under water are shaped by the caustics of the surface above
            vis *= mix(1.0, waterCaustics(worldPos.xz, 3.0), 0.6);
        }

        vec3 S = sigmaS * (lightIrr * vis * phase * cloudT + ambient * 0.5); // isotropic: sigma_s * (2pi * L_sky) / (4pi)
        vec3 stepT = exp(-sigmaT * stepLen);
        inscatter += transmittance * (S - S * stepT) / max(sigmaT, vec3(1e-7));
        transmittance *= stepT;
    }
    outVL = vec4(inscatter, dot(transmittance, vec3(0.2126, 0.7152, 0.0722)));
#endif
}
#endif
