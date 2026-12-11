/*
    REALITY ENGINE SHADERS - materials

    Material ids come from block.properties (mc_Entity.x - 10000) and are stored in the G-buffer.
    PBR data is stored in colortex2 in the labPBR 1.3 layout:
        r = perceptual smoothness       (roughness_perceptual = 1 - r, GGX alpha = roughness^2)
        g = F0 (0..229/255 dielectric), 230..255 = metal
        b = porosity (0..64) / subsurface scattering (65..255)
        a = emission (stored linear here, 0 = none; labPBR's 255 = "none" is converted on write)

    PBR_MODE 0: no external maps -> values are derived per material class from the vanilla
                texture (documented fallbacks, nothing invented per texel except what the albedo
                itself encodes: e.g. emissive flames are the brightest texels of a torch).
    PBR_MODE 1: labPBR resource pack (Iris "normals"/"specular" samplers). Texels whose specular
                map is empty fall back to the procedural table.
*/
#ifndef MATERIALS_GLSL
#define MATERIALS_GLSL

#define MAT_DEFAULT 0
#define MAT_PLANT 1
#define MAT_PLANT_LOWER 2
#define MAT_PLANT_UPPER 3
#define MAT_LEAVES 4
#define MAT_VINE 5
#define MAT_CROP 6
#define MAT_WATER 8
#define MAT_LAVA 9
#define MAT_LIGHT 10
#define MAT_TORCH 11
#define MAT_FIRE 12
#define MAT_ICE 13
#define MAT_GLASS 14
#define MAT_METAL 15
#define MAT_SAND 16
#define MAT_STONE 17
#define MAT_WOOD 18
#define MAT_DIRT 19
#define MAT_GRASS_BLOCK 20
#define MAT_SNOW 21
#define MAT_POLISHED 22
#define MAT_GEM 23
#define MAT_PORTAL 24
#define MAT_SLIME 25
#define MAT_MAGMA 26
#define MAT_GLOW_LOW 27
#define MAT_STAINED_GLASS 28
#define MAT_WOOL 29
#define MAT_ORE 30
#define MAT_ENTITY 200
#define MAT_BLOCK_ENTITY 201
#define MAT_BEACON 202
#define MAT_HAND 250

bool isPlantId(int id) { return id >= MAT_PLANT && id <= MAT_CROP; }
bool isFoliageId(int id) { return id == MAT_LEAVES || id == MAT_VINE; }
bool usesUpNormal(int id) { return id == MAT_PLANT || id == MAT_PLANT_LOWER || id == MAT_PLANT_UPPER || id == MAT_CROP; }

struct Material {
    float roughness;  // perceptual
    vec3 f0;
    float metalness;
    float sss;
    float porosity;
    float emission;
};

