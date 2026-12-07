# Chronicles of Eldoria

**Um RPG medieval de fantasia em desenvolvimento com Godot 4.**

A primeira versão é um protótipo 3D estilizado com câmera isométrica, pensado para evoluir até um RPG de mundo aberto para Android.

## Sistemas implementados

- Mundo 3D procedural com carregamento e descarregamento de chunks.
- Quatro regiões visuais: floresta, planícies, deserto, montanhas e neve.
- Vila medieval com NPCs que caminham e permitem interação.
- Vida selvagem e inimigos distribuídos em acampamentos.
- Quatro famílias de inimigos com atributos e recompensas diferentes.
- Combate corpo a corpo com sequência de golpes.
- Esquiva direcional com breve janela de invulnerabilidade.
- Magias: bola de fogo, explosão arcana e teleporte.
- Progressão por experiência, níveis e aumento de atributos.
- Baús com recompensas aleatórias.
- Inventário, poções, equipamentos e receitas de criação.
- Salvamento e carregamento local do progresso no Android.
- HUD com vida, mana, experiência, coordenadas, bioma e inimigos próximos.
- Minimap tático com inimigos, NPCs, animais e baús.
- Joystick virtual e botões de ação para telas sensíveis ao toque.

## Controles

- **WASD / setas:** movimentar.
- **Espaço:** atacar.
- **Shift:** esquivar.
- **Q / E / R:** bola de fogo, explosão arcana e teleporte.
- **Tela sensível ao toque:** botões direcionais e botão ATACAR.

## Como abrir

1. Instale o **Godot Engine 4.x**.
2. Clone ou baixe este repositório.
3. No Godot, importe o arquivo `project.godot`.
4. Execute a cena principal.

## Próximos marcos

1. Melhorar movimentação, animações e combate.
2. Criar inventário, equipamentos e itens coletáveis.
3. Adicionar NPCs, comerciantes e missões.
4. Construir dungeons, chefes e novas regiões.
5. Implementar as classes: Guerreiro, Mago, Arqueiro, Furtivo, Ladrão, Paladino, Necromante e Druida.
6. Preparar exportação e testes em Android.

> Este repositório contém o código-fonte inicial. Ainda não é um APK pronto para instalar.

## Referências de pesquisa

A arquitetura de funcionalidades foi estudada a partir de projetos públicos de Godot, incluindo [VoidQuest](https://github.com/alex-pyslar/VoidQuest) e [Godot Survival Prototype](https://github.com/AidanxCannon/godot-survival-prototype). Os sistemas descritos neste repositório foram adaptados e implementados para a estrutura GDScript/Godot 4.3 do Chronicles of Eldoria; não foram importados arquivos de código desses projetos.
