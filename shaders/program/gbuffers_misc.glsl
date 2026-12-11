/*
    REALITY ENGINE SHADERS - small helper programs

    DISCARD   : gbuffers_skybasic, gbuffers_skytextured, gbuffers_clouds. The sky, sun, moon,
                stars and clouds are rendered physically in deferred2 / deferred, so the vanilla
                versions are suppressed (vanilla clouds/sun/moon are also disabled in
                shaders.properties).
    ALBEDO_OVERLAY : gbuffers_damagedblock (crack texture multiplies the albedo),
                gbuffers_armor_glint and gbuffers_spidereyes (blended into albedo; eyes also set
                emission so they glow in the dark).
*/
#include "/lib/settings.glsl"
#include "/lib/buffers.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"

#ifdef VERTEX
#include "/lib/jitter.glsl"
out vec2 texcoord;
out vec4 vColor;
void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    vColor = gl_Color;
    gl_Position = ftransform();
    applyTAAJitter(gl_Position);
}
#endif

#ifdef FRAGMENT
in vec2 texcoord;
in vec4 vColor;

#if defined DISCARD
/* RENDERTARGETS: 3 */
layout(location = 0) out vec4 outColor;
void main() {
    outColor = vec4(0.0);
    discard;
}
#elif defined EMISSIVE_OVERLAY
uniform sampler2D gtexture;
/* RENDERTARGETS: 0,2 */
layout(location = 0) out vec4 outAlbedo;
layout(location = 1) out vec4 outSpecular;
void main() {
    vec4 c = texture(gtexture, texcoord) * vColor;
    if (c.a < 0.004) discard;
    outAlbedo = c;
    outSpecular = vec4(0.0, 0.0, 0.0, c.a * luminance(c.rgb));
}
#else
uniform sampler2D gtexture;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outAlbedo;
void main() {
    vec4 c = texture(gtexture, texcoord) * vColor;
    if (c.a < 0.004) discard;
    outAlbedo = c;
}
#endif
#endif
