/*
    REALITY ENGINE SHADERS - standard (OptiFine/Iris) uniforms shared by every program.
    Only uniforms documented by the OptiFine shader specification / Iris are used.
    Samplers are declared per program to avoid accidental feedback loops.
*/
#ifndef UNIFORMS_GLSL
#define UNIFORMS_GLSL

uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferPreviousModelView;
uniform mat4 gbufferPreviousProjection;
uniform mat4 shadowModelView;
uniform mat4 shadowModelViewInverse;
uniform mat4 shadowProjection;
uniform mat4 shadowProjectionInverse;

uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;
uniform vec3 sunPosition;
uniform vec3 moonPosition;
uniform vec3 shadowLightPosition;
uniform vec3 upPosition;
uniform vec3 skyColor;
uniform vec3 fogColor;

uniform float frameTimeCounter;
uniform float frameTime;
uniform int frameCounter;
uniform int worldTime;
uniform int moonPhase;
uniform float sunAngle;
uniform float rainStrength;
uniform float wetness;
uniform float thunderStrength;
uniform int isEyeInWater;
uniform ivec2 eyeBrightnessSmooth;
uniform float eyeAltitude;
uniform float viewWidth;
uniform float viewHeight;
uniform float aspectRatio;
uniform float near;
uniform float far;
uniform float nightVision;
uniform float blindness;
uniform float darknessFactor;
uniform int heldBlockLightValue;
uniform int heldBlockLightValue2;
uniform float centerDepthSmooth;

// Custom uniform defined in shaders.properties (biome_precipitation == snow, smoothed)
uniform float snowBiome;

#endif
