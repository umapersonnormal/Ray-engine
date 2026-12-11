/*
    REALITY ENGINE SHADERS - composite6: optional depth of field and camera motion blur

    DOF: thin-lens circle of confusion from the auto-focus distance (centerDepthSmooth),
         gathered with a golden-angle spiral (scatter-as-gather weighting so sharp foreground
         is not smeared by the blurry background).
    Motion blur: camera-only velocity from depth reprojection, dithered line integral.
*/
#include "/lib/settings.glsl"
#include "/lib/buffers.glsl"
#include "/lib/uniforms.glsl"
#include "/lib/common.glsl"

#ifdef VERTEX
void main() { gl_Position = ftransform(); }
#endif

#ifdef FRAGMENT
uniform sampler2D depthtex0;
uniform sampler2D colortex5;

/* RENDERTARGETS: 3 */
layout(location = 0) out vec4 outColor;

float cocPixels(float depth, float focusDist) {
    if (depth < 0.56) return 0.0; // hand stays sharp
    float z = linearDepth(depth);
    float coc = abs(1.0 - focusDist / max(z, 1e-3));
    return min(coc * DOF_APERTURE * viewHeight * 0.012, 24.0);
}

void main() {
    vec2 uv = gl_FragCoord.xy / viewSize();
    vec3 color = texelFetch(colortex5, ivec2(gl_FragCoord.xy), 0).rgb;
    float depth = texelFetch(depthtex0, ivec2(gl_FragCoord.xy), 0).r;
    float dither = temporalIGN(gl_FragCoord.xy);

#ifdef DEPTH_OF_FIELD
    {
        float focus = linearDepth(centerDepthSmooth);
        float coc = cocPixels(depth, focus);
        if (coc > 0.5) {
            vec3 sum = color;
            float wsum = 1.0;
            for (int i = 0; i < DOF_SAMPLES; i++) {
                float r = sqrt((float(i) + dither) / float(DOF_SAMPLES)) * coc;
                float a = float(i) * 2.39996323 + dither * TAU;
                vec2 o = vec2(cos(a), sin(a)) * r / viewSize();
                vec2 suv = clamp(uv + o, vec2(0.0), vec2(1.0));
                float sd = textureLod(depthtex0, suv, 0.0).r;
                float scoc = cocPixels(sd, focus);
                // a sample contributes if its own blur reaches this pixel
                float w = saturate(scoc - r + 1.0);
                if (sd > depth) w = max(w, saturate(coc - r + 1.0)); // background behind a blurry pixel
                sum += textureLod(colortex5, suv, 0.0).rgb * w;
                wsum += w;
            }
            color = sum / wsum;
        }
    }
#endif

#ifdef MOTION_BLUR
    if (depth >= 0.56) {
        vec3 playerPos = viewToPlayer(screenToView(vec3(uv, depth)));
        vec2 prevUV = depth >= 1.0
            ? (projectAndDivide(gbufferPreviousProjection, mat3(gbufferPreviousModelView) * (mat3(gbufferModelViewInverse) * screenToView(vec3(uv, 1.0)))) * 0.5 + 0.5).xy
            : reprojectPlayer(playerPos).xy;
        vec2 vel = (uv - prevUV) * MOTION_BLUR_STRENGTH;
        float maxVel = 0.04;
        if (length(vel) > maxVel) vel = normalize(vel) * maxVel;
        if (length(vel * viewSize()) > 1.0) {
            vec3 sum = vec3(0.0);
            const int N = 10;
            for (int i = 0; i < N; i++) {
                float t = (float(i) + dither) / float(N) - 0.5;
                sum += textureLod(colortex5, clamp(uv + vel * t, vec2(0.0), vec2(1.0)), 0.0).rgb;
            }
            color = sum / float(N);
        }
    }
#endif

    outColor = vec4(color, 1.0);
}
#endif
