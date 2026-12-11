/*
    REALITY ENGINE SHADERS - deferred2: main lighting of opaque geometry + sky

    Per pixel:
      direct   = (Lambert + GGX) * sun/moon irradiance * PCSS shadow * contact shadow * cloud shadow
      sss      = foliage / snow translucency using the shadow-map thickness (blocker distance)
      water    = underwater receivers: Beer-Lambert absorption along the light + caustics
      indirect = albedo * SSGI (denoised, upsampled) * vanilla AO
      block    = inverse-square torch light with black-body colour, hand-held light
      emission = emissive texels
    Sky pixels: atmosphere LUT + sun disk + moon + stars, composited with volumetric clouds.
    Ambient specular / reflections are added in composite1 (after translucents are drawn).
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
uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D colortex2;
uniform sampler2D colortex4;
uniform sampler2D colortex6;
uniform sampler2D colortex11;
uniform sampler2D colortex13;
uniform sampler2D colortex14;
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

// Depth-aware upsampling of the reduced-resolution GI buffer.
vec4 upsampleGI(vec2 fragCoord, float dist) {
#if HALF_RES_EFFECTS == 1
    vec2 p = fragCoord * EFFECT_SCALE - 0.5;
    ivec2 base = ivec2(floor(p));
    vec2 f = fract(p);
    ivec2 maxPx = ivec2(effectSize()) - 1;
    vec4 sum = vec4(0.0);
    float wsum = 0.0;
    for (int i = 0; i < 4; i++) {
        ivec2 o = ivec2(i & 1, i >> 1);
        ivec2 q = clamp(base + o, ivec2(0), maxPx);
        float d = texelFetch(colortex11, q, 0).r;
        float bw = (o.x == 1 ? f.x : 1.0 - f.x) * (o.y == 1 ? f.y : 1.0 - f.y);
        float w = (bw + 0.02) * exp(-abs(d - dist) / (dist * 0.02 + 0.05));
        sum += texelFetch(colortex6, q, 0) * w;
        wsum += w;
    }
    return wsum > 1e-4 ? sum / wsum : texelFetch(colortex6, clamp(base, ivec2(0), maxPx), 0);
#else
    return texelFetch(colortex6, ivec2(fragCoord), 0);
#endif
}

vec4 sampleClouds(vec2 fragCoord) {
    vec2 uv = (fragCoord * EFFECT_SCALE) / viewSize();
    vec2 maxUV = (effectSize() - 0.5) / viewSize();
    return texture(colortex14, min(uv, maxUV));
}

// Default water absorption used for light reaching underwater surfaces (per block)
const vec3 WATER_ABSORPTION_COEFF = vec3(0.34, 0.075, 0.045);

void main() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    vec2 uv = gl_FragCoord.xy / viewSize();
    float depth = texelFetch(depthtex0, px, 0).r;
    vec3 viewPos = screenToView(vec3(uv, depth));
    vec3 playerPos = viewToPlayer(viewPos);
    vec3 dirW = normalize(mat3(gbufferModelViewInverse) * viewPos);

    /*---------------- sky ----------------*/
    if (depth >= 1.0) {
        vec3 sky = fullSky(dirW, true);
#if defined VOLUMETRIC_CLOUDS && !defined NETHER && !defined END
        vec4 clouds = sampleClouds(gl_FragCoord.xy);
        sky = sky * clouds.a + clouds.rgb;
#endif
        outColor = vec4(sky, 1.0);
        return;
    }

    /*---------------- G-buffer ----------------*/
    vec3 albedo = srgbToLinear(texelFetch(colortex0, px, 0).rgb);
    vec4 gb = texelFetch(colortex1, px, 0);
    vec3 N = decodeNormal(gb.rg);
    vec2 lm = unpack2x8(gb.b);
    vec2 idAo = unpack2x8(gb.a);
    int id = int(idAo.x * 255.0 + 0.5);
    float vanillaAO = idAo.y;
    vec3 geoN = decodeNormal(texelFetch(colortex4, px, 0).rg);
    Material mat = decodeMaterial(texelFetch(colortex2, px, 0), albedo);
    vec3 worldPos = playerPos + cameraPosition;
    applyWetness(mat, albedo, N, geoN, worldPos, lm.y, id);

    vec3 V = -dirW;
    float dist = length(viewPos);
    float dither = temporalIGN(gl_FragCoord.xy);
    vec3 diffuseAlbedo = albedo * (1.0 - mat.metalness);
    vec3 f0 = mix(mat.f0, albedo, mat.metalness);
    bool plant = isPlantId(id);
    float sssAmount = mat.sss * SSS_STRENGTH;

    vec3 color = vec3(0.0);

    /*---------------- direct light (sun / moon) ----------------*/
