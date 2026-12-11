/*
    REALITY ENGINE SHADERS - light source helpers shared by deferred and forward passes.

    Block light: Minecraft only provides a per-vertex light level (0..15) that decays by 1 per
    block of Manhattan distance. We convert it to an approximate distance to the emitter and
    apply an inverse-square falloff with a black-body colour, so torches have a bright,
    physically shaped hot spot instead of a flat linear glow.
*/
#ifndef LIGHTING_GLSL
#define LIGHTING_GLSL

vec3 blockLightColor() { return blackbody(float(BLOCKLIGHT_TEMPERATURE)); }

// Irradiance from block lights (relative units, multiply by colour).
float blockLightFalloff(float lmBlock) {
    float level = lmBlock * 15.0;
    float d = max(14.0 - level, 0.0) + 0.6;           // approx. distance to the emitter (blocks)
    float inverseSquare = 1.0 / (d * d);
    float fill = lmBlock * lmBlock * 0.06;           // indirect bounce of the light in the room
    float cutoff = smoothstep(0.0, 0.2, lmBlock);    // light level 0..3 fades to nothing
    return (inverseSquare * 1.8 + fill) * cutoff;
}

vec3 blockLightIrradiance(float lmBlock) {
    return blockLightColor() * blockLightFalloff(lmBlock) * BLOCKLIGHT_INTENSITY;
}

// Light carried by the player (dynamic hand light), positioned at the camera.
vec3 handLightIrradiance(float dist) {
#ifdef HANDHELD_LIGHT
    float level = float(max(heldBlockLightValue, heldBlockLightValue2));
    if (level < 0.5) return vec3(0.0);
    float range = level;
    float falloff = 1.0 / (dist * dist + 1.0) * smoothstep(range, range * 0.5, dist);
    return blockLightColor() * falloff * level / 15.0 * BLOCKLIGHT_INTENSITY * 0.5;
#else
    return vec3(0.0);
#endif
}

// Minimum ambient so unlit caves are dark but not numerically black (plus night vision).
vec3 minimumLight() {
    return vec3(MIN_LIGHT) * vec3(0.8, 0.9, 1.0) + vec3(nightVision * 0.05);
}

#endif
