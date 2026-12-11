/*
    REALITY ENGINE SHADERS - settings.glsl
    Every user-facing option lives here. Iris parses the "#define NAME VALUE // [a b c]"
    lines to build the options menu; profiles in shaders.properties change these values.
*/
#ifndef SETTINGS_GLSL
#define SETTINGS_GLSL

#define INFO 0 // [0]

/*---------------------------------------------------------------------------
    SHADOWS
---------------------------------------------------------------------------*/
const int shadowMapResolution = 2048; // [1024 1536 2048 3072 4096 6144]
const float shadowDistance = 160.0; // [96.0 128.0 160.0 192.0 224.0 256.0 320.0]
const float shadowDistanceRenderMul = 1.0;
const float shadowIntervalSize = 2.0;
const bool shadowHardwareFiltering = false;
const float sunPathRotation = -25.0; // [-45.0 -40.0 -35.0 -30.0 -25.0 -20.0 -15.0 -10.0 -5.0 0.0 5.0 10.0 15.0 20.0 25.0 30.0]

#define SHADOW_FILTER 2          // [0 1 2]
#define SHADOW_SAMPLES 16        // [8 12 16 24 32]
#define SHADOW_SOFTNESS 1.0      // [0.25 0.5 0.75 1.0 1.25 1.5 2.0 3.0]
#define SHADOW_DISTORTION 0.85   // [0.70 0.75 0.80 0.85 0.90]
#define CONTACT_SHADOWS
#define CONTACT_SHADOW_STEPS 12  // [6 8 12 16 24]
#define COLORED_SHADOWS
#define CLOUD_SHADOWS

/*---------------------------------------------------------------------------
    GLOBAL ILLUMINATION / AMBIENT OCCLUSION
---------------------------------------------------------------------------*/
#define SSGI
#define SSGI_RAYS 1              // [1 2 3 4]
#define SSGI_STEPS 12            // [8 12 16 20 24 32]
#define SSGI_RADIUS 12.0         // [4.0 6.0 8.0 12.0 16.0 24.0]
#define SSGI_BOUNCE_STRENGTH 1.0 // [0.0 0.25 0.5 0.75 1.0 1.25 1.5 2.0]
#define GI_TEMPORAL_FRAMES 24    // [8 12 16 24 32 48 64]
#define SSAO_SAMPLES 8           // [4 6 8 12 16]
#define VANILLA_AO_STRENGTH 0.6  // [0.0 0.2 0.4 0.6 0.8 1.0]

/*---------------------------------------------------------------------------
    LIGHTING
---------------------------------------------------------------------------*/
#define SUN_ILLUMINANCE 16.0     // [8.0 10.0 12.0 14.0 16.0 18.0 20.0 24.0 28.0 32.0]
#define MOON_ILLUMINANCE 0.08    // [0.02 0.04 0.06 0.08 0.10 0.15 0.20 0.30]
#define SKY_LIGHT_STRENGTH 1.0   // [0.5 0.75 1.0 1.25 1.5 2.0]
#define BLOCKLIGHT_INTENSITY 3.0 // [1.0 1.5 2.0 2.5 3.0 3.5 4.0 5.0 6.0]
#define BLOCKLIGHT_TEMPERATURE 2700 // [1800 2000 2200 2400 2700 3000 3400 4000 5000]
#define EMISSIVE_STRENGTH 4.0    // [1.0 2.0 3.0 4.0 6.0 8.0 12.0]
#define HANDHELD_LIGHT
#define MIN_LIGHT 0.004          // [0.0 0.001 0.002 0.004 0.008 0.015]
#define SUBSURFACE_SCATTERING
#define SSS_STRENGTH 1.0         // [0.0 0.25 0.5 0.75 1.0 1.25 1.5 2.0]

/*---------------------------------------------------------------------------
    MATERIALS
---------------------------------------------------------------------------*/
#define PBR_MODE 0               // [0 1]
#define GENERATED_NORMALS
#define GENERATED_NORMAL_STRENGTH 0.6 // [0.0 0.2 0.4 0.6 0.8 1.0 1.5]
#define NORMAL_MAP_STRENGTH 1.0  // [0.0 0.25 0.5 0.75 1.0 1.25 1.5]
#define SPECULAR_REFLECTIONS
#define RAIN_PUDDLES
#define PUDDLE_AMOUNT 0.6        // [0.0 0.2 0.4 0.6 0.8 1.0]
#define SNOW_SPARKLES