#if !defined NETHER && !defined END
    vec3 L = lightDirWorld();
    vec3 lightIrr = directIrradiance();
    float NdotL = dot(N, L);
    float geoNdotL = dot(geoN, L);
    #ifndef SUBSURFACE_SCATTERING
    sssAmount = 0.0;
    #endif
    if ((NdotL > 0.0 || sssAmount > 0.0) && maxOf(lightIrr) > 1e-5) {
        ShadowResult sh = computeShadow(playerPos, geoN, L, dither, plant || sssAmount > 0.5);
        // outside the shadow map: approximate with the sky light level
        vec3 shadow = mix(vec3(smoothstep(0.6, 0.95, lm.y)), sh.color, sh.inside);

    #ifdef CONTACT_SHADOWS
        if (id != MAT_HAND && NdotL > 0.0 && dist < 48.0) {
            vec3 Lv = mat3(gbufferModelView) * L;
            shadow *= contactShadow(depthtex0, viewPos + mat3(gbufferModelView) * geoN * 0.01 * (1.0 + dist * 0.05), Lv, dither);
        }
    #endif
        float cloudT = cloudShadow(worldPos, L);
        shadow *= cloudT;

        // Light reaching an underwater receiver: absorption + caustics
        if (sh.waterDepth > 0.0) {
            // the shadow map measures the column along the light direction
            vec3 surfaceXZ = worldPos + L * sh.waterDepth;
            shadow *= exp(-WATER_ABSORPTION_COEFF * WATER_ABSORPTION * sh.waterDepth);
            shadow *= waterCaustics(surfaceXZ.xz, sh.waterDepth);
        }

        // Lambert + GGX
        float nl = saturate(NdotL) * step(0.0, geoNdotL + (plant ? 1.0 : 0.05));
        vec3 spec = specularGGX(N, V, L, mat.roughness, f0);
        vec3 kd = (1.0 - F_Schlick(f0, saturate(dot(V, normalize(V + L))))) * diffuseAlbedo;
        color += (kd * RCP_PI * nl + spec) * lightIrr * shadow;

    #ifdef SNOW_SPARKLES
        if (id == MAT_SNOW || id == MAT_SAND) {
            vec3 cell = floor(worldPos * 16.0 + N * 0.5);
            vec3 h = hash33i(ivec3(cell));
            vec3 facet = normalize(N + (h - 0.5) * 1.2);
            float glint = pow(saturate(dot(reflect(-V, facet), L)), 400.0) * step(0.93, h.x);
            color += glint * lightIrr * shadow * (id == MAT_SNOW ? 6.0 : 1.5);
        }
    #endif

        // Subsurface scattering (leaves, grass, snow): light transmitted through thin material.
        if (sssAmount > 0.0) {
            float thickness = sh.blockerDist < 0.0 ? 0.0 : sh.blockerDist;
            float transmission = exp(-thickness * (plant || id == MAT_LEAVES ? 1.1 : 3.0));
            float VdotL = dot(-V, L);
            float phase = mix(0.25, phaseHG(VdotL, 0.55) * 4.0 * PI * 0.25, 0.7);
            vec3 sssColor = albedo * sqrt(albedo) * 2.2; // light is filtered by the leaf twice
            float occl = mix(smoothstep(0.6, 0.95, lm.y), 1.0, sh.inside);
            color += sssColor * lightIrr * transmission * phase * sssAmount * (1.0 - saturate(NdotL) * 0.5)
                     * cloudT * occl * 0.6;
        }
    }
#endif

    /*---------------- indirect diffuse ----------------*/
    vec4 gi = upsampleGI(gl_FragCoord.xy, dist);
    float ao = mix(1.0, vanillaAO, VANILLA_AO_STRENGTH) * gi.a;
    vec3 indirect = gi.rgb;
#if defined NETHER
    indirect = skyAmbient() * gi.a;
#elif defined END
    indirect = skyAmbient() * gi.a;
#endif
    color += diffuseAlbedo * indirect * mix(1.0, vanillaAO, VANILLA_AO_STRENGTH);

    /*---------------- block light / hand light / emission ----------------*/
    color += diffuseAlbedo * RCP_PI * blockLightIrradiance(lm.x) * (0.5 + 0.5 * ao);
    color += diffuseAlbedo * RCP_PI * handLightIrradiance(dist) * saturate(dot(N, V) * 0.8 + 0.2);
    color += diffuseAlbedo * minimumLight() * ao;
    color += albedo * mat.emission * EMISSIVE_STRENGTH;

    outColor = vec4(max(color, 0.0), 1.0);
}
#endif
