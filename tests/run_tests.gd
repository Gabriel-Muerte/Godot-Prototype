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
	_new_rules(db)
	_menus(db)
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
