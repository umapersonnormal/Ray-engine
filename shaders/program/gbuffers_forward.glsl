/*
    REALITY ENGINE SHADERS - forward-lit programs drawn after the deferred lighting:
    gbuffers_textured / gbuffers_textured_lit (PARTICLES), gbuffers_weather (WEATHER),
    gbuffers_basic (BASIC: block outline, leashes, debug lines).
    They blend directly onto the HDR scene (colortex3).
*/
#include "/lib/settings.glsl"
#include "/lib/buffers.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"

#ifdef VERTEX
#include "/lib/jitter.glsl"

out vec2 texcoord;
out vec2 lmcoord;
out vec4 vColor;
out vec3 playerPos;

void main() {
    texcoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lmcoord = saturate(((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy - 1.0 / 32.0) * (16.0 / 15.0));
    vColor = gl_Color;
    vec3 viewPos = (gl_ModelViewMatrix * gl_Vertex).xyz;
    playerPos = mat3(gbufferModelViewInverse) * viewPos + gbufferModelViewInverse[3].xyz;
    gl_Position = gl_ProjectionMatrix * vec4(viewPos, 1.0);
#ifndef BASIC
    applyTAAJitter(gl_Position);
#endif
}
#endif

#ifdef FRAGMENT
#ifndef BASIC
uniform sampler2D gtexture;
#endif
uniform sampler2D colortex13;

#include "/lib/atmosphere.glsl"
#include "/lib/sky.glsl"
#include "/lib/lighting.glsl"

in vec2 texcoord;
in vec2 lmcoord;
in vec4 vColor;
in vec3 playerPos;

/* RENDERTARGETS: 3 */
layout(location = 0) out vec4 outColor;

void main() {
#ifdef BASIC
    vec4 albedo = vColor;
#else
    vec4 albedo = texture(gtexture, texcoord) * vColor;
#endif
    if (albedo.a < 0.004) discard;
    vec3 a = srgbToLinear(albedo.rgb);
    vec3 color;

#if defined BASIC
    color = a * 0.25; // block outline: neutral, unlit
#else
    float skyL = skyFactor(lmcoord.y);
    vec3 ambient = skyAmbient() * skyL * SKY_LIGHT_STRENGTH;
    #if !defined NETHER && !defined END
    vec3 direct = directIrradiance() * RCP_PI * 0.5 * smoothstep(0.7, 0.95, lmcoord.y);
    #else
    vec3 direct = vec3(0.0);
    #endif
    vec3 block = blockLightIrradiance(lmcoord.x) * RCP_PI;
    color = a * (ambient + direct + block + minimumLight());
    #ifdef WEATHER
    // rain streaks: thin, slightly bright water lit by the sky; snow flakes are diffuse
    albedo.a *= RAIN_OPACITY * (snowBiome > 0.5 ? 2.0 : 1.0);
    color = mix(color, (ambient + direct) * 0.6 * vec3(0.9, 0.95, 1.0), 0.5 * (1.0 - snowBiome));
    #else
    // emissive particles (flames, lava drips, glow): the lightmap is full at the emitter
    float emissive = smoothstep(0.92, 1.0, lmcoord.x) * smoothstep(0.5, 0.8, maxOf(albedo.rgb));
    color += a * emissive * EMISSIVE_STRENGTH;
    #endif
#endif
    outColor = vec4(color, albedo.a);
}
#endif
