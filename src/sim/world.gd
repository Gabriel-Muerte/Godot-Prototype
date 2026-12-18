class_name World extends RefCounted
## Fachada da simulação. A apresentação (texto/2D) só chama isto e ouve os signals.
signal message(text: String)
signal day_passed(day: int)
signal child_born(child: Actor)

const STEP_HOURS := 0.25
const DAYS_PER_YEAR := 360.0
const GESTATION_DAYS := 30
const TALK_RADIUS := 6.0
const BASE_POS := Vector2(100, 100)

var db: ContentDB
var rng := RandomNumberGenerator.new()
var player := Actor.new()
var player_pos := BASE_POS
var population: Population
var base: BaseGrid
var effects: EffectSystem
var social: Social
var hours: float = 8.0
var materials: int = 100
var pregnancies: Array[Dictionary] = []   # {due_day, a, b}

func _init(content: ContentDB, seed_value := 1) -> void:
	db = content
	rng.seed = seed_value
	population = Population.new(db)
	base = BaseGrid.new(db)
	effects = EffectSystem.new(db)
	social = Social.new(db)
	player.body = Genetics.express(Genetics.random_genome(db, rng), db, rng)
	player.genome = Genetics.genome_from_body(player.body, db)
	# Ao capturar `self` em lambda, um RefCounted criaria um ciclo; use método.
	effects.effect_applied.connect(_on_effect_applied)

func day() -> int:
	return int(hours / 24.0)

func start(npc_count := 60) -> void:
	for id in [&"faca", &"pistola", &"jaqueta", &"flor", &"soro_felino", &"machado", &"arco",
			&"rifle_precisao", &"capacete", &"botas", &"soro_reptil", &"soro_abissal"]:
		player.inventory.append(ItemInstance.new(id))
	for i in npc_count:
		var npc := NpcGenerator.generate(db, rng)
		var pos := Vector2(rng.randf() * Population.WORLD_SIZE, rng.randf() * Population.WORLD_SIZE)
		if i < 4:  # alguns sempre começam por perto
			pos = player_pos + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
		population.add(npc, pos)

func nearby() -> Array[Actor]:
	return population.nearby(player_pos, TALK_RADIUS)

func residents() -> Array[Actor]:
	return population.actors.filter(func(a: Actor) -> bool: return a.resident)

func advance(amount: float) -> void:
	var remaining := amount
	while remaining > 0.0001:
		var dt := minf(STEP_HOURS, remaining)
		var before := day()
		hours += dt
		remaining -= dt
		population.step(dt, player_pos, base.restore_rates(residents().size()), rng, effects)
		effects.tick(player, dt)
		player.mana_spent = maxf(0.0, player.mana_spent - 10.0 * dt)
		player.damage = maxf(0.0, player.damage - 2.0 * dt)
		if day() != before:
			_new_day()

func _new_day() -> void:
	for def in base.defs():
		materials += int(def.produces.get("materials", 0))
	player.age += 1.0 / DAYS_PER_YEAR
	for npc in population.actors:
		npc.age += 1.0 / DAYS_PER_YEAR
		npc.relationship.daily.clear()
		npc.damage = maxf(0.0, npc.damage - 30.0)
		npc.mana_spent = 0.0
		if npc.resident:
			var happy := population.happiness(npc.id)
			npc.relationship.change(1 if happy > 60.0 else -2 if happy < 30.0 else 0)
	for i in range(pregnancies.size() - 1, -1, -1):
		if day() >= int(pregnancies[i].due_day):
			_birth(pregnancies[i])
			pregnancies.remove_at(i)
	day_passed.emit(day())

func actor_by_id(id: int) -> Actor:
	return player if id == Actor.PLAYER_ID else population.get_actor(id)

func recruit(npc: Actor) -> String:
	var error := social.can_recruit(npc, base.beds() - residents().size(), social.recruit_threshold(player))
	if error != "":
		return error
	npc.resident = true
	population.move_to(npc.id, BASE_POS)
	npc.relationship.remember(&"recrutado", day())
	return "%s agora mora na sua base!" % npc.name

func romance(npc: Actor) -> String:
	var error := social.can_romance(player, npc)
	if error != "":
		return error
	player.partner_id = npc.id
	npc.partner_id = player.id
	npc.relationship.set_flag(&"romance")
	return "Você e %s começam um romance." % npc.name

func plan_child(npc: Actor) -> String:
	if player.partner_id != npc.id:
		return "Vocês precisam estar em um romance."
	var error := social.can_romance(player, npc)
	if error != "":
		return error
	if not pregnancies.is_empty():
		return "Vocês já esperam uma criança."
	pregnancies.append({"due_day": day() + GESTATION_DAYS, "a": player.id, "b": npc.id})
	return "Vocês esperam uma criança. Chega em %d dias." % GESTATION_DAYS