/*
    Procedural fallback. Returns colortex2 data in the layout described above.
    albedo: linear albedo of the texel, lumaContrast: texel luminance relative to the tile mean.
*/
vec4 proceduralSpecular(int id, vec3 albedo, float lumaContrast) {
    float rough = 0.85;   // perceptual
    float f0 = 0.04;
    float sss = 0.0;
    float porosity = 0.5;
    float emission = 0.0;
    float metal = 0.0;
    float luma = luminance(albedo);

    if (isPlantId(id))              { rough = 0.62; sss = 0.70; porosity = 0.0; }
    else if (id == MAT_LEAVES)      { rough = 0.55; sss = 0.85; porosity = 0.0; }
    else if (id == MAT_VINE)        { rough = 0.60; sss = 0.70; porosity = 0.0; }
    else if (id == MAT_STONE)       { rough = 0.72 - lumaContrast * 0.25; porosity = 0.35; }
    else if (id == MAT_POLISHED)    { rough = 0.30; f0 = 0.045; porosity = 0.1; }
    else if (id == MAT_WOOD)        { rough = 0.68 - lumaContrast * 0.15; porosity = 0.55; }
    else if (id == MAT_DIRT)        { rough = 0.92; porosity = 0.9; }
    else if (id == MAT_GRASS_BLOCK) { rough = 0.80; porosity = 0.6; }
    else if (id == MAT_SAND)        { rough = 0.88; porosity = 0.8; }
    else if (id == MAT_SNOW)        { rough = 0.55; sss = 0.55; porosity = 0.0; }
    else if (id == MAT_ICE)         { rough = 0.04; f0 = 0.018; }
    else if (id == MAT_GLASS || id == MAT_STAINED_GLASS) { rough = 0.02; f0 = 0.04; }
    else if (id == MAT_GEM)         { rough = 0.12; f0 = 0.08; }
    else if (id == MAT_WOOL)        { rough = 0.97; porosity = 0.25; sss = 0.25; }
    else if (id == MAT_ORE)         { float speck = smoothstep(0.08, 0.25, lumaContrast); rough = mix(0.75, 0.25, speck); f0 = mix(0.04, 0.10, speck); }
    else if (id == MAT_SLIME)       { rough = 0.15; sss = 0.6; }
    else if (id == MAT_METAL)       { metal = 1.0; rough = 0.30 + saturate(0.25 - lumaContrast * 0.6); }
    else if (id == MAT_LAVA)        { rough = 0.6; emission = 0.30 + 0.45 * smoothstep(0.35, 0.85, luma); } // crust darker than the molten cracks
    else if (id == MAT_LIGHT)       { rough = 0.5; emission = 0.35 + 0.65 * smoothstep(0.2, 0.7, luma); }
    else if (id == MAT_TORCH)       { emission = smoothstep(0.45, 0.75, maxOf(albedo)) ; rough = 0.7; }
    else if (id == MAT_FIRE)        { emission = 1.0; }
    else if (id == MAT_MAGMA)       { emission = smoothstep(0.15, 0.45, albedo.r - albedo.b) ; rough = 0.6; }
    else if (id == MAT_GLOW_LOW)    { emission = 0.35 * smoothstep(0.35, 0.7, luma); rough = 0.4; }
    else if (id == MAT_PORTAL)      { emission = 0.8; rough = 0.1; }
    else if (id == MAT_BEACON)      { emission = 1.0; }
    else if (id == MAT_ENTITY)      { rough = 0.70; porosity = 0.2; }

    float g = metal > 0.5 ? 1.0 : f0;           // 255 = albedo-tinted metal
    float b = sss > 0.0 ? mix(65.0, 255.0, sss) / 255.0 : porosity * 64.0 / 255.0;
    return vec4(1.0 - rough, g, b, emission);
}

// labPBR hardcoded metals (230..237) -> F0 (linear sRGB approximations of measured n,k)
vec3 labPBRMetalF0(int index, vec3 albedo) {
    if (index == 230) return vec3(0.531, 0.512, 0.496); // iron
    if (index == 231) return vec3(0.944, 0.776, 0.373); // gold
    if (index == 232) return vec3(0.912, 0.914, 0.920); // aluminium
    if (index == 233) return vec3(0.556, 0.554, 0.554); // chrome
    if (index == 234) return vec3(0.926, 0.721, 0.504); // copper
    if (index == 235) return vec3(0.632, 0.626, 0.641); // lead
    if (index == 236) return vec3(0.679, 0.642, 0.588); // platinum
    if (index == 237) return vec3(0.962, 0.949, 0.922); // silver
    return albedo;
}

Material decodeMaterial(vec4 spec, vec3 albedo) {
    Material m;
    m.roughness = clamp(1.0 - spec.r, 0.02, 1.0);
    int g = int(spec.g * 255.0 + 0.5);
    if (g >= 230) {
        m.metalness = 1.0;
        m.f0 = labPBRMetalF0(g, albedo);
    } else {
        m.metalness = 0.0;
        m.f0 = vec3(spec.g);
    }
    float b = spec.b * 255.0;
    m.porosity = b < 64.5 ? b / 64.0 : 0.0;
    m.sss = b > 64.5 ? (b - 65.0) / 190.0 : 0.0;
    m.emission = spec.a;
    return m;
}

#endif
