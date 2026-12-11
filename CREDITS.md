# Créditos e licenças

Todo o código GLSL e Python deste repositório foi escrito para este projeto e é distribuído sob a licença MIT
(ver `LICENSE`). Nenhum código, textura, modelo ou som de terceiros está incluído no shaderpack.

## Algoritmos e referências técnicas (implementações próprias)

| Técnica | Referência | Onde |
|---|---|---|
| Atmosfera física, LUT sky-view, integração com conservação de energia | S. Hillaire, *A Scalable and Production Ready Sky and Atmosphere Rendering Technique*, EGSR 2020; *Physically Based Sky, Atmosphere and Cloud Rendering in Frostbite*, SIGGRAPH 2016 | `lib/atmosphere.glsl`, `lib/clouds.glsl`, `program/composite.glsl` |
| Coeficientes de Rayleigh/Mie/ozônio | E. Bruneton, *Precomputed Atmospheric Scattering* (2008, 2017) | `lib/atmosphere.glsl` |
| Função de fase Cornette-Shanks / Henyey-Greenstein | Cornette & Shanks 1992; Henyey & Greenstein 1941 | `lib/atmosphere.glsl` |
| Espalhamento múltiplo em nuvens por oitavas | M. Wrenninge et al., *Oz: The Great and Volumetric*, SIGGRAPH 2013 | `lib/clouds.glsl` |
| PCSS | R. Fernando, *Percentage-Closer Soft Shadows*, SIGGRAPH 2005 | `lib/shadows.glsl` |
| GGX / Smith correlacionado | Walter et al. 2007; E. Heitz, *Understanding the Masking-Shadowing Function*, JCGT 2014 | `lib/brdf.glsl` |
| Amostragem VNDF do GGX | E. Heitz, *Sampling the GGX Distribution of Visible Normals*, JCGT 2018 | `lib/brdf.glsl` |
| Env BRDF analítico | B. Karis, *Physically Based Shading on Mobile*, 2014 | `lib/brdf.glsl` |
| Oclusão especular | Lagarde & de Rousiers, *Moving Frostbite to PBR*, 2014 | `program/composite1.glsl` |
| Codificação octaédrica de normais | Cigolle et al., JCGT 2014 | `lib/common.glsl` |
| Interleaved gradient noise | J. Jimenez, *Next Generation Post Processing in Call of Duty: AW*, 2014 | `lib/common.glsl` |
| Sequência R2 | M. Roberts, *The Unreasonable Effectiveness of Quasirandom Sequences*, 2018 | `lib/common.glsl` |
| Hash PCG3D | Jarzynski & Olano, *Hash Functions for GPU Rendering*, JCGT 2020 | `lib/common.glsl` |
| TAA (Catmull-Rom 5 taps, variance clipping) | B. Karis 2014; M. Salvi 2016; J. Jimenez 2016 | `program/composite2.glsl` |
| Curva ACES ajustada | S. Hill / MJP, *BakingLab* (licença MIT) — apenas as matrizes e o polinômio de ajuste | `program/final.glsl` |
| Curva fílmica | J. Hable, *Uncharted 2 Tone Mapping*, 2010 | `program/final.glsl` |
| Aproximação de corpo negro | T. Helland, *How to Convert Temperature (K) to RGB*, 2012 | `lib/common.glsl` |
| Sharpening adaptativo ao contraste | T. Lottes / AMD FidelityFX CAS (ideia; implementação própria simplificada) | `program/final.glsl` |
| Escurecimento de materiais molhados | Lekner & Dorf, *Why some things are darker when wet*, Applied Optics 1988 | `lib/wetness.glsl` |
| Formato labPBR 1.3 | rre36 et al., *labPBR Material Standard* | `lib/materials.glsl` |
| Especificação de shaderpacks | OptiFine `shaders.txt` (sp614x) e documentação do Iris | todo o pacote |

## Ferramentas usadas nos testes (não distribuídas no shaderpack)

- Mesa 3D (llvmpipe) — MIT
- glslang / glslangValidator (Khronos) — BSD-3-Clause/Apache-2.0
- Python, NumPy (BSD), Pillow (HPND), PyOpenGL (BSD), pyGLFW (MIT), GLFW (zlib)

Minecraft é marca da Mojang/Microsoft. Este projeto não é afiliado à Mojang, Microsoft, Iris ou Sodium.
