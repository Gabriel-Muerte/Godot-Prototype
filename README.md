# Future Game — esqueleto (Godot 4.7, GDScript)

## Rodar
- Abra `project.godot` no Godot 4.7 e aperte **F5** (versão em texto). O menu à direita mostra o que dá para fazer; também é possível digitar comandos (`ajuda`).
  **Esc** abre a pausa (salvar, carregar, menu principal, pastas, sair).
- Protótipo 2D: abra `src/view2d/map_view.tscn` e aperte **F6** (setas movem; 500 NPCs).
- Testes: `godot --headless --import` (só na primeira vez), depois `godot --headless -s res://tests/run_tests.gd`
- Benchmark: `godot --headless -s res://tools/benchmark.gd`

## Camadas
    content/    .tres: todo o conteúdo (edite no Inspector)
    src/defs/   classes Resource (o "schema")
    src/sim/    regras e estado, sem nenhum Node
    src/ai/     provedores de IA (só geram texto)
    src/text/   interface em texto
    src/view2d/ base para o 2D (MultiMesh, paper doll, mapa)
A apresentação chama `World` e ouve seus signals. Regra de jogo nunca vai na UI.

## Onde está cada sistema
| Sistema | Arquivos |
|---|---|
| Corpo, mutações, editor | `body.gd`, `body_editor.gd` |
| Genética | `genetics.gd`, `content/genes` |
| Itens e mods | `item_instance.gd`, `stats.gd` |
| Magias | `spell_builder.gd`, `effect_system.gd` |
| NPCs e relacionamento | `npc_generator.gd`, `relationship.gd`, `social.gd` |
| Base | `base_grid.gd`, `content/buildings` |
| Escala | `population.gd`, `spatial_hash.gd` |
| Save | `save_system.gd` (JSON, em `user://saves/`) |
| Menus e explicações | `src/text/menus.gd`, `describe.gd` |
| Menu principal, pausa, pastas | `src/text/main.gd`, `folders.gd` |

## Adicionar conteúdo
Duplique um `.tres`, troque o `id` e os campos. Um **tipo novo de efeito** é um handler:
`world.effects.register(&"teleporte", minha_funcao)`.
Uma parte de corpo herdável precisa também entrar em `alleles` do gene do slot.

Preencha `description`: ela aparece nos menus, junto com atributos, "libera" e "bloqueia" (calculados sozinhos).

Partes e mutações liberam ou bloqueiam coisas por **tags**: `body_required_tags` em efeitos e itens,
`body_forbidden_tags` em itens. O nome legível de cada tag fica em `src/sim/tags.gd`.

`tools/build_content.gd` criou o conteúdo inicial e só recria arquivos que faltarem.

## Mods
Pastas em `user://mods/<nome>/` são carregadas depois do jogo base; mesmo `id` sobrescreve.
**Atenção:** `.tres` pode embutir scripts que executam código. Antes de aceitar mods de terceiros,
troque por um formato só de dados (JSON) ou valide os arquivos.

## IA
`ia player2` | `ia local [url]` (llama-server) | `ia http <url> [modelo]` | `ia off`
- Chave de API externa: variável de ambiente `FUTURE_GAME_API_KEY`.
- A IA recebe aparência, personalidade, disposição e memórias; não altera o estado do jogo.
- Sem resposta, o NPC usa o diálogo offline.
- llama.cpp embutido (GDExtension): crie um `AIProvider` e atribua a `ai.provider`.

## Escala e C++/Rust
NPCs não são Nodes. Posição e necessidades ficam em arrays; o LOD atualiza os distantes a cada
4 ou 16 passos. No teste headless, 2000 NPCs custaram ~1 ms por passo de simulação
(sem renderização), então **GDExtension ainda não compensa**. Se o profiler mudar isso,
o alvo é `Population.step`.

## 2D
Peças, mods e itens já têm `visual_layer`/`z_order`. Coloque PNGs em `res://art/<camada>.png`
e use `PaperDoll.show_actor(ator, db)`.

## Decisões que você pode querer mudar
- Editar o corpo na criação reescreve os genes (filhos herdam o que você escolheu).
  Mudanças posteriores só passam aos filhos se a mutação for `heritable`.
- Personagens têm 18+ na criação; romance exige adultos sem parentesco; sem conteúdo sexual.
  Crianças não recebem magia de dano ou mutação.
- Filhos não dependem do sexo dos pais; gestação de 30 dias; 1 ano = 360 dias.
- NPCs distantes se mantêm sozinhos; só moradores dependem da base.

## Ainda não existe
Combate por turnos, IA hostil, inventário de recursos além de materiais, pathfinding,
romance/filhos entre NPCs, arte, editor visual da base e árvores de diálogo com escolhas.
