/*
    REALITY ENGINE SHADERS - gbuffers_skybasic, gbuffers_skytextured, gbuffers_clouds
    The sky, sun, moon, stars and clouds are rendered physically in deferred2 / deferred, so the
    vanilla versions are suppressed (vanilla clouds/sun/moon are also disabled in shaders.properties).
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

/* RENDERTARGETS: 3 */
layout(location = 0) out vec4 outColor;
void main() {
    outColor = vec4(0.0);
    discard;
}
#endif
