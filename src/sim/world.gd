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
const BASE_LOCATION_ID := -1
const UNKNOWN_LOCATION_ID := -2

var db: ContentDB
var rng := RandomNumberGenerator.new()
var player := Actor.new()
var player_pos := BASE_POS
var current_location_id: int = BASE_LOCATION_ID
var population: Population
var base: BaseGrid
var effects: EffectSystem
var social: Social
var hours: float = 8.0
var materials: int = 100
var pregnancies: Array[Dictionary] = []   # {due_day, a, b}
var locations: Array[Location] = []
var factions: Dictionary = {}              # id -> Faction
var combat: Combat = null
## Animais avistados onde o jogador está (somem ao viajar)
var sightings: Array[Animal] = []
var livestock: Array[Animal] = []          # animais capturados/domesticados no curral
var breeding: Array[Dictionary] = []       # {due_day, child}
var plots: Array[Plant] = []               # plantas cultivadas
var stash: Array[ItemInstance] = []        # armazém da base (protegido de roubo)
## Emboscadas ao viajar/esperar e invasões da base. A interface liga; os testes de regras ficam determinísticos.
var hazards := false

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
	# Começa com a pistola e a jaqueta equipadas
	player.equipped["weapon"] = player.inventory[1]
	player.equipped["armor"] = player.inventory[2]
	for id in [&"bandagem", &"armadilha"]:
		if db.item(id):
			var starter := ItemInstance.new(id)
			starter.qty = 2
			player.add_item(starter, db)
	for i in npc_count:
		var npc := NpcGenerator.generate(db, rng)
		var pos := Vector2(rng.randf() * Population.WORLD_SIZE, rng.randf() * Population.WORLD_SIZE)
		if i < 4:  # alguns sempre começam por perto
			pos = player_pos + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
		population.add(npc, pos)
	# Depois dos NPCs comuns, para que os primeiros ids continuem perto da base
	generate_content()

func nearby() -> Array[Actor]:
	return population.nearby(player_pos, TALK_RADIUS)

func residents() -> Array[Actor]:
	return population.actors.filter(func(a: Actor) -> bool: return a.resident and not a.dead and not a.captive)

## Gera áreas, facções e bases de facção (também atualiza saves antigos).
func generate_content() -> void:
	if locations.is_empty():
		WorldGenerator.generate(self)

func at_base() -> bool:
	return current_location_id == BASE_LOCATION_ID and player_pos.distance_to(BASE_POS) <= 8.0

## Lugar atual (null se o jogador está fora de um lugar conhecido).
func current_location() -> Location:
	if current_location_id < 0 or current_location_id >= locations.size():
		return null
	return locations[current_location_id]

func faction_of(a: Actor) -> Faction:
	return factions.get(a.faction_id) if a.faction_id >= 0 else null

func faction_members(faction_id: int) -> Array[Actor]:
	var out: Array[Actor] = []
	for a in population.actors:
		if a.faction_id == faction_id and not a.dead:
			out.append(a)
	return out

func prisoners() -> Array[Actor]:
	var out: Array[Actor] = []
	for a in population.actors:
		if a.captive and not a.dead:
			out.append(a)
	return out

## Membros de facção voltam a rondar a base da facção (depois de carregar um save).
func reanchor() -> void:
	for a in population.actors:
		var f := faction_of(a)
		if f and f.location_id >= 0 and not a.captive and not a.resident:
			population.set_anchor(a.id, locations[f.location_id].pos, 6.0)

func current_area() -> AreaDef:
	var loc := current_location()
	if loc:
		return db.area(loc.area_id)
	return db.area(&"planicie")

