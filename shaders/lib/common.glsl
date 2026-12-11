/*
    REALITY ENGINE SHADERS - common math, encoding, noise and space transforms.
    Requires: settings.glsl, uniforms.glsl
*/
#ifndef COMMON_GLSL
#define COMMON_GLSL

#define PI 3.14159265359
#define TAU 6.28318530718
#define HALF_PI 1.57079632679
#define RCP_PI 0.31830988618

float saturate(float x) { return clamp(x, 0.0, 1.0); }
vec2 saturate(vec2 x) { return clamp(x, 0.0, 1.0); }
vec3 saturate(vec3 x) { return clamp(x, 0.0, 1.0); }
vec4 saturate(vec4 x) { return clamp(x, 0.0, 1.0); }
float sqr(float x) { return x * x; }
float pow4(float x) { float x2 = x * x; return x2 * x2; }
float pow5(float x) { float x2 = x * x; return x2 * x2 * x; }
float maxOf(vec3 v) { return max(v.x, max(v.y, v.z)); }
float minOf(vec3 v) { return min(v.x, min(v.y, v.z)); }
float luminance(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }
float remap(float x, float a, float b) { return saturate((x - a) / (b - a)); }

vec3 srgbToLinear(vec3 c) {
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}
vec3 linearToSrgb(vec3 c) {
    c = max(c, 0.0);
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

/* Black-body colour approximation (Tanner Helland fit), returned in linear sRGB,
   normalised so that its luminance is 1. Used for torch light and white balance. */
vec3 blackbody(float kelvin) {
    float t = kelvin / 100.0;
    vec3 c;
    c.r = t <= 66.0 ? 1.0 : saturate(1.29293618606 * pow(t - 60.0, -0.1332047592));
    c.g = t <= 66.0 ? saturate(0.39008157876 * log(t) - 0.63184144378)
                    : saturate(1.12989086089 * pow(t - 60.0, -0.0755148492));
    c.b = t >= 66.0 ? 1.0 : (t <= 19.0 ? 0.0 : saturate(0.54320678911 * log(t - 10.0) - 1.19625408914));
    c = srgbToLinear(c);
    return c / max(luminance(c), 1e-4);
}

/*---------------------------------------------------------------------------
    Octahedral unit-vector encoding (Cigolle et al. 2014)
---------------------------------------------------------------------------*/
vec2 signNotZero(vec2 v) { return vec2(v.x >= 0.0 ? 1.0 : -1.0, v.y >= 0.0 ? 1.0 : -1.0); }
vec2 encodeNormal(vec3 n) {
    n /= (abs(n.x) + abs(n.y) + abs(n.z));
    vec2 e = n.z >= 0.0 ? n.xy : (1.0 - abs(n.yx)) * signNotZero(n.xy);
    return e * 0.5 + 0.5;
}
vec3 decodeNormal(vec2 e) {
    e = e * 2.0 - 1.0;
    vec3 n = vec3(e, 1.0 - abs(e.x) - abs(e.y));
    if (n.z < 0.0) n.xy = (1.0 - abs(n.yx)) * signNotZero(n.xy);
    return normalize(n);
}

/* Two 8-bit values in one 16-bit UNORM channel (exact). */
float pack2x8(vec2 v) {
    vec2 q = floor(saturate(v) * 255.0 + 0.5);
    return (q.x + q.y * 256.0) / 65535.0;
}
vec2 unpack2x8(float p) {
    float x = floor(p * 65535.0 + 0.5);
    float hi = floor(x / 256.0);
    return vec2(x - hi * 256.0, hi) / 255.0;
}

/*---------------------------------------------------------------------------
    Noise
---------------------------------------------------------------------------*/
// Interleaved gradient noise (Jimenez 2014), animated with a golden-ratio offset per frame.
float interleavedGradientNoise(vec2 p) {
    return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}
float temporalIGN(vec2 fragCoord) {
    return interleavedGradientNoise(fragCoord + 5.588238 * float(frameCounter % 64));
}
// R2 low-discrepancy sequence (Roberts 2018)
vec2 r2Sequence(int n) {
    return fract(vec2(float(n % 4096)) * vec2(0.7548776662, 0.5698402910) + 0.5);
}

// PCG3D integer hash (Jarzynski & Olano 2020)
uvec3 pcg3d(uvec3 v) {
    v = v * 1664525u + 1013904223u;
    v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
    v ^= v >> 16u;
    v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
    return v;
}
float hash13i(ivec3 p) { return float(pcg3d(uvec3(p)).x) * (1.0 / 4294967295.0); }
vec3 hash33i(ivec3 p) { return vec3(pcg3d(uvec3(p))) * (1.0 / 4294967295.0); }
float hash12i(ivec2 p) { return hash13i(ivec3(p, 7)); }

// Cheap integer lattice hash for value noise (multiply-xorshift, ~8 ALU ops; pcg3d is kept for
// places that need high quality random vectors such as the star field).
float latticeHash(ivec3 p) {
    uint h = (uint(p.x) * 0x8da6b343u) ^ (uint(p.y) * 0xd8163841u) ^ (uint(p.z) * 0xcb1ab31fu);
    h ^= h >> 13u;
    h *= 0x5bd1e995u;
    h ^= h >> 15u;
    return float(h) * (1.0 / 4294967295.0);
}

// Value noise with smoothstep interpolation
float latticeHash2(ivec2 p) { return latticeHash(ivec3(p, 7)); }
float valueNoise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = p - i;
    vec2 u = f * f * (3.0 - 2.0 * f);
    ivec2 ii = ivec2(i);
    float a = latticeHash2(ii);
    float b = latticeHash2(ii + ivec2(1, 0));
    float c = latticeHash2(ii + ivec2(0, 1));
    float d = latticeHash2(ii + ivec2(1, 1));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
float valueNoise3(vec3 p) {
    vec3 i = floor(p);
    vec3 f = p - i;
    vec3 u = f * f * (3.0 - 2.0 * f);
    ivec3 ii = ivec3(i);
    float a = latticeHash(ii);
    float b = latticeHash(ii + ivec3(1, 0, 0));
    float c = latticeHash(ii + ivec3(0, 1, 0));
    float d = latticeHash(ii + ivec3(1, 1, 0));
    float e = latticeHash(ii + ivec3(0, 0, 1));
    float f1 = latticeHash(ii + ivec3(1, 0, 1));
    float g = latticeHash(ii + ivec3(0, 1, 1));
    float h = latticeHash(ii + ivec3(1, 1, 1));
    return mix(mix(mix(a, b, u.x), mix(c, d, u.x), u.y),
               mix(mix(e, f1, u.x), mix(g, h, u.x), u.y), u.z);
}
float fbm2(vec2 p, int octaves) {
    float sum = 0.0, amp = 0.5, norm = 0.0;
    for (int i = 0; i < octaves; i++) {
        sum += valueNoise2(p) * amp;
        norm += amp;
        p = mat2(1.6, 1.2, -1.2, 1.6) * p;
        amp *= 0.5;
    }
    return sum / norm;
}

/*---------------------------------------------------------------------------
    Space transforms
    screen: [0,1] uv + [0,1] depth | view: camera space | player: world-aligned, camera-relative
---------------------------------------------------------------------------*/
vec3 projectAndDivide(mat4 m, vec3 p) {
    vec4 h = m * vec4(p, 1.0);
    return h.xyz / h.w;
}
vec3 screenToView(vec3 s) { return projectAndDivide(gbufferProjectionInverse, s * 2.0 - 1.0); }
vec3 viewToScreen(vec3 v) { return projectAndDivide(gbufferProjection, v) * 0.5 + 0.5; }
vec3 viewToPlayer(vec3 v) { return mat3(gbufferModelViewInverse) * v + gbufferModelViewInverse[3].xyz; }
vec3 playerToView(vec3 p) { return mat3(gbufferModelView) * p + gbufferModelView[3].xyz; }

// Positive view-space distance along -Z for a raw depth-buffer value.
float linearDepth(float depth) {
    float ndc = depth * 2.0 - 1.0;
    float z = gbufferProjectionInverse[2][2] * ndc + gbufferProjectionInverse[3][2];
    float w = gbufferProjectionInverse[2][3] * ndc + gbufferProjectionInverse[3][3];
    return -z / w;
}

// Reproject a camera-relative position into the previous frame's screen space.
vec3 reprojectPlayer(vec3 playerPos) {
    vec3 prevPlayer = playerPos + cameraPosition - previousCameraPosition;
    vec4 prevView = gbufferPreviousModelView * vec4(prevPlayer, 1.0);
    vec4 prevClip = gbufferPreviousProjection * prevView;
    return prevClip.xyz / prevClip.w * 0.5 + 0.5;
}

vec2 viewSize() { return vec2(viewWidth, viewHeight); }
vec2 texelSize() { return 1.0 / vec2(viewWidth, viewHeight); }

// Size (in pixels) of the reduced-resolution region used by GI / volumetrics / clouds.
#if HALF_RES_EFFECTS == 1
    #define EFFECT_SCALE 0.5
#else
    #define EFFECT_SCALE 1.0
#endif
vec2 effectSize() { return ceil(vec2(viewWidth, viewHeight) * EFFECT_SCALE); }

// Sky light / block light helpers
float skyFactor(float lmSky) { return lmSky * lmSky; }

// Time of day helpers (world space sun direction is derived from view-space sunPosition)
vec3 sunDirWorld() { return normalize(mat3(gbufferModelViewInverse) * sunPosition); }
vec3 moonDirWorld() { return normalize(mat3(gbufferModelViewInverse) * moonPosition); }
vec3 lightDirWorld() { return normalize(mat3(gbufferModelViewInverse) * shadowLightPosition); }

#endif
