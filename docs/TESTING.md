# Metodologia de testes

Sem GPU e sem acesso à rede da Mojang/Modrinth não foi possível rodar Minecraft + Iris. Para não declarar nada
sem verificação, foram montados três níveis de teste automatizados, todos reproduzíveis com os scripts em
`tools/`. Os números estão em [TEST_RESULTS.md](TEST_RESULTS.md).

## 1. Validação estática — `tools/validate_pack.py`

- 100 opções do menu: todo valor usado nos perfis PERFORMANCE/HIGH/ULTRA existe na lista de valores da opção;
  os valores padrão são exatamente o perfil HIGH; todas as opções estão acessíveis por alguma tela.
- Todas as opções e telas têm nome em `pt_br.lang` e `en_us.lang`; não há chaves órfãs.
- Ids de `block.properties` dentro do intervalo decodificado pelos shaders.
- Todos os programas existem com `.vsh` e `.fsh` nas três dimensões; todo buffer escrito por
  deferred/composite tem formato declarado.

## 2. Compilação real — `tools/compile_check.py`

O código é pré-processado como o Iris faz (expansão de `#include` absolutos, aplicação de valores de opção,
macros do Iris após `#version`) e depois:

- compilado **e vinculado** (vertex + fragment) pelo driver OpenGL do **Mesa 25.2** em contexto
  **4.5 compatibility** (o mesmo perfil `#version 330 compatibility` usado pelo pacote);
- compilado pelo **glslangValidator** (compilador de referência da Khronos), que é mais rigoroso com a
  especificação.

Configurações: PERFORMANCE, HIGH, ULTRA e duas combinações alternativas que ligam/desligam os caminhos
opcionais (labPBR, PCF duro, sem TAA, DOF + motion blur, tone mappers alternativos, tudo desligado…), em
overworld, Nether e End — **465 variantes, 0 erros, 0 avisos**. O teste foi conferido injetando um erro
proposital, que foi detectado.

## 3. Renderização com pipeline emulado — `tools/harness/`

`pipeline.py` reimplementa as partes do Iris de que o pacote depende: colortex0-15 com formatos/clear/cores
declarados e *ping-pong* (passes de composite escrevem no buffer alternativo e trocam), buffers persistentes,
mipmaps (`colortexNMipmapEnabled`), `depthtex0/1`, `shadowtex0/1`/`shadowcolor0` (opacos copiados antes dos
translúcidos), `RENDERTARGETS`, matrizes e uniforms padrão (posições celestes em espaço de visão, matrizes do
quadro anterior, `eyeBrightnessSmooth` a partir do lightmap…), ordem shadow → prepare → gbuffers →
deferred → translúcidos → composite → final, e atributos `mc_Entity`, `mc_midTexCoord`, `at_tangent`,
lightmap UV2 0–240 com a matriz de textura do vanilla, AO separado na cor do vértice.

`world.py` gera um mundo voxel de teste (floresta, lago, oceano, caverna com tochas, casa com vidro/vidro
colorido/glowstone/ferro, platô nevado com lago congelado), luz do céu e de blocos por propagação estilo
Minecraft, iluminação suave + AO por vértice, e texturas procedurais 16×16 (nenhum asset da Mojang).

`run_tests.py` renderiza cada cenário por 16 quadros (para o GI/TAA convergirem) e mede:

- **NaN/Inf** no HDR final;
- **cintilação temporal**: diferença média entre os 6 últimos quadros (câmera parada);
- **custo por passagem** (ms, llvmpipe).

Cenários: os 12 obrigatórios (floresta ao sol, raios volumétricos na floresta, lago com reflexos, oceano, caverna
escura, casa com luz artificial à noite, nascer do sol, pôr do sol, noite com lua, chuva, neve, superfícies
molhadas) + extras: nuvens, câmera submersa, as dimensões Nether/End (`--dimension`) e dois cenários
(`15_extras_night`, `16_extras_day`) que exercitam os programas que o mundo voxel sozinho não alcança —
entidade com flash de dano (`gbuffers_entities`/`entityColor`), olhos emissivos (`gbuffers_spidereyes`, blend
aditivo), feixe de beacon (`gbuffers_beaconbeam`), rachadura de quebra (`gbuffers_damagedblock`, blend
multiplicativo do vanilla), contorno de bloco (`gbuffers_basic`, linhas), partículas (`gbuffers_textured`),
mão com tocha (`gbuffers_hand`, profundidade comprimida por 0,125 como no Minecraft) e vidro na mão
(`gbuffers_hand_water`), além de uma piscina de lava. Um teste determinístico confirma que cada um desses
programas altera pixels da imagem (foi assim que se encontrou o `RENDERTARGETS` duplicado).

### Limites do harness

- As texturas e o mundo são sintéticos; a aparência no jogo real depende das texturas do resource pack.
- A chuva/neve do harness usa um quad com textura própria, não a textura e animação do vanilla.
- Entidades, mão e partículas do teste são caixas/quads simples, não modelos e animações do jogo;
  `gbuffers_armor_glint` só foi compilado, não renderizado.
- Comportamentos do Iris não documentados que o harness assume estão listados em
  [LIMITATIONS.md](LIMITATIONS.md).

## Como testar dentro do jogo (checklist sugerido)

1. Carregar o pacote e abrir o log (`logs/latest.log`): procurar `Failed to compile`/`[Iris]` erros.
2. `F3` + câmera parada por 5 s em cada cenário da lista acima; observar cintilação e rastros ao girar a câmera.
3. Trocar entre PERFORMANCE/HIGH/ULTRA e medir FPS em cada um no mesmo local.
4. Testar `/weather rain`, `/weather thunder`, `/time set 23000` (nascer), `12500` (pôr), `18000` (noite) e um
   bioma nevado (`/locate biome minecraft:snowy_plains`).
5. Testar com um resource pack labPBR (modo PBR = labPBR) e sem nenhum.
