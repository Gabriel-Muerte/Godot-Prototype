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
	check(db.all(&"BodyPartDef").size() > 15 and db.all(&"GeneDef").size() == 14, "conteúdo carregado")
	_references(db)
	_body_and_genes(db)
	_items(db)
	_spells(db)
	_world(db)
	_playthrough(db)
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
		check(npc.is_adult(), "NPC gerado é adulto")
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
	c.save_path = "user://test_save.json"
	var script := ["ajuda", "nome Ana", "idade 12", "idade 27", "slots", "opcoes cauda", "parte cauda cauda_reptil",
		"cor eyes dourado", "medida height 182", "mutacoes", "mutacao marca_arcana", "ver", "confirmar",
		"status", "corpo", "olhar", "ver 1", "conversar 1", "conversar 1", "presentear 1 4", "falar 1 como vai?",
		"inv", "mods", "modificar 2 silenciador", "usar 2", "usar 4", "efeitos", "magia nova Chama", "magia add fogo 20 1 3",
		"magia salvar", "magias", "lancar 1 2", "predios", "construir abrigo 0 0", "construir praca 4 4", "base",
		"demolir 0 0", "recrutar 1", "namorar 1", "filho 1", "moradores", "ir 20", "ir base", "esperar 48",
		"npcs", "xyz", "salvar", "carregar", "status"]
	for line: String in script:
		var out := c.execute(line)
		if OS.get_cmdline_user_args().has("--show"):
			print("> %s\n%s" % [line, out])
	check(not c.creating and c.world.player.name == "Ana" and c.world.player.age < 28, "partida pelo parser")
	check(c.ai_request.has("text"), "pedido de IA")
	DirAccess.remove_absolute(c.save_path)
