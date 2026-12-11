# Documentação técnica dos efeitos

Cada item indica **a técnica real usada**, o arquivo onde está e o que ela *não* faz.

## Pipeline e buffers

| Passo | Programa | Função |
|---|---|---|
| 1 | `shadow` | shadow map distorcido; vegetação animada; `shadowcolor0` = tinta do vidro (alfa ≤ 0,95) ou marcador de água (alfa = 1) |
| 2 | `prepare` | LUT do céu 256×128 + cores de luz (sol, lua, ambiente, horizonte) em `colortex13` |
| 3 | `gbuffers_*` opacos | G-buffer: albedo, normal octaédrica, lightmaps, id de material, AO do vanilla, dados PBR |
| 4 | `deferred` | SSGI/SSAO e nuvens volumétricas (meia resolução opcional) |
| 5 | `deferred1` | denoise espacial + acumulação temporal do GI |
| 6 | `deferred2` | iluminação completa dos opacos + céu/nuvens |
| 7 | `gbuffers_water`, `gbuffers_hand_water` | água (só dados), vidro/gelo (forward com sombras) |
| 8 | `gbuffers_textured`, `gbuffers_weather`, `gbuffers_basic` | partículas, chuva/neve, contorno de bloco (forward) |
| 9 | `composite` | luz volumétrica (meia resolução opcional) |
| 10 | `composite1` | água, reflexos, refração, névoa atmosférica, composição volumétrica |
| 11 | `composite2` | TAA → histórico HDR `colortex5` |
| 12 | `composite3`–`5` | atlas de bloom (6 níveis) + exposição automática |
| 13 | `composite6` | DOF / motion blur opcionais |
| 14 | `final` | bloom, exposição, Purkinje, sharpening, tone mapping, grading, vinheta, dithering |

O layout completo dos buffers está documentado no topo de `shaders/lib/buffers.glsl`.

## Sombras — `lib/shadows.glsl`, `program/deferred2.glsl`

- **Distorção radial** (`SHADOW_DISTORTION`): mais texels perto do jogador; o *bias* por deslocamento na normal
  escala com o tamanho local do texel.
- **PCSS** (Fernando 2005): 8 amostras de busca de oclusores no `shadowtex1`; a distância média oclusor→receptor
  (convertida para blocos pela matriz ortográfica) define a largura da penumbra para um sol de diâmetro
  aparente ~2° (`SHADOW_SOFTNESS`). PCF com disco de Poisson rotacionado por pixel/quadro. Resultado: sombra dura
  no contato, suave longe dele (**penumbra progressiva**).
- **Sombras coloridas**: texel presente em `shadowtex0` e ausente em `shadowtex1` = oclusor translúcido →
  multiplica pela cor de `shadowcolor0`.
- **Sombras de contato** (`lib/raytrace.glsl`): *ray marching* curto **em espaço de tela** na direção da luz
  contra o depth buffer; preenche detalhes menores que um texel do shadow map. Não enxerga geometria fora da tela.
- **Sombras das nuvens**: densidade de cobertura amostrada no ponto onde o raio de luz cruza a camada de nuvens.
- *O que não é*: não existe traçado de raios contra a geometria do mundo (voxels). "Raycasted shadows" aqui =
  shadow map filtrado fisicamente + raios em espaço de tela.

## Iluminação global — `program/deferred.glsl`, `program/deferred1.glsl`

- **SSGI Monte-Carlo**: `SSGI_RAYS` raios por pixel com distribuição cosseno (sequência R2 + IGN), traçados em
  espaço de tela com passos geométricos e refinamento binário. No acerto, a radiância é lida do **quadro anterior
  já iluminado** (reprojetado) → luz rebatida, inclusive de múltiplos rebotes acumulados ao longo dos quadros. Na
  falha, usa-se a radiância do céu naquela direção, atenuada pelo nível de luz do céu do lightmap (evita vazamento
  de luz do céu em cavernas, já que geometria fora da tela é desconhecida).
- Como a média da radiância com amostragem cosseno é irradiância/π, o resultado multiplica só o albedo.
- **Denoise**: filtro espacial 3×3 (passo 2) ponderado por profundidade e normal + média móvel exponencial de até
  `GI_TEMPORAL_FRAMES` quadros com reprojeção e rejeição por distância de visão.
- **AO**: fração de raios que acertam algo a menos de ~2 blocos; o AO do vanilla (`separateAo`) é combinado.
- Sem SSGI: SSAO hemisférico + irradiância analítica do céu.
- *O que não é*: não é path tracing; só o que está na tela contribui com luz rebatida.

## Luz volumétrica — `program/composite.glsl`

- Marcha do raio de visão até a primeira superfície (ou `shadowDistance` no céu), `VL_STEPS` amostras com início
  pontilhado (*dither*) e resolução reduzida opcional reconstruída por upsampling bilateral de profundidade.
- Em cada amostra: visibilidade pelo `shadowtex1` (com tinta de vidro), meio participante com densidade
  exponencial de altura + névoa da manhã (máxima ao nascer do sol) + névoa de chuva + ruído 3D advectado.
- **Espalhamento anisotrópico**: fase Henyey-Greenstein de dois lóbulos (`VL_ANISOTROPY`) para a luz do sol/lua,
  isotrópico para a luz do céu (reduzida em ambientes fechados pela luminosidade do olho).
- Integração com conservação de energia por passo (Hillaire 2015). Sob a água, o meio é água (absorção +
  espalhamento) e os feixes são modulados pelas cáusticas da superfície.
