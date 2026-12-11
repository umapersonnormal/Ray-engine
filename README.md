# Reality Engine Shaders

Shaderpack fisicamente baseado para **Minecraft Java Edition 1.21.11 + Fabric + Sodium + Iris**.

Céu com dispersão atmosférica Rayleigh/Mie, luz volumétrica por *ray marching* no shadow map (god rays),
nuvens volumétricas, água com refração/absorção/cáusticas/reflexos, sombras PCSS com penumbra progressiva,
iluminação global em espaço de tela com acumulação temporal, materiais PBR (procedural ou labPBR), chuva com
superfícies molhadas e poças, e pós-processamento cinematográfico (TAA, bloom, exposição automática, ACES).

![Pôr do sol](docs/screenshots/08_sunset.jpg)

> **Importante – como este pacote foi validado.** O código foi compilado e vinculado por um driver OpenGL real
> (Mesa 25.2, perfil de compatibilidade 4.5) e pelo `glslangValidator` (compilador de referência da Khronos) em
> todas as variantes de perfil/dimensão, e todos os cenários de teste foram renderizados por um *harness* que
> emula o pipeline do Iris (ver [docs/TESTING.md](docs/TESTING.md)). **Ele não pôde ser executado dentro do
> Minecraft com o Iris** neste ambiente (sem GPU e sem acesso aos servidores da Mojang/Modrinth). Veja
> [docs/LIMITATIONS.md](docs/LIMITATIONS.md) antes de publicar.

Resultados dos testes (14 cenários × 3 perfis + Nether/End, 0 NaN/Inf, cintilação média ≤ 1,3/255):
[docs/TEST_RESULTS.md](docs/TEST_RESULTS.md) · comparação de perfis:
[docs/screenshots/profiles_comparison.jpg](docs/screenshots/profiles_comparison.jpg)

| | |
|---|---|
| ![](docs/screenshots/02_forest_godrays.jpg) | ![](docs/screenshots/03_lake_reflections.jpg) |
| ![](docs/screenshots/06_house_lights_night.jpg) | ![](docs/screenshots/07_sunrise.jpg) |
| ![](docs/screenshots/12_wet_surfaces.jpg) | ![](docs/screenshots/09_night_moon.jpg) |

*(Renderizado pelo harness com texturas procedurais de teste, não com as texturas do Minecraft.)*

## Instalação

1. Instale o **Fabric Loader** para 1.21.11, o **Sodium** e o **Iris** compatíveis com 1.21.11.
2. Copie `dist/RealityEngine-v1.0.0.zip` (não extraia) para `.minecraft/shaderpacks/`.
3. No jogo: *Opções → Vídeo → Shader Packs* → selecione **RealityEngine-v1.0.0** → *Aplicar*.
4. Escolha o perfil (*Desempenho*, *Alto* ou *Ultra*) no topo da tela de opções do shader.

Recomendado: distância de renderização ≥ 12 chunks, gráficos *Fancy*, iluminação suave ligada (o AO do
vanilla é usado como dado de entrada).

## Perfis de qualidade

| | PERFORMANCE | HIGH (padrão) | ULTRA |
|---|---|---|---|
| Shadow map / distância | 1536² / 128 | 2048² / 160 | 3072² / 224 |
| Filtro de sombra | PCF suave, 8 amostras | PCSS, 16 amostras | PCSS, 24 amostras |
| Sombras de contato | não | 12 passos | 16 passos |
| Iluminação indireta | SSAO (6 amostras) + céu | SSGI 1 raio × 12 passos | SSGI 2 raios × 16 passos |
| Luz volumétrica | 8 passos, sem ruído | 16 passos | 24 passos |
| Nuvens | 12 + 3 passos | 24 + 5 passos | 32 + 6 passos |
| SSR | 16 passos, corte de rugosidade 0,3 | 24 passos, 0,45 | 32 passos, 0,6 |
| Ondas da água | 7 frequências | 10 | 14 |
| Nuvens nos reflexos | não | sim | sim |
| GI / volumetria / nuvens | meia resolução | meia resolução | resolução total |

Todas as opções podem ser ajustadas individualmente (menus *Iluminação, Sombras, GI, Água, Atmosfera, Nuvens,
Materiais, Vegetação, Câmera, Desempenho*). Idiomas: português (pt_BR) e inglês (en_US).

## O que está implementado (resumo)

Detalhes técnicos de cada efeito em [docs/EFFECTS.md](docs/EFFECTS.md).

