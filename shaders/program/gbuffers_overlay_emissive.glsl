/*
    REALITY ENGINE SHADERS - gbuffers_spidereyes
    Glowing eyes are blended into the albedo and also set emission so they glow in the dark.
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

/* RENDERTARGETS: 0,2 */
layout(location = 0) out vec4 outAlbedo;
layout(location = 1) out vec4 outSpecular;
void main() {
    vec4 c = texture(gtexture, texcoord) * vColor;
    if (c.a < 0.004) discard;
    outAlbedo = c;
    outSpecular = vec4(0.0, 0.0, 0.0, c.a * luminance(c.rgb));
}
#endif
