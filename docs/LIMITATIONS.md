# Limitações conhecidas

## Validação

1. **Não executado dentro do Minecraft.** O ambiente de desenvolvimento não tinha GPU, nem acesso aos servidores
   da Mojang, Fabric ou Modrinth (bloqueados pela política de rede), então o pacote não foi carregado no Iris de
   verdade. A validação feita foi:
   - compilação + link de **465 variantes** (3 perfis + 2 combinações alternativas × 3 dimensões × 31 programas)
     no driver OpenGL do Mesa 25.2 (perfil de compatibilidade 4.5) e no `glslangValidator`, sem erros;
   - renderização dos 12 cenários obrigatórios + extras (nuvens, câmera submersa, entidade/mão/partículas/lava/
     beacon/rachadura/contorno, Nether e End) num *harness* que emula o pipeline do Iris
     (ver [TESTING.md](TESTING.md)), sem NaN/Inf e com cintilação temporal medida.
   O que **não** foi verificado: o comportamento exato do Iris em pontos onde o harness faz suposições (abaixo),
   compiladores de GPUs NVIDIA/AMD/Intel reais, e desempenho em GPU.
2. **Documentação conferida**: o site oficial do Iris (`shaders.properties`) não é acessível desta rede, então
   o pacote foi conferido contra a especificação OptiFine (`shaders.txt` e `shaders.properties` do repositório
   oficial), que o Iris implementa. Confirmados: nomes de todos os programas, pastas `world-1`/`world1` (sem
   fallback para a raiz — por isso cada pasta tem os 31 programas), atributos `mc_Entity` (vec3),
   `mc_midTexCoord`, `at_tangent`, todos os uniforms usados exceto `thunderStrength` (não consta na
   especificação OptiFine; se o Iris não o fornecer vale 0 e apenas a intensificação extra de trovoada se perde),
   diretivas do `shaders.properties`, sintaxe de perfis/telas/sliders, `uniform.float` com `if()`/`smooth()`,
   `biome_precipitation`/`PPT_SNOW`, `const` de formato/clear/mipmap e as constantes de sombra/clima.
   Correções feitas a partir dessa conferência: `smooth()` com id explícito, arquivos de idioma em minúsculas
   (`en_us.lang`, `pt_br.lang`), `#ifdef` de cada opção booleana no mesmo arquivo da definição, e um único
   comentário `RENDERTARGETS` por programa (antes, um arquivo compartilhado tinha três).
3. **Suposições sobre o Iris que precisam de confirmação em jogo** (todas seguem a especificação OptiFine/Iris
   documentada, mas não foram testadas no Iris 1.21.11):
   - o passo `prepare` roda antes dos gbuffers (o `colortex13` é persistente, então mesmo que o Iris limpe
     buffers depois do `prepare` a LUT do céu nunca é lida vazia — no pior caso fica um quadro atrasada);
   - os buffers com `colortexNClear = false` mantêm o conteúdo entre quadros e passes de composite que leem e
     escrevem o mesmo buffer leem o conteúdo anterior (*ping-pong*);
   - `separateAo=true` entrega o AO do vanilla em `gl_Color.a` no `gbuffers_terrain`;
   - o uniform customizado `snowBiome` (`biome_precipitation`, `PPT_SNOW`) — se o Iris não o reconhecer, vale 0
     e biomas de neve recebem poças;
   - nomes de blocos de 1.21.11 em `block.properties` (a especificação não diz o que acontece com nomes
     inexistentes; espera-se que sejam ignorados com um aviso no log).
4. **Desempenho**: os tempos medidos são do llvmpipe (renderização por CPU), úteis só como custo *relativo* entre
   passagens e perfis. Não há números de FPS em GPU.

## Limitações técnicas inerentes

- **Sem ray tracing de mundo**: o Iris não dá acesso à geometria do mundo fora do que é rasterizado. Sombras usam
  shadow map (PCSS) + raios em espaço de tela; não há sombras de objetos fora do shadow map além de
  `shadowDistance` (usa-se o lightmap como aproximação).
- **SSR e SSGI são em espaço de tela**: objetos fora da tela ou ocultos não aparecem em reflexos nem rebatem luz.
  Nas bordas da tela os reflexos desvanecem para o céu. Reflexos da parte de baixo de objetos (vistos só pelo
  reflexo) não existem.
- **A luz de blocos (tochas)** não tem posição: é reconstruída do nível de luz do lightmap (inverse-square
  aproximado) e não projeta sombras. Não há luz colorida por tipo de fonte (lava e tocha têm a mesma cor).
- **A malha da água não é deslocada**: as ondas são normais procedurais (o Minecraft fornece um quad por bloco;
  deslocar vértices causaria rachaduras). Silhuetas de ondas não aparecem no horizonte.
- **Cáusticas** usam a coluna de água medida no shadow map e só existem dentro de `shadowDistance`.
- **Folhas**: translucidez é uma aproximação (espessura do shadow map + fase HG), não transporte real.
- **Nuvens** não projetam sombras volumétricas no ar (só no chão), não interagem com montanhas acima da camada e
  usam ruído de valor (mais suave que Worley).
- **Entidades em movimento**: TAA e reprojeção do GI consideram só o movimento da câmera; entidades rápidas podem
  deixar leve rastro.
- **Mão do jogador**: usa projeção própria; recebe iluminação mas não participa do GI/SSR.
- **Nether e End**: sem atmosfera física nem sombras de sol; neblina e ambiente simplificados.
- **labPBR**: suporte à versão 1.3 (normais, especular, emissão, porosidade/SSS); *POM* (parallax) não foi
  implementado.
- **Motion blur + DOF** juntos: o motion blur usa a imagem antes do DOF.