/*---------------------------------------------------------------------------
    REFLECTIONS (screen space)
---------------------------------------------------------------------------*/
#define SSR
#define SSR_STEPS 24             // [12 16 24 32 48 64]
#define SSR_REFINE_STEPS 5       // [2 3 4 5 6 8]
#define SSR_ROUGHNESS_CUTOFF 0.45 // [0.2 0.3 0.45 0.6 0.8]
#define REFLECTED_CLOUDS

/*---------------------------------------------------------------------------
    WATER
---------------------------------------------------------------------------*/
#define WATER_WAVES
#define WATER_WAVE_HEIGHT 1.0    // [0.25 0.5 0.75 1.0 1.25 1.5 2.0 3.0]
#define WATER_WAVE_SPEED 1.0     // [0.25 0.5 0.75 1.0 1.25 1.5 2.0]
#define WATER_WAVE_OCTAVES 10    // [5 7 10 14 18]
#define WATER_CAUSTICS
#define WATER_REFRACTION
#define WATER_REFRACTION_STRENGTH 1.0 // [0.0 0.25 0.5 0.75 1.0 1.5 2.0]
#define WATER_ABSORPTION 1.0     // [0.25 0.5 0.75 1.0 1.25 1.5 2.0 3.0]
#define WATER_SCATTERING 1.0     // [0.0 0.25 0.5 0.75 1.0 1.5 2.0]
#define WATER_USE_BIOME_COLOR
#define RAIN_RIPPLES

/*---------------------------------------------------------------------------
    VOLUMETRICS / ATMOSPHERE
---------------------------------------------------------------------------*/
#define VOLUMETRIC_LIGHT
#define VL_STEPS 16              // [6 8 12 16 20 24 32 48]
#define VL_DENSITY 1.0           // [0.0 0.25 0.5 0.75 1.0 1.5 2.0 3.0 4.0]
#define VL_NOISE
#define VL_ANISOTROPY 0.65       // [0.0 0.2 0.4 0.5 0.6 0.65 0.7 0.75 0.8 0.85]
#define MORNING_FOG 1.0          // [0.0 0.5 1.0 1.5 2.0 3.0]
#define RAIN_FOG 1.0             // [0.0 0.5 1.0 1.5 2.0 3.0]
#define AERIAL_PERSPECTIVE 1.0   // [0.0 0.5 1.0 1.5 2.0 3.0]
#define BORDER_FOG

#define VOLUMETRIC_CLOUDS
#define CLOUD_STEPS 24           // [8 12 16 24 32 48 64]
#define CLOUD_LIGHT_STEPS 5      // [2 3 4 5 6 8]
#define CLOUD_ALTITUDE 420.0     // [192.0 256.0 320.0 384.0 420.0 512.0 640.0 768.0]
#define CLOUD_THICKNESS 300.0    // [100.0 150.0 200.0 250.0 300.0 400.0 500.0]
#define CLOUD_COVERAGE 0.45      // [0.1 0.2 0.3 0.35 0.4 0.45 0.5 0.55 0.6 0.7 0.8]
#define CLOUD_SPEED 1.0          // [0.0 0.25 0.5 1.0 2.0 4.0 8.0]
#define STARS
#define STAR_AMOUNT 1.0          // [0.0 0.25 0.5 0.75 1.0 1.5 2.0]
#define SUN_SIZE 1.0             // [0.5 0.75 1.0 1.5 2.0 3.0]
#define MOON_SIZE 1.0            // [0.5 0.75 1.0 1.5 2.0 3.0]

/*---------------------------------------------------------------------------
    VEGETATION / WEATHER
---------------------------------------------------------------------------*/
#define WAVING_PLANTS
#define WAVING_LEAVES
#define WIND_STRENGTH 1.0        // [0.0 0.25 0.5 0.75 1.0 1.25 1.5 2.0 3.0]
#define WIND_SPEED 1.0           // [0.25 0.5 0.75 1.0 1.5 2.0]
#define RAIN_OPACITY 0.30        // [0.1 0.2 0.3 0.45 0.6 0.8 1.0]

