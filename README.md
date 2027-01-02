# Future Game — esqueleto (Godot 4.7, GDScript)

## Rodar
- Abra `project.godot` no Godot 4.7 e aperte **F5** (versão em texto). O menu à direita mostra o que dá para fazer; também é possível digitar comandos (`ajuda`).
  **Esc** abre a pausa (salvar, carregar, menu principal, pastas, sair).
- Protótipo 2D: abra `src/view2d/map_view.tscn` e aperte **F6** (setas movem; 500 NPCs, retrato do jogador e mapa ASCII conectado no canto).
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
| Save (vários slots, renomear) | `save_system.gd` (JSON, em `user://saves/`) |
| Menus e explicações | `src/text/menus.gd`, `describe.gd` |
| Menu principal, pausa, pastas | `src/text/main.gd`, `folders.gd` |
| Facções, tags de facção, bases | `faction.gd`, `faction_generator.gd`, `content/faction_traits`, `world_generator.gd` |
| Inimigos, combate, roubo, saque | `enemy_factory.gd`, `combat.gd`, `combat_unit.gd` |
| Exploração e lugares | `exploration.gd`, `location.gd`, `content/areas` |
| Animais (tags mãe/filhas, temperamento) | `tag_tree.gd`, `animal.gd`, `animal_generator.gd`, `content/tags`, `content/animals` |
| Plantas, cultivo, cruzamento | `plant.gd`, `farming.gd`, `breeding.gd`, `content/plants` |
| Domesticação, criação, abate | `ranch.gd` |
| Nível, treino, habilidades procedurais | `progression.gd`, `skill_generator.gd`, `teaching.gd`, `content/skills` |

## Regras do mundo
Pausa → **Regras do mundo…** (ou `regras` / `regra <nome> <on|off>`). Ficam salvas em cada partida.
- **Survival** — barras de fome, sede e energia; `beber` (poço na base ou área com água), `dormir` (abrigo recupera tudo), comer pelo inventário (cozinha/taverna fazem render mais).
- **Against the Heavens** — facções e animais selvagens hostis; moradores, prisioneiros e domesticados não.
- **Horde** — ataques contra o jogador ganham 4+ reforços.
- **Slow World** — 1,5x a 10x: recuperação, cultivo, produção, animais, gestação e treino. Viagens, sono e barras não mudam.
- **Decaying World** — em 30 a 360 dias somem gente, lugares, facções e recursos. Base, moradores e itens ficam.

**Balanceamento:** em Regras do mundo → Balanceamento (ou `regra <valor> <número>`).

## Atributos
Árvore em `src/sim/attributes.gd` (`TREE`): o principal soma em todos os subs, e o sub comanda a função. `treinar <id>` vale para os dois níveis.
- **Físico** — max_hp, hp_regen, armor, resistance, strength, speed, dexterity, perception.
- **Mental** — spell_power, max_mana, mana_regen, focus, aim, learning, ingenuity, knowledge, green_thumb.
- **Social** — charisma, empathy, animal_handling, bargaining, diplomacy.

## Captura e armadilhas
- Em combate, `capturar <n>` leva um animal enfraquecido para o curral.
- `armadilha colocar` / `armadilha recolher`: pega só animais que fugiriam.

## Sociedade das facções
Cada facção tem peças principais, aceitas e rejeitadas. A lealdade de cada membro depende do corpo dele e define o equipamento.
Rejeitados são exilados, mortos ou escravizados conforme os traços; pais tentam fugir com o filho. Crianças nunca lutam nem podem ser atacadas. Exilados suficientes formam uma facção rival.

Facções rivais fazem cruzadas sozinhas e podem desaparecer; sobreviventes já vistos tendem a virar escravos da vencedora.
Atrocidades geram alianças temporárias contra o autor (inclusive o jogador). Caçar um filhote atrai os adultos.
Descendentes podem nascer diferentes dos pais (atavismo ou mutação).

Código: `faction_politics.gd`, `vendetta.gd`, `faction_society.gd`, `traps.gd`, `world_rules.gd`, `world_decay.gd` e a seção "regras do mundo" de `world.gd`.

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
e use `PaperDoll.show_actor(ator, db)`. Sem PNGs, o jogador usa o PaperDoll desenhado por código.

## 2ª iteração: o que existe agora
Rode `godot --headless -s res://tools/build_content_2.gd` para (re)gerar o conteúdo novo
(não toca no conteúdo da 1ª iteração, só adiciona `tags` às 4 construções originais).

**Menus (sua interface, estendida)** — `menus.gd` ganhou as páginas *Explorar*, *Animais*, *Plantas* e *Evoluir*, e a
página de cada pessoa agora tem Ajudar, Treinar com ela, Aprender habilidades e Atacar. Em combate o menu vira só o
menu de combate (Atacar, Magias, Curar-se, Fugir). A tela de pausa tem "Salvar como…", lista de saves para carregar e
gerenciar (renomear/apagar). Todo botão continua sendo só um comando de texto.