## Vizinhos acessíveis a partir do lugar atual.
func reachable_neighbors() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if current_location_id == BASE_LOCATION_ID:
		for loc in locations:
			if loc.neighbors.has(BASE_LOCATION_ID):
				out.append(_neighbor_info(loc))
	elif current_location_id >= 0 and current_location_id < locations.size():
		var cur := current_location()
		for neighbor_id in cur.neighbors:
			if neighbor_id == BASE_LOCATION_ID:
				out.append({"id": BASE_LOCATION_ID, "name": "Sua base",
					"hours": travel_hours(BASE_POS), "discovered": true, "kind": &"base"})
			elif neighbor_id >= 0 and neighbor_id < locations.size():
				out.append(_neighbor_info(locations[neighbor_id]))
	return out

func _neighbor_info(loc: Location) -> Dictionary:
	return {
		"id": loc.id,
		"name": loc.name if loc.discovered else "???",
		"hours": travel_hours(loc.pos),
		"discovered": loc.discovered,
		"kind": loc.kind,
	}

## Devolve uma mensagem de erro se o destino não for acessível diretamente.
func can_travel_to(location_id: int) -> String:
	if location_id == current_location_id:
		return "Você já está aqui."
	if location_id == BASE_LOCATION_ID:
		if at_base():
			return "Você já está na base."
		var cur := current_location()
		if cur == null or cur.neighbors.has(BASE_LOCATION_ID):
			return ""
		return "A base não é vizinha deste lugar. Volte por outro caminho."
	if location_id < 0 or location_id >= locations.size():
		return "Local inválido."
	var target := locations[location_id]
	if not target.discovered:
		return "Você ainda não descobriu este lugar."
	if current_location_id == BASE_LOCATION_ID:
		if not target.neighbors.has(BASE_LOCATION_ID):
			return "Este lugar não é vizinho da base. Explore ou passe por áreas intermediárias."
	else:
		var cur := current_location()
		if cur == null or not cur.neighbors.has(location_id):
			return "Não há caminho direto. Use o mapa e passe pelos vizinhos."
	return ""

## Viaja para um lugar vizinho; `location_id == BASE_LOCATION_ID` representa a base.
func travel_to_location(location_id: int) -> String:
	var err := can_travel_to(location_id)
	if err != "":
		return err
	var dest_pos := BASE_POS if location_id == BASE_LOCATION_ID else locations[location_id].pos
	var spent := travel_hours(dest_pos)
	player_pos = dest_pos
	current_location_id = location_id
	sightings.clear()
	advance(spent)
	if hazards and combat == null and not at_base() and rng.randf() < minf(0.35, spent * 0.05):
		var units := EnemyFactory.group(self, rng.randi_range(1, 2))
		message.emit(start_combat(units, false, "Você é emboscado no caminho: %s!" % EnemyFactory.describe_group(units)))
	if location_id == BASE_LOCATION_ID:
		return "Você volta à base (%.1f h)." % spent
	return "Você chega a %s (%.1f h)." % [locations[location_id].name, spent]

## BFS entre lugares descobertos. O caminho inclui o destino e exclui a origem.
func path_between(from_id: int, to_id: int) -> Array[int]:
	if from_id == to_id:
		return []
	var queue: Array = [[from_id]]
	var visited: Dictionary = {from_id: true}
	while not queue.is_empty():
		var path: Array = queue.pop_front()
		var node: int = path.back()
		for neighbor_id in _neighbors_of(node):
			if visited.has(neighbor_id):
				continue
			if neighbor_id != BASE_LOCATION_ID and (neighbor_id < 0 or neighbor_id >= locations.size() or not locations[neighbor_id].discovered):
				continue
			var next_path: Array = path.duplicate()
			next_path.append(neighbor_id)
			if neighbor_id == to_id:
				next_path.pop_front()
				var result: Array[int] = []
				for id in next_path:
					result.append(int(id))
				return result
			visited[neighbor_id] = true
			queue.append(next_path)
	return []

func _neighbors_of(location_id: int) -> Array[int]:
	var out: Array[int] = []
	if location_id == BASE_LOCATION_ID:
		for loc in locations:
			if loc.neighbors.has(BASE_LOCATION_ID):
				out.append(loc.id)
	elif location_id >= 0 and location_id < locations.size():
		out = locations[location_id].neighbors.duplicate()
	return out

