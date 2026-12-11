/*
    REALITY ENGINE SHADERS - bloom tile atlas layout (shared by composite3/4/5 and final)
    Tile k has 1/2^(k+2) of the screen resolution; tiles are laid out left to right with a
    gap so the blur never reads a neighbouring tile.
*/
#ifndef BLOOMTILES_GLSL
#define BLOOMTILES_GLSL

#define BLOOM_TILES 6

// xy = pixel offset, zw = pixel size
vec4 bloomTileRect(int k) {
    vec2 screen = vec2(viewWidth, viewHeight);
    float x = 0.0;
    for (int j = 0; j < k; j++) x += ceil(screen.x * exp2(-float(j + 2))) + 16.0;
    vec2 size = ceil(screen * exp2(-float(k + 2)));
    return vec4(x + 8.0, 8.0, size);
}

#endif
