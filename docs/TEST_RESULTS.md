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

## Custo médio por passagem (ms no llvmpipe, média dos cenários)

| Passagem | PERFORMANCE | HIGH | ULTRA |
|---|---|---|---|
| clear *(geometria, CPU)* | 8.7 | 9.1 | 8.7 |
| composite | 12.1 | 31.0 | 162.1 |
| composite1 | 39.1 | 47.5 | 55.7 |
| composite2 | 24.9 | 24.7 | 24.7 |
| composite3 | 12.8 | 12.8 | 12.8 |
| composite4 | 8.5 | 8.5 | 8.4 |
| composite5 | 8.2 | 8.3 | 8.2 |
| composite6 | 3.3 | 3.4 | 3.4 |
| deferred | 12.0 | 21.0 | 103.5 |
| deferred1 | 9.4 | 9.2 | 26.3 |
| deferred2 | 25.7 | 37.2 | 38.9 |
| final | 26.9 | 26.8 | 26.9 |
| gbuffers_terrain *(geometria, CPU)* | 126.4 | 126.7 | 127.2 |
| gbuffers_water+weather *(geometria, CPU)* | 11.6 | 11.8 | 12.5 |
| prepare | 6.0 | 6.0 | 5.9 |
| shadow *(geometria, CPU)* | 137.1 | 133.3 | 163.8 |

## Dimensões (programas `world-1/` e `world1/`, perfil HIGH)

| Dimensão | Cenário | NaN/Inf | Cintilação |
|---|---|---|---|
| Nether (world-1) | `01_forest_sunlight` | 0 | 0.64 |
| Nether (world-1) | `06_house_lights_night` | 0 | 0.60 |
| Nether (world-1) | `10_rain` | 0 | 0.56 |
| End (world1) | `01_forest_sunlight` | 0 | 0.73 |
| End (world1) | `06_house_lights_night` | 0 | 0.68 |
| End (world1) | `10_rain` | 0 | 0.63 |