func describe_path(path: Array[int]) -> String:
	var names: PackedStringArray = []
	for location_id in path:
		if location_id == BASE_LOCATION_ID:
			names.append("Base")
		elif location_id >= 0 and location_id < locations.size():
			names.append(locations[location_id].name if locations[location_id].discovered else "???")
	return " → ".join(names)

## Bônus ou penalidade que a aparência atual do jogador causa neste NPC.
func appearance_bonus(a: Actor) -> int:
	var f := faction_of(a)
	return f.appearance_opinion(player.body, db) if f else 0

## Confiança + aparência. Calculado na hora: não altera `disposition`.
func attitude(a: Actor) -> int:
	return clampi(a.relationship.disposition + appearance_bonus(a), -100, 100)

func recruit_threshold(a: Actor) -> int:
	return social.recruit_threshold(player) - appearance_bonus(a)

func is_hostile(a: Actor) -> bool:
	# Moradores e prisioneiros já conhecem você: a aparência não os torna hostis
	var seen := a.relationship.disposition if a.resident or a.captive else attitude(a)
	if a.hostile or seen <= -60:
		return true
	var f := faction_of(a)
	return f != null and f.is_hostile()

func is_harmful(spell: Dictionary) -> bool:
	return spell.components.any(func(c: Dictionary) -> bool:
		var e := db.effect(StringName(c.effect))
		return e != null and EffectSystem.HARMFUL.has(e.handler))

func training_multiplier() -> float:
	return 1.0 + 0.5 * minf(2.0, float(base.count_tag(&"treinamento"))) if at_base() else 1.0

func give_xp(amount: int) -> String:
	return "\n".join(Progression.gain_xp(player, amount, db, rng))

func advance(amount: float) -> void:
	var remaining := amount
	while remaining > 0.0001:
		var dt := minf(STEP_HOURS, remaining)
		var before := day()
		hours += dt
		remaining -= dt
		population.step(dt, player_pos, base.restore_rates(residents().size()), rng, effects)
		effects.tick(player, dt)
		player.mana_spent = maxf(0.0, player.mana_spent - player.stat(&"mana_regen", db) * dt)
		var heal := player.stat(&"hp_regen", db) + (3.0 * minf(2.0, float(base.count_tag(&"medicina"))) if at_base() else 0.0)
		player.damage = maxf(0.0, player.damage - heal * dt)
		if day() != before:
			_new_day()
		if combat != null:
			break  # uma emboscada interrompe o que você fazia

func _new_day() -> void:
	for def in base.defs():
		materials += int(def.produces.get("materials", 0))
	player.age += 1.0 / DAYS_PER_YEAR
	for npc in population.actors:
		if npc.dead:
			continue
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
	for text in Farming.new(self).daily():
		message.emit(text)
	for text in Ranch.new(self).daily():
		message.emit(text)
	if hazards:
		_roll_raid()
	day_passed.emit(day())

## Invasão da base: defesa (tag defesa) reduz a chance e protege os materiais.
func _roll_raid() -> void:
	var defense := base.defense_power()
	if combat != null or rng.randf() >= maxf(0.02, 0.12 - 0.02 * defense):
		return
	var units := EnemyFactory.group(self, rng.randi_range(1, 2 + int(player.level / 4.0)))
	if at_base():
		message.emit(start_combat(units, false, "Invasores atacam a base: %s!" % EnemyFactory.describe_group(units)))
	elif defense >= 2:
		message.emit("Invasores rondaram a base, mas as defesas os repeliram.")
	else:
		var lost := int(materials * rng.randf_range(0.08, 0.2))
		materials -= lost
		message.emit("Invasores saquearam a base em sua ausência (-%d materiais). Construa defesas." % lost)

func actor_by_id(id: int) -> Actor:
	return player if id == Actor.PLAYER_ID else population.get_actor(id)