func make_child(a: Actor, b: Actor) -> Actor:
	var child := Actor.new()
	child.name = "Filho(a) de %s e %s" % [a.name, b.name]
	child.age = 0.0
	child.genome = Genetics.crossover(a.genome, b.genome, db, rng)
	child.body = Genetics.express(child.genome, db, rng)
	Genetics.inherit_mutations(a.body, b.body, child.body, db, rng)
	child.parents = [a.id, b.id]
	child.ancestors = child.parents.duplicate()
	for id: int in a.ancestors + b.ancestors:
		if not child.ancestors.has(id):
			child.ancestors.append(id)
	child.relationship.disposition = 60
	return child

func _birth(p: Dictionary) -> void:
	var child := make_child(actor_by_id(int(p.a)), actor_by_id(int(p.b)))
	child.resident = true
	population.add(child, BASE_POS)
	message.emit("Nasceu: %s!" % child.name)
	child_born.emit(child)

const TARGET_RADIUS := 30.0

## Velocidade 10 percorre 20 unidades por hora.
func travel_hours(pos: Vector2) -> float:
	var speed := maxf(1.0, player.stat(&"speed", db))
	return maxf(0.25, player_pos.distance_to(pos) / (2.0 * speed))

## Toque exige estar ao lado; magia com componente "à distância" (e nenhum de toque) alcança mais longe.
func spell_reach(spell: Dictionary) -> float:
	var ranges: Array = spell.components.map(func(c: Dictionary) -> String: return c.range)
	return TARGET_RADIUS if ranges.has("target") and not ranges.has("touch") else TALK_RADIUS

func in_spell_reach(spell: Dictionary, npc: Actor) -> bool:
	return population.positions[npc.id - 1].distance_to(player_pos) <= spell_reach(spell)

## Viaja até uma posição; o tempo passa conforme a distância.
func travel(pos: Vector2) -> float:
	var spent := travel_hours(pos)
	player_pos = pos
	advance(spent)
	return spent

func can_reach(npc: Actor) -> bool:
	return population.positions[npc.id - 1].distance_to(player_pos) <= TALK_RADIUS

func cast(spell: Dictionary, target: Actor) -> String:
	var harmful: bool = spell.components.any(func(c: Dictionary) -> bool:
		var e := db.effect(StringName(c.effect))
		return e != null and e.handler in EffectSystem.HARMFUL)
	if harmful and target != player and not target.is_adult():
		return "Você não pode fazer isso com uma criança."
	var area_radius := 0
	for c: Dictionary in spell.components:
		area_radius = maxi(area_radius, int(c.area))
	var around: Array = []
	if area_radius > 0 and target != player:
		around = population.nearby(population.positions[target.id - 1], area_radius).filter(func(a: Actor) -> bool: return a != target and (a.is_adult() or not harmful))
	return effects.cast(player, spell, target, around)

func _on_effect_applied(caster: Actor, target: Actor, e: SpellEffectDef, magnitude: float) -> void:
	message.emit("%s afeta %s (%d)." % [e.display_name, target.name, int(magnitude)])
	if e.handler == &"mutate":
		_enforce_equipment(target)
	if caster == player and target != player and EffectSystem.HARMFUL.has(e.handler):
		social.harmed(target, day())

func use_item(item: ItemInstance) -> String:
	var def := db.item(item.def_id)
	if def.grants_mutation != &"":
		var error := player.body.add_mutation(def.grants_mutation, db)
		if error == "":
			player.inventory.erase(item)
			_enforce_equipment(player)
		return error if error != "" else "Seu corpo se transforma: %s." % db.mutation(def.grants_mutation).display_name
	if Actor.EQUIP_CATEGORIES.has(def.category):
		var blocked := player.equip_block(item.def_id, db)
		if blocked != "":
			return blocked
		player.equipped[String(def.category)] = item
		return "Você equipa %s." % item.full_name(db)
	return "Não dá para usar isso."

## Uma mutação pode impedir equipamentos já vestidos; eles voltam para a mochila.
func _enforce_equipment(actor: Actor) -> void:
	for slot: String in actor.equipped.keys():
		var item: ItemInstance = actor.equipped[slot]
		var def := db.item(item.def_id)
		var body_tags := actor.body.tags(db)
		if def.body_forbidden_tags.any(func(t: StringName) -> bool: return body_tags.has(t)) or actor.missing_tag(def.body_required_tags, db) != &"":
			actor.equipped.erase(slot)
			if actor == player:
				message.emit("Seu corpo mudou: %s foi desequipado." % item.full_name(db))

func mod_item(item: ItemInstance, mod_id: StringName) -> String:
	var m := db.mod(mod_id)
	if m == null:
		return "Mod desconhecido."
	if materials < m.material_cost:
		return "Faltam materiais (%d)." % m.material_cost
	var error := item.attach(mod_id, db)
	if error != "":
		return error
	materials -= m.material_cost
	return "Instalado: " + item.describe(db)

func build(def_id: StringName, x: int, y: int, rot := false) -> String:
	var def := db.building(def_id)
	if def == null:
		return "Construção desconhecida."
	if materials < def.material_cost:
		return "Faltam materiais (%d)." % def.material_cost
	var error := base.place(def_id, x, y, rot)
	if error != "":
		return error
	materials -= def.material_cost
	return "Construção concluída: %s." % def.display_name
