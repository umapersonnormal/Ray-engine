/*
    REALITY ENGINE SHADERS - composite1: water, reflections, refraction and atmospheric fog

    Water (camera above):
        refraction   : the lit opaque scene is sampled along the refracted ray (Snell, n = 1.333)
        absorption   : Beer-Lambert over the true path length through water, coefficients
                       derived from the biome water colour
        scattering   : single-scattering in-scatter of sun (shadowed at the surface) and sky light
        reflection   : screen-space reflections, falling back to the sky (+ clouds, moon, stars)
        fresnel      : exact dielectric Fresnel equations (air -> water)
        sun glint    : GGX specular with spatially varying roughness (wind slicks), shadowed
    Water (camera below): Snell's window, total internal reflection, refraction of the world above.
    Glass / ice: Fresnel-weighted reflections on top of the forward-lit translucent layer.
    Opaque: SSR for smooth surfaces (GGX VNDF-sampled rays, resolved by TAA), sky reflections for
            rough ones, weighted by the split-sum environment BRDF and specular occlusion.
    Finally: aerial perspective, border fog, volumetric light (upsampled), underwater/lava fog.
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
uniform sampler2D depthtex1;
uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D colortex2;
uniform sampler2D colortex3;
uniform sampler2D colortex4;
uniform sampler2D colortex7;
uniform sampler2D colortex13;
uniform sampler2D shadowtex0;
uniform sampler2D shadowtex1;
uniform sampler2D shadowcolor0;

#include "/lib/atmosphere.glsl"
#include "/lib/sky.glsl"
#include "/lib/brdf.glsl"
#include "/lib/materials.glsl"
#include "/lib/shadows.glsl"
#include "/lib/raytrace.glsl"
#include "/lib/lighting.glsl"
#include "/lib/waves.glsl"
#include "/lib/clouds.glsl"
#include "/lib/wetness.glsl"

/* RENDERTARGETS: 3 */
layout(location = 0) out vec4 outColor;

const float WATER_IOR = 1.333;

// Sky seen in a reflection (no sun disk: the sun is handled analytically by GGX).
vec3 reflectedSky(vec3 R, float skyLm, float dither, bool withClouds) {
    vec3 sky = fullSky(R, false);
#if defined REFLECTED_CLOUDS && defined VOLUMETRIC_CLOUDS && !defined NETHER && !defined END
    if (withClouds && R.y > 0.0) {
        vec4 c = marchClouds(cameraPosition, R, 1e6, dither, max(CLOUD_STEPS / 3, 6), lightDirWorld(),
                             directIrradiance(), skyAmbient() * 1.4, skyAmbient() * 0.5);
        sky = sky * c.a + c.rgb;
    }
#endif
    // Indoors / under overhangs the sky is not visible: rely on the sky-light level
    return sky * smoothstep(0.2, 0.95, skyLm);
}

// Screen-space reflection. Returns rgb and the confidence of the hit in a.
vec4 screenReflection(vec3 viewPos, vec3 Rv, float dither, sampler2D depthTex) {
#ifdef SSR
    vec3 hit;
    if (traceScreenSpace(depthTex, viewPos, Rv, far * 1.2, SSR_STEPS, SSR_REFINE_STEPS, dither, 3.0, hit)) {
        vec2 edge = smoothstep(0.0, 0.06, hit.xy) * smoothstep(1.0, 0.94, hit.xy);
        float conf = edge.x * edge.y;
        return vec4(textureLod(colortex3, hit.xy, 0.0).rgb, conf);
    }
#endif
    return vec4(0.0);
}

