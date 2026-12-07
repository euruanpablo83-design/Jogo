# Créditos e licenças de recursos de terceiros

Os modelos abaixo são incorporados ao jogo durante a compilação Android. As licenças se aplicam aos arquivos de mídia, não ao código do repositório.

## Vila medieval — Quaternius
- Arquivos: `assets/village/*.glb` (House_1, House_2, House_3, Inn, Blacksmith, MarketStand_1, Mill, Stable, Well, Bell_Tower).
- Origem: Quaternius Medieval Village Pack, espelhado em https://github.com/trebeljahr/quaternius-showcase/tree/main/public/glb/medieval_village_pack
- Licença declarada para o pacote: CC0 1.0. Registro de origem/licença: https://github.com/trebeljahr/quaternius-showcase/blob/main/LICENSES.md

## Personagens NPC — KayKit / Kay Lousberg
- Arquivos: `assets/npcs/*.glb` (Knight, Barbarian, Mage, Rogue).
- Origem: KayKit Adventurers, https://kaylousberg.itch.io/kaykit-adventurers
- Licença: CC0 1.0. Registro de redistribuição: https://github.com/euuuuuuan/cairnfall-public/blob/main/CREDITS.md

## Criaturas — KayKit / Kay Lousberg
- Arquivos: `assets/monsters/Skeleton_*.glb`.
- Origem: KayKit Character Pack: Skeletons, https://kaylousberg.itch.io/kaykit-skeletons
- Licença: CC0 1.0. Registro: https://github.com/euuuuuuan/cairnfall-public/blob/main/CREDITS.md

## Monstros — Quaternius
- Arquivos: `assets/monsters/Bat.glb`, `Dragon.glb`, `Slime.glb`.
- Origem: Lowpoly Animated Monsters, https://quaternius.itch.io/lowpoly-animated-monsters
- Licença: CC0 1.0. Registro: https://github.com/euuuuuuan/cairnfall-public/blob/main/CREDITS.md

Os modelos são usados como conteúdo do jogo, não como pacote independente de assets. Os créditos são mantidos mesmo quando CC0 não exige atribuição.

## Texturas PBR de terreno — ambientCG
- `assets/textures/WildMeadowGrass.jpg`: Wild Meadow Grass, textura principal de grama, pacote PBR 2K. https://www.meshy.ai/textures/grass/wild-meadow-grass
- `assets/textures/Ground037.jpg`: Ground 037, terra úmida e musgo usada no caminho. https://ambientcg.com/view?id=Ground037
- `assets/textures/Rock030.jpg`: Rock 030, superfície rochosa usada em pedras. https://ambientcg.com/view?id=Rock030
- Licença dos três materiais: CC0 1.0 Universal. https://docs.ambientcg.com/license/
- Os pacotes são baixados em resolução 2K durante a compilação. O APK inclui os mapas JPG de cor, normal OpenGL e rugosidade para os três materiais.

## Árvores e vegetação — Quaternius
- Arquivos: `assets/nature/*.glb` (CommonTree_1, CommonTree_3, BirchTree_2, PineTree_1).
- Origem: Quaternius Ultimate Nature Pack, CC0 1.0: https://quaternius.com/packs/ultimatenature.html
- Espelho dos modelos GLB: https://github.com/trebeljahr/quaternius-showcase/tree/main/public/glb/nature_pack


## Personagens e animações humanoides — KayKit (Kay Lousberg)
- Arquivos de personagens: `assets/npcs/*.glb` e modelos KayKit Adventurers usados nos NPCs.
- O pacote KayKit Adventurers inclui personagens rigados e animações integradas ao esqueleto, como Idle, Walking, Running, ataques corpo a corpo, bloqueio, pulo, dano e morte.
- Origem e licença: https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Adventures-1.0 — CC0 1.0 Universal.
- O jogo seleciona os clipes disponíveis no próprio GLB pelo nome real, sem presumir que todos os modelos tenham os mesmos nomes de animação.

## Interface gráfica — Kenney UI Pack
- Arquivos incorporados em `assets/ui/`: painel, botões e fonte TTF extraídos do pacote.
- Origem: https://kenney.nl/assets/ui-pack
- Licença: Creative Commons CC0 1.0 Universal. Espelho com SHA-256 verificado durante a compilação: https://github.com/bill2432/kenney-2d-mirror (manifesto do pacote `ui-pack.zip`).
- Atribuição não obrigatória; crédito mantido por transparência.

## Vegetação e rochas — Quaternius Ultimate Nature Pack
- Arquivos: `assets/nature/*.glb`, incluindo árvores comuns, bétulas, pinheiros, palmeiras, variantes de neve/outono, arbustos, flores, plantas e rochas.
- Origem: https://quaternius.com/packs/ultimatenature.html
- Licença: CC0 1.0. Modelos GLB servidos pelo espelho https://github.com/trebeljahr/quaternius-showcase/tree/main/public/glb/nature_pack.
- Os modelos são selecionados por bioma e escalados automaticamente para manter o encaixe com o terreno.

## Texturas de árvores — ambientCG
- `assets/textures/TreeBark.jpg`: Bark 004, cor, normal e rugosidade em 2K, aplicado aos troncos quando identificados no modelo. https://ambientcg.com/view?id=Bark004
- `assets/textures/TreeFoliage.jpg`: Foliage 001, atlas de folhagem em 2K, aplicado às malhas de folhas identificadas. https://ambientcg.com/view?id=Foliage001
- Licença: CC0 1.0 Universal; uso comercial permitido.
