/*
    REALITY ENGINE SHADERS - gbuffers_damagedblock, gbuffers_armor_glint
    The crack texture / enchantment glint is blended into the albedo with Minecraft's blend mode.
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
uniform sampler2D gtexture;
in vec2 texcoord;
in vec4 vColor;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outAlbedo;
void main() {
    vec4 c = texture(gtexture, texcoord) * vColor;
    if (c.a < 0.004) discard;
    outAlbedo = c;
}
#endif