vec3 sampleVL(vec2 fragCoord, float dist, out float transmittance) {
    vec2 p = fragCoord * EFFECT_SCALE - 0.5;
    ivec2 base = ivec2(floor(p));
    vec2 f = fract(p);
    ivec2 maxPx = ivec2(effectSize()) - 1;
    vec4 sum = vec4(0.0);
    float wsum = 0.0;
    for (int i = 0; i < 4; i++) {
        ivec2 o = ivec2(i & 1, i >> 1);
        ivec2 q = clamp(base + o, ivec2(0), maxPx);
        ivec2 fq = min(ivec2(vec2(q) / EFFECT_SCALE), ivec2(viewSize()) - 1);
        float dq = texelFetch(depthtex0, fq, 0).r;
        float distQ = dq >= 1.0 ? far * 4.0 : length(screenToView(vec3((vec2(fq) + 0.5) / viewSize(), dq)));
        float bw = (o.x == 1 ? f.x : 1.0 - f.x) * (o.y == 1 ? f.y : 1.0 - f.y);
        float w = (bw + 0.01) * exp(-abs(distQ - dist) / (dist * 0.05 + 0.2));
        sum += texelFetch(colortex7, q, 0) * w;
        wsum += w;
    }
    vec4 r = wsum > 1e-5 ? sum / wsum : vec4(0.0, 0.0, 0.0, 1.0);
    transmittance = r.a;
    return r.rgb;
}

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec2 uv = gl_FragCoord.xy / viewSize();
    float depth0 = texelFetch(depthtex0, px, 0).r;
    float depth1 = texelFetch(depthtex1, px, 0).r;
    vec3 color = texelFetch(colortex3, px, 0).rgb;
    vec3 viewPos0 = screenToView(vec3(uv, depth0));
    vec3 dirW = normalize(mat3(gbufferModelViewInverse) * viewPos0);
    vec3 V = -dirW;
    float dist0 = length(viewPos0);
    float dither = temporalIGN(gl_FragCoord.xy);
    bool eyeUnderwater = isEyeInWater == 1;

    vec4 transData = texelFetch(colortex4, px, 0);
    vec2 transInfo = unpack2x8(transData.b);
    int transId = depth0 < 1.0 ? int(transInfo.x * 255.0 + 0.5) : TRANS_NONE;
    float transSky = transInfo.y;

#if !defined NETHER && !defined END
    vec3 L = lightDirWorld();
    vec3 lightIrr = directIrradiance();
#else
    vec3 L = vec3(0.0, 1.0, 0.0);
    vec3 lightIrr = vec3(0.0);