func recruit(npc: Actor) -> String:
	var error := social.can_recruit(npc, base.beds() - residents().size(), recruit_threshold(npc))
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
	sync_current_location()
	sightings.clear()
	advance(spent)
	if hazards and combat == null and pos.distance_to(BASE_POS) > 8.0 and rng.randf() < minf(0.4, spent * 0.05):
		var units := EnemyFactory.group(self, rng.randi_range(1, 2))
		message.emit(start_combat(units, false, "Você é emboscado na estrada: %s!" % EnemyFactory.describe_group(units)))
	return spent

func sync_current_location() -> void:
	if player_pos.distance_to(BASE_POS) <= 8.0:
		current_location_id = BASE_LOCATION_ID
		return
	var nearest_id := UNKNOWN_LOCATION_ID
	var nearest_distance := 8.0
	for loc in locations:
		if not loc.discovered:
			continue
		var distance := player_pos.distance_to(loc.pos)
		if distance <= nearest_distance:
			nearest_distance = distance
			nearest_id = loc.id
	current_location_id = nearest_id

## Esperar com risco de emboscada fora da base.
func wait(amount: float) -> void:
	var left := amount
	while left > 0.0001 and combat == null:
		var chunk := minf(6.0, left)
		advance(chunk)
		left -= chunk
		if combat == null and hazards and not at_base() and rng.randf() < 0.08 * (chunk / 6.0) * (1.0 + current_area().danger):
			var units := EnemyFactory.group(self, rng.randi_range(1, 2))
			message.emit(start_combat(units, false, "Enquanto espera, você é atacado: %s!" % EnemyFactory.describe_group(units)))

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
	var error := effects.cast(player, spell, target, around)
	if error == "":
		for m in Progression.on_cast(player, SpellBuilder.cost_of(spell, db), harmful):
			message.emit(m)
	return error

func _on_effect_applied(caster: Actor, target: Actor, e: SpellEffectDef, magnitude: float) -> void:
	message.emit("%s afeta %s (%d)." % [e.display_name, target.name, int(magnitude)])
	if e.handler == &"mutate":
		_enforce_equipment(target)
	if caster != player or target == player:
		return
	if EffectSystem.HARMFUL.has(e.handler):
		if combat == null and not is_hostile(target):
			player_hurt(target)
	elif e.handler in [&"heal", &"buff", &"regen"]:
		player_helped(target)

func use_item(item: ItemInstance) -> String:
	var def := db.item(item.def_id)
	if def.heal_amount > 0:
		var label := item.full_name(db)
		var toxic := float(item.data.get("toxicity", 0.0)) > 0.5
		player.take_item(item, 1)
		if toxic:
			player.damage = minf(player.stat(&"max_hp", db), player.damage + 10.0)
			return "%s estava tóxica! Você passa mal (-10 de vida)." % label
		player.damage = maxf(0.0, player.damage - def.heal_amount)
		return "Você usa %s (+%d de vida)." % [label, def.heal_amount]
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

# --- combate e consequências sociais --------------------------------------

func start_combat(units: Array, by_player: bool, intro: String) -> String:
	if combat != null:
		return ""
	combat = Combat.new(self, units, by_player)
	combat.finished.connect(_on_combat_finished)
	var hint := "" if player.equipped.has("weapon") else "\n(Você está desarmado: equipe uma arma com 'usar <item#>'.)"
	return "%s\n%s\n(atacar <n> | lancar <magia#> <n> | usar <item#> | fugir)%s" % [intro, combat.describe(), hint]

func _on_combat_finished() -> void:
	combat = null

## O jogador ataca um NPC (qualquer personagem adulto). Ver Combat para as penalidades.
func begin_attack(npc: Actor) -> String:
	if combat != null:
		return "Você já está em combate."
	if npc.dead:
		return "%s já está morto." % npc.name
	if not npc.is_adult():
		return "Você não pode atacar uma criança."
	if npc.captive:
		return "%s está preso e indefeso." % npc.name
	return start_combat([CombatUnit.of_actor(npc, db, true)], true, "Você ataca %s!" % npc.name)

