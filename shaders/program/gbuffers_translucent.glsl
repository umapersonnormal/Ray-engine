/*
    REALITY ENGINE SHADERS - translucent pass (gbuffers_water, gbuffers_hand_water)

    Water: no colour is written here (alpha 0). Its procedural wave normal, biome tint and sky
    light are stored so that composite1 can do refraction, absorption, scattering, reflections
    and sun glints physically, using the opaque scene that is already lit underneath.

    Glass / ice / slime / portals: forward-lit here (sun with shadows, sky, block light) and
    alpha-blended onto the HDR scene; composite1 adds reflections with their normal.
*/
#include "/lib/settings.glsl"
#include "/lib/buffers.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/materials.glsl"

/*===========================================================================*/
#ifdef VERTEX

#include "/lib/jitter.glsl"

in vec3 mc_Entity;
in vec4 at_tangent;

out vec2 texcoord;
out vec2 lmcoord;
out vec4 vColor;
out vec3 vNormal;
out vec3 playerPos;
flat out int matId;

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord = saturate(((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy - 1.0 / 32.0) * (16.0 / 15.0));
    vColor = gl_Color;
#ifdef HAND
    matId = MAT_HAND;
#else
    int id = int(mc_Entity.x + 0.5);
    matId = (id >= 10000 && id < 10256) ? id - 10000 : MAT_DEFAULT;
#endif
    vec3 viewPos = (gl_ModelViewMatrix * gl_Vertex).xyz;
    vNormal = mat3(gbufferModelViewInverse) * normalize(gl_NormalMatrix * gl_Normal);
    playerPos = mat3(gbufferModelViewInverse) * viewPos + gbufferModelViewInverse[3].xyz;
    gl_Position = gl_ProjectionMatrix * vec4(viewPos, 1.0);
    applyTAAJitter(gl_Position);
}

#endif
/*===========================================================================*/
#ifdef FRAGMENT

#define SHADOW_SAMPLERS_AVAILABLE
uniform sampler2D gtexture;
uniform sampler2D colortex13;
uniform sampler2D shadowtex0;
uniform sampler2D shadowtex1;
uniform sampler2D shadowcolor0;

#include "/lib/atmosphere.glsl"
#include "/lib/sky.glsl"
#include "/lib/brdf.glsl"
#include "/lib/shadows.glsl"
#include "/lib/lighting.glsl"
#include "/lib/waves.glsl"
#include "/lib/clouds.glsl"

in vec2 texcoord;
in vec2 lmcoord;
in vec4 vColor;
in vec3 vNormal;
in vec3 playerPos;
flat in int matId;

/* RENDERTARGETS: 3,4,2 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outData;
layout(location = 2) out vec4 outTint;

int translucentType(int id) {
    if (id == MAT_WATER) return TRANS_WATER;
    if (id == MAT_ICE) return TRANS_ICE;
    if (id == MAT_GLASS) return TRANS_GLASS;
    if (id == MAT_STAINED_GLASS) return TRANS_STAINED;
    if (id == MAT_PORTAL) return TRANS_PORTAL;
    return TRANS_OTHER;
}

void main() {
    vec3 geoN = normalize(vNormal);
    int type = translucentType(matId);
    float skyLm = lmcoord.y;

    if (type == TRANS_WATER) {
        vec3 worldPos = playerPos + cameraPosition;
        float footprint = length(fwidth(worldPos.xz));
        vec3 N;
        float rainExposure = rainStrength * smoothstep(0.85, 0.95, skyLm) * (1.0 - snowBiome);
        if (abs(geoN.y) > 0.5) {
            N = waterNormal(worldPos.xz, footprint, rainExposure);
            if (geoN.y < 0.0) N = -N; // surface seen from below
        } else {
            // side faces (waterfalls / flowing edges): perturb along the face
            vec3 wn = waterNormal(worldPos.xz + worldPos.y * 0.7, footprint, 0.0);
            N = normalize(geoN + (wn - vec3(0.0, 1.0, 0.0)) * 0.6);
        }
        outColor = vec4(0.0);
        outData = vec4(encodeNormal(N), pack2x8(vec2(float(TRANS_WATER) / 255.0, skyLm)), 1.0);
#ifdef WATER_USE_BIOME_COLOR
        outTint = vec4(vColor.rgb, 1.0);
#else
        outTint = vec4(0.247, 0.463, 0.894, 1.0); // default plains water colour #3F76E4
#endif
        return;
    }

    vec4 albedo = texture(gtexture, texcoord) * vColor;
    if (albedo.a < 0.01) discard;
    vec3 albedoLin = srgbToLinear(albedo.rgb);

    // Forward lighting
    vec3 N = geoN;
    vec3 V = -normalize(playerPos);
    vec3 color = vec3(0.0);
#if !defined NETHER && !defined END
    vec3 L = lightDirWorld();
    float NdotL = dot(N, L);
    vec3 direct = vec3(0.0);
    if (abs(NdotL) > 0.0) {
        ShadowResult sh = computeShadow(playerPos, N, L, temporalIGN(gl_FragCoord.xy), false);
        vec3 shadow = mix(vec3(smoothstep(0.6, 0.9, skyLm)), sh.color, sh.inside);
        shadow *= cloudShadow(playerPos + cameraPosition, L);
        // thin translucent sheets also transmit light from behind
        float wrap = max(NdotL, 0.0) + max(-NdotL, 0.0) * 0.5;
        direct = albedoLin * RCP_PI * directIrradiance() * wrap * shadow;
    }
    color += direct;
    color += albedoLin * skyAmbient() * skyFactor(skyLm) * SKY_LIGHT_STRENGTH;
#elif defined NETHER
    color += albedoLin * srgbToLinear(fogColor) * 0.4;
#else
    color += albedoLin * vec3(0.06, 0.04, 0.09);
#endif
    color += albedoLin * RCP_PI * blockLightIrradiance(lmcoord.x);
    color += albedoLin * minimumLight();
    if (type == TRANS_PORTAL) color += albedoLin * EMISSIVE_STRENGTH * 1.5;

    // Fresnel-weighted transmission: reflections are added in composite1
    float alpha = albedo.a;
    if (type == TRANS_GLASS || type == TRANS_STAINED) alpha = mix(alpha, 1.0, 0.04);

    outColor = vec4(color, alpha);
    outData = vec4(encodeNormal(N), pack2x8(vec2(float(type) / 255.0, skyLm)), 1.0);
    outTint = vec4(albedo.rgb, 1.0);
}

#endif