#endif

    float waterPath = 0.0; // distance travelled through water before the camera (eye underwater)

    if (transId == TRANS_WATER) {
        /*==================== WATER ====================*/
        vec3 N = decodeNormal(transData.rg);
        vec3 playerPos0 = viewToPlayer(viewPos0);
        vec3 worldPos0 = playerPos0 + cameraPosition;
        // keep the shading normal visible from the camera (grazing angles)
        if (dot(N, V) < 0.02) N = normalize(N + V * (0.02 - dot(N, V)) * 2.0);
        float NdotV = saturate(dot(N, V));
        vec3 Nv = mat3(gbufferModelView) * N;

        vec3 tint = srgbToLinear(texelFetch(colortex2, px, 0).rgb);
        vec3 sigmaA = (vec3(0.30, 0.065, 0.040) * 0.6 + (1.0 - tint) * 0.12) * WATER_ABSORPTION;
        vec3 sigmaS = vec3(0.020, 0.040, 0.045) * (0.5 + tint) * WATER_SCATTERING;
        vec3 sigmaT = sigmaA + sigmaS;
        float roughness = 0.02 + 0.05 * valueNoise2(worldPos0.xz * 0.04 + frameTimeCounter * 0.02) + rainStrength * 0.05;

        if (!eyeUnderwater) {
            // ---------- refraction ----------
            vec2 refrUV = uv;
            float d1 = depth1;
        #ifdef WATER_REFRACTION
            float thick = linearDepth(depth1) - linearDepth(depth0);
            vec3 refrDirV = refract(-normalize(-viewPos0), Nv, 1.0 / WATER_IOR);
            vec3 refrPos = viewPos0 + refrDirV * clamp(thick, 0.0, 3.0) * WATER_REFRACTION_STRENGTH;
            vec2 candidate = viewToScreen(refrPos).xy;
            if (candidate.x > 0.0 && candidate.x < 1.0 && candidate.y > 0.0 && candidate.y < 1.0) {
                float dc = texture(depthtex1, candidate).r;
                if (dc > depth0) { refrUV = candidate; d1 = dc; }
            }
        #endif
            vec3 behind = texture(colortex3, refrUV).rgb;
            float path = d1 >= 1.0 ? 48.0 : length(screenToView(vec3(refrUV, d1)) - viewPos0);
            vec3 T = exp(-sigmaT * path);

            // light entering the water volume: sun (shadowed at the surface) + sky
            ShadowResult sh = computeShadow(playerPos0, vec3(0.0, 1.0, 0.0), L, dither, false);
            vec3 surfShadow = mix(vec3(smoothstep(0.6, 0.95, transSky)), sh.color, sh.inside);
            surfShadow *= cloudShadow(worldPos0, L);
            float phaseW = phaseHG(dot(-V, L), 0.6) * 4.0 * PI * 0.25 + 0.15;
            vec3 lightIn = lightIrr * surfShadow * phaseW * (1.0 - F_Dielectric(saturate(L.y), 1.0, WATER_IOR))
                         + skyAmbient() * skyFactor(transSky);
            vec3 inscatter = sigmaS / sigmaT * (1.0 - T) * lightIn;
            vec3 refracted = behind * T + inscatter;

            // ---------- reflection ----------
            vec3 Rv = reflect(normalize(viewPos0), Nv);
            vec3 R = mat3(gbufferModelViewInverse) * Rv;
            R.y = abs(R.y); // reflections never point below the surface
            vec3 sky = reflectedSky(R, transSky, dither, true);
            vec4 ssr = screenReflection(viewPos0 + Nv * 0.02, Rv, dither, depthtex0);
            vec3 reflection = mix(sky, ssr.rgb, ssr.a);

            float F = F_Dielectric(NdotV, 1.0, WATER_IOR);
            color = mix(refracted, reflection, F);
            // sun / moon glint
            color += specularGGX(N, V, L, roughness, vec3(0.02)) * lightIrr * surfShadow;
            // soft shoreline (very shallow water fades into the shore)
            color = mix(behind, color, smoothstep(0.0, 0.12, path));
        } else {
            // ---------- seen from below ----------
            float cosI = NdotV;
            float F = F_Dielectric(cosI, WATER_IOR, 1.0);
            vec3 refrDirV = refract(normalize(viewPos0), Nv, WATER_IOR);
            vec3 above = color;
            if (dot(refrDirV, refrDirV) > 0.0) {
                vec2 cand = viewToScreen(viewPos0 + refrDirV * 4.0).xy;
                if (cand.x > 0.0 && cand.x < 1.0 && cand.y > 0.0 && cand.y < 1.0) above = texture(colortex3, cand).rgb;
            }
            vec3 Rv = reflect(normalize(viewPos0), Nv);
            vec4 ssr = screenReflection(viewPos0 + Nv * 0.02, Rv, dither, depthtex0);
            vec3 deep = sigmaS / sigmaT * (skyAmbient() * skyFactor(transSky) + lightIrr * 0.1);
            vec3 reflection = mix(deep, ssr.rgb, ssr.a);
            color = mix(above, reflection, F);
        }
    } else if (transId == TRANS_GLASS || transId == TRANS_STAINED || transId == TRANS_ICE || transId == TRANS_OTHER) {
        /*==================== GLASS / ICE ====================*/
        vec3 N = decodeNormal(transData.rg);
        if (dot(N, V) < 0.0) N = -N;
        float NdotV = saturate(dot(N, V));
        float f0 = transId == TRANS_ICE ? 0.018 : 0.04;
        float F = f0 + (1.0 - f0) * pow5(1.0 - NdotV);
        vec3 Nv = mat3(gbufferModelView) * N;
        vec3 Rv = reflect(normalize(viewPos0), Nv);
        vec3 R = mat3(gbufferModelViewInverse) * Rv;
        vec3 reflection = reflectedSky(R, transSky, dither, false);
        vec4 ssr = screenReflection(viewPos0 + Nv * 0.02, Rv, dither, depthtex1);
        reflection = mix(reflection, ssr.rgb, ssr.a);
        color = color * (1.0 - F) + reflection * F;
        color += specularGGX(N, V, L, 0.05, vec3(f0)) * lightIrr * smoothstep(0.6, 0.95, transSky);
    } else if (depth0 < 1.0 && transId == TRANS_NONE) {
        /*==================== OPAQUE SPECULAR ====================*/
    #ifdef SPECULAR_REFLECTIONS
        vec3 albedo = srgbToLinear(texelFetch(colortex0, px, 0).rgb);
        vec4 gb = texelFetch(colortex1, px, 0);
        vec3 N = decodeNormal(gb.rg);
        vec2 lm = unpack2x8(gb.b);
        vec2 idAo = unpack2x8(gb.a);
        int id = int(idAo.x * 255.0 + 0.5);
        if (id != MAT_HAND) {
            vec3 geoN = decodeNormal(transData.rg);
            Material mat = decodeMaterial(texelFetch(colortex2, px, 0), albedo);
            vec3 worldPos = viewToPlayer(viewPos0) + cameraPosition;
            applyWetness(mat, albedo, N, geoN, worldPos, lm.y, id);
            vec3 f0 = mix(mat.f0, albedo, mat.metalness);
            float NdotV = max(dot(N, V), 1e-3);
            vec3 envBRDF = envBRDFApprox(f0, mat.roughness, NdotV);
            float ao = mix(1.0, idAo.y, 0.8);
            // specular occlusion (Lagarde & de Rousiers 2014)
            float specOcc = saturate(pow(NdotV + ao, exp2(-16.0 * mat.roughness - 1.0)) - 1.0 + ao);

            vec3 reflection;
            vec3 Nv = mat3(gbufferModelView) * N;
            if (mat.roughness < SSR_ROUGHNESS_CUTOFF && maxOf(envBRDF) > 0.02) {
                // GGX VNDF importance-sampled reflection ray (glossy reflections via TAA)
                mat3 tbn = basisFromDir(Nv);
                vec3 Vv = -normalize(viewPos0);
                vec3 Ve = vec3(dot(Vv, tbn[0]), dot(Vv, tbn[1]), dot(Vv, tbn[2]));
                vec2 xi = fract(r2Sequence(frameCounter) + vec2(dither, interleavedGradientNoise(gl_FragCoord.yx)));
                xi.x *= 0.85; // trim the long GGX tail (less noise)
                vec3 Hm = sampleGGXVNDF(Ve, mat.roughness * mat.roughness, xi);
                vec3 Hv = tbn * Hm;
                vec3 Rv = reflect(-Vv, Hv);
                if (dot(Rv, Nv) < 0.0) Rv = reflect(-Vv, Nv);
                vec3 R = mat3(gbufferModelViewInverse) * Rv;
                vec3 sky = reflectedSky(R, lm.y, dither, mat.roughness < 0.1);
                vec4 ssr = screenReflection(viewPos0 + Nv * (0.01 + dist0 * 0.002), Rv, dither, depthtex0);
                reflection = mix(sky, ssr.rgb, ssr.a);
            } else {
                vec3 R = mat3(gbufferModelViewInverse) * reflect(normalize(viewPos0), Nv);
                reflection = skyRadiance(normalize(mix(R, N, mat.roughness * mat.roughness))) * smoothstep(0.2, 0.95, lm.y);
            }
            color += reflection * envBRDF * specOcc;
        }
    #endif
    }

    /*==================== FOG / ATMOSPHERE ====================*/