- Os raios surgem naturalmente em copas, janelas e entradas de cavernas porque vêm do shadow map — não são
  desenhados em espaço de tela.

## Céu e atmosfera — `lib/atmosphere.glsl`, `program/prepare.glsl`, `lib/sky.glsl`

- Planeta esférico (R = 6360 km), Rayleigh (β = 5,8/13,6/33,1 ×10⁻³ km⁻¹, H = 8 km), Mie (Cornette-Shanks,
  g = 0,78, H = 1,2 km), ozônio (perfil em tenda a 25 km). Transmitância por marcha de luz, sombra da Terra no
  pôr do sol, termo isotrópico de espalhamento múltiplo.
- LUT *sky-view* (Hillaire 2020): azimute relativo ao sol × elevação não linear. A lua do Minecraft é sempre
  oposta ao sol, então a mesma LUT contém o céu iluminado pela lua.
- Sol com escurecimento de borda; lua esférica com fase (`moonPhase`) e *mares*; estrelas por hash com
  cintilação e faixa difusa tipo Via Láctea, girando no eixo celeste; *airglow* noturno.
- Chuva: céu dessaturado/escurecido e luz direta reduzida na própria LUT.

## Nuvens volumétricas — `lib/clouds.glsl`

- Camada entre `CLOUD_ALTITUDE` e `+CLOUD_THICKNESS`. Cobertura 2D (fbm) define a altura local da nuvem
  (base plana, topo arredondado) e ruído 3D erode a silhueta.
- Luz: marcha em direção ao sol/lua com extinção de transporte, 4 oitavas de espalhamento múltiplo (Wrenninge),
  termo de difusão, fase de dois lóbulos (borda prateada), *powder*, ambiente graduado pela altura.
- Perspectiva aérea esmaece nuvens distantes. Nuvens aparecem também em reflexos lisos (`REFLECTED_CLOUDS`).

## Água — `lib/waves.glsl`, `program/gbuffers_translucent.glsl`, `program/composite1.glsl`

- **Superfície**: soma de ondas direcionais com ω = √(g·k) (dispersão de águas profundas), perfil de crista
  `exp(sin x − 1)`, *domain warp* entre oitavas, gradiente analítico. Oitavas menores que a pegada do pixel são
  atenuadas (sem cintilação). Ondulações de chuva = anéis amortecidos em células aleatórias.
- **Refração**: raio refratado (n = 1,333) amostra a cena opaca já iluminada; rejeita amostras à frente da água.
- **Absorção**: Beer-Lambert sobre o comprimento real do caminho dentro da água; coeficientes derivados da cor
  da água do bioma (vertex color).
- **Espalhamento**: espalhamento simples do sol (sombreado na superfície) e do céu dentro do volume.
- **Cáusticas**: o mapa x → x + c·D·∇h desvia a luz conforme a inclinação; intensidade = 1/|det J| (Jacobiano).
  Aplicadas no fundo usando a profundidade da coluna de água obtida do shadow map, junto da absorção da luz.
- **Reflexos**: SSR (somente o que está na tela) com fallback para céu + lua/estrelas + nuvens; Fresnel exato
  de dielétrico; brilho do sol por GGX com rugosidade variando no espaço (manchas de vento) e sombreado.
- **Câmera submersa**: janela de Snell, reflexão interna total, névoa de água com feixes volumétricos.

## Materiais PBR — `lib/materials.glsl`, `lib/brdf.glsl`, `program/gbuffers_solid.glsl`

- BRDF: Lambert + GGX com visibilidade Smith correlacionada (Heitz 2014) e Fresnel de Schlick; ambiente com
  aproximação analítica do split-sum (Karis 2014) e oclusão especular (Lagarde 2014).
- **Modo procedural**: cada classe (pedra, madeira, terra, areia, grama, folhas, metais, vidro, gelo, neve,
  gemas, lã, minérios, emissivos) recebe rugosidade/F0/SSS/porosidade documentados; emissão de tochas/lâmpadas
  vem dos texels mais brilhantes da própria textura; normais geradas pela luminância da textura (relevo).
- **Modo labPBR 1.3**: lê `normals` e `specular` do resource pack; metais hardcoded 230–237 com F0 medidos; se o
  texel não tiver dados, cai no procedural.
- SSS em folhas/grama/neve usando a espessura estimada pelo shadow map; reflexos especulares em todos os opacos
  (SSR amostrado por VNDF para superfícies lisas, céu para rugosas).

## Clima — `lib/wetness.glsl`

- Superfícies expostas ao céu ficam molhadas conforme `wetness`: escurecimento proporcional à porosidade,
  rugosidade reduzida, F0 mínimo da água. Poças em superfícies voltadas para cima via máscara de ruído no mundo,
  com ondulações de chuva. Biomas de neve (`biome_precipitation`) não formam poças.

## Pós-processamento

- **TAA** (`composite2`): jitter Halton(2,3) em todos os gbuffers, reprojeção pela profundidade mais próxima,
  histórico Catmull-Rom, *variance clipping* em YCoCg, peso tonal anti-flicker.
- **Bloom** (`composite3–5`, `final`): sem limiar, 6 níveis a partir da cadeia de mipmaps, blur gaussiano
  separável; mistura energética (`BLOOM_STRENGTH`).
- **Exposição** (`composite3`): média logarítmica ponderada ao centro, adaptação exponencial, limite escotópico.
- **Final**: Purkinje (visão de bastonetes em baixa luz), CAS simplificado, balanço de branco (corpo negro),
  ACES ajustado (Hill/MJP), contraste/saturação, vinheta cos⁴, dithering triangular.
