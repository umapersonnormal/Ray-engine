/*
    REALITY ENGINE SHADERS - opaque G-buffer pass
    Used by gbuffers_terrain (TERRAIN), gbuffers_entities (ENTITIES), gbuffers_block
    (BLOCK_ENTITIES), gbuffers_hand (HAND) and gbuffers_beaconbeam (BEACON).

    Writes albedo, normals, lightmaps, material id, vanilla AO and PBR data; lighting happens
    later in deferred2.
*/
#include "/lib/settings.glsl"
#include "/lib/buffers.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/materials.glsl"

/*===========================================================================*/
#ifdef VERTEX

#include "/lib/wind.glsl"
#include "/lib/jitter.glsl"

in vec3 mc_Entity;
in vec2 mc_midTexCoord;
in vec4 at_tangent;

out vec2 texcoord;
out vec2 lmcoord;
out vec4 vColor;
out vec3 vNormal;
out vec4 vTangent;
out vec4 tileRect;
out float viewDist;
flat out int matId;

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord = saturate(((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy - 1.0 / 32.0) * (16.0 / 15.0));
    vColor = gl_Color;

#if defined TERRAIN
    int id = int(mc_Entity.x + 0.5);
    matId = (id >= 10000 && id < 10256) ? id - 10000 : MAT_DEFAULT;
#elif defined HAND
    matId = MAT_HAND;
#elif defined BEACON
    matId = MAT_BEACON;
#elif defined BLOCK_ENTITIES
    matId = MAT_BLOCK_ENTITY;
#else
    matId = MAT_ENTITY;
#endif

    vec3 viewPos = (gl_ModelViewMatrix * gl_Vertex).xyz;
    vec3 n = normalize(gl_NormalMatrix * gl_Normal);
    vNormal = mat3(gbufferModelViewInverse) * n;
    vTangent = vec4(mat3(gbufferModelViewInverse) * normalize(gl_NormalMatrix * at_tangent.xyz),
                    at_tangent.w < 0.0 ? -1.0 : 1.0);

#ifdef TERRAIN
    vec2 halfSize = abs(texcoord - mc_midTexCoord);
    tileRect = vec4(mc_midTexCoord - halfSize, max(2.0 * halfSize, vec2(1e-6)));
#else
    tileRect = vec4(0.0, 0.0, 1.0, 1.0);
#endif

#ifdef HAND
    gl_Position = gl_ProjectionMatrix * vec4(viewPos, 1.0);
#else
    vec3 playerPos = mat3(gbufferModelViewInverse) * viewPos + gbufferModelViewInverse[3].xyz;
  #if defined TERRAIN && (defined WAVING_PLANTS || defined WAVING_LEAVES)
    vec3 worldPos = playerPos + cameraPosition;
    bool top = texcoord.y < mc_midTexCoord.y;
    float weight = 0.0;
    bool leaves = false;
    #ifdef WAVING_PLANTS
    if (matId == MAT_PLANT || matId == MAT_CROP || matId == MAT_PLANT_LOWER) weight = top ? 1.0 : 0.0;
    if (matId == MAT_PLANT_LOWER) weight *= 0.5;
    if (matId == MAT_PLANT_UPPER) weight = top ? 1.0 : 0.5;
    #endif
    #ifdef WAVING_LEAVES
    if (matId == MAT_LEAVES || matId == MAT_VINE) { weight = 1.0; leaves = true; }
    #endif
    // plants under a roof barely move (sky light approximates exposure to wind)
    weight *= smoothstep(0.3, 0.9, lmcoord.y);
    if (weight > 0.0) playerPos += windOffset(worldPos, weight, leaves);
  #endif
    viewDist = length(playerPos);
    gl_Position = gl_ProjectionMatrix * (gbufferModelView * vec4(playerPos, 1.0));
#endif
#ifdef HAND
    viewDist = length(viewPos);
#endif
    applyTAAJitter(gl_Position);
}

#endif
/*===========================================================================*/
#ifdef FRAGMENT

uniform sampler2D gtexture;
#if PBR_MODE == 1
uniform sampler2D normals;
uniform sampler2D specular;
#endif
#ifdef TERRAIN
uniform ivec2 atlasSize;
#endif
#ifdef ENTITIES
uniform vec4 entityColor;
#endif

in vec2 texcoord;
in vec2 lmcoord;
in vec4 vColor;
in vec3 vNormal;
in vec4 vTangent;
in vec4 tileRect;
in float viewDist;
flat in int matId;