func player_hurt(a: Actor) -> void:
	social.harmed(a, day())
	player.note(&"hurt", 0.5)
	var f := faction_of(a)
	if f:
		f.change(-12)
		for m in faction_members(f.id):
			if m != a:
				m.relationship.change(-8)
				m.relationship.remember(&"agressao", day())
		message.emit("Sua relação com %s piora (%d)." % [f.name, f.rel])

func player_helped(a: Actor) -> void:
	a.relationship.change(a.relationship.diminishing("help", 6))
	a.relationship.remember(&"ajuda", day())
	player.note(&"heal")
	var f := faction_of(a)
	if f:
		f.change(3)
		for m in faction_members(f.id):
			if m != a:
				m.relationship.change(2)
		message.emit("Sua relação com %s melhora (%d)." % [f.name, f.rel])

## Curar/alimentar um NPC. `item`: bandagem ou comida (opcional; sem ele tenta uma magia de cura).
func help(npc: Actor, item: ItemInstance) -> String:
	if npc.dead:
		return "Tarde demais."
	var cured := false
	if npc.damage > 0.0:
		if item != null and db.item(item.def_id).heal_amount > 0:
			npc.damage = maxf(0.0, npc.damage - db.item(item.def_id).heal_amount)
			player.take_item(item, 1)
			cured = true
		else:
			for s: Dictionary in player.spells:
				var e := db.effect(StringName(s.components[0].effect))
				if e and e.handler == &"heal" and effects.cast(player, s, npc, []) == "":
					return "Você cura %s." % npc.name  # o efeito já registra a ajuda
	elif item != null and db.item(item.def_id).category == &"food":
		var i := (npc.id - 1) * population.need_ids.size() + population.need_ids.find("fome")
		if i >= 0 and population.needs[i] < 70.0:
			population.needs[i] = minf(100.0, population.needs[i] + 40.0)
			player.take_item(item, 1)
			cured = true
	if not cured:
		return "%s não precisa de ajuda agora (ou você não tem o que oferecer)." % npc.name
	player_helped(npc)
	return "Você ajuda %s." % npc.name

func player_defeated() -> String:
	combat = null
	var lost := materials / 10
	materials -= lost
	player.damage = player.stat(&"max_hp", db) * 0.5
	player_pos = BASE_POS
	current_location_id = BASE_LOCATION_ID
	advance(12.0)
	return "Você desmaia... Acorda na base horas depois (-%d materiais, vida pela metade)." % lost

func collect_drops(a: Animal, multiplier := 1.0) -> String:
	var def := db.species(a.species)
	var parts: PackedStringArray = []
	for item_id: String in def.drops:
		var range_: Array = def.drops[item_id]
		var attr := float(a.attrs.get("hide" if item_id == "couro" else "meat" if item_id.begins_with("carne") else "vigor", 1.0))
		var qty := roundi(rng.randi_range(int(range_[0]), int(range_[1])) * attr * multiplier * (0.8 + def.size * 0.2))
		if qty > 0 and db.item(StringName(item_id)):
			var it := ItemInstance.new(StringName(item_id))
			it.qty = qty
			player.add_item(it, db)
			parts.append("%s x%d" % [db.item(StringName(item_id)).display_name, qty])
	return "Você obtém: %s." % ", ".join(parts) if not parts.is_empty() else "Nada aproveitável."

