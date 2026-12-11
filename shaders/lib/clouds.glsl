/*
    REALITY ENGINE SHADERS - volumetric cumulus cloud layer

    A slab between CLOUD_ALTITUDE and CLOUD_ALTITUDE + CLOUD_THICKNESS (world Y) is ray-marched.
    Density = weather coverage (2D fbm) shaped by a cumulus height profile and eroded by 3D
    value-noise fbm. Lighting: Beer-Lambert light march towards the sun/moon, dual-lobe
    Henyey-Greenstein phase, multi-octave multiple-scattering approximation (Wrenninge 2013),
    "powder" darkening and a height-graded sky ambient term.

    Requires: common.glsl, atmosphere.glsl
*/
#ifndef CLOUDS_GLSL
#define CLOUDS_GLSL

#define CLOUD_BOTTOM CLOUD_ALTITUDE
#define CLOUD_TOP (CLOUD_ALTITUDE + CLOUD_THICKNESS)

vec2 cloudWind() { return vec2(1.0, 0.35) * frameTimeCounter * 4.0 * CLOUD_SPEED; }

float cloudCoverageAmount() {
    return saturate(CLOUD_COVERAGE + rainStrength * 0.45 + thunderStrength * 0.15);
}

// Low-frequency weather map: where clouds can exist (0..1).
float cloudCoverage(vec2 xz) {
    vec2 p = (xz + cloudWind()) * 0.0011;
    float n = fbm2(p, 3) * 1.3 - 0.15;
    float cov = cloudCoverageAmount();
    return smoothstep(1.0 - cov - 0.05, 1.0 - cov + 0.30, n);
}

/*
    Cumulus shape: the local coverage sets how tall the cloud grows (towering cores, thin edges),
    the base is flat (condensation level) and the top is rounded. 3D noise then erodes the
    silhouette, more strongly near the base, giving cauliflower tops and wispy bottoms.
*/
float cloudDensity(vec3 worldPos, bool detail) {
    float h = (worldPos.y - CLOUD_BOTTOM) / CLOUD_THICKNESS;
    if (h <= 0.0 || h >= 1.0) return 0.0;
    float cov = cloudCoverage(worldPos.xz);
    if (cov <= 0.001) return 0.0;
    float shape = saturate((cov * 1.1 - h) * 3.5) * smoothstep(0.0, 0.07, h);
    if (shape <= 0.0) return 0.0;
    float d = shape;
    if (detail) {
        vec3 wind3 = vec3(cloudWind().x, 0.0, cloudWind().y);
        vec3 q = (worldPos + wind3 * 1.3) * 0.012;
        float n = valueNoise3(q) * 0.55 + valueNoise3(q * 2.6 + 3.1) * 0.30 + valueNoise3(q * 6.3 + 7.7) * 0.15;
        d = saturate(shape - (1.0 - n) * mix(0.55, 0.30, h));
    }
    return d * (1.5 + rainStrength * 1.5);
}

// Optical depth towards the light through the slab (exponentially growing steps).
float cloudLightOpticalDepth(vec3 p, vec3 lightDir, float dither) {
    float od = 0.0;
    float stepLen = CLOUD_THICKNESS * 0.04;
    float t = 0.0;
    for (int i = 0; i < CLOUD_LIGHT_STEPS; i++) {
        float s = stepLen * (i == 0 ? dither + 0.5 : 1.0);
        t += s;
        od += cloudDensity(p + lightDir * t, i == 0) * s;
        stepLen *= 1.6;
    }
    return od;
}

