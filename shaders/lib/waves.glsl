/*
    REALITY ENGINE SHADERS - procedural water surface

    Height field = sum of directional waves whose angular frequency follows the deep-water
    dispersion relation w = sqrt(g k) (1 block = 1 m, g = 9.81). Each wave uses a sharpened
    profile exp(sin(x) - 1) (narrow crests, wide troughs) and the domain is slightly dragged by
    the previous octaves so the pattern does not look like a sum of sines.
    Gradients are analytic; octaves whose wavelength is below the pixel footprint fade out
    (filtering instead of aliasing / shimmering).

    Caustics: the refraction map x -> x + c*D*grad(h) (light bent by the surface slope, D = water
    column depth) compresses/expands area; intensity is 1/|det J| (Jacobian of that map).

    Requires: common.glsl
*/
#ifndef WAVES_GLSL
#define WAVES_GLSL

float waterTime() { return frameTimeCounter * WATER_WAVE_SPEED; }

// Returns (height, dh/dx, dh/dz) at world-space xz.
vec3 waterWaves(vec2 p, float t, int octaves, float footprint) {
    float h = 0.0;
    vec2 grad = vec2(0.0);
    float amp = 0.055 * WATER_WAVE_HEIGHT * (1.0 + rainStrength * 0.6);
    float wavelength = 9.0;
    float angle = 0.6;
    for (int i = 0; i < octaves; i++) {
        vec2 d = vec2(cos(angle), sin(angle));
        float k = TAU / wavelength;
        float w = sqrt(9.81 * k);
        float x = dot(d, p) * k - w * t + float(i) * 1.7;
        float e = exp(sin(x) - 1.0);
        // footprint filtering: waves shorter than ~3 pixels are faded out
        float lod = saturate(wavelength / max(footprint * 6.0, 1e-4) - 0.5);
        float a = amp * lod;
        vec2 dh = a * e * cos(x) * k * d;
        h += a * e;
        grad += dh;
        p -= dh * 0.18 * wavelength; // wave drag (domain warp)
        angle += 2.39996 + 0.3 * float(i & 1);
        wavelength *= 0.73;
        amp *= 0.70;
    }
    return vec3(h, grad);
}

// Rain ripples: expanding damped rings in random cells. Returns gradient (d/dx, d/dz).
vec2 rainRipples(vec2 p, float t) {
    vec2 grad = vec2(0.0);
    p *= 1.6;
    vec2 cell = floor(p);
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            ivec2 c = ivec2(cell) + ivec2(x, y);
            vec3 h = hash33i(ivec3(c, 91));
            vec2 center = vec2(c) + h.xy;
            float age = fract(t * 0.85 + h.z);
            vec2 dv = p - center;
            float r = length(dv);
            float R = age * 0.9;
            float s = r - R;
            float env = (1.0 - age) * (1.0 - age) * exp(-s * s * 60.0);
            // d/dr of env*cos(s*f): dominated by the oscillation
            float dhdr = -env * sin(s * 38.0) * 38.0 * 0.004;
            grad += dhdr * dv / max(r, 1e-3);
        }
    }
    return grad * 1.6;
}

// World-space water normal (y up) at xz.
vec3 waterNormal(vec2 xz, float footprint, float rainAmount) {
#ifdef WATER_WAVES
    vec3 w = waterWaves(xz, waterTime(), WATER_WAVE_OCTAVES, footprint);
    vec2 g = w.yz;
#else
    vec2 g = vec2(0.0);
#endif
#ifdef RAIN_RIPPLES
    if (rainAmount > 0.01) g += rainRipples(xz, frameTimeCounter) * rainAmount;
#endif
    return normalize(vec3(-g.x, 1.0, -g.y));
}

/*
    Short-wave component used for caustics: caustic networks are produced by the curvature of the
    short waves (the long swell only tilts the pattern), and their cellular look comes from many
    directions interfering. Six isotropically distributed short waves obeying the same dispersion
    relation as the surface give that network.
*/
vec2 causticWaveGradient(vec2 p, float t) {
    vec2 g = vec2(0.0);
    for (int i = 0; i < 6; i++) {
        float ang = float(i) * 1.0471976 + 0.37 * float(i * i);
        vec2 d = vec2(cos(ang), sin(ang));
        float wl = 2.0 + 1.4 * fract(float(i) * 0.618034);
        float k = TAU / wl;
        float x = dot(d, p) * k - sqrt(9.81 * k) * t + float(i) * 2.1;
        g += cos(x) * k * d * 0.018 * WATER_WAVE_HEIGHT;
    }
    return g;
}

// Caustic intensity on a surface D blocks below the water surface (along the light).
float waterCaustics(vec2 xz, float depth) {
#ifdef WATER_CAUSTICS
    float t = waterTime();
    const float e = 0.04;
    // The refraction map x -> x + c * D * grad(h) with c = -(1 - 1/n) moves light sideways in
    // proportion to the slope; the ratio of areas (1/|det J|) is the caustic intensity.
    float c = -0.25 * clamp(depth, 0.0, 6.0) * 2.0;
    vec2 g0 = causticWaveGradient(xz, t);
    vec2 gx = causticWaveGradient(xz + vec2(e, 0.0), t);
    vec2 gz = causticWaveGradient(xz + vec2(0.0, e), t);
    mat2 J = mat2(1.0, 0.0, 0.0, 1.0) + c * mat2((gx - g0) / e, (gz - g0) / e);
    float det = abs(determinant(J));
    float caustic = 1.0 / max(det, 0.12);
    // keep the mean energy ~1 and the peaks bounded
    return clamp(mix(1.0, caustic, saturate(depth * 0.8)), 0.2, 5.0);
#else
    return 1.0;
#endif
}

#endif