- **Sombras**: shadow map com distorção radial, **PCSS** (busca de oclusores → penumbra proporcional à distância
  oclusor/receptor), sombras coloridas por vidro tingido, **sombras de contato por ray marching em espaço de
  tela**, sombras das nuvens.
- **Iluminação global**: **SSGI** Monte-Carlo em espaço de tela (raios com distribuição cosseno, radiância do
  quadro anterior reprojetada = luz rebatida multi-bounce ao longo do tempo), denoiser espacial + acumulação
  temporal com rejeição por profundidade; AO derivado dos mesmos raios. *Não é path tracing completo.*
- **Luz volumétrica / god rays**: *ray marching* do raio de visão através do shadow map com espalhamento
  anisotrópico (Henyey-Greenstein), névoa de altura, névoa da manhã, névoa de chuva, ruído 3D; luz atravessando
  copas, janelas e entradas de cavernas; raios subaquáticos moldados pelas cáusticas.
- **Céu**: LUT de céu (Hillaire 2020) com Rayleigh + Mie + ozônio e aproximação de espalhamento múltiplo; sol
  com escurecimento de borda; lua procedural com fases; estrelas cintilantes que giram com o céu.
- **Nuvens volumétricas** (cúmulos) com espalhamento múltiplo, fase de dois lóbulos e perspectiva aérea.
- **Água**: ondas procedurais com relação de dispersão de águas profundas, filtragem por pegada do pixel,
  ondulações de chuva, refração (Snell), absorção Beer-Lambert pelo caminho real dentro da água (cor do bioma),
  espalhamento interno, **cáusticas pelo Jacobiano do mapa de refração**, Fresnel exato, SSR + céu/nuvens,
  brilho solar GGX, janela de Snell e reflexão interna total quando a câmera está submersa.
- **Materiais PBR**: GGX + Smith correlacionado + Fresnel; modo procedural (tabela por classe de material +
  normais derivadas da luminância da textura) ou **labPBR 1.3** (com fallback por texel), metais,
  emissivos, SSS em folhas/grama/neve, brilho na neve e areia.
- **Clima**: superfícies molhadas (escurecimento por porosidade, menor rugosidade), poças com ondulações,
  céu encoberto, luz direta atenuada, névoa de chuva; bioma de neve detectado pela precipitação.
- **Vegetação**: vento procedural (rajadas advectadas + oscilação + tremulação das folhas) também no shadow pass.
- **Pós**: HDR, TAA (Catmull-Rom + clipping de variância YCoCg), bloom multi-escala sem limiar, exposição
  automática com adaptação, DOF opcional (círculo de confusão de lente fina), motion blur opcional, ACES
  (ajuste de Hill) / Hable / Reinhard-Jodie, balanço de branco, contraste/saturação, efeito Purkinje noturno,
  sharpening adaptativo, vinheta óptica, dithering.

## Estrutura do repositório

```
shaders/                 o shaderpack (vai para o ZIP)
  shaders.properties     perfis, menus, uniform customizado, opções do Iris
  block.properties       ids de material (gerado)
  lang/                  pt_BR.lang, en_US.lang (gerados)
  lib/                   módulos GLSL reutilizáveis
  program/               implementação de cada programa
  *.vsh/*.fsh            wrappers (overworld); world-1/ (Nether); world1/ (End)
tools/                   geradores, compile_check.py, build_zip.py, harness/ (pipeline emulado)
docs/                    EFFECTS.md, LIMITATIONS.md, TESTING.md, screenshots/
test-results/            relatórios JSON e imagens dos testes por perfil
dist/                    ZIP pronto para instalar
```

## Desenvolvimento

```bash
python3 tools/gen_wrappers.py          # programas .vsh/.fsh para as 3 dimensões
python3 tools/gen_block_properties.py  # block.properties
python3 tools/gen_lang.py              # arquivos de idioma
xvfb-run -a python3 tools/compile_check.py                       # compila tudo (Mesa + glslang)
xvfb-run -a python3 tools/harness/run_tests.py --profile HIGH    # renderiza os cenários de teste
python3 tools/build_zip.py v1.0.0      # gera dist/RealityEngine-v1.0.0.zip
```

Dependências das ferramentas: Python 3, `numpy`, `Pillow`, `PyOpenGL`, `glfw`, Xvfb, Mesa, `glslang-tools`.

## Licença e créditos

Código sob licença MIT ([LICENSE](LICENSE)). Técnicas e referências em [CREDITS.md](CREDITS.md). Nenhum asset da
Mojang é distribuído; as texturas usadas no harness de teste são geradas proceduralmente.
