/*
    REALITY ENGINE SHADERS - buffer layout

    The block below is read by Iris (it parses "const" directives even inside comments).

    colortex0  RGBA8    G-buffer: albedo (sRGB) | a: 1
    colortex1  RGBA16   G-buffer: rg octahedral world normal | b: pack(blocklight, skylight) | a: pack(material id, vanilla AO)
    colortex2  RGBA8    G-buffer: r smoothness, g F0/metal (labPBR), b porosity/SSS, a emission (linear)
                        (translucents overwrite rgb with the biome water tint)
    colortex3  RGBA16F  HDR scene colour (lit in deferred2, translucents blended on top, composited in composite1)
    colortex4  RGBA16   rg: octahedral geometric/translucent normal | b: pack(translucent id, translucent skylight)
    colortex5  RGBA16F  TAA history / previous frame HDR (persistent, mipmapped for bloom + exposure)
    colortex6  RGBA16F  GI temporal accumulation (persistent, half-res region)
    colortex7  RGBA16F  volumetric light (half-res region): rgb in-scatter, a transmittance
    colortex8  RGBA16F  bloom tile atlas
    colortex9  RGBA16F  exposure (pixel 0,0) (persistent)
    colortex10 RGBA16F  raw GI + AO of the current frame (half-res region)
    colortex11 RGBA16F  GI history: r view distance, g history length (persistent)
    colortex13 RGBA16F  sky-view LUT + light colours (written in prepare every frame; kept persistent so that
                        it can never be read cleared, whatever the clear/prepare ordering is)
    colortex14 RGBA16F  volumetric clouds (half-res region): rgb scattering, a transmittance

const int colortex0Format  = RGBA8;
const int colortex1Format  = RGBA16;
const int colortex2Format  = RGBA8;
const int colortex3Format  = RGBA16F;
const int colortex4Format  = RGBA16;
const int colortex5Format  = RGBA16F;
const int colortex6Format  = RGBA16F;
const int colortex7Format  = RGBA16F;
const int colortex8Format  = RGBA16F;
const int colortex9Format  = RGBA16F;
const int colortex10Format = RGBA16F;
const int colortex11Format = RGBA16F;
const int colortex13Format = RGBA16F;
const int colortex14Format = RGBA16F;

const bool colortex5Clear  = false;
const bool colortex6Clear  = false;
const bool colortex9Clear  = false;
const bool colortex11Clear = false;
const bool colortex13Clear = false;

const vec4 colortex0ClearColor  = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex1ClearColor  = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex2ClearColor  = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex3ClearColor  = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex4ClearColor  = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex7ClearColor  = vec4(0.0, 0.0, 0.0, 1.0);
const vec4 colortex8ClearColor  = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex10ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
const vec4 colortex14ClearColor = vec4(0.0, 0.0, 0.0, 1.0);
*/

#ifndef BUFFERS_GLSL
#define BUFFERS_GLSL

// Layout of the prepare-pass sky texture (colortex13)
#define SKY_LUT_W 256
#define SKY_LUT_H 128
#define SKY_DATA_ROW 130   // y of the light-colour texels
#define SKY_TEXEL_SUN 0    // sun irradiance at the camera (transmitted)
#define SKY_TEXEL_MOON 1   // moon irradiance at the camera
#define SKY_TEXEL_AMBIENT 2 // cosine-weighted mean sky radiance (upper hemisphere)
#define SKY_TEXEL_HORIZON 3 // mean horizon radiance (for fog)

// Translucent ids stored in colortex4.b
#define TRANS_NONE 0
#define TRANS_WATER 1
#define TRANS_GLASS 2
#define TRANS_ICE 3
#define TRANS_STAINED 4
#define TRANS_OTHER 5
#define TRANS_PORTAL 6

#endif