## Consequências de derrotar uma unidade. Devolve a experiência ganha.
func resolve_defeat(u: CombatUnit, player_started: bool, out: PackedStringArray) -> int:
	if u.animal:
		out.append("%s foi derrotado. %s" % [u.display_name(), collect_drops(u.animal)])
		return int(10.0 * db.species(u.animal.species).size) + 4
	var a := u.actor
	var dropped: PackedStringArray = []
	for it in a.inventory.duplicate():
		var moved := a.take_item(it, it.qty)
		dropped.append(moved.describe(db))
		player.add_item(moved, db)
	a.equipped.clear()
	out.append("%s é derrotado%s." % [a.name, " e deixa cair: " + "; ".join(dropped) if not dropped.is_empty() else ""])
	if not is_hostile(a):
		# Matar quem não era inimigo pesa muito na facção e em quem o conhecia
		var f := faction_of(a)
		if f:
			f.change(-25)
			for m in faction_members(f.id):
				m.relationship.change(-15)
		if player.partner_id == a.id:
			player.partner_id = -1
		a.dead = true
		out.append("Você tirou uma vida. Os conhecidos de %s não esquecerão." % a.name)
	else:
		capture_or_discard(a, out)
	return 20 * a.level

## Inimigo derrotado: com cela livre (tag prisao) vira prisioneiro e suas habilidades podem ser aprendidas;
## sem cela, ele se vai e as habilidades dele se perdem.
func capture_or_discard(a: Actor, out: PackedStringArray) -> void:
	var cells := base.capacity_of(&"prisao")
	if prisoners().size() < cells:
		a.captive = true
		a.hostile = true
		a.damage = maxf(0.0, a.stat(&"max_hp", db) - 10.0)
		a.relationship.disposition = -20
		if a.id < 0:
			population.add(a, BASE_POS)
		else:
			population.move_to(a.id, BASE_POS)
		out.append("%s é preso na base.%s" % [a.name, " Habilidades para aprender: %d ('aprender %d')." % [a.skills.size(), a.id] if not a.skills.is_empty() else ""])
	else:
		if not a.skills.is_empty():
			out.append("Sem celas livres (construa uma prisão): as %d habilidades de %s se perdem." % [a.skills.size(), a.name])
			a.skills.clear()
		if a.id > 0:
			a.dead = true

func release(npc: Actor) -> String:
	if not npc.captive:
		return "%s não está preso." % npc.name
	npc.captive = false
	npc.hostile = false
	npc.relationship.disposition = maxi(npc.relationship.disposition, 10)
	population.move_to(npc.id, BASE_POS + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6)))
	return "Você liberta %s." % npc.name

# --- armazém ---------------------------------------------------------------

func stash_capacity() -> int:
	return base.capacity_of(&"armazenamento")

func _stash_add(item: ItemInstance) -> bool:
	if item.stackable(db):
		for other in stash:
			if other.can_stack_with(item, db):
				other.qty += item.qty
				return true
	if stash.size() >= stash_capacity():
		return false
	stash.append(item)
	return true

func store(item: ItemInstance, qty: int) -> String:
	if not at_base():
		return "Você precisa estar na base."
	var moved := player.take_item(item, clampi(qty, 1, item.qty))
	if not _stash_add(moved):
		player.add_item(moved, db)
		return "O armazém está cheio (construa mais: tag armazenamento)."
	return "Guardado: %s." % moved.full_name(db)

func retrieve(index: int, qty: int) -> String:
	if not at_base():
		return "Você precisa estar na base."
	if index < 0 or index >= stash.size():
		return "Item inválido (veja 'armazem')."
	var item := stash[index]
	var n := clampi(qty, 1, item.qty)
	var moved: ItemInstance = item
	if item.qty > n:
		item.qty -= n
		moved = ItemInstance.new(item.def_id)
		moved.qty = n
		moved.data = item.data.duplicate(true)
	else:
		stash.remove_at(index)
	player.add_item(moved, db)
	return "Retirado: %s." % moved.full_name(db)

## Produção do rebanho/colheitas: vai para o armazém, se houver espaço; senão com o jogador.
func store_or_carry(item: ItemInstance) -> void:
	if not _stash_add(item):
		player.add_item(item, db)

func add_sighting(a: Animal) -> void:
	sightings.append(a)
	while sightings.size() > 6:
		sightings.pop_front()
