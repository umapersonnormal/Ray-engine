/*
    REALITY ENGINE SHADERS - shadow map pass

    shadowtex0: all casters (incl. translucents) | shadowtex1: opaque only (Iris)
    shadowcolor0: rgb = translucent tint (sRGB), a = opacity; a = 1.0 marks a water surface.
    Vegetation is animated with the same wind as the G-buffer so shadows move with the leaves.
*/
#include "/lib/settings.glsl"
#include "/lib/buffers.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"
#include "/lib/materials.glsl"
#include "/lib/shadows.glsl"

/*===========================================================================*/
#ifdef VERTEX

#include "/lib/wind.glsl"

in vec3 mc_Entity;
in vec2 mc_midTexCoord;

out vec2 texcoord;
out vec4 vColor;
flat out int matId;

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    vColor = gl_Color;
    int id = int(mc_Entity.x + 0.5);
    matId = (id >= 10000 && id < 10256) ? id - 10000 : MAT_DEFAULT;

    vec4 playerPos = shadowModelViewInverse * (gl_ModelViewMatrix * gl_Vertex);
#if defined WAVING_PLANTS || defined WAVING_LEAVES
    vec2 lm = saturate(((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy - 1.0 / 32.0) * (16.0 / 15.0));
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
    weight *= smoothstep(0.3, 0.9, lm.y);
    if (weight > 0.0) playerPos.xyz += windOffset(playerPos.xyz + cameraPosition, weight, leaves);
#endif
    gl_Position = shadowProjection * (shadowModelView * playerPos);
    gl_Position.xyz = distortShadowClip(gl_Position.xyz);
}

#endif
/*===========================================================================*/
#ifdef FRAGMENT

uniform sampler2D gtexture;

in vec2 texcoord;
in vec4 vColor;
flat in int matId;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outShadowColor;

void main() {
    if (matId == MAT_WATER) {
        outShadowColor = vec4(vColor.rgb, 1.0); // water marker (column depth is computed later)
        return;
    }
    vec4 albedo = texture(gtexture, texcoord) * vColor;
    if (albedo.a < 0.1) discard;
    // Opaque casters only need depth; translucent ones store tint with opacity <= 0.95
    outShadowColor = vec4(albedo.rgb, min(albedo.a, 0.95));
}

#endif
