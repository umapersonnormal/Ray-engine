/*
    REALITY ENGINE SHADERS - shadow mapping

    - Radial distortion of the shadow map (more texels near the player).
    - PCSS (Fernando 2005): blocker search -> penumbra width proportional to the
      receiver/blocker distance -> Poisson-disk PCF with that radius. This produces the
      "progressive penumbra": contact-hard, distance-soft shadows.
    - Coloured shadows through stained glass (shadowtex0 vs shadowtex1 + shadowcolor0).
    - Water column depth along the light from the shadow map, used for underwater
      absorption and caustics.

    Requires: common.glsl and the samplers shadowtex0, shadowtex1, shadowcolor0.
*/
#ifndef SHADOWS_GLSL
#define SHADOWS_GLSL

#define SHADOW_Z_SCALE 0.2

float shadowDistortFactor(vec2 clipXY) {
    return length(clipXY) * SHADOW_DISTORTION + (1.0 - SHADOW_DISTORTION);
}
vec3 distortShadowClip(vec3 c) {
    return vec3(c.xy / shadowDistortFactor(c.xy), c.z * SHADOW_Z_SCALE);
}
// Undistorted shadow clip space of a player-space position (orthographic: w = 1).
vec3 playerToShadowClip(vec3 playerPos) {
    vec4 p = shadowProjection * (shadowModelView * vec4(playerPos, 1.0));
    return p.xyz;
}
// Converts a difference of stored shadow depths ([0,1] after distortion) to blocks.
float shadowDepthToBlocks(float d01) {
    return d01 * 2.0 / (SHADOW_Z_SCALE * abs(shadowProjection[2][2]));
}

#ifdef SHADOW_SAMPLERS_AVAILABLE

// 32-point Poisson disk (unit radius)
const vec2 poissonDisk[32] = vec2[](
    vec2(-0.613392, 0.617481), vec2(0.170019, -0.040254), vec2(-0.299417, 0.791925), vec2(0.645680, 0.493210),
    vec2(-0.651784, 0.717887), vec2(0.421003, 0.027070), vec2(-0.817194, -0.271096), vec2(-0.705374, -0.668203),
    vec2(0.977050, -0.108615), vec2(0.063326, 0.142369), vec2(0.203528, 0.214331), vec2(-0.667531, 0.326090),
    vec2(-0.098422, -0.295755), vec2(-0.885922, 0.215369), vec2(0.566637, 0.605213), vec2(0.039766, -0.396100),
    vec2(0.751946, 0.453352), vec2(0.078707, -0.715323), vec2(-0.075838, -0.529344), vec2(0.724479, -0.580798),
    vec2(0.222999, -0.215125), vec2(-0.467574, -0.405438), vec2(-0.248268, -0.814753), vec2(0.354411, -0.887570),
    vec2(0.175817, 0.382366), vec2(0.487472, -0.063082), vec2(-0.084078, 0.898312), vec2(0.488876, -0.783441),
    vec2(0.470016, 0.217933), vec2(-0.696890, -0.549791), vec2(-0.149693, 0.605762), vec2(0.034211, 0.979980)
);

vec2 rotateDisk(vec2 v, vec2 cs) { return vec2(v.x * cs.x - v.y * cs.y, v.x * cs.y + v.y * cs.x); }

struct ShadowResult {
    vec3 color;        // visibility * translucent tint
    float blockerDist; // distance (blocks) between receiver and average blocker, -1 if none
    float waterDepth;  // water column along the light above the receiver (blocks), 0 if none
    float inside;      // 1 inside the shadow map, fades to 0 at its border
};