/* RENDERTARGETS: 0,1,2,4 */
layout(location = 0) out vec4 outAlbedo;
layout(location = 1) out vec4 outNormal;
layout(location = 2) out vec4 outSpecular;
layout(location = 3) out vec4 outGeometry;

#if defined TERRAIN && defined GENERATED_NORMALS
// Wraps a texel coordinate inside the current atlas tile (so neighbours never bleed).
vec2 wrapInTile(vec2 uv) {
    return tileRect.xy + mod(uv - tileRect.xy, tileRect.zw);
}
/*
    "Generated normals": the luminance of the vanilla texture is used as a height field and
    differentiated per texel. This is derived from the existing texture (no invented data);
    it gives stone/wood/dirt their relief under grazing light.
*/
vec3 generatedNormalTS(vec2 uv, float strength) {
    vec2 texel = 1.0 / vec2(atlasSize);
    vec2 c = (floor(uv / texel) + 0.5) * texel;
    float hL = luminance(textureLod(gtexture, wrapInTile(c - vec2(texel.x, 0.0)), 0.0).rgb);
    float hR = luminance(textureLod(gtexture, wrapInTile(c + vec2(texel.x, 0.0)), 0.0).rgb);
    float hD = luminance(textureLod(gtexture, wrapInTile(c - vec2(0.0, texel.y)), 0.0).rgb);
    float hU = luminance(textureLod(gtexture, wrapInTile(c + vec2(0.0, texel.y)), 0.0).rgb);
    vec2 grad = vec2(hR - hL, hU - hD) * 0.5;
    return normalize(vec3(-grad * strength * 4.0, 1.0));
}
#endif

void main() {
    vec4 tex = texture(gtexture, texcoord);
#ifdef TERRAIN
    // separateAo: vertex colour alpha holds vanilla smooth-lighting AO
    vec4 albedo = vec4(tex.rgb * vColor.rgb, tex.a);
    float vanillaAO = vColor.a;
#else
    vec4 albedo = tex * vColor;
    float vanillaAO = 1.0;
#endif
    if (albedo.a < 0.1) discard;
#ifdef ENTITIES
    albedo.rgb = mix(albedo.rgb, entityColor.rgb, entityColor.a);
#endif

    vec3 geoN = normalize(vNormal);
    vec3 T = normalize(vTangent.xyz - geoN * dot(vTangent.xyz, geoN));
    vec3 B = cross(geoN, T) * vTangent.w;
    mat3 tbn = mat3(T, B, geoN);

    vec3 albedoLin = srgbToLinear(albedo.rgb);
    float tileLuma = luminance(srgbToLinear(textureLod(gtexture, texcoord, 4.0).rgb * vColor.rgb));
    float lumaContrast = luminance(albedoLin) - tileLuma;

    vec3 N = geoN;
    vec4 spec = proceduralSpecular(matId, albedoLin, lumaContrast);

#if PBR_MODE == 1
    vec4 nTex = texture(normals, texcoord);
    if (nTex.r + nTex.g + nTex.b + nTex.a > 0.01) {
        vec2 nxy = nTex.rg * 2.0 - 1.0;
        vec3 nts = vec3(nxy * NORMAL_MAP_STRENGTH, sqrt(saturate(1.0 - dot(nxy, nxy))));
        N = normalize(tbn * nts);
        vanillaAO *= mix(1.0, nTex.b, 0.8); // material AO
    }
    vec4 sTex = texture(specular, texcoord);
    if (sTex.r + sTex.g + sTex.b > 0.002 || (sTex.a > 0.002 && sTex.a < 0.999)) {
        float emission = sTex.a < 0.999 ? sTex.a * 255.0 / 254.0 : 0.0;
        spec = vec4(sTex.rgb, emission);
    }
#elif defined TERRAIN && defined GENERATED_NORMALS
    float fade = saturate(1.0 - viewDist / 40.0);
    if (fade > 0.0 && !isPlantId(matId) && matId != MAT_LAVA) {
        vec3 nts = generatedNormalTS(texcoord, GENERATED_NORMAL_STRENGTH * fade);
        N = normalize(tbn * nts);
    }
#endif

#ifdef TERRAIN
    if (usesUpNormal(matId)) N = vec3(0.0, 1.0, 0.0); // cross-model plants: light like the ground
#endif

    outAlbedo = vec4(albedo.rgb, 1.0);
    outNormal = vec4(encodeNormal(N), pack2x8(lmcoord), pack2x8(vec2(float(matId) / 255.0, vanillaAO)));
    outSpecular = spec;
    outGeometry = vec4(encodeNormal(usesUpNormal(matId) ? vec3(0.0, 1.0, 0.0) : geoN), 0.0, 1.0);
}

#endif