#if !defined NETHER && !defined END
    if (!eyeUnderwater && isEyeInWater == 0) {
        if (depth0 < 1.0) {
            // aerial perspective: haze coloured by the sky in the view direction
            float density = 0.0005 * AERIAL_PERSPECTIVE * (1.0 + rainStrength * RAIN_FOG * 3.0);
            float Ta = exp(-dist0 * density);
            vec3 haze = skyRadiance(normalize(vec3(dirW.x, max(dirW.y, 0.03), dirW.z)));
            color = color * Ta + haze * (1.0 - Ta) * smoothstep(0.0, 0.5, float(eyeBrightnessSmooth.y) / 240.0 + 0.3);
        #ifdef BORDER_FOG
            float horiz = length(viewToPlayer(viewPos0).xz);
            float border = smoothstep(far * 0.72, far * 0.98, horiz);
            color = mix(color, fullSky(dirW, false), border);
        #endif
        }
        float vlT;
        vec3 vl = sampleVL(gl_FragCoord.xy, depth0 >= 1.0 ? far * 4.0 : dist0, vlT);
        color = color * vlT + vl;
    }
#endif
    if (eyeUnderwater) {
        vec3 sigmaT = vec3(0.30, 0.07, 0.045) * WATER_ABSORPTION + vec3(0.012, 0.022, 0.026) * WATER_SCATTERING;
        float d = depth0 >= 1.0 ? 64.0 : dist0;
        vec3 T = exp(-sigmaT * d);
        float vlT;
        vec3 vl = sampleVL(gl_FragCoord.xy, depth0 >= 1.0 ? far * 4.0 : dist0, vlT);
    #ifdef VOLUMETRIC_LIGHT
        color = color * T + vl;
    #else
        vec3 waterSky = skyAmbient() * float(eyeBrightnessSmooth.y) / 240.0;
        color = color * T + waterSky * vec3(0.04, 0.09, 0.11) / sigmaT * (1.0 - T);
    #endif
    } else if (isEyeInWater == 2) {
        color = mix(color, vec3(2.0, 0.35, 0.02), 1.0 - exp(-dist0 * 1.2));
    } else if (isEyeInWater == 3) {
        color = mix(color, skyAmbient() * 2.0 + vec3(0.2), 1.0 - exp(-dist0 * 0.8));
    }
#if defined NETHER
    {
        float Tn = exp(-dist0 * 0.012);
        color = color * Tn + srgbToLinear(fogColor) * 0.35 * (1.0 - Tn);
    }
#elif defined END
    {
        float Te = exp(-dist0 * 0.006);
        color = color * Te + vec3(0.03, 0.02, 0.05) * (1.0 - Te);
    }
#endif
    // blindness / darkness effects: fade to black with distance
    float dark = max(blindness, darknessFactor);
    color *= mix(1.0, exp(-dist0 * 0.35), dark);

    outColor = vec4(max(color, 0.0), 1.0);
}
#endif
