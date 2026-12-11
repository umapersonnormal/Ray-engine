/*
    REALITY ENGINE SHADERS - physically based atmosphere

    Single-scattering Rayleigh + Mie (Cornette-Shanks phase) + ozone absorption, ray-marched
    through a spherical planet (Earth parameters from Bruneton 2017 / Hillaire 2020).
    A cheap isotropic multiple-scattering term brightens twilight like the real sky.

    The full march is done once per frame in the prepare pass into a 256x128 "sky-view" LUT
    (Hillaire 2020 parameterisation: azimuth relative to the sun, non-linear elevation).
    Because the Minecraft moon is always opposite the sun, the same LUT holds moonlit scattering.

    Units: kilometres for the planet, radiance relative to SUN_ILLUMINANCE.
*/
#ifndef ATMOSPHERE_GLSL
#define ATMOSPHERE_GLSL

const float PLANET_RADIUS = 6360.0;
const float ATMOSPHERE_RADIUS = 6460.0;
const vec3  RAYLEIGH_SCATTERING = vec3(5.802, 13.558, 33.100) * 1e-3;
const float RAYLEIGH_HEIGHT = 8.0;
const float MIE_SCATTERING = 3.996e-3;
const float MIE_EXTINCTION = 4.440e-3;
const float MIE_HEIGHT = 1.2;
const float MIE_G = 0.78;
const vec3  OZONE_ABSORPTION = vec3(0.650, 1.881, 0.085) * 1e-3;
const vec3  SUN_COLOR = vec3(1.0, 0.973, 0.938);   // solar spectrum in linear sRGB (~5800K)
const vec3  MOON_COLOR = vec3(0.72, 0.84, 1.10);   // moonlight as perceived in scotopic vision

float phaseRayleigh(float mu) { return 0.0596831 * (1.0 + mu * mu); }
float phaseHG(float mu, float g) {
    float g2 = g * g;
    return 0.0795775 * (1.0 - g2) / pow(max(1.0 + g2 - 2.0 * g * mu, 1e-4), 1.5);
}
float phaseCornetteShanks(float mu, float g) {
    float g2 = g * g;
    return 0.119366 * (1.0 - g2) * (1.0 + mu * mu) / ((2.0 + g2) * pow(max(1.0 + g2 - 2.0 * g * mu, 1e-4), 1.5));
}

// Ray / sphere (centred at origin). Returns (tNear, tFar); tFar < 0 means no hit.
vec2 raySphere(vec3 ro, vec3 rd, float radius) {
    float b = dot(ro, rd);
    float c = dot(ro, ro) - radius * radius;
    float h = b * b - c;
    if (h < 0.0) return vec2(-1.0);
    h = sqrt(h);
    return vec2(-b - h, -b + h);
}

// Densities (rayleigh, mie, ozone) at altitude h (km)
vec3 atmosphereDensity(float h) {
    return vec3(exp(-h / RAYLEIGH_HEIGHT), exp(-h / MIE_HEIGHT), max(0.0, 1.0 - abs(h - 25.0) / 15.0));
}
vec3 atmosphereExtinction(vec3 d) {
    return RAYLEIGH_SCATTERING * d.x + MIE_EXTINCTION * d.y + OZONE_ABSORPTION * d.z;
}

// Transmittance from point p (km, planet-centred) towards the light, by a short ray march.
vec3 atmosphereTransmittance(vec3 p, vec3 dir, int steps) {
    if (raySphere(p, dir, PLANET_RADIUS).y > 0.0) {
        // Smooth Earth-shadow terminator instead of a hard cut: fade over ~0.6 degrees.
        float horizonCos = -sqrt(max(0.0, 1.0 - sqr(PLANET_RADIUS / length(p))));
        float mu = dot(normalize(p), dir);
        if (mu < horizonCos - 0.01) return vec3(0.0);
    }
    float tMax = raySphere(p, dir, ATMOSPHERE_RADIUS).y;
    float dt = tMax / float(steps);
    vec3 od = vec3(0.0);
    for (int i = 0; i < steps; i++) {
        vec3 s = p + dir * (dt * (float(i) + 0.5));
        od += atmosphereDensity(length(s) - PLANET_RADIUS) * dt;
    }
    return exp(-atmosphereExtinction(od));
}

