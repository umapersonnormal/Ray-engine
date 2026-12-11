# Resultados dos testes (gerado por `tools/harness/make_report.py`)

Renderizador: `llvmpipe (LLVM 20.1.2, 256 bits)` — resolução 1280×720, 16 quadros por cenário (acumulação temporal), câmera estática.

* **NaN/Inf**: texels não finitos no buffer HDR final (deve ser 0).
* **Cintilação**: diferença média absoluta (0–255) entre quadros consecutivos já convergidos (inclui o jitter do TAA e animações reais: vento, ondas, nuvens).
* **Custo de fragmento**: soma das passagens de tela cheia (deferred/composite/final/prepare) em ms no llvmpipe (CPU). Serve apenas para comparar perfis/passagens entre si; não é FPS de GPU.

| Cenário | Descrição | PERFORMANCE: NaN · cintilação · custo | HIGH: NaN · cintilação · custo | ULTRA: NaN · cintilação · custo |
|---|---|---|---|---|
| `01_forest_sunlight` | Forest in late-morning sun: PCSS shadows, leaf SSS, SSGI bounce | 0 · 0.88 · 198 ms | 0 · 0.99 · 245 ms | 0 · 0.97 · 471 ms |
| `02_forest_godrays` | Low morning sun behind trees: volumetric light shafts + morning mist | 0 · 0.74 · 189 ms | 0 · 0.70 · 243 ms | 0 · 0.66 · 467 ms |
| `03_lake_reflections` | Lake: SSR of house/trees, refraction, absorption, sky reflection | 0 · 0.93 · 202 ms | 0 · 0.89 · 267 ms | 0 · 0.89 · 518 ms |
| `04_ocean_waves` | Open water toward the low sun: waves, sun glint, Fresnel | 0 · 0.47 · 196 ms | 0 · 0.58 · 261 ms | 0 · 0.59 · 497 ms |
| `05_dark_cave` | Cave with torches and the player holding a torch | 0 · 0.46 · 198 ms | 0 · 0.50 · 238 ms | 0 · 0.50 · 450 ms |
| `06_house_lights_night` | House with glowstone and torches at night | 0 · 0.65 · 186 ms | 0 · 0.70 · 225 ms | 0 · 0.70 · 469 ms |
| `07_sunrise` | Sunrise: Rayleigh/Mie scattering, warm low light | 0 · 0.47 · 186 ms | 0 · 0.45 · 238 ms | 0 · 0.45 · 483 ms |
| `08_sunset` | Sunset: red horizon, long shadows, aerial perspective | 0 · 0.54 · 190 ms | 0 · 0.55 · 226 ms | 0 · 0.53 · 466 ms |
| `09_night_moon` | Night with crescent moon, stars, moonlight shadows | 0 · 0.43 · 166 ms | 0 · 0.43 · 196 ms | 0 · 0.43 · 446 ms |
| `10_rain` | Rain: overcast sky, wet surfaces, puddles, ripples, fog | 0 · 0.75 · 199 ms | 0 · 0.81 · 269 ms | 0 · 0.66 · 521 ms |
| `11_snow` | Snowy plateau with frozen lake: snow material, sparkles, ice | 0 · 0.60 · 197 ms | 0 · 0.60 · 227 ms | 0 · 0.56 · 494 ms |
| `12_wet_surfaces` | Sun after rain: wet darkened materials, puddle reflections | 0 · 0.90 · 186 ms | 0 · 1.03 · 262 ms | 0 · 1.04 · 525 ms |
| `14_underwater` | Extra: camera under water - Snell's window, total internal reflection, shafts | 0 · 1.28 · 189 ms | 0 · 0.96 · 216 ms | 0 · 0.97 · 417 ms |
| `13_cloudscape` | Extra: volumetric cumulus clouds in the afternoon sky | 0 · 0.49 · 164 ms | 0 · 0.47 · 198 ms | 0 · 0.47 · 450 ms |
| `15_extras_night` | Extra: lava light, beacon beam, particles, entity with glowing eyes, hand + torch, held stained glass, block outline and cracks | 0 · 0.66 · 163 ms | 0 · 0.83 · 193 ms | 0 · 0.79 · 387 ms |
| `16_extras_day` | Extra: same objects by day, entity hurt flash (entityColor) | 0 · 0.79 · 162 ms | 0 · 0.85 · 192 ms | 0 · 0.85 · 389 ms |

## Custo médio por passagem (ms no llvmpipe, média dos cenários)

| Passagem | PERFORMANCE | HIGH | ULTRA |
|---|---|---|---|
| clear *(geometria, CPU)* | 8.6 | 8.9 | 8.5 |
| composite | 11.8 | 30.4 | 158.6 |
| composite1 | 38.5 | 45.8 | 53.3 |
| composite2 | 24.4 | 24.2 | 24.2 |
| composite3 | 12.6 | 12.5 | 12.6 |
| composite4 | 8.3 | 8.3 | 8.2 |
| composite5 | 8.1 | 8.1 | 8.0 |
| composite6 | 3.3 | 3.3 | 3.3 |
| deferred | 11.6 | 20.4 | 100.9 |
| deferred1 | 9.4 | 9.2 | 26.4 |
| deferred2 | 25.3 | 36.5 | 38.1 |
| final | 26.4 | 26.3 | 26.3 |
| gbuffers_terrain *(geometria, CPU)* | 124.2 | 124.0 | 124.3 |
| gbuffers_water+weather *(geometria, CPU)* | 10.7 | 10.9 | 11.5 |
| prepare | 5.9 | 5.9 | 5.7 |
| shadow *(geometria, CPU)* | 132.1 | 130.7 | 162.7 |

## Dimensões (programas `world-1/` e `world1/`, perfil HIGH)

| Dimensão | Cenário | NaN/Inf | Cintilação |
|---|---|---|---|
| Nether (world-1) | `01_forest_sunlight` | 0 | 0.64 |
| Nether (world-1) | `06_house_lights_night` | 0 | 0.60 |
| Nether (world-1) | `10_rain` | 0 | 0.56 |
| End (world1) | `01_forest_sunlight` | 0 | 0.73 |
| End (world1) | `06_house_lights_night` | 0 | 0.68 |
| End (world1) | `10_rain` | 0 | 0.63 |
