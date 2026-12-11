/*
    REALITY ENGINE SHADERS - rain wetness and puddles

    Surfaces exposed to the sky (sky light ~15) get wet while it rains (uniform "wetness" ramps up
    and dries slowly). Porous materials darken (water fills the pores, Lekner & Dorf 1988),
    every material gets smoother, and up-facing surfaces form puddles from a world-space noise
    mask: in a puddle the surface becomes a water film (F0 0.02, roughness ~0) with rain ripples.
    Deterministic, so deferred2 and composite1 see the same surface.

    Requires: common.glsl, materials.glsl, waves.glsl
*/
#ifndef WETNESS_GLSL
#define WETNESS_GLSL

float puddleMask(vec3 worldPos, vec3 geoN, float skyLm) {
#if defined RAIN_PUDDLES && !defined NETHER && !defined END
    float wet = wetness * (1.0 - snowBiome);
    if (wet < 0.001) return 0.0;
    float exposure = smoothstep(0.87, 0.97, skyLm);
    float up = smoothstep(0.7, 0.98, geoN.y);
    float n = fbm2(worldPos.xz * 0.16, 3);
    float threshold = 1.0 - PUDDLE_AMOUNT * 0.75 * wet;
    return smoothstep(threshold, threshold + 0.08, n) * exposure * up;
#else
    return 0.0;
#endif
}

float surfaceWetness(float skyLm) {
#if !defined NETHER && !defined END
    return wetness * (1.0 - snowBiome) * smoothstep(0.87, 0.97, skyLm);
#else
    return 0.0;
#endif
}

void applyWetness(inout Material m, inout vec3 albedo, inout vec3 N, vec3 geoN, vec3 worldPos, float skyLm, int id) {
    if (isPlantId(id) || id == MAT_HAND || id == MAT_LAVA) return;
    float wet = surfaceWetness(skyLm);
    if (wet < 0.001) return;
    float puddle = puddleMask(worldPos, geoN, skyLm);

    // darken porous materials (pores filled with water)
    albedo *= mix(1.0, mix(1.0, 0.55, m.porosity), wet);
    // a thin film of water smooths every surface
    m.roughness = mix(m.roughness, m.roughness * 0.45, wet);
    m.f0 = mix(m.f0, max(m.f0, vec3(0.02)), wet);

    if (puddle > 0.0) {
        m.roughness = mix(m.roughness, 0.03, puddle);
        m.f0 = mix(m.f0, vec3(0.02), puddle * (1.0 - m.metalness));
        albedo *= mix(1.0, 0.45, puddle); // standing water hides the diffuse ground
        vec3 puddleN = vec3(0.0, 1.0, 0.0);
    #ifdef RAIN_RIPPLES
        if (rainStrength > 0.01) {
            vec2 g = rainRipples(worldPos.xz, frameTimeCounter) * rainStrength;
            puddleN = normalize(vec3(-g.x, 1.0, -g.y));
        }
    #endif
        N = normalize(mix(N, puddleN, puddle));
    }
}

#endif