**Inimigos e combate** — `atacar`, `lancar`, `fugir`, `usar` em rodadas. Inimigos aleatórios (saqueadores, ladrões)
aparecem ao explorar, viajar, esperar fora da base e em invasões; ladrões roubam um item e fogem na rodada seguinte.
Ao serem derrotados soltam tudo que carregavam. Armaduras reduzem o dano em proporção (5%/ponto, máx. 80%).
Ajuste de dificuldade: `Combat.ENEMY_POWER`.

**Facções** — cada facção sorteia 2-3 *tags* (`content/faction_traits`). Uma tag pode dar chance maior de usar certos
tipos de item (`item_weights`), de ter certas peças/mutações (`part_chances`/`mutation_chances`; com `all_members` vale
para **todos** os membros) e de ter certas magias (`effect_weights`). Tags de hostilidade opostas não se misturam.
Alguns inimigos avulsos vêm com tag de facção; as bases das facções são geradas com construções escolhidas pelas tags.

**Explorar** — `explorar` abre o menu com mapa ASCII e conexões. `explorar aqui` revela locais vizinhos; só é possível
viajar por caminhos conhecidos, e `ir local <n>` usa a rota conhecida mais curta. `explorar conhecida <n>` também
explora o destino. `aleatorio`, `pessoas` e `inimigos` continuam disponíveis (inimigos por arquétipo, `feras` ou
`faccao <id>`). `locais` lista os lugares descobertos.
O mundo gera áreas (floresta, deserto, lago, ruínas, montanha, pântano, tundra, caverna, ilhota, planície) e bases de
facção (neutras e hostis) que começam *não descobertas*.

**Relações** — atacar qualquer NPC (adulto) piora a relação com ele, com a facção e com os colegas dela
(`World.player_hurt`); curar/ajudar/presentear melhora (`World.player_helped`, comando `ajudar`).
Quem não é hostil se rende com pouca vida; matar um NPC pacífico pesa muito na facção.

**Saves** — `salvar <nome>`, `saves`, `carregar [n|nome]`, `renomear <n|nome> <novo>`, `apagar`. `salvar` sem nome só
regrava o slot atual; um nome já usado por outro slot exige `sobrescrever`. Saves das versões 1 e 2 ainda carregam
(ganham áreas, facções e conexões ao carregar).

**Base** — as construções têm *tags* (`social`, `comida`, `treinamento`, `defesa`, `armazenamento`, `agricultura`,
`pecuaria`, `prisao`, `medicina`, `magia`, `pesquisa`, `descanso`, `producao`) e elas têm efeito: defesa reduz invasões e
ataques de predadores; armazenamento guarda itens a salvo de ladrões; agricultura/pecuária limitam canteiros/animais;
prisão guarda inimigos derrotados; treinamento acelera treino; medicina cura mais rápido; pesquisa acelera cruzamentos.

**Animais** — tags em árvore (`content/tags`): *herbívoro → frutívoro/folívoro/graminívoro*, *carnívoro →
necrófago/piscívoro/insetívoro*. Misturadas a comportamento (territorial, agressivo, calmo, oportunista, tático…)
mudam o temperamento (`TagTree.resolve_traits`). Regras: predadores começam *arredios*, presas *acuadas*; presa em
área que predador mal alcança (`predator_access` baixo) fica *ingênua*; predador em área fria ou com pouca
água/comida tende a ser *tático* (só ataca presa que parece fraca); e 35% dos indivíduos fogem do padrão da espécie.
Caçar, capturar (`armadilha`/isca), domesticar, cruzar com seleção de atributo, abater e produtos do rebanho (ovo, leite, lã).

**Plantas** — frutas/raízes achadas exploradas são plantáveis (guardam seus atributos). `plantar`, `colher`,
`cruzar planta`. Plantas atraem animais (por tag de dieta) e esses atraem seus predadores para a base.

**Nível, treino e habilidades** — XP ao vencer, descobrir e domesticar. Subir de nível dá vida/mana/potência e oferece 3
habilidades **geradas na hora** (`SkillGenerator`) a partir das suas mutações, corpo e hábitos (`Actor.habits`).
Atributos também sobem com o uso (gastar muita mana melhora a regeneração de mana) e treinando (`treinar`).
NPCs têm habilidades próprias e ensinam (`aprender`, `treinar <npc> <atributo>`). Inimigos derrotados só viram
prisioneiros (e podem ensinar) se houver cela livre; sem prisão, as habilidades deles se perdem.

## Ainda não existe
Pathfinding, romance/filhos entre NPCs, arte, editor visual da base, árvores de diálogo com escolhas,
comércio, e estações do ano.