/*
    Ray-march the atmosphere along rd starting at ro. lightDirA / lightDirB are two light
    sources (sun and moon) with their illuminance. Returns in-scattered radiance.
*/
vec3 atmosphereScatter(vec3 ro, vec3 rd, vec3 lightDirA, vec3 illumA, vec3 lightDirB, vec3 illumB,
                       int steps, int lightSteps, out vec3 transmittance) {
    transmittance = vec3(1.0);
    vec2 tAtmo = raySphere(ro, rd, ATMOSPHERE_RADIUS);
    if (tAtmo.y < 0.0) return vec3(0.0);
    float tStart = max(tAtmo.x, 0.0);
    float tEnd = tAtmo.y;
    vec2 tGround = raySphere(ro, rd, PLANET_RADIUS);
    bool hitsGround = tGround.x > 0.0;
    if (hitsGround) tEnd = tGround.x;

    float muA = dot(rd, lightDirA), muB = dot(rd, lightDirB);
    float phRA = phaseRayleigh(muA), phMA = phaseCornetteShanks(muA, MIE_G);
    float phRB = phaseRayleigh(muB), phMB = phaseCornetteShanks(muB, MIE_G);

    vec3 radiance = vec3(0.0);
    float tPrev = tStart;
    for (int i = 0; i < steps; i++) {
        // Quadratic step distribution: more samples near the viewer where density is highest.
        float x = (float(i) + 0.5) / float(steps);
        float xn = (float(i) + 1.0) / float(steps);
        float t = mix(tStart, tEnd, x * x);
        float tn = mix(tStart, tEnd, xn * xn);
        float dt = tn - tPrev;
        tPrev = tn;

        vec3 p = ro + rd * t;
        float h = length(p) - PLANET_RADIUS;
        vec3 dens = atmosphereDensity(h);
        vec3 ext = atmosphereExtinction(dens);
        vec3 stepT = exp(-ext * dt);

        vec3 rayS = RAYLEIGH_SCATTERING * dens.x;
        float mieS = MIE_SCATTERING * dens.y;

        vec3 tA = atmosphereTransmittance(p, lightDirA, lightSteps);
        vec3 tB = atmosphereTransmittance(p, lightDirB, lightSteps);
        vec3 single = illumA * tA * (rayS * phRA + mieS * phMA)
                    + illumB * tB * (rayS * phRB + mieS * phMB);
        // Isotropic multiple-scattering approximation (energy of second+ orders).
        vec3 multi = (rayS + mieS * 0.25) * (illumA * tA + illumB * tB) * 0.0796 * 0.9;
        vec3 S = single + multi;

        // Energy-conserving integration over the step (Hillaire 2015)
        radiance += transmittance * (S - S * stepT) / max(ext, 1e-7);
        transmittance *= stepT;
    }
    if (hitsGround) {
        // Lambertian ground (albedo 0.3) lit by the transmitted light; seen through the air column.
        vec3 pg = ro + rd * tEnd;
        vec3 ng = normalize(pg);
        vec3 ground = illumA * atmosphereTransmittance(pg, lightDirA, lightSteps) * max(dot(ng, lightDirA), 0.0)
                    + illumB * atmosphereTransmittance(pg, lightDirB, lightSteps) * max(dot(ng, lightDirB), 0.0);
        radiance += transmittance * ground * 0.3 * RCP_PI;
    }
    return radiance;
}

// Camera position in planet space (km). Minecraft sea level is y = 63.
vec3 atmosphereOrigin() {
    return vec3(0.0, PLANET_RADIUS + 0.35 + max(eyeAltitude - 63.0, 0.0) * 0.001, 0.0);
}

/*---------------------------------------------------------------------------
    Sky-view LUT mapping
---------------------------------------------------------------------------*/
vec2 skyViewUV(vec3 dir, vec3 sunDir) {
    float elevation = asin(clamp(dir.y, -1.0, 1.0));
    vec2 dh = dir.xz;
    vec2 sh = sunDir.xz;
    float az = 0.0;
    if (dot(dh, dh) > 1e-8 && dot(sh, sh) > 1e-8) {
        az = acos(clamp(dot(normalize(dh), normalize(sh)), -1.0, 1.0));
    }
    float v = 0.5 + 0.5 * sign(elevation) * sqrt(abs(elevation) / HALF_PI);
    return vec2(az / PI, v);
}
vec3 skyViewDir(vec2 uv, vec3 sunDir) {
    float vv = uv.y * 2.0 - 1.0;
    float elevation = sign(vv) * vv * vv * HALF_PI;
    float sunAz = atan(sunDir.z, sunDir.x);
    float az = uv.x * PI + sunAz;
    float ce = cos(elevation);
    return vec3(ce * cos(az), sin(elevation), ce * sin(az));
}

#endif