/*---------------------------------------------------------------------------
    PERFORMANCE
---------------------------------------------------------------------------*/
#define HALF_RES_EFFECTS 1       // [0 1]

/*---------------------------------------------------------------------------
    CAMERA / POST PROCESSING
---------------------------------------------------------------------------*/
#define TAA
#define TAA_BLEND 0.10           // [0.05 0.07 0.10 0.15 0.20]
#define TAA_SHARPEN 0.35         // [0.0 0.1 0.2 0.35 0.5 0.75 1.0]
#define BLOOM
#define BLOOM_STRENGTH 0.06      // [0.0 0.02 0.04 0.06 0.08 0.10 0.15 0.20]
#define AUTO_EXPOSURE
#define EXPOSURE_BIAS 0.0        // [-2.0 -1.5 -1.0 -0.5 0.0 0.5 1.0 1.5 2.0]
#define EXPOSURE_SPEED 1.5       // [0.25 0.5 1.0 1.5 2.0 3.0 5.0]
#define MANUAL_EXPOSURE 0.0      // [-4.0 -3.0 -2.0 -1.0 0.0 1.0 2.0 3.0 4.0]
//#define DEPTH_OF_FIELD
#define DOF_APERTURE 1.0         // [0.25 0.5 1.0 1.5 2.0 3.0 4.0]
#define DOF_SAMPLES 32           // [16 24 32 48 64]
//#define MOTION_BLUR
#define MOTION_BLUR_STRENGTH 0.5 // [0.1 0.25 0.5 0.75 1.0]
#define TONEMAP 0                // [0 1 2]
#define COLOR_SATURATION 1.0     // [0.6 0.7 0.8 0.9 1.0 1.05 1.1 1.2 1.3]
#define COLOR_CONTRAST 1.0       // [0.8 0.9 0.95 1.0 1.05 1.1 1.2]
#define WHITE_BALANCE 6500       // [4500 5000 5500 6000 6500 7000 7500 8000 9000]
#define VIGNETTE 0.20            // [0.0 0.1 0.2 0.3 0.4 0.5]
#define PURKINJE_SHIFT 0.6       // [0.0 0.2 0.4 0.6 0.8 1.0]

/*---------------------------------------------------------------------------
    Vanilla engine constants (read by Iris)
---------------------------------------------------------------------------*/
const float wetnessHalflife = 300.0;
const float drynessHalflife = 120.0;
const float eyeBrightnessHalflife = 8.0;
const float centerDepthHalflife = 1.5;
const float ambientOcclusionLevel = 1.0;

/* OptiFine/Iris only expose a boolean option when an #ifdef for it is in the same file. */
#ifdef CONTACT_SHADOWS
#endif
#ifdef COLORED_SHADOWS
#endif
#ifdef CLOUD_SHADOWS
#endif
#ifdef SSGI
#endif
#ifdef HANDHELD_LIGHT
#endif
#ifdef SUBSURFACE_SCATTERING
#endif
#ifdef GENERATED_NORMALS
#endif
#ifdef SPECULAR_REFLECTIONS
#endif
#ifdef RAIN_PUDDLES
#endif
#ifdef SNOW_SPARKLES
#endif
#ifdef SSR
#endif
#ifdef REFLECTED_CLOUDS
#endif
#ifdef WATER_WAVES
#endif
#ifdef WATER_CAUSTICS
#endif
#ifdef WATER_REFRACTION
#endif
#ifdef WATER_USE_BIOME_COLOR
#endif
#ifdef RAIN_RIPPLES
#endif
#ifdef VOLUMETRIC_LIGHT
#endif
#ifdef VL_NOISE
#endif
#ifdef BORDER_FOG
#endif
#ifdef VOLUMETRIC_CLOUDS
#endif
#ifdef STARS
#endif
#ifdef WAVING_PLANTS
#endif
#ifdef WAVING_LEAVES
#endif
#ifdef TAA
#endif
#ifdef BLOOM
#endif
#ifdef AUTO_EXPOSURE
#endif
#ifdef DEPTH_OF_FIELD
#endif
#ifdef MOTION_BLUR
#endif

#endif