/*
    Ray-march the cloud slab. Returns rgb = in-scattered radiance, a = transmittance.
    maxDist limits the march (terrain occlusion); lightIllum = sun/moon irradiance at cloud height.
*/
vec4 marchClouds(vec3 camWorld, vec3 dir, float maxDist, float dither, int steps,
                 vec3 lightDir, vec3 lightIllum, vec3 ambientTop, vec3 ambientBottom) {
    if (abs(dir.y) < 1e-4) return vec4(0.0, 0.0, 0.0, 1.0);
    float tBottom = (CLOUD_BOTTOM - camWorld.y) / dir.y;
    float tTop = (CLOUD_TOP - camWorld.y) / dir.y;
    float tEnter = max(min(tBottom, tTop), 0.0);
    float tExit = max(tBottom, tTop);
    tExit = min(tExit, maxDist);
    tExit = min(tExit, tEnter + CLOUD_THICKNESS * 6.0); // limit grazing paths
    if (tExit <= tEnter || tEnter > 40000.0) return vec4(0.0, 0.0, 0.0, 1.0);

    float stepLen = (tExit - tEnter) / float(steps);
    float mu = dot(dir, lightDir);
    const float sigma = 0.045; // extinction per block at density 1

    vec3 scattering = vec3(0.0);
    float transmittance = 1.0;
    for (int i = 0; i < steps; i++) {
        float t = tEnter + stepLen * (float(i) + dither);
        vec3 p = camWorld + dir * t;
        float dens = cloudDensity(p, true);
        if (dens < 1e-4) continue;
        float h = saturate((p.y - CLOUD_BOTTOM) / CLOUD_THICKNESS);
        float od = cloudLightOpticalDepth(p, lightDir, dither);

        // Multiple scattering: sum of octaves with reduced extinction / eccentricity
        // (Wrenninge 2013). Real cumulus have optical depths of 10-30, so the light that makes
        // their sunlit sides white is almost entirely multiply scattered.
        vec3 direct = vec3(0.0);
        float a = 1.0, b = 1.0, c = 1.0;
        // Effective extinction along the light path is reduced (forward-peaked scattering keeps
        // most photons travelling towards the eye: "transport" extinction, ~ (1 - g) * sigma).
        const float sigmaLight = sigma * 0.35;
        for (int o = 0; o < 4; o++) {
            float ph = mix(phaseHG(mu, -0.25 * c), phaseHG(mu, 0.80 * c), 0.7);
            direct += b * exp(-od * sigmaLight * a) * ph * lightIllum;
            a *= 0.25; b *= 0.65; c *= 0.5;
        }
        // Diffusion term: deeply scattered light leaving the cloud isotropically
        direct += lightIllum * 0.0796 * 0.8 * exp(-od * sigmaLight * 0.08);
        float powder = 1.0 - exp(-dens * sigma * 30.0); // dark edges facing the light
        direct *= mix(0.6, 1.0, powder);
        vec3 ambient = mix(ambientBottom, ambientTop, h) * (0.35 + 0.65 * h);

        float sigmaT = dens * sigma;
        float stepT = exp(-sigmaT * stepLen);
        vec3 S = (direct + ambient) * sigmaT;
        scattering += transmittance * (S - S * stepT) / max(sigmaT, 1e-6);
        transmittance *= stepT;
        if (transmittance < 0.01) break;
    }
    // Aerial perspective: distant clouds fade into the sky haze.
    float fade = exp(-tEnter * 0.00006);
    return vec4(scattering * fade, mix(1.0, transmittance, fade));
}

// Cheap cloud shadow: coverage-based density sampled along the light at mid-layer height.
float cloudShadow(vec3 worldPos, vec3 lightDir) {
#if defined CLOUD_SHADOWS && defined VOLUMETRIC_CLOUDS
    if (lightDir.y < 0.02) return 1.0;
    float t = (CLOUD_BOTTOM + CLOUD_THICKNESS * 0.4 - worldPos.y) / lightDir.y;
    if (t < 0.0) return 1.0;
    vec3 p = worldPos + lightDir * t;
    float d = cloudDensity(p, false);
    return mix(1.0, exp(-d * 0.045 * CLOUD_THICKNESS * 0.35), 0.9);
#else
    return 1.0;
#endif
}

#endif
