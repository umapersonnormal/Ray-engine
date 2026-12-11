/*
    REALITY ENGINE SHADERS - sky lookups, sun disk, moon and stars.
    Requires: common.glsl, atmosphere.glsl, buffers.glsl and "uniform sampler2D colortex13;"
*/
#ifndef SKY_GLSL
#define SKY_GLSL

#define SUN_ANGULAR_RADIUS (0.0120 * SUN_SIZE)
#define MOON_ANGULAR_RADIUS (0.0300 * MOON_SIZE)

vec3 sunIrradiance()  { return texelFetch(colortex13, ivec2(SKY_TEXEL_SUN, SKY_DATA_ROW), 0).rgb; }
vec3 moonIrradiance() { return texelFetch(colortex13, ivec2(SKY_TEXEL_MOON, SKY_DATA_ROW), 0).rgb; }
vec3 skyAmbient()     { return texelFetch(colortex13, ivec2(SKY_TEXEL_AMBIENT, SKY_DATA_ROW), 0).rgb; }
vec3 horizonRadiance(){ return texelFetch(colortex13, ivec2(SKY_TEXEL_HORIZON, SKY_DATA_ROW), 0).rgb; }
// Irradiance of whichever body casts the shadows (the other is below the horizon).
vec3 directIrradiance() { return sunIrradiance() + moonIrradiance(); }

// Sky radiance in a world-space direction (no sun disk), from the prepare-pass LUT.
vec3 skyRadiance(vec3 dir) {
#if defined NETHER
    return srgbToLinear(fogColor) * 0.6;
#elif defined END
    return vec3(0.010, 0.006, 0.016) + vec3(0.02, 0.01, 0.03) * saturate(dir.y);
#else
    // Below the horizon the (infinite) world continues: use the horizon radiance there
    dir = normalize(vec3(dir.x, max(dir.y, 0.004), dir.z));
    vec2 uv = skyViewUV(dir, sunDirWorld());
    // clamp to texel centres to avoid bleeding outside the LUT region
    vec2 px = clamp(uv * vec2(SKY_LUT_W, SKY_LUT_H), vec2(0.5), vec2(SKY_LUT_W, SKY_LUT_H) - 0.5);
    return texture(colortex13, px / vec2(viewWidth, viewHeight)).rgb;
#endif
}

// Orthonormal basis around a direction
mat3 basisFromDir(vec3 n) {
    vec3 up = abs(n.y) < 0.999 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
    vec3 t = normalize(cross(up, n));
    vec3 b = cross(n, t);
    return mat3(t, b, n);
}

// Sun disk with limb darkening (Neckel & Labs polynomial, simplified).
vec3 sunDisk(vec3 dir, vec3 sunDir) {
    float cosR = cos(SUN_ANGULAR_RADIUS);
    float mu = dot(dir, sunDir);
    if (mu < cosR - 0.00005) return vec3(0.0);
    float r = saturate(acos(clamp(mu, -1.0, 1.0)) / SUN_ANGULAR_RADIUS);
    float limb = 1.0 - 0.6 * (1.0 - sqrt(max(0.0, 1.0 - r * r)));
    float edge = smoothstep(1.0, 0.92, r);
    // Disk radiance = irradiance / solid angle; clamped so bloom stays well behaved.
    float solidAngle = TAU * (1.0 - cosR);
    return sunIrradiance() / solidAngle * limb * edge * 0.25;
}

// Procedural moon: lit sphere with phase from moonPhase (0 = full ... 4 = new) and maria.
vec3 moonDisk(vec3 dir, vec3 moonDir) {
    float mu = dot(dir, moonDir);
    float cosR = cos(MOON_ANGULAR_RADIUS);
    if (mu < cosR - 0.0002) return vec3(0.0);
    mat3 tbn = basisFromDir(moonDir);
    vec2 p = vec2(dot(dir, tbn[0]), dot(dir, tbn[1])) / sin(MOON_ANGULAR_RADIUS);
    float r2 = dot(p, p);
    if (r2 > 1.0) return vec3(0.0);
    vec3 n = vec3(p, sqrt(1.0 - r2)); // sphere normal, z towards viewer
    float phaseAngle = float(moonPhase) * (TAU / 8.0);
    vec3 l = vec3(sin(phaseAngle), 0.0, cos(phaseAngle)); // light direction in moon space
    float lit = smoothstep(-0.02, 0.06, dot(n, l));
    float maria = 0.65 + 0.35 * fbm2(p * 3.0 + 11.0, 4);
    float craters = smoothstep(0.35, 0.0, valueNoise2(p * 9.0)) * 0.15;
    float albedo = maria - craters;
    vec3 earthshine = vec3(0.004);
    return MOON_COLOR * (albedo * lit * 0.55 + earthshine) * smoothstep(1.0, 0.97, r2) * MOON_ILLUMINANCE * 40.0;
}

// Star field rotating with the celestial sphere.
vec3 stars(vec3 dir) {
#ifdef STARS
    float rot = sunAngle * TAU;
    float tilt = radians(sunPathRotation);
    vec3 axis = normalize(vec3(0.0, sin(tilt), cos(tilt)));
    // Rodrigues rotation of the direction around the celestial axis
    vec3 d = dir * cos(rot) + cross(axis, dir) * sin(rot) + axis * dot(axis, dir) * (1.0 - cos(rot));
    vec3 p = d * 220.0;
    ivec3 cell = ivec3(floor(p));
    vec3 h = hash33i(cell);
    float brightness = pow(h.x, 28.0 / STAR_AMOUNT);
    vec3 center = vec3(cell) + 0.25 + 0.5 * h;
    float dist = length(p - center);
    float star = smoothstep(0.30, 0.0, dist) * brightness;
    // Twinkle (atmospheric scintillation), stronger near the horizon
    star *= 0.75 + 0.25 * sin(frameTimeCounter * (2.0 + 6.0 * h.y) + h.z * 40.0) * (1.0 - saturate(dir.y));
    vec3 tint = blackbody(mix(3500.0, 11000.0, h.y));
    // Milky-way-like faint band of unresolved stars
    float band = exp(-sqr(dot(d, normalize(vec3(0.3, 0.2, 1.0))) * 4.5)) * fbm2(d.xy * 6.0 + d.z * 3.0, 4);
    return (star * tint * 0.08 + band * vec3(0.0010, 0.0012, 0.0018) * STAR_AMOUNT) * smoothstep(-0.05, 0.15, dir.y);
#else
    return vec3(0.0);
#endif
}

// Everything visible when looking at the sky in a direction (without clouds).
vec3 fullSky(vec3 dir, bool includeSunDisk) {
    vec3 col = skyRadiance(dir);
#if !defined NETHER && !defined END
    vec3 sd = sunDirWorld();
    float nightness = saturate(-sd.y * 6.0 + 0.3);
    col += stars(dir) * nightness * (1.0 - rainStrength);
    col += moonDisk(dir, moonDirWorld()) * (1.0 - rainStrength * 0.9);
    if (includeSunDisk) col += sunDisk(dir, sd) * (1.0 - rainStrength);
    // Natural night-sky airglow floor so night is dark-blue rather than pitch black
    col += vec3(0.0006, 0.0009, 0.0018) * MOON_ILLUMINANCE * 12.0 * saturate(dir.y + 0.2);
#elif defined END
    col += stars(dir) * 1.5;
#endif
    return col;
}

#endif
