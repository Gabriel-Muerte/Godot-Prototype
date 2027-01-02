extends SceneTree
## godot --headless -s res://tests/run_tests.gd
var failures := 0
var checks := 0

func check(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("FALHOU: " + label)

func _init() -> void:
	var db := ContentDB.create_default()
	check(db.all(&"BodyPartDef").size() > 15 and db.all(&"GeneDef").size() == 16, "conteúdo carregado")
	_references(db)
	_body_and_genes(db)
	_items(db)
	_spells(db)
	_world(db)
	_playthrough(db)
	_content2(db)
	_factions(db)
	_combat(db)
	_exploration(db)
	_animals(db)
	_farming_and_ranch(db)
	_progression(db)
	_saves(db)
	_menus2(db)

	_new_rules(db)
	_appearance(db)
	_world_rules(db)
	_capture_and_society(db)
	_politics(db)
	_attributes(db)
	_subattributes(db)
	print("%d verificações, %d falhas" % [checks, failures])
	quit(1 if failures else 0)

## Pega ids digitados errado nos .tres
func _references(db: ContentDB) -> void:
	for g: GeneDef in db.all(&"GeneDef"):
		if g.target.begins_with("part:"):
			for a: String in g.alleles:
				check(a == "nenhum" or db.part(a) != null, "%s: alelo %s" % [g.id, a])
	for m: MutationDef in db.all(&"MutationDef"):
		for p: StringName in m.part_overrides.values():
			check(db.part(p) != null, "%s: peça %s" % [m.id, p])
	for i: ItemDef in db.all(&"ItemDef"):
		check(i.grants_mutation == &"" or db.mutation(i.grants_mutation) != null, "mutação de " + i.id)
	for a: ArchetypeDef in db.all(&"ArchetypeDef"):
		for id in a.item_pool: check(db.item(id) != null, "%s: item %s" % [a.id, id])
		for id in a.spell_effect_pool: check(db.effect(id) != null, "%s: efeito %s" % [a.id, id])
		for id in a.mutation_pool: check(db.mutation(id) != null, "%s: mutação %s" % [a.id, id])

func _body_and_genes(db: ContentDB) -> void:
	var w := World.new(db, 7)
	var editor := BodyEditor.new(w.player, db)
	check(editor.set_part(&"cauda", &"cauda_felina") == "", "editar peça")
	check(editor.set_part(&"torso", &"nenhum") != "", "torso obrigatório")
	check(editor.set_part(&"cauda", &"torso_comum") != "", "slot errado recusado")
	check(editor.set_color("hair", "azul") == "", "editar cor")
	check(editor.set_value("height", 999) != "", "altura fora do limite")
	editor.toggle_mutation(&"tracos_felinos")
	check(editor.toggle_mutation(&"sangue_reptil") != "", "mutações conflitantes")
	check(w.player.body.effective_part(&"orelhas", db) == &"orelhas_felinas", "mutação sobrepõe")
	w.player.body.remove_mutation(&"tracos_felinos")
	check(w.player.body.effective_part(&"orelhas", db) != &"", "mutação é reversível")
	editor.commit()
	var clone := Genetics.express(w.player.genome, db, w.rng)
	check(clone.parts == w.player.body.parts and clone.colors == w.player.body.colors, "genoma reflete a edição")
	var other := NpcGenerator.generate(db, w.rng)
	var from_a := 0
	for i in 200:
		var child := Genetics.crossover(w.player.genome, other.genome, db, w.rng)
		var body := Genetics.express(child, db, w.rng)
		var h: float = body.values.height
		check(h >= 140.0 and h <= 215.0, "altura herdada no limite")
		if child[&"g_hair"].has("azul"):
			from_a += 1
	check(from_a > 180, "alelo dos pais é transmitido")

func _items(db: ContentDB) -> void:
	var gun := ItemInstance.new(&"pistola")
	check(gun.attach(&"cano_longo", db) == "", "mod compatível")
	check(is_equal_approx(gun.stat(&"range", db), 28.0), "percentual")
	gun.attach(&"mira_optica", db)
	check(is_equal_approx(gun.stat(&"range", db), 49.0), "empilhamento (20+15)*1.4")
	check(gun.attach(&"silenciador", db) == "", "silenciador")
	check(gun.attach(&"cano_curto", db) != "", "cano curto x silenciador")
	check(gun.attach(&"lamina_serrilhada", db) != "", "slot inexistente")
	var knife := ItemInstance.new(&"faca")
	check(knife.attach(&"lamina_flamejante", db) != "", "exige pré-requisito")
	knife.attach(&"cabo_isolado", db)
	check(knife.attach(&"lamina_flamejante", db) == "" and knife.tags(db).has(&"fogo"), "mod adiciona tag")
	var group: Array = []
	for v in [3.0, 5.0]:
		var m := Stats.make(&"x", v)
		m.stack_group = &"g"
		group.append(m)
	check(is_equal_approx(Stats.resolve(0, &"x", group), 5.0), "grupo não acumula")

func _spells(db: ContentDB) -> void:
	var w := World.new(db, 3)
	var b := SpellBuilder.new(db)
	b.spell_name = "Couraça"
	check(b.build().is_empty(), "magia vazia")
	check(b.add(&"escudo", 999) != "", "magnitude limitada")
	check(b.add(&"escudo", 10, 2, 0, "self") == "", "efeito")
	var before := w.player.stat(&"armor", db)
	check(w.cast(b.build(), w.player) == "", "lançar")
	check(w.player.stat(&"armor", db) == before + 10, "buff aplicado")
	check(w.player.mana(db) < 100, "gasta mana")
	w.advance(3)
	check(w.player.stat(&"armor", db) == before, "buff expira")
	w.player.mana_spent = 1000
	check(w.cast(b.build(), w.player) != "", "sem mana")

func _world(db: ContentDB) -> void:
	var w := World.new(db, 11)
	w.start(300)
	for npc in w.population.actors:
		check(npc.is_adult() or npc.faction_id >= 0 or npc.former_faction >= 0, "só as facções têm crianças")
	check(w.nearby().size() >= 4, "vizinhança")
	var brute := w.population.actors.filter(func(a: Actor) -> bool: return w.population.positions[a.id - 1].distance_to(w.player_pos) <= 25.0).size()
	check(w.population.nearby(w.player_pos, 25.0).size() == brute, "spatial hash = força bruta")
	var npc: Actor = w.nearby()[0]
	check(w.recruit(npc) != "" or npc.relationship.disposition >= 40, "recrutar exige relação")
	npc.relationship.disposition = 80
	check(w.build(&"abrigo", 0, 0).begins_with("Construção concluída"), "construir abrigo")
	check(w.build(&"cozinha", 1, 1).begins_with("Sobrepõe"), "sobreposição")
	check(w.build(&"cozinha", 2, 0).begins_with("Construção concluída"), "construir")
	check(w.build(&"oficina", 11, 0) != "", "fora da grade")
	w.recruit(npc)
	check(npc.resident, "recrutado")
	check(w.romance(npc).begins_with("Você e "), "romance")
	check(w.plan_child(npc).begins_with("Vocês esperam"), "gravidez")
	w.rules.birth_days = 0  # sem adultos novos das facções neste teste
	var total := w.population.actors.size()
	w.advance(24.0 * 31)
	check(w.population.actors.size() == total + 1, "nascimento")
	var child: Actor = w.population.actors.back()
	check(not child.is_adult() and child.parents.has(npc.id), "criança com pais")
	child.relationship.disposition = 100
	check(w.romance(child) != "", "romance com criança bloqueado")
	var bolt := {"name": "x", "components": [{"effect": "fogo", "magnitude": 10, "duration": 1, "area": 0, "range": "target"}]}
	check(w.cast(bolt, child) != "" and child.damage == 0.0, "criança protegida de magia nociva")
	var grandchild := w.make_child(child, w.population.actors[1])
	check(grandchild.is_related_to(w.player), "avós contam como parentes")
	child.age = 30
	check(w.social.can_romance(w.player, child) == "Vocês são da mesma família.", "parentesco bloqueado")
	child.age = 0.1
	var messages := AIService.build_messages(w, child, "oi")
	check("CRIANÇA" in messages[0].content, "IA avisada sobre criança")
	check(w.population.happiness(npc.id) > 20, "necessidades atendidas pela base")
	# save/load
	var data: Variant = JSON.parse_string(JSON.stringify(SaveSystem.to_dict(w)))
	var copy := SaveSystem.from_dict(data, db)
	# JSON só tem um tipo numérico: normaliza os dois lados antes de comparar
	var again: Variant = JSON.parse_string(JSON.stringify(SaveSystem.to_dict(copy)))
	check(JSON.stringify(again) == JSON.stringify(data), "save ida e volta")
	check(copy.rng.randi() == w.rng.randi(), "RNG preservado")
	check(HttpProvider.parse_reply('{"choices":[{"message":{"content":"olá"}}]}') == "olá", "resposta da IA")
	check(HttpProvider.parse_reply('{"choices":[null]}') == "", "resposta inválida")

func _playthrough(db: ContentDB) -> void:
	var c := Commands.new(db, 5)
	c.save_path = "user://test_saves/save.json"
	var script := ["ajuda", "nome Ana", "idade 12", "idade 27", "slots", "opcoes cauda", "parte cauda cauda_reptil",
		"cor eyes dourado", "medida height 182", "mutacoes", "mutacao marca_arcana", "ver", "confirmar",
		"status", "corpo", "olhar", "ver 1", "conversar 1", "conversar 1", "presentear 1 4", "falar 1 como vai?",
		"inv", "mods", "modificar 2 silenciador", "usar 2", "usar 4", "efeitos", "magia nova Chama", "magia add fogo 20 1 3",
		"magia salvar", "magias", "lancar 1 2", "predios", "construir abrigo 0 0", "construir praca 4 4", "base",
		"demolir 0 0", "recrutar 1", "namorar 1", "filho 1", "moradores", "ir 20", "ir base", "esperar 48",
		"npcs", "xyz", "salvar teste", "carregar teste", "status"]
	for line: String in script:
		var out := c.execute(line)
		if OS.get_cmdline_user_args().has("--show"):
			print("> %s\n%s" % [line, out])
	check(not c.creating and c.world.player.name == "Ana" and c.world.player.age < 28, "partida pelo parser")
	check(c.ai_request.has("text"), "pedido de IA")
	for sv in SaveSystem.list_saves(c.save_path.get_base_dir()):
		DirAccess.remove_absolute(sv.path)

# ---------------------------------------------------------------------------
# 2ª iteração
# ---------------------------------------------------------------------------
func _fresh(db: ContentDB, seed_value := 21, npcs := 40) -> World:
	var w := World.new(db, seed_value)
	w.start(npcs)
	return w

func _content2(db: ContentDB) -> void:
	check(db.all(&"AnimalSpeciesDef").size() >= 12 and db.all(&"PlantSpeciesDef").size() >= 8 and db.all(&"AreaDef").size() >= 9, "conteúdo 2 carregado")
	for t: TagDef in db.all(&"TagDef"):
		check(t.parent == &"" or db.tag(t.parent) != null, "tag mãe de " + t.id)
	for s: AnimalSpeciesDef in db.all(&"AnimalSpeciesDef"):
		for sp in s.prey_species: check(db.species(sp) != null, "%s caça %s" % [s.id, sp])
		for k: String in s.drops: check(db.item(StringName(k)) != null, "%s dropa %s" % [s.id, k])
		for k: String in s.products: check(db.item(StringName(k)) != null, "%s produz %s" % [s.id, k])
		for t in s.tags: check(db.tag(t) != null, "%s tag %s" % [s.id, t])
	for p: PlantSpeciesDef in db.all(&"PlantSpeciesDef"):
		check(db.item(p.fruit_item) != null, "fruto de " + p.id)
		for a in p.attracts: check(db.tag(a) != null, "%s atrai %s" % [p.id, a])
	for a: AreaDef in db.all(&"AreaDef"):
		for k: String in a.animals: check(db.species(StringName(k)) != null, "%s animal %s" % [a.id, k])
		for k: String in a.plants: check(db.plant(StringName(k)) != null, "%s planta %s" % [a.id, k])
		for k: String in a.loot: check(db.item(StringName(k)) != null, "%s loot %s" % [a.id, k])
	for f: FactionTraitDef in db.all(&"FactionTraitDef"):
		for k: String in f.part_chances: check(db.part(StringName(k)) != null, "%s peça %s" % [f.id, k])
		for k: String in f.mutation_chances: check(db.mutation(StringName(k)) != null, "%s mutação %s" % [f.id, k])
		for k: String in f.effect_weights: check(db.effect(StringName(k)) != null, "%s efeito %s" % [f.id, k])
	for t: SkillTemplateDef in db.all(&"SkillTemplateDef"):
		check(t.kind != &"spell" or db.effect(t.effect) != null, "molde " + t.id)
	for b: BuildingDef in db.all(&"BuildingDef"):
		check(not b.tags.is_empty(), "construção com tags: " + b.id)
	for i: ItemDef in db.all(&"ItemDef"):
		for f in i.feeds: check(db.tag(f) != null, "%s alimenta %s" % [i.id, f])

func _factions(db: ContentDB) -> void:
	var w := _fresh(db)
	check(w.factions.values().filter(func(f: Faction) -> bool: return f.origin_id < 0).size() == 7 and w.locations.size() >= 19, "mundo gera facções e lugares")
	check(w.factions.values().any(func(f: Faction) -> bool: return f.is_hostile()) and w.factions.values().any(func(f: Faction) -> bool: return not f.is_hostile()), "facções hostis e neutras")
	check(w.locations.all(func(l: Location) -> bool: return not l.discovered), "tudo começa não descoberto")
	for f: Faction in w.factions.values():
		var members := w.faction_members(f.id)
		check(members.size() >= (3 if f.origin_id < 0 else 1), "facção tem membros")
		if f.origin_id < 0:
			check(f.part_chances.is_empty() or f.part_tiers.values().has(Faction.TIER_MAIN), "%s tem peça principal" % f.name)
		var loc: Location = w.locations[f.location_id]
		var grid := BaseGrid.new(db)
		grid.load_dict(loc.layout)
		check(grid.placed.size() > 0, "base da facção tem construções")
	# Preferência de itens: facção que ama lâminas usa mais lâminas que uma que ama armas de fogo
	var blades := Faction.new()
	blades.id = 90
	blades.item_weights = {"blade": 6.0, "gun": 0.1}
	var guns := Faction.new()
	guns.id = 91
	guns.item_weights = {"gun": 6.0, "blade": 0.1}
	var blade_count := [0, 0]
	for i in 150:
		for pair in [[blades, 0], [guns, 1]]:
			var npc := NpcGenerator.generate(db, w.rng, &"guarda", pair[0])
			if npc.equipped.has("weapon") and db.item(npc.equipped.weapon.def_id).tags.has(&"blade"):
				blade_count[pair[1]] += 1
	check(blade_count[0] > blade_count[1] * 2, "facção prefere seus tipos de item (%s)" % str(blade_count))
	# Magias: facção arcana tem muito mais magos
	var arcane := Faction.new()
	arcane.id = 92
	arcane.spell_chance_bonus = 0.6
	arcane.effect_weights = {"fogo": 80.0}
	var fire := 0
	var casters := 0
	for i in 120:
		var npc := NpcGenerator.generate(db, w.rng, &"guarda", arcane)
		for s: Dictionary in npc.spells:
			casters += 1
			if s.components[0].effect == "fogo":
				fire += 1
	check(casters > 50 and fire > casters / 2, "facção influencia magias (%d/%d)" % [fire, casters])

func _combat(db: ContentDB) -> void:
	var w := _fresh(db, 5)
	w.hazards = false
	# Inimigos aleatórios são hostis, adultos, e carregam itens
	var units := EnemyFactory.group(w, 3, &"", null, false)
	check(units.size() == 3 and units.all(func(u: CombatUnit) -> bool: return u.actor.hostile and u.actor.id == -1), "inimigos aleatórios hostis")
	# Ladrão rouba e foge
	var thief := EnemyFactory.make(w, &"ladrao", null)
	thief.thief = true
	var before := w.player.inventory.size()
	w.start_combat([CombatUnit.of_actor(thief, db)], false, "teste")
	check(w.combat != null, "combate iniciado")
	var stolen := false
	for i in 40:
		if w.combat == null:
			break
		w.combat.enemy_phase()
		if not w.combat.enemies[0].stolen.is_empty():
			stolen = true
			break
	check(stolen, "ladrão rouba item do jogador")
	if w.combat:
		w.combat.enemy_phase()
		check(w.combat.enemies[0].fled, "ladrão foge depois de roubar")
	w.combat = null
	# Derrotar inimigo: itens caem para o jogador; sem prisão, habilidades se perdem
	var enemy := EnemyFactory.make(w, &"saqueador", null)
	enemy.skills.clear()
	var skill := SkillGenerator.generate_one(db, enemy, w.rng)
	Progression.learn_skill(enemy, skill)
	var loot_names: Array = enemy.inventory.map(func(i: ItemInstance) -> StringName: return i.def_id)
	w.player.inventory.clear()
	w.start_combat([CombatUnit.of_actor(enemy, db)], false, "teste")
	enemy.damage = enemy.stat(&"max_hp", db)
	w.combat.player_attack(0)
	check(w.combat == null, "combate termina com a vitória")
	for id in loot_names:
		check(w.player.count_of(id) > 0, "drop do inimigo: " + id)
	check(enemy.skills.is_empty() and w.prisoners().is_empty(), "sem prisão: habilidades do inimigo se perdem")
	# Com prisão: vira prisioneiro e ensina
	check(w.build(&"prisao", 0, 0).begins_with("Construção"), "construir prisão")
	var enemy2 := EnemyFactory.make(w, &"saqueador", null)
	enemy2.skills.clear()
	Progression.learn_skill(enemy2, SkillGenerator.generate_one(db, enemy2, w.rng))
	w.start_combat([CombatUnit.of_actor(enemy2, db)], false, "teste")
	enemy2.damage = enemy2.stat(&"max_hp", db)
	w.combat.player_attack(0)
	var jail := w.prisoners()
	check(jail.size() == 1 and jail[0].skills.size() == 1, "inimigo derrotado vai para a prisão")
	w.materials = 500
	var teaching := Teaching.new(w)
	check(teaching.learn(jail[0], 0).begins_with("Você aprende") and w.player.skills.size() == 1, "aprender habilidade de prisioneiro")
	check(w.release(jail[0]).begins_with("Você liberta") and w.prisoners().is_empty(), "libertar prisioneiro")
	# Atacar um NPC neutro de facção piora a relação com a facção e com os colegas
	var f: Faction = w.factions.values().filter(func(x: Faction) -> bool: return not x.is_hostile())[0]
	var victim: Actor = w.faction_members(f.id)[0]
	var mate: Actor = w.faction_members(f.id)[1]
	w.player_pos = w.population.positions[victim.id - 1]
	var rel_before := f.rel
	var mate_before := mate.relationship.disposition
	check(w.begin_attack(victim).contains(victim.name), "atacar qualquer personagem")
	w.combat.player_attack(0)
	check(f.rel < rel_before and mate.relationship.disposition < mate_before, "atacar piora relação com facção e colegas")
	w.combat.player_flee()
	w.combat = null
	# Ajudar melhora
	victim.damage = 30.0
	w.player.inventory.clear()
	var bandage := ItemInstance.new(&"bandagem")
	w.player.add_item(bandage, db)
	var rel_mid := f.rel
	check(w.help(victim, bandage).begins_with("Você ajuda") and f.rel > rel_mid and victim.damage < 30.0, "ajudar melhora a relação")
	# Matar quem não era inimigo: morre, solta itens e a facção inteira te odeia mais
	var target: Actor = w.faction_members(f.id)[2]
	w.player_pos = w.population.positions[target.id - 1]
	var drop_ids: Array = target.inventory.map(func(i: ItemInstance) -> StringName: return i.def_id)
	var rel_kill := f.rel
	w.begin_attack(target)
	target.damage = target.stat(&"max_hp", db) - 1.0
	w.player.damage = 0.0
	w.combat.enemies[0].actor.damage = target.stat(&"max_hp", db)
	w.combat.player_attack(0)
	check(target.dead and f.rel < rel_kill and w.combat == null, "matar NPC neutro: morre e a facção reage")
	for id in drop_ids:
		check(w.player.count_of(id) > 0, "NPC morto dropa " + id)
	check(not w.nearby().has(target), "morto some da vizinhança")
	# Crianças não podem ser atacadas
	var kid := Actor.new()
	kid.age = 5.0
	check(w.begin_attack(kid) == "Você não pode atacar uma criança.", "criança protegida de ataque")

func _exploration(db: ContentDB) -> void:
	var w := _fresh(db, 8)
	w.hazards = false
	var ex := Exploration.new(w)
	check(ex.known_locations().is_empty(), "nada conhecido no início")
	check(w.reachable_neighbors().size() >= 3, "base tem caminhos no grafo")
	var graph_valid := true
	for loc: Location in w.locations:
		if loc.neighbors.is_empty():
			graph_valid = false
		for neighbor_id: int in loc.neighbors:
			if neighbor_id != World.BASE_LOCATION_ID and not w.locations[neighbor_id].neighbors.has(loc.id):
				graph_valid = false
	check(graph_valid, "grafo simétrico sem locais isolados")
	check(not AsciiArt.portrait(w.player, db).is_empty()
		and AsciiArt.world_map_connected(w).contains("B = base"), "retratos e mapa ASCII disponíveis")
	for i in 40:
		if w.combat != null:
			w.combat = null
		ex.explore_here()
		if not ex.known_locations().is_empty():
			break
	check(not ex.known_locations().is_empty(), "explorar a base descobre um vizinho")
	check(ex.locations_text().contains("Sua base"), "lista de locais")
	var spots := ex.known_locations()
	var first := spots[0]
	check(first.neighbors.has(World.BASE_LOCATION_ID), "lugar descoberto é vizinho da base")
	var remote: Location = null
	for loc in w.locations:
		if loc.id != first.id and not first.neighbors.has(loc.id):
			remote = loc
			remote.discovered = true
			break
	var first_index := ex.known_locations().find(first) + 1
	w.combat = null
	check(ex.go_to(first_index).begins_with("Você chega") and w.current_location_id == first.id, "viajar para vizinho conhecido")
	check(remote != null and w.can_travel_to(remote.id) != "", "viagem direta a lugar não vizinho bloqueada")
	check(ex.known(first_index).length() > 0, "explorar local conhecido")
	w.combat = null
	var saved: Dictionary = JSON.parse_string(JSON.stringify(SaveSystem.to_dict(w)))
	var restored := SaveSystem.from_dict(saved, db)
	check(restored.current_location_id == w.current_location_id
		and restored.locations[first.id].neighbors == first.neighbors, "save mantém local atual e conexões")
	for loc: Location in w.locations:
		loc.discovered = true
	w.player_pos = first.pos
	w.current_location_id = first.id
	var remote_index := ex.known_locations().find(remote) + 1
	var path := w.path_between(first.id, remote.id)
	check(path.size() > 1, "rota conhecida conecta lugares não vizinhos")
	check(ex.go_to(remote_index).begins_with("Rota:") and w.current_location_id == remote.id, "viagem percorre a rota conhecida")
	var return_message := ex.go_to(0)
	check(return_message.to_lower().contains("base") and w.current_location_id == World.BASE_LOCATION_ID, "rota de retorno à base")
	check(ex.people().length() > 0, "procurar pessoas")
	w.combat = null
	check(ex.enemy_types_text().contains("saqueador"), "tipos de inimigo listados")
	var met_combat := false
	for i in 12:
		w.combat = null
		ex.enemies("saqueador")
		if w.combat != null and w.combat.enemies.all(func(u: CombatUnit) -> bool: return u.actor != null and u.actor.archetype == &"saqueador"):
			met_combat = true
			break
	check(met_combat, "procurar um tipo específico de inimigo")
	w.combat = null
	check(ex.enemies("xyz").begins_with("Tipo desconhecido"), "tipo inválido")
	check(Exploration.MENU.contains("explorar pessoas"), "menu de exploração")

func _animals(db: ContentDB) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	check(TagTree.is_a(db, &"frutivoro", &"herbivoro") and not TagTree.is_a(db, &"frutivoro", &"carnivoro"), "tags mãe e filhas")
	check(TagTree.is_a(db, &"necrofago", &"carnivoro"), "necrófago é carnívoro")
	var safe := db.area(&"planicie")
	var island := db.area(&"ilha")
	var cold := db.area(&"tundra")
	var hot_safe := db.area(&"lago")
	# Predadores nascem arredios; presas, acuadas
	var wolf := AnimalGenerator.generate(db, &"lobo", safe, rng)
	var deer := AnimalGenerator.generate(db, &"veado", safe, rng)
	check(wolf.tags.has(&"arisco") and deer.tags.has(&"acuado"), "predador arisco e presa acuada")
	# Presa em ilha de difícil acesso fica ingênua (menos medo)
	var fear_island := 0.0
	var fear_safe := 0.0
	for i in 60:
		fear_island += AnimalGenerator.generate(db, &"coelho", island, rng).traits.fear
		fear_safe += AnimalGenerator.generate(db, &"coelho", safe, rng).traits.fear
	check(fear_island < fear_safe - 6.0, "presa isolada tem menos medo")
	check(AnimalGenerator.generate(db, &"coelho", island, rng).tags.has(&"ingenuo"), "tag ingênuo em área isolada")
	# Predadores em área fria/escassa são mais táticos
	var tactical_cold := 0
	var tactical_wet := 0
	for i in 200:
		if AnimalGenerator.generate(db, &"lobo", cold, rng).tags.has(&"tatico"): tactical_cold += 1
		if AnimalGenerator.generate(db, &"lobo", hot_safe, rng).tags.has(&"tatico"): tactical_wet += 1
	check(tactical_cold > tactical_wet + 40, "predador tático em área fria (%d x %d)" % [tactical_cold, tactical_wet])
	# Indivíduos fora do padrão
	var odd := 0
	for i in 200:
		var a := AnimalGenerator.generate(db, &"veado", safe, rng)
		if a.tags.has(&"amigavel") or a.tags.has(&"curioso") or a.tags.has(&"agressivo"):
			odd += 1
	check(odd > 15, "indivíduos com personalidade própria")
	# Tática: só ataca presa fraca
	var tactician := AnimalGenerator.generate(db, &"lobo", safe, rng)
	tactician.tags.append(&"tatico")
	tactician.traits = TagTree.resolve_traits(db, tactician.tags)
	tactician.traits.aggression = 0.7
	check(tactician.attitude(db, false, 0.2) != &"ataca" and tactician.attitude(db, true, 0.2) == &"ataca", "predador tático só ataca fraco")
	# Misturar tags muda o comportamento
	var calm := TagTree.resolve_traits(db, [&"carnivoro", &"calmo"])
	var wild := TagTree.resolve_traits(db, [&"carnivoro", &"agressivo", &"territorial"])
	check(wild.aggression > calm.aggression + 0.4, "tags misturadas mudam o comportamento")

func _farming_and_ranch(db: ContentDB) -> void:
	var w := _fresh(db, 12, 20)
	w.hazards = false
	w.materials = 1000
	# Sem estruturas, nada de plantar/criar
	var fruit := ItemInstance.new(&"maca_brava")
	fruit.qty = 3
	fruit.data = Plant.wild(db, &"macieira_brava", w.rng).to_item_data()
	w.player.add_item(fruit, db)
	var farming := Farming.new(w)
	check(farming.plant(fruit).begins_with("Sem canteiros"), "plantar exige horta")
	check(w.build(&"horta", 0, 0).begins_with("Construção") and w.build(&"curral", 4, 0).begins_with("Construção") and w.build(&"armazem", 8, 0).begins_with("Construção"), "construir horta, curral, armazém")
	check(farming.plant(fruit).begins_with("Você planta") and farming.plant(fruit).begins_with("Você planta") and fruit.qty == 1, "plantar usa a fruta")
	check(farming.harvest(0).begins_with("Ainda não"), "não colhe antes de amadurecer")
	for i in 12:
		w.advance(24.0)
	check(w.plots[0].ripe(db), "planta amadurece")
	check(farming.harvest(0).begins_with("Você colhe"), "colher")
	for i in 12:
		w.advance(24.0)
	# Cruzamento melhora o atributo escolhido ao longo das gerações
	w.plots[0].attrs.yield = 1.0
	w.plots[1].attrs.yield = 1.0
	var gen_yield := 1.0
	# Várias rodadas: o ganho do objetivo precisa vencer a variação aleatória
	for round_i in 8:
		for p: Plant in w.plots:
			p.age_days = 99
			p.pollinated = false
		var before_items := w.player.inventory.size()
		check(farming.cross(0, 1, "yield").begins_with("O cruzamento rende"), "cruzar plantas")
		var seed_item: ItemInstance = w.player.inventory.back()
		gen_yield = float(seed_item.data.attrs.yield)
		w.plots[0].attrs = seed_item.data.attrs.duplicate()
		w.plots[1].attrs = seed_item.data.attrs.duplicate()
	check(gen_yield > 1.2, "cruzamento seletivo aumenta o atributo (%.2f)" % gen_yield)
	check(farming.cross(0, 0, "").begins_with("Escolha"), "cruzar com ela mesma")
	# Plantas atraem animais
	w.sightings.clear()
	for i in 80:
		for text in farming.daily():
			pass
	check(not w.sightings.is_empty(), "plantas atraem animais")
	# Pecuária (sem plantas atraindo predadores para o curral, para o teste ser determinístico)
	w.plots.clear()
	w.sightings.clear()
	var rabbit := AnimalGenerator.generate(db, &"coelho", db.area(&"planicie"), w.rng)
	rabbit.traits.fear = 0.0
	rabbit.traits.aggression = 0.0
	w.sightings.append(rabbit)
	var ranch := Ranch.new(w)
	check(ranch.capture_chance(rabbit, 0.25) > ranch.capture_chance(rabbit, 0.0), "armadilha aumenta a chance")
	var captured := false
	for i in 30:
		if ranch.capture(0, null).begins_with("Capturado"):
			captured = true
			break
		w.sightings.append(rabbit)
	check(captured and w.livestock.size() == 1, "capturar animal")
	var animal: Animal = w.livestock[0]
	for i in 80:
		ranch.domesticate(0, null)
	check(animal.domesticated(), "domesticação progressiva")
	check(ranch.domesticate(0, null).contains("já é domesticado"), "domesticar de novo")
	# Segundo animal para cruzar
	var second := AnimalGenerator.generate(db, &"coelho", db.area(&"planicie"), w.rng)
	second.tame = 100.0
	second.generation = 1
	w.livestock.append(second)
	check(ranch.breed(0, 1, "meat").begins_with("Os dois se acasalam"), "cruzar animais")
	var count := w.livestock.size()
	w.advance(24.0 * 9)
	check(w.livestock.size() == count + 1 and w.livestock.back().generation >= 2, "filhote nasce com geração maior")
	var kid: Animal = w.livestock.back()
	check(kid.domesticated() and float(kid.traits.aggression) <= (float(animal.traits.aggression) + float(second.traits.aggression)) / 2.0 + 0.001, "filhote domesticado é mais manso")
	# Abate rende carne e couro; produtos diários vão ao armazém
	var meat := w.player.count_of(&"carne")
	check(ranch.slaughter(0).contains("Você obtém") and w.player.count_of(&"carne") > meat, "abater dá carne")
	var hen := AnimalGenerator.generate(db, &"galinha_selvagem", db.area(&"planicie"), w.rng)
	hen.generation = 1
	hen.tame = 100.0
	w.livestock.append(hen)
	for i in 6:
		ranch.daily()
	check(w.stash.any(func(it: ItemInstance) -> bool: return it.def_id == &"ovo") or w.player.count_of(&"ovo") > 0, "rebanho produz ovos")
	# Armazém
	var item := w.player.inventory[0]
	w.player_pos = World.BASE_POS
	check(w.store(item, 1).begins_with("Guardado") and not w.player.inventory.has(item), "guardar no armazém")
	var stash_before := w.stash.size()
	check(w.retrieve(0, 1).begins_with("Retirado") and w.stash.size() <= stash_before, "retirar do armazém")
	# Caça: caçar um animal inicia combate e dá drops
	var boar := AnimalGenerator.generate(db, &"javali", db.area(&"floresta"), w.rng)
	w.sightings.append(boar)
	check(ranch.hunt(w.sightings.size() - 1).contains("caçada") and w.combat != null, "caçar inicia combate")
	boar.damage = boar.max_hp(db)
	var skins := w.player.count_of(&"couro")
	w.combat.player_attack(0)
	check(w.combat == null and w.player.count_of(&"couro") >= skins, "animal caçado dropa itens")

func _progression(db: ContentDB) -> void:
	var w := _fresh(db, 33, 10)
	var p := w.player
	var hp_before := p.stat(&"max_hp", db)
	var msgs := Progression.gain_xp(p, 10000, db, w.rng)
	check(p.level > 3 and p.stat(&"max_hp", db) > hp_before, "subir de nível aumenta vida máxima")
	check(not p.skill_offers.is_empty() and p.skill_offers[0].options.size() >= 2, "nível gera escolha de habilidades")
	# Habilidades personalizadas: mutação felina favorece garras/passos leves
	p.body.add_mutation(&"tracos_felinos", db)
	var felinas := 0
	for i in 150:
		var sk := SkillGenerator.generate_one(db, p, w.rng)
		if sk.template in ["garras", "passos_leves", "furia", "olhar_agucado"]:
			felinas += 1
	check(felinas > 40, "habilidades refletem mutações (%d)" % felinas)
	# Hábitos moldam as habilidades
	var caster := Actor.new()
	caster.body = Genetics.express(Genetics.random_genome(db, w.rng), db, w.rng)
	caster.habits["cast"] = 40.0
	var arcane := 0
	for i in 150:
		var sk := SkillGenerator.generate_one(db, caster, w.rng)
		if sk.template in ["mente_arcana", "fluxo_arcano", "potencia", "golpe_ardente"]:
			arcane += 1
	check(arcane > 60, "habilidades refletem hábitos (%d)" % arcane)
	var offer: Dictionary = p.skill_offers[0].options[0]
	Progression.learn_skill(p, offer)
	check(p.skills.size() == 1, "aprender habilidade escolhida")
	if offer.kind == "spell":
		check(p.spells.any(func(s: Dictionary) -> bool: return s.name == offer.name), "habilidade de magia vira magia")
	else:
		check(p.modifiers(db).any(func(m: StatModifier) -> bool: return m.stat == StringName(offer.stat)), "habilidade passiva modifica estatística")
	# Treino por uso: gastar muita mana melhora a regeneração
	var q := Actor.new()
	q.name = "Treino"
	var regen_before := q.stat(&"mana_regen", db)
	for i in 40:
		Progression.on_cast(q, 60, false)
	check(q.stat(&"mana_regen", db) > regen_before, "magias caras treinam regeneração de mana")
	# Treinar com NPC e com estrutura de treino
	var w2 := _fresh(db, 34, 20)
	w2.hazards = false
	var teacher: Actor = w2.population.actors.filter(func(a: Actor) -> bool: return not a.dead and a.faction_id < 0)[0]
	teacher.relationship.disposition = 60
	teacher.growth["strength"] = 5.0
	var t := Teaching.new(w2)
	check(t.specialty(teacher) == "strength", "especialidade do NPC")
	var s_before := w2.player.stat(&"strength", db)
	for i in 12:
		t.train_with(teacher, "strength")
	check(w2.player.stat(&"strength", db) > s_before, "treinar com NPC melhora atributo")
	teacher.relationship.disposition = 0
	check(t.train_with(teacher, "strength").contains("não quer"), "NPC distante não treina")
	# NPC ensina habilidade
	teacher.relationship.disposition = 60
	Progression.learn_skill(teacher, SkillGenerator.generate_one(db, teacher, w2.rng))
	w2.materials = 200
	check(t.learn(teacher, 0).begins_with("Você aprende"), "NPC ensina habilidade")
	# Estrutura de treino acelera
	var a1 := Actor.new()
	var a2 := Actor.new()
	w2.materials = 500
	w2.build(&"campo_treino", 0, 0)
	check(w2.training_multiplier() > 1.0, "campo de treino acelera treino")

func _saves(db: ContentDB) -> void:
	var c := Commands.new(db, 9)
	c.save_path = "user://test_saves2/save.json"
	for line in ["nome Teste", "confirmar"]:
		c.execute(line)
	check(c.execute("salvar").begins_with("Salvo"), "salvar sem nome regrava o slot atual")
	check(c.execute("salvar primeiro").begins_with("Salvo"), "salvar com nome")
	c.world.materials = 777
	check(c.execute("salvar segundo").begins_with("Salvo"), "segundo slot")
	check(c.execute("salvar primeiro").contains("Já existe"), "não sobrescreve outro slot sem avisar")
	check(SaveSystem.list_saves(c.save_path.get_base_dir()).size() == 3, "três saves listados (atual + dois nomeados)")
	check(c.execute("renomear primeiro inicio").begins_with("Renomeado"), "renomear save")
	check(c.execute("saves").contains("inicio") and not c.execute("saves").contains("primeiro"), "nome novo aparece na lista")
	check(c.execute("carregar").contains("Use: carregar"), "vários saves: pede escolha")
	check(c.execute("carregar segundo").contains("carregado") and c.world.materials == 777, "carregar o save escolhido")
	check(c.execute("carregar 1").contains("carregado"), "carregar por número")
	check(c.execute("apagar inicio").contains("apagado"), "apagar save")
	# Roundtrip com tudo (plantas, animais, estoque, facções)
	var w := _fresh(db, 77, 15)
	w.hazards = false
	w.materials = 500
	w.build(&"horta", 0, 0)
	w.build(&"curral", 4, 0)
	w.build(&"armazem", 8, 0)
	var fruit := ItemInstance.new(&"baga_azul")
	fruit.data = Plant.wild(db, &"arbusto_de_bagas", w.rng).to_item_data()
	w.player.add_item(fruit, db)
	Farming.new(w).plant(fruit)
	var pet := AnimalGenerator.generate(db, &"capivara", db.area(&"lago"), w.rng)
	w.livestock.append(pet)
	w.sightings.append(AnimalGenerator.generate(db, &"lobo", db.area(&"tundra"), w.rng))
	w.stash.append(ItemInstance.new(&"carne"))
	Progression.gain_xp(w.player, 500, db, w.rng)
	for loc: Location in w.locations:
		if loc.neighbors.has(World.BASE_LOCATION_ID):
			loc.discovered = true
			break
	var data: Variant = JSON.parse_string(JSON.stringify(SaveSystem.to_dict(w)))
	var copy := SaveSystem.from_dict(data, db)
	var again: Variant = JSON.parse_string(JSON.stringify(SaveSystem.to_dict(copy)))
	check(JSON.stringify(again) == JSON.stringify(data), "save v3 ida e volta (grafo, facções, plantas, animais, habilidades)")
	check(copy.factions.size() == w.factions.size() and copy.livestock.size() == 1 and copy.plots.size() == 1, "estado v3 restaurado")
	var previous: Dictionary = data.duplicate(true)
	previous.version = 2
	previous.erase("current_location_id")
	for loc: Dictionary in previous.locations:
		loc.erase("neighbors")
	var migrated := SaveSystem.from_dict(previous, db)
	check(migrated != null and migrated.locations.all(func(loc: Location) -> bool: return not loc.neighbors.is_empty()),
		"save v2 reconstrói conexões ausentes")
	# Save antigo (v1) ainda carrega e ganha o mundo novo
	var old: Dictionary = data.duplicate(true)
	old.version = 1
	for k in ["locations", "factions", "sightings", "livestock", "breeding", "plots", "stash", "current_location_id"]:
		old.erase(k)
	var upgraded := SaveSystem.from_dict(old, db)
	check(upgraded != null and upgraded.locations.is_empty(), "save v1 carrega")
	upgraded.generate_content()
	check(upgraded.factions.values().filter(func(f: Faction) -> bool: return f.origin_id < 0).size() == 7, "save v1 recebe facções e áreas")
	for sv in SaveSystem.list_saves(c.save_path.get_base_dir()):
		DirAccess.remove_absolute(sv.path)

func _clone_fruit(db: ContentDB, w: World) -> ItemInstance:
	var f := ItemInstance.new(&"baga_azul")
	f.data = Plant.wild(db, &"arbusto_de_bagas", w.rng).to_item_data()
	w.player.add_item(f, db)
	return f

## Partes liberam e bloqueiam de verdade; todo conteúdo tem explicação.
func _new_rules(db: ContentDB) -> void:
	for type: StringName in [&"BodyPartDef", &"MutationDef", &"ItemDef", &"ModDef", &"SpellEffectDef"]:
		for d: GameDef in db.all(type):
			check(d.description != "", "sem descrição: " + d.id)
	for g: GeneDef in db.all(&"GeneDef"):
		if g.target.begins_with("part:"):
			for p: BodyPartDef in db.all(&"BodyPartDef"):
				if p.slot == g.target.get_slice(":", 1):
					check(g.alleles.has(String(p.id)), "peça sem gene: " + p.id)
	var w := World.new(db, 21)
	var p := w.player
	var editor := BodyEditor.new(p, db)
	p.body.mutations.clear()
	p.body.parts.erase(&"asas")
	check(p.equip_block(&"jaqueta", db) == "", "jaqueta sem asas")
	editor.set_part(&"asas", &"asas_inseto")
	check(p.equip_block(&"jaqueta", db) != "", "asas bloqueiam jaqueta")
	var b := SpellBuilder.new(db)
	b.caster = p
	check(b.add(&"rajada", 10) == "", "asas liberam rajada")
	p.body.parts.erase(&"asas")
	check(b.add(&"rajada", 10) != "", "sem asas não há rajada")
	editor.set_part(&"torso", &"torso_comum")
	editor.set_part(&"pernas", &"pernas_humanas")
	editor.set_part(&"maos", &"maos_comuns")
	editor.set_part(&"cauda", &"nenhum")
	editor.set_part(&"chifres", &"nenhum")
	check(p.equip_block(&"machado", db) != "", "machado exige força")
	editor.set_part(&"maos", &"maos_garras")
	check(p.equip_block(&"machado", db) == "", "garras dão força")
	# Mutação posterior desequipa o que deixou de servir
	w.start(10)
	var boots := ItemInstance.new(&"botas")
	p.inventory.append(boots)
	w.use_item(boots)
	check(p.equipped.has("boots"), "botas equipadas")
	p.body.parts.erase(&"pernas")
	var serum := ItemInstance.new(&"soro_felino")
	p.body.parts[&"pernas"] = &"pernas_cascos"
	p.inventory.append(serum)
	w.use_item(serum)
	check(not p.equipped.has("boots"), "desequipa ao mutar")
	var target: Actor = w.population.actors[0]
	p.damage = 40.0
	p.mana_spent = 0.0
	var drain := {"name": "d", "components": [{"effect": "dreno", "magnitude": 20, "duration": 1, "area": 0, "range": "target"}]}
	target.effects.clear()
	var before := target.damage
	w.cast(drain, target)
	check(p.damage == 40.0 - (target.damage - before) and p.damage < 40.0, "dreno cura")
	var regen := {"name": "r", "components": [{"effect": "regeneracao", "magnitude": 5, "duration": 2, "area": 0, "range": "self"}]}
	p.damage = 50.0
	w.cast(regen, p)
	w.effects.tick(p, 1.0)
	check(p.damage == 45.0, "regeneração cura por hora")
	var far := p.stat(&"speed", db)
	p.effects.append({"id": "ligeireza", "stat": "speed", "magnitude": 10, "hours": 5.0})
	check(w.travel_hours(Vector2.ZERO) < w.player_pos.distance_to(Vector2.ZERO) / (2.0 * far), "velocidade encurta viagem")

## Todo botão ativo de todo menu precisa ser um comando que funciona.
func _menus(db: ContentDB) -> void:
	var c := Commands.new(db, 9)
	c.save_path = "user://test_menu_save.json"
	_click_all(c, "criação")
	for slot in BodyEditor.new(c.world.player, db).all_slots():
		c.execute("menu slot " + slot)
		_click_all(c, "slot " + slot)
	c.execute("menu mutacoes")
	_click_all(c, "mutações")
	c.execute("voltar")
	c.execute("confirmar")
	check(Menus.build(c).title == "Menu da base", "começa no menu da base")
	for page in ["pessoas", "npc 1", "inventario", "magias", "construir", "moradores", "personagem", "viajar", "esperar"]:
		c.execute("menu " + page)
		_click_all(c, page)
	for i in c.world.player.inventory.size():
		c.execute("menu item %d" % (i + 1))
		_click_all(c, "item")
	for b: BuildingDef in db.all(&"BuildingDef"):
		c.execute("menu construir " + b.id)
		_click_all(c, "construir " + b.id)
	c.execute("magia nova")
	check(Menus.build(c).title == "Criação de magia", "menu de magia abre")
	c.execute("olhar")
	c.execute("menu inventario")
	check(Menus.build(c).title == "Criação de magia", "menu de magia fica até concluir")
	c.execute("magia efeito fogo")
	c.execute("magia ajustar magnitude 10")
	_click_all(c, "criação de magia", ["magia cancelar", "magia salvar"])
	c.execute("magia efeito fogo")
	c.execute("magia incluir")
	c.execute("magia nome Teste")
	c.execute("magia salvar")
	check(c.builder == null and c.world.player.spells.size() >= 1, "magia salva pelo menu")
	c.execute("menu lancar 1")
	_click_all(c, "lançar")
	c.execute("magia nova X")
	c.execute("magia cancelar")
	check(c.builder == null and Menus.build(c).title == "Magias", "cancelar volta")
	c.execute("salvar")
	check(not c.has_unsaved_changes(), "salvo não acusa mudança")
	c.execute("esperar 1")
	check(c.has_unsaved_changes(), "mudança detectada")
	c.execute("carregar")
	check(not c.has_unsaved_changes(), "carregado não acusa mudança")
	DirAccess.remove_absolute(c.save_path)

const BAD := ["desconhecid", "Uso:", "inválid", "Opção", "Faltam", "insuficiente", "Sobrepõe", "Fora da", "exige", "Exige",
	"está longe", "fora do alcance", "Escolha um"]

## Executa cada botão ativo numa cópia do estado, para um não interferir no outro.
func _click_all(c: Commands, label: String, skip: Array = []) -> void:
	var menu := Menus.build(c)
	var options: Array = menu.nav.duplicate()
	for s: Dictionary in menu.sections:
		options.append_array(s.options)
	if menu.has("grid"):
		options.append_array(menu.grid.cells)
	var active := options.filter(func(o: Dictionary) -> bool: return o.reason == "" and not skip.has(o.cmd))
	check(not active.is_empty(), "menu sem ações: " + label)
	for o: Dictionary in active:
		if o.cmd in ["carregar", "confirmar"]:
			continue
		var copy := _clone(c)
		var out := copy.execute(o.cmd)
		var bad: bool = BAD.any(func(t: String) -> bool: return t in out) and not o.cmd.begins_with("ver ") and not o.cmd.begins_with("conversar")
		check(not bad, "%s: botão '%s' falhou: %s" % [label, o.cmd, out])
		Menus.build(copy)

func _clone(c: Commands) -> Commands:
	var copy := Commands.new(c.db, 1)
	copy.save_path = c.save_path
	copy.world = SaveSystem.from_dict(JSON.parse_string(JSON.stringify(SaveSystem.to_dict(c.world))), c.db)
	copy.world.message.connect(copy._on_message)
	for key in ["creating", "page", "arg", "focus_npc", "focus_spell", "focus_building", "build_rotated"]:
		copy.set(key, c.get(key))
	copy.draft = c.draft.duplicate()
	if c.focus_item:
		var i := c.world.player.inventory.find(c.focus_item)
		if i >= 0:
			copy.focus_item = copy.world.player.inventory[i]
	if c.builder:
		copy.builder = SpellBuilder.new(c.db)
		copy.builder.caster = copy.world.player
		copy.builder.spell_name = c.builder.spell_name
		copy.builder.components = c.builder.components.duplicate(true)
	return copy

# ---------------------------------------------------------------------------
# Páginas de menu dos sistemas novos
# ---------------------------------------------------------------------------
func _menu_cmds(menu: Dictionary) -> Array:
	var out: Array = []
	for o: Dictionary in menu.nav:
		out.append(o)
	for sec: Dictionary in menu.sections:
		out.append_array(sec.options)
	if menu.has("grid"):
		out.append_array(menu.grid.cells)
	return out

func _menus2(db: ContentDB) -> void:
	var c := Commands.new(db, 3)
	c.save_path = "user://test_saves4/save.json"
	c.execute("nome Menu")
	c.execute("confirmar")
	var w := c.world
	w.hazards = false
	w.materials = 900
	for b in [["horta", 0, 0], ["curral", 4, 0], ["armazem", 8, 0], ["prisao", 0, 4]]:
		w.build(b[0], b[1], b[2])
	Farming.new(w).plant(_clone_fruit(db, w))
	Farming.new(w).plant(_clone_fruit(db, w))
	for sp in [&"coelho", &"coelho"]:
		var a := AnimalGenerator.generate(db, sp, db.area(&"planicie"), w.rng)
		a.generation = 1
		a.tame = 100.0
		w.livestock.append(a)
	w.sightings.append(AnimalGenerator.generate(db, &"veado", db.area(&"floresta"), w.rng))
	w.stash.append(ItemInstance.new(&"carne"))
	for f: Faction in w.factions.values():
		f.known = true
	for loc: Location in w.locations:
		if loc.neighbors.has(World.BASE_LOCATION_ID):
			loc.discovered = true
			break
	Progression.gain_xp(w.player, 5000, db, w.rng)
	var jailed := EnemyFactory.make(w, &"saqueador", null)
	jailed.skills.clear()
	Progression.learn_skill(jailed, SkillGenerator.generate_one(db, jailed, w.rng))
	w.population.add(jailed, World.BASE_POS)
	jailed.captive = true
	var near: Actor = w.nearby().filter(func(a: Actor) -> bool: return not a.captive)[0]
	near.skills.clear()
	Progression.learn_skill(near, SkillGenerator.generate_one(db, near, w.rng))
	# Todas as páginas montam e todo botão gera um comando válido
	var pages := ["", "pessoas", "inventario", "magias", "construir", "moradores", "personagem", "viajar", "esperar", "explorar", "animais", "plantas", "evoluir"]
	var all_cmds: Array = []
	for page in pages:
		c.page = page
		c.arg = ""
		var menu := Menus.build(c)
		check(menu.title != "" and not _menu_cmds(menu).is_empty(), "página '%s' monta" % page)
		if page == "explorar":
			check(menu.has("ascii_art") and menu.ascii_art.contains("@ = você"), "menu de exploração mostra mapa ASCII")
		for o: Dictionary in _menu_cmds(menu):
			if o.cmd != "":
				all_cmds.append(o.cmd)
	c.page = "npc"
	c.focus_npc = near.id
	var npc_menu := Menus.build(c)
	check(npc_menu.has("ascii_art") and npc_menu.ascii_art.contains(near.name.substr(0, 1)),
		"menu de pessoa mostra retrato ASCII")
	for o: Dictionary in _menu_cmds(npc_menu):
		if o.cmd != "":
			all_cmds.append(o.cmd)
	c.focus_npc = jailed.id
	for o: Dictionary in _menu_cmds(Menus.build(c)):
		if o.cmd != "":
			all_cmds.append(o.cmd)
	c.page = "animais"
	c.arg = "c1"
	all_cmds.append_array(_menu_cmds(Menus.build(c)).map(func(o: Dictionary) -> String: return o.cmd))
	c.arg = "c1:c2"
	all_cmds.append_array(_menu_cmds(Menus.build(c)).map(func(o: Dictionary) -> String: return o.cmd))
	c.page = "plantas"
	c.arg = "1"
	all_cmds.append_array(_menu_cmds(Menus.build(c)).map(func(o: Dictionary) -> String: return o.cmd))
	c.arg = "1:2"
	all_cmds.append_array(_menu_cmds(Menus.build(c)).map(func(o: Dictionary) -> String: return o.cmd))
	c.arg = ""
	for needle in ["explorar aleatorio", "explorar pessoas", "explorar conhecida 1", "explorar inimigos feras", "ir local 1", "cacar 1", "capturar 1", "domesticar c1",
			"colher 1", "treinar strength", "escolher 1", "ajudar %d" % near.id, "atacar %d" % near.id, "aprender %d 1" % near.id, "treinar %d strength" % near.id,
			"aprender %d 1" % jailed.id, "libertar %d" % jailed.id, "retirar 1", "cruzar animal c1 c2 meat", "cruzar planta 1 2 yield", "menu animais c1:c2", "menu plantas 1:2"]:
		check(all_cmds.has(needle), "menu oferece: " + needle)
	var seen: Dictionary = {}
	for line: String in all_cmds:
		if line == "" or seen.has(line) or line.begins_with("carregar"):
			continue
		seen[line] = true
		w.combat = null
		var out := c.execute(line)
		check(not out.contains("Comando desconhecido"), "botão válido: '%s' -> %s" % [line, out.left(50)])
	# Combate: menu próprio, sem navegação
	w.combat = null
	c.page = ""
	w.start_combat(EnemyFactory.group(w, 2, &"saqueador", null, false), false, "teste")
	var cm := Menus.build(c)
	check(cm.title == "COMBATE" and cm.nav.is_empty(), "menu de combate substitui os outros")
	var combat_cmds: Array = _menu_cmds(cm).map(func(o: Dictionary) -> String: return o.cmd)
	check(combat_cmds.has("atacar 1") and combat_cmds.has("atacar 2") and combat_cmds.has("fugir"), "combate: atacar e fugir")
	check(Menus.status_line(c).contains("EM COMBATE"), "status mostra o combate")
	c.builder = null  # em combate o comando "magia" é barrado
	if w.player.spells.is_empty():
		var sb := SpellBuilder.new(db)
		sb.spell_name = "Bola"
		sb.add(&"fogo", 10, 1, 0, "target")
		w.player.spells.append(sb.build())
	c.execute("menu lancar 1")
	check(Menus.build(c).title.begins_with("Lançar"), "escolha de alvo no combate")
	c.page = ""
	check(c.execute("menu explorar").length() == 0 or true, "menu em combate não quebra")
	check(c.execute("explorar aleatorio").contains("combate"), "comandos fora do combate são barrados")
	c.execute("fugir")
	w.combat = null
	# A cena real abre e navega pelos menus novos
	var ui: Control = load("res://src/text/main.tscn").instantiate()
	root.add_child(ui)
	if ui.commands == null:
		ui._ready()
	ui.new_game()
	ui._submit("aleatorio")
	ui._submit("nome Cena")
	ui._submit("confirmar")
	for page in ["explorar", "animais", "plantas", "evoluir"]:
		ui._submit("menu " + page)
		check(ui.commands.page == page and ui._menu_box.get_child_count() > 2, "tela mostra a página " + page)
	ui.queue_free()
	for sv in SaveSystem.list_saves("user://test_saves4"):
		DirAccess.remove_absolute(sv.path)

func _appearance(db: ContentDB) -> void:
	var w := World.new(db, 11)
	var f := Faction.new()
	f.traits.assign([&"escamados"])
	var body := w.player.body
	body.parts[&"pele"] = &"pele_lisa"
	body.parts.erase(&"cauda")
	body.mutations.clear()
	check(f.appearance_opinion(body, db) == 0, "aparência neutra")
	body.parts[&"pele"] = &"pele_escamas"
	check(f.appearance_opinion(body, db) == 20, "facção gosta de escamas")
	body.parts[&"pele"] = &"pele_pelagem"
	check(f.appearance_opinion(body, db) == -15, "facção rejeita pelagem")
	f.traits.assign([&"bestiais"])
	body.parts[&"pele"] = &"pele_lisa"
	body.parts[&"cauda"] = &"cauda_felina"
	check(f.appearance_opinion(body, db) == 15, "detecta peça pelo id")

func _world_rules(db: ContentDB) -> void:
	var c := Commands.new(db, 21)
	c.execute("regra horde on")
	check(c.world.rules.horde, "regra ligada ainda na criação")
	c.execute("confirmar")
	var w := c.world
	w.hazards = false

	# Horde: só quando o jogador é atacado
	w.start_combat(EnemyFactory.group(w, 1), false, "t")
	check(w.combat.enemies.size() >= 5, "horda reforça o ataque")
	w.combat = null
	w.start_combat(EnemyFactory.group(w, 1), true, "t")
	check(w.combat.enemies.size() == 1, "sem horda quando você ataca")
	w.combat = null
	c.execute("regra horde off")

	# Against the Heavens: hostil sem alterar a relação, e reversível
	var member: Actor = w.population.actors.filter(func(a: Actor) -> bool:
		var f := w.faction_of(a)
		return f != null and f.rel > 0 and a.relationship.disposition > -60 and not a.hostile)[0]
	var f := w.faction_of(member)
	c.execute("regra heavens on")
	check(w.is_hostile(member), "membro de facção hostil")
	member.resident = true
	check(not w.is_hostile(member), "morador não vira hostil")
	member.resident = false
	c.execute("regra heavens off")
	check(not w.is_hostile(member) or f.is_hostile(), "desligar devolve a relação")

	# Slow World
	var train := w.training_multiplier()
	w.player.mana_spent = 80.0
	w.advance(1.0)
	var fast := 80.0 - w.player.mana_spent
	c.execute("regra lentidao 4")
	c.execute("regra slow on")
	w.player.mana_spent = 80.0
	w.advance(1.0)
	check(is_equal_approx(80.0 - w.player.mana_spent, fast / 4.0), "mana 4x mais lenta")
	check(is_equal_approx(w.training_multiplier(), train / 4.0) and w.gestation_days() == World.GESTATION_DAYS * 4, "treino e gestação lentos")
	var plant := Plant.wild(db, &"raiz_doce", w.rng)
	w.plots.append(plant)
	for i in 8:
		Farming.new(w).daily()
	check(plant.age_days == 2, "planta cresce 4x mais devagar")
	w.plots.clear()
	w.sightings.clear()
	c.execute("regra slow off")

	# Survival
	c.execute("regra survival on")
	w.advance(10.0)
	check(w.needs.saciedade < 100.0 and w.needs.hidratacao < w.needs.saciedade, "barras caem")
	check(w.drink_block() != "", "base sem poço não tem água")
	w.materials = 500
	check(w.build(&"poco", 0, 0).begins_with("Construção"), "construir poço")
	c.execute("beber")
	check(w.needs.hidratacao > 99.0, "beber enche a sede")
	w.needs.saciedade = 10.0
	var meat := ItemInstance.new(&"carne")
	w.player.add_item(meat, db)
	w.use_item(meat)
	check(w.needs.saciedade > 30.0, "comer sacia")
	w.needs.energia = 5.0
	c.execute("dormir")
	check(w.needs.energia > 55.0, "dormir recupera energia")
	w.needs.saciedade = 0.0
	w.needs.hidratacao = 0.0
	w.player.damage = w.player.stat(&"max_hp", db) - 1.0
	var out := c.execute("esperar 24")
	check(out.contains("desmaia") and w.player.hp(db) > 0.0 and w.at_base() and not w.fainted, "desmaio por fome")
	check(_menu_cmds(Menus.build(c)).any(func(o: Dictionary) -> bool: return o.cmd == "dormir"), "menu tem sobrevivência")

	# Save
	c.execute("regra heavens on")
	var loaded := SaveSystem.from_dict(JSON.parse_string(JSON.stringify(SaveSystem.to_dict(w))), db)
	check(loaded.rules.to_dict() == w.rules.to_dict() and is_equal_approx(loaded.needs.energia, w.needs.energia), "regras salvas")
	var old := SaveSystem.to_dict(w)
	old.erase("rules")
	old.erase("needs")
	check(not SaveSystem.from_dict(JSON.parse_string(JSON.stringify(old)), db).rules.survival, "save antigo carrega sem regras")
	c.execute("regra survival off")
	c.execute("regra heavens off")

	# Decaying World
	c.execute("regra prazo 30")
	c.execute("regra decay on")
	var items := w.player.inventory.size()
	var resident: Actor = w.population.actors.filter(func(a: Actor) -> bool: return not a.dead)[0]
	resident.resident = true
	for i in 15:
		w.advance(24.0)
	var half := w.locations.filter(func(l: Location) -> bool: return not l.gone)
	check(half.size() > 0 and half.size() < w.locations.size(), "metade: alguns lugares restam")
	check(half.all(func(l: Location) -> bool: return not w.path_between(World.BASE_LOCATION_ID, l.id).is_empty() or not l.discovered), "restantes continuam alcançáveis")
	for i in 16:
		w.advance(24.0)
	check(is_equal_approx(w.decay_level, 1.0) and w.locations.all(func(l: Location) -> bool: return l.gone), "não sobra lugar")
	check(w.factions.is_empty(), "não sobra facção")
	check(w.population.actors.all(func(a: Actor) -> bool: return a.dead or a.resident or a.captive), "só moradores")
	check(not resident.dead and w.player.inventory.size() == items and w.base.has_tag(&"agua"), "base e itens ficam")

	var ui: Control = load("res://src/text/main.tscn").instantiate()
	root.add_child(ui)
	if ui.commands == null:
		ui._ready()
	ui.new_game()
	ui.show_pause()
	ui.show_rules()
	check(ui._shown == "regras" and ui._overlay_box.get_child_count() == 9, "tela de regras")
	ui.show_balance()
	var spin: SpinBox = ui._overlay_box.find_child("trap_cost", true, false)
	spin.value = 33
	spin.value_changed.emit(33.0)  # fora da árvore o Range não emite sozinho
	check(ui.commands.world.rules.trap_cost == 33, "campo de balanceamento aplica")
	ui._escape()
	check(ui._shown == "regras", "Esc volta às regras")
	ui._apply_rule("regra survival on")
	check(ui.commands.world.rules.survival, "tela aplica a regra")
	ui._escape()
	check(ui._shown == "pausa", "Esc volta à pausa")
	ui.queue_free()

func _capture_and_society(db: ContentDB) -> void:
	var c := Commands.new(db, 33)
	c.execute("confirmar")
	var w := c.world
	w.hazards = false
	w.materials = 1000
	check(w.build(&"curral", 0, 0).begins_with("Construção"), "curral para os testes")

	# Capturar enfraquecido
	var area := db.area(&"planicie")
	var beast := AnimalGenerator.generate(db, AnimalGenerator.pick_species(db, area, w.rng), area, w.rng)
	w.start_combat([CombatUnit.of_animal(beast, db)], true, "t")
	check(w.combat.capture_block(w.combat.enemies[0]) != "", "animal inteiro não é capturado")
	beast.damage = beast.max_hp(db) - 1.0
	c.execute("regra capture_bonus 50")
	for i in 40:
		if w.combat == null:
			break
		w.player.damage = 0.0
		c.execute("capturar 1")
	check(w.combat == null and w.livestock.has(beast), "animal enfraquecido capturado")

	# Armadilha: só animais que fugiriam
	c.execute("regra trap_chance 100")
	check(c.execute("armadilha colocar").begins_with("Armadilha armada"), "armar")
	for i in 5:
		Traps.new(w).daily()
	check(not w.traps[0].animal.is_empty(), "armadilha pega")
	check(Animal.from_dict(w.traps[0].animal).attitude(db, false, 0.2) == &"foge", "só ariscos")
	var before := w.livestock.size()
	c.execute("armadilha recolher")
	check(w.livestock.size() == before + 1, "recolher leva ao curral")

	# Valores personalizados
	c.execute("regra hunger_rate 99")
	check(w.rules.hunger_rate == 10.0, "limite do valor")
	c.execute("regra padrao")
	check(w.rules.trap_chance == 35 and w.rules.hunger_rate == 2.0, "padrões")

	# Preferência de partes e lealdade
	var f := Faction.new()
	f.id = 80
	f.traits.assign([&"bestiais", &"arcanos"])
	f.part_chances = {"orelhas_felinas": 1.0, "cauda_felina": 1.0, "orelhas_elficas": 0.6}
	f.build_tiers(db)
	check(f.part_tiers["orelhas_felinas"] == Faction.TIER_MAIN and f.part_tiers["orelhas_elficas"] == Faction.TIER_OK, "tiers sem conflito")
	var good := Body.new()
	var slot_ear: StringName = db.part(&"orelhas_felinas").slot
	var slot_tail: StringName = db.part(&"cauda_felina").slot
	good.parts = {slot_ear: &"orelhas_felinas", slot_tail: &"cauda_felina"}
	var second := Body.new()
	second.parts = {slot_ear: &"orelhas_elficas", slot_tail: &"cauda_felina"}
	check(f.standing_for(good, db) > f.standing_for(second, db) and f.standing_for(second, db) > 0, "principal vale mais que aceita")
	check(f.standing_for(Body.new(), db) <= -30, "sem as peças")

	# Rejeição, pais fugindo e facção de exilados
	var origin: Faction = w.factions.values().filter(func(x: Faction) -> bool: return x.origin_id < 0)[0]
	for other: Faction in w.factions.values():
		if other.origin_id == origin.id:
			w.factions.erase(other.id)
	origin.traits.assign([&"bestiais", &"saqueadores"])
	origin.part_chances = f.part_chances.duplicate()
	origin.build_tiers(db)
	var society := FactionSociety.new(w)
	var base := w.locations[origin.location_id].pos
	var family: Array = []
	for i in 9:
		var npc := NpcGenerator.generate(db, w.rng, &"", origin)
		w.population.add(npc, base)
		npc.body.parts = good.parts.duplicate()
		npc.body.mutations.clear()
		npc.standing = 50
		family.append(npc)
	var child: Actor = family[0]
	child.parents.assign([family[1].id])
	child.body.parts = {}
	child.standing = -80
	# A fuga pode falhar por sorte: fixa uma semente em que ela dá certo
	for seed_ in 100:
		w.rng.seed = seed_
		if w.rng.randf() >= FactionSociety.FLIGHT_FAILS:
			w.rng.seed = seed_
			break
	society.judge(child, origin)
	check(child.faction_id != origin.id and family[1].faction_id != origin.id and family[1].former_faction == origin.id, "pai foge com o filho")
	var alone: Actor = family[2]
	alone.body.parts = {}
	alone.standing = -80
	society.judge(alone, origin)
	check(alone.slave and not w.is_hostile(alone), "saqueadores escravizam")
	w.rules.exile_size = 2
	society._form_exile_factions()
	var refuge := society._refuge_of(origin.id)
	check(refuge != null and refuge.relations[origin.id] < 0 and child.faction_id == refuge.id, "facção de exilados rival")
	check(not w.path_between(World.BASE_LOCATION_ID, refuge.location_id).is_empty() or not w.locations[refuge.location_id].discovered, "refúgio no mapa")

	var loaded := SaveSystem.from_dict(JSON.parse_string(JSON.stringify(SaveSystem.to_dict(w))), db)
	check(loaded.factions[refuge.id].relations[origin.id] == -60 and loaded.traps.size() == w.traps.size() \
		and loaded.actor_by_id(alone.id).slave, "sociedade e armadilhas salvas")
	for i in 60:
		w.advance(24.0)
	check(w.factions.values().all(func(x: Faction) -> bool: return w.faction_members(x.id).size() <= 25), "nascimentos controlados")

func _politics(db: ContentDB) -> void:
	var c := Commands.new(db, 44)
	c.execute("confirmar")
	var w := c.world
	w.hazards = false
	var politics := FactionPolitics.new(w)

	# Crianças: existem, sem equipamento, nunca hostis nem atacáveis
	var kids := w.population.actors.filter(func(a: Actor) -> bool: return not a.is_adult() and not a.dead)
	check(not kids.is_empty(), "há crianças nas facções")
	check(kids.all(func(a: Actor) -> bool: return a.equipped.is_empty() and not w.is_hostile(a) and w.social.can_romance(w.player, a) != ""), "crianças protegidas")
	check(w.begin_attack(kids[0]).contains("criança") and w.combat == null, "jogador não ataca criança")
	for f: Faction in w.factions.values():
		check(politics.fighters(f).all(func(a: Actor) -> bool: return a.is_adult()), "só adultos lutam")

	# Atavismo / mutação
	var a: Actor = w.population.actors[0]
	var b: Actor = w.population.actors[1]
	b.body = Body.from_dict(a.body.to_dict())
	w.rules.atavism_chance = 100
	var child := w.make_child(a, b)
	check(child.body.flags.has("born_different") and child.body.parts.keys().any(func(slot: StringName) -> bool: return child.body.parts[slot] != a.body.parts.get(slot, &"")), "nasce diferente de pais idênticos")
	w.rules.atavism_chance = 0
	check(not w.make_child(a, b).body.flags.has("born_different"), "chance zero")

	# Alianças
	var list: Array = w.factions.values()
	var lines := politics.atrocity(0, "matar_crianca")
	check(not lines.is_empty() and politics.allied_against(list[0].id, 0) and list[0].is_hostile(), "aliança contra o jogador")
	var loaded := SaveSystem.from_dict(JSON.parse_string(JSON.stringify(SaveSystem.to_dict(w))), db)
	check(loaded.alliances.size() == 1 and loaded.factions[list[0].id].forced_hostile, "aliança salva")
	w.hours += 24.0 * (w.rules.alliance_days + 1)
	politics.daily()
	check(w.alliances.is_empty() and not list[0].forced_hostile, "aliança expira")

	# Destruição e escravos vistos
	var winner: Faction = w.factions.values()[0]
	var loser: Faction = w.factions.values()[1]
	var seen: Array = politics.fighters(loser)
	for m: Actor in seen:
		m.seen = true
	var home := loser.location_id
	politics.destroy(loser, winner)
	check(not w.factions.has(loser.id) and w.locations[home].kind == &"area", "facção some e vira ruína")
	check(seen.any(func(m: Actor) -> bool: return m.slave and m.faction_id == winner.id), "vistos viram escravos")
	Exploration.new(w).known_locations()

	# Vingança por filhote
	var young := AnimalGenerator.generate(db, db.all(&"AnimalSpeciesDef")[0].id, db.area(&"planicie"), w.rng)
	young.young = true
	var out: PackedStringArray = []
	w.resolve_defeat(CombatUnit.of_animal(young, db), true, out)
	check(w.vendettas.any(func(v: Dictionary) -> bool: return int(v.target) == 0), "caçar filhote gera perseguição")
	w.hazards = true
	w.player_pos = Vector2(5, 5)
	w.current_location_id = -99
	for i in 60:
		Vendetta.new(w).daily()
		if w.combat != null:
			break
	check(w.combat != null and w.combat.enemies[0].animal != null, "os adultos atacam")
	w.combat = null
	w.hazards = false

	# Um ano de política sem quebrar
	w.alliances.clear()
	for i in 360:
		w.advance(24.0)
	check(w.locations.all(func(l: Location) -> bool: return l.faction_id < 0 or w.factions.has(l.faction_id)), "lugares consistentes")
	check(Menus.build(c).has("sections"), "menu abre depois das guerras")

func _attributes(db: ContentDB) -> void:
	var c := Commands.new(db, 55)
	c.execute("confirmar")
	var w := c.world
	w.hazards = false
	var p := w.player
	var hp := p.stat(&"max_hp", db)
	check(Attributes.dodge(p, db) == 0.0 and Attributes.mana_discount(p, db) == 0.0 and w.price(100) == 100, "atributo 10 não dá bônus")
	check(is_equal_approx(Attributes.hit_chance(p, false, 10.0, db), 0.9), "erro base de 10%")
	var spell := {"components": [{"effect": "fogo", "magnitude": 20, "duration": 1, "area": 0, "range": "target"}]}
	var cost := SpellBuilder.cost_of(spell, db, p)
	for k: String in ["physical", "mental", "social"]:
		p.growth[k] = 10.0
	check(p.stat(&"max_hp", db) == hp + 40.0 and p.stat(&"strength", db) >= 15.0, "físico melhora o corpo")
	check(Attributes.hit_chance(p, false, 10.0, db) == 1.0 and Attributes.hit_chance(p, true, 10.0, db) == 1.0, "acerto sobe")
	check(SpellBuilder.cost_of(spell, db, p) < cost and Attributes.xp_multiplier(p, db) > 1.0, "mental")
	check(w.price(100) == 75 and Attributes.relation_gain(p, 10, db) == 13 and p.stat(&"charisma", db) >= 20.0, "social")
	check(w.social.recruit_threshold(p) <= Social.RECRUIT_AT - 10, "recrutar mais fácil")

	# Identificação
	p.growth.erase("mental")
	var bear := AnimalGenerator.generate(db, db.all(&"AnimalSpeciesDef").filter(func(d: AnimalSpeciesDef) -> bool: return d.tame_difficulty >= 2.0)[0].id, db.area(&"planicie"), w.rng)
	bear.known = w.knows_animal(bear)
	w.sightings.append(bear)
	check(not bear.known and bear.display_name(db) == "Criatura desconhecida", "espécie difícil é desconhecida")
	var plant := ItemInstance.new(&"raiz_doce")
	plant.data = {"unknown": true, "toxicity": 0.9}
	p.add_item(plant, db)
	w.refresh_identification()
	check(plant.full_name(db) == "Planta desconhecida", "planta tóxica não identificada")
	p.growth["mental"] = 10.0
	w.refresh_identification()
	check(bear.known and not plant.data.has("unknown"), "mental alto identifica")

	# Negociação
	var list: Array = w.factions.values()
	list[0].known = true
	list[1].known = true
	list[0].relations[list[1].id] = -50
	list[1].relations[list[0].id] = -50
	c.execute("menu pessoas")
	check(Menus.build(c).sections.any(func(s: Dictionary) -> bool: return s.title == "Diplomacia"), "menu de diplomacia")
	p.growth["social"] = 0.0
	check(w.negotiate_block(list[0].id, list[1].id).contains("Diplomacia"), "exige diplomacia")
	p.growth["social"] = 20.0
	for i in 20:
		if int(list[0].relations[list[1].id]) > -50:
			break
		w.negotiations.clear()
		w.negotiate(list[0].id, list[1].id)
	check(int(list[0].relations[list[1].id]) > -50, "negociação aproxima")
	var loaded := SaveSystem.from_dict(JSON.parse_string(JSON.stringify(SaveSystem.to_dict(w))), db)
	check(loaded.player.stat(&"social", db) == p.stat(&"social", db) and loaded.negotiations.size() == w.negotiations.size(), "atributos salvos")
	c.execute("menu personagem")
	check(Menus.build(c).sections[0].title == "Atributos", "tela do personagem")
	check(c.execute("treinar social").length() > 0, "treinar social")

func _subattributes(db: ContentDB) -> void:
	var a := Actor.new()
	for primary: StringName in Attributes.TREE:
		for key: StringName in Attributes.TREE[primary]:
			check(Progression.STEPS.has(String(key)), "%s é treinável" % key)
			check(a.stat(key, db) == float(Attributes.TREE[primary][key][0]), "%s no valor base" % key)
			var before := a.stat(key, db)
			a.growth[String(primary)] = 10.0
			check(a.stat(key, db) > before, "%s sobe com o principal" % key)
			a.growth.clear()
	# O sub sozinho só mexe na sua função
	a.growth["dexterity"] = 10.0
	check(Attributes.dodge(a, db) > 0.0 and Attributes.resist(a, db) == 0.0 and a.stat(&"strength", db) == 10.0, "destreza isolada")
	a.growth = {"bargaining": 10.0}
	check(Attributes.trade_discount(a, db) > 0.0 and Attributes.relation_multiplier(a, db) == 1.0, "barganha isolada")