/*
    playerPos: camera-relative position of the receiver.
    geoNormal: world geometric normal (for normal-offset bias).
    dither: per-pixel noise in [0,1) for disk rotation.
*/
ShadowResult computeShadow(vec3 playerPos, vec3 geoNormal, vec3 lightDir, float dither, bool isPlant) {
    ShadowResult res;
    res.color = vec3(1.0);
    res.blockerDist = -1.0;
    res.waterDepth = 0.0;

    vec3 clip0 = playerToShadowClip(playerPos);
    float distortF = shadowDistortFactor(clip0.xy);
    // Normal offset bias, scaled with the local texel size of the distorted map.
    float texelWorld = 2.0 * shadowDistance / float(shadowMapResolution) * distortF;
    float NdotL = dot(geoNormal, lightDir);
    vec3 biasDir = isPlant ? lightDir : geoNormal * (NdotL >= 0.0 ? 1.0 : -1.0);
    vec3 biasedPos = playerPos + biasDir * texelWorld * (0.6 + 1.2 * (1.0 - abs(NdotL)));
    vec3 clip = playerToShadowClip(biasedPos);

    float edge = maxOf(vec3(abs(clip.xy), 0.0));
    res.inside = smoothstep(1.0, 0.9, edge);
    if (edge >= 1.0 || abs(clip.z * SHADOW_Z_SCALE) >= 1.0) { res.inside = 0.0; return res; }

    vec3 center = distortShadowClip(clip) * 0.5 + 0.5;
    float receiver = center.z - 0.00002;

    float angle = dither * TAU;
    vec2 cs = vec2(cos(angle), sin(angle));
    float worldToClip = shadowProjection[0][0];

    // Minimum filter (≈1.5 texels) so that hard shadows are still anti-aliased
    float minRadius = 1.5 * texelWorld * worldToClip;
    float radius = minRadius;

#if SHADOW_FILTER == 2
    // --- PCSS blocker search ---
    float searchRadius = (0.25 + 1.6 * SHADOW_SOFTNESS) * worldToClip;
    float blockerSum = 0.0;
    float blockerCount = 0.0;
    for (int i = 0; i < 8; i++) {
        vec2 off = rotateDisk(poissonDisk[i * 4], cs) * searchRadius;
        vec3 s = distortShadowClip(vec3(clip.xy + off, clip.z)) * 0.5 + 0.5;
        float d = textureLod(shadowtex1, s.xy, 0.0).r;
        if (d < receiver) { blockerSum += d; blockerCount += 1.0; }
    }
    if (blockerCount < 0.5) {
        // nothing in range: fully lit by opaque casters (translucent tint handled below)
        radius = -1.0;
    } else {
        float avgBlocker = blockerSum / blockerCount;
        float dist = shadowDepthToBlocks(receiver - avgBlocker);
        res.blockerDist = dist;
        // tan(angular diameter) of an "atmospheric" sun (larger than the true 0.53 deg disc)
        float penumbra = dist * 0.035 * SHADOW_SOFTNESS;
        radius = max(minRadius, min(penumbra * worldToClip, searchRadius));
    }
#else
    #if SHADOW_FILTER == 1
    radius = minRadius * 2.0 * SHADOW_SOFTNESS;
    #else
    radius = minRadius * 0.6;
    #endif
    // Without the PCSS search, estimate the occluder distance (used for subsurface scattering
    // thickness) from the centre tap.
    float centerBlocker = textureLod(shadowtex1, center.xy, 0.0).r;
    if (centerBlocker < receiver) res.blockerDist = shadowDepthToBlocks(receiver - centerBlocker);
#endif

    float vis = 1.0;
    if (radius > 0.0) {
        vis = 0.0;
        for (int i = 0; i < SHADOW_SAMPLES; i++) {
            vec2 off = rotateDisk(poissonDisk[(i * 32) / SHADOW_SAMPLES], cs) * radius;
            vec3 s = distortShadowClip(vec3(clip.xy + off, clip.z)) * 0.5 + 0.5;
            vis += step(receiver, textureLod(shadowtex1, s.xy, 0.0).r);
        }
        vis /= float(SHADOW_SAMPLES);
    }
    res.color = vec3(vis);

#ifdef COLORED_SHADOWS
    // Translucent casters: present in shadowtex0 but not in shadowtex1
    float dAll = textureLod(shadowtex0, center.xy, 0.0).r;
    if (dAll < receiver && vis > 0.0) {
        vec4 tint = textureLod(shadowcolor0, center.xy, 0.0);
        if (tint.a > 0.97) {
            // water surface: store the column depth, absorption is applied by the caller
            res.waterDepth = shadowDepthToBlocks(receiver - dAll);
        } else {
            vec3 glass = srgbToLinear(tint.rgb);
            res.color *= mix(vec3(1.0), glass, saturate(tint.a * 1.6));
        }
    }
#endif
    return res;
}

// Single-tap visibility, used by the volumetric ray-march (returns tinted visibility).
vec3 shadowVisibilityFast(vec3 shadowClip) {
    if (maxOf(vec3(abs(shadowClip.xy), 0.0)) >= 1.0) return vec3(-1.0);
    vec3 s = distortShadowClip(shadowClip) * 0.5 + 0.5;
    float opaque = step(s.z, textureLod(shadowtex1, s.xy, 0.0).r);
    if (opaque < 0.5) return vec3(0.0);
#ifdef COLORED_SHADOWS
    float dAll = textureLod(shadowtex0, s.xy, 0.0).r;
    if (dAll < s.z) {
        vec4 tint = textureLod(shadowcolor0, s.xy, 0.0);
        if (tint.a <= 0.97) return mix(vec3(1.0), srgbToLinear(tint.rgb), saturate(tint.a * 1.6));
    }
#endif
    return vec3(1.0);
}

#endif // SHADOW_SAMPLERS_AVAILABLE
#endif
