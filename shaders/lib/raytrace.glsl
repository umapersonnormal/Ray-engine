/*
    REALITY ENGINE SHADERS - screen-space ray tracing against the depth buffer

    IMPORTANT: this is *screen-space* tracing. Only geometry visible on screen can be hit;
    rays that leave the screen or pass behind occluders fall back to the sky / shadow map.
    Used by SSR, SSGI and contact shadows.

    Algorithm: march in view space with geometrically growing steps (dense near the origin,
    sparse far away), project every sample, report a hit when the ray is behind the depth
    buffer by less than a thickness that scales with the step, then refine with a binary search.

    Requires: common.glsl
*/
#ifndef RAYTRACE_GLSL
#define RAYTRACE_GLSL

bool traceScreenSpace(sampler2D depthTex, vec3 startView, vec3 dirView, float maxDist, int steps, int refine,
                      float jitter, float thickness, out vec3 hitScreen) {
    hitScreen = vec3(0.0);
    float rayLen = maxDist;
    // Never cross the near plane (view space looks down -Z)
    if (dirView.z > 0.0) rayLen = min(rayLen, (-near - startView.z) / dirView.z * 0.98);
    if (rayLen <= 0.0) return false;

    const float growth = 1.18;
    float s0 = rayLen * (growth - 1.0) / (pow(growth, float(steps)) - 1.0);
    float stepLen = s0;
    float t = s0 * jitter;

    for (int i = 0; i < steps; i++) {
        float tPrev = t;
        t += stepLen;
        vec3 p = startView + dirView * t;
        vec3 s = viewToScreen(p);
        if (s.x < 0.0 || s.x > 1.0 || s.y < 0.0 || s.y > 1.0 || s.z <= 0.0) return false;
        float sceneDepth = textureLod(depthTex, s.xy, 0.0).r;
        float sceneZ = linearDepth(sceneDepth);
        float rayZ = -p.z;
        float diff = rayZ - sceneZ;
        float tol = stepLen * thickness + sceneZ * 0.006;
        if (diff > 0.0 && diff < tol && sceneDepth < 1.0) {
            // binary refinement
            float lo = tPrev, hi = t;
            for (int r = 0; r < refine; r++) {
                float mid = 0.5 * (lo + hi);
                vec3 pm = startView + dirView * mid;
                vec3 sm = viewToScreen(pm);
                float zm = linearDepth(textureLod(depthTex, sm.xy, 0.0).r);
                if (-pm.z > zm) hi = mid; else lo = mid;
            }
            hitScreen = viewToScreen(startView + dirView * hi);
            return true;
        }
        stepLen *= growth;
    }
    return false;
}

// Short fixed-length march for contact shadows: returns visibility in [0,1].
float contactShadow(sampler2D depthTex, vec3 viewPos, vec3 lightDirView, float jitter) {
    float dist = -viewPos.z;
    float len = 0.25 + dist * 0.015;
    float stepLen = len / float(CONTACT_SHADOW_STEPS);
    vec3 p = viewPos + lightDirView * stepLen * jitter;
    for (int i = 0; i < CONTACT_SHADOW_STEPS; i++) {
        p += lightDirView * stepLen;
        vec3 s = viewToScreen(p);
        if (s.x < 0.0 || s.x > 1.0 || s.y < 0.0 || s.y > 1.0) return 1.0;
        float sceneZ = linearDepth(textureLod(depthTex, s.xy, 0.0).r);
        float diff = -p.z - sceneZ;
        if (diff > 0.02 * (1.0 + dist * 0.02) && diff < 0.35 + dist * 0.01) {
            // soften with travelled distance (penumbra grows away from the contact)
            return saturate(float(i) / float(CONTACT_SHADOW_STEPS) * 0.6);
        }
    }
    return 1.0;
}

#endif
