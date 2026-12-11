/*
    REALITY ENGINE SHADERS - procedural wind for vegetation (vertex animation)

    A travelling gust field (low-frequency noise advected along the wind direction) drives a
    bending motion; a faster per-position flutter is added for leaves. Base vertices of plants
    stay anchored (weight 0), so geometry never detaches from the ground.
    Wind intensifies with rain and thunder. Same function is used by the shadow pass so shadows
    move with the plants.
*/
#ifndef WIND_GLSL
#define WIND_GLSL

vec3 windOffset(vec3 worldPos, float weight, bool leaves) {
    float t = frameTimeCounter * WIND_SPEED;
    float strength = WIND_STRENGTH * (1.0 + rainStrength * 1.0 + thunderStrength * 1.0);
    vec2 windDir = normalize(vec2(1.0, 0.45));

    // Gusts: noise advected with the wind, in [0,1]
    vec2 gp = worldPos.xz * 0.035 - windDir * t * 0.9;
    float gust = valueNoise2(gp) * 0.7 + valueNoise2(gp * 2.3 + 17.0) * 0.3;
    gust = gust * gust;

    // Bending sway around the gust-driven offset
    float phase = dot(worldPos.xz, vec2(0.37, 0.21));
    float sway = sin(t * 1.9 + phase) * 0.55 + sin(t * 3.3 + phase * 1.7) * 0.25;

    vec3 offset;
    if (leaves) {
        // leaves: small multi-axis flutter
        float f = sin(t * 4.2 + worldPos.x * 1.3 + worldPos.y * 0.9) * sin(t * 2.9 + worldPos.z * 1.1);
        offset = vec3(windDir.x, 0.0, windDir.y) * (gust * 0.06 + sway * 0.025)
               + vec3(f * 0.018, sin(t * 3.7 + worldPos.x + worldPos.z) * 0.012, f * 0.014);
    } else {
        offset = vec3(windDir.x, 0.0, windDir.y) * (gust * 0.20 + sway * 0.07);
        offset.xz += vec2(sin(t * 5.1 + phase * 3.0), cos(t * 4.3 + phase * 2.0)) * 0.012;
        offset.y = -length(offset.xz) * 0.35; // keep stem length roughly constant
    }
    return offset * strength * weight;
}

#endif
