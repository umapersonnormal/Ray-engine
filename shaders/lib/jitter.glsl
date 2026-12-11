/*
    REALITY ENGINE SHADERS - TAA sub-pixel jitter (Halton 2,3 - 8 samples)
*/
#ifndef JITTER_GLSL
#define JITTER_GLSL

vec2 taaOffset() {
    const vec2 halton[8] = vec2[](
        vec2(0.500000, 0.333333), vec2(0.250000, 0.666667), vec2(0.750000, 0.111111), vec2(0.125000, 0.444444),
        vec2(0.625000, 0.777778), vec2(0.375000, 0.222222), vec2(0.875000, 0.555556), vec2(0.062500, 0.888889)
    );
    return halton[frameCounter % 8] - 0.5;
}

void applyTAAJitter(inout vec4 clipPos) {
#ifdef TAA
    clipPos.xy += taaOffset() * 2.0 / vec2(viewWidth, viewHeight) * clipPos.w;
#endif
}

#endif
