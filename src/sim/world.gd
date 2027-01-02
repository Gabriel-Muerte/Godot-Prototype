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
# --- regras do mundo --------------------------------------------------------
var rules := WorldRules.new()
## Barras do modo Survival (100 = satisfeito)
var needs := {"saciedade": 100.0, "hidratacao": 100.0, "energia": 100.0}
## A vida chegou a zero por fome ou sede; resolvido ao fim do comando (ver `collapse`)
var fainted := false
var sleeping := false
## Decaying World: 0 = mundo inteiro, 1 = só resta a base
var decay_level := 0.0
var produce_progress := 0.0
## Armadilhas armadas: {location, animal (vazio enquanto nada caiu)}
var traps: Array[Dictionary] = []
## Alianças temporárias: {members: [ids], against: id da facção (0 = jogador), until: dia}
var alliances: Array[Dictionary] = []
## Animais atrás de vingança: {species, target (0 = jogador, senão id do NPC), until: dia}
var vendettas: Array[Dictionary] = []
## Espécies de animais já conhecidas de perto
var identified: Dictionary = {}
## Par de facções "a-b" -> dia em que pode ser negociado de novo
var negotiations: Dictionary = {}
const LOW_NEED := 20.0

func _init(content: ContentDB, seed_value := 1) -> void:
	db = content
	rng.seed = seed_value
	population = Population.new(db)
	base = BaseGrid.new(db)
	effects = EffectSystem.new(db)
	effects.rng = rng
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
	var out := population.nearby(player_pos, TALK_RADIUS)
	for a in out:
		a.seen = true
	return out

func residents() -> Array[Actor]:
	return population.actors.filter(func(a: Actor) -> bool: return a.resident and not a.dead and not a.captive)

## Gera áreas, facções e bases de facção (também atualiza saves antigos).
func generate_content() -> void:
	if locations.is_empty():
		WorldGenerator.generate(self)
	apply_rules()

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
			if loc.neighbors.has(BASE_LOCATION_ID) and not loc.gone:
				out.append(_neighbor_info(loc))
	elif current_location_id >= 0 and current_location_id < locations.size():
		var cur := current_location()
		for neighbor_id in cur.neighbors:
			if neighbor_id == BASE_LOCATION_ID:
				out.append({"id": BASE_LOCATION_ID, "name": "Sua base",
					"hours": travel_hours(BASE_POS), "discovered": true, "kind": &"base"})
			elif neighbor_id >= 0 and neighbor_id < locations.size() and not locations[neighbor_id].gone:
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
	if target.gone:
		return "Este lugar não existe mais."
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
	if hazards and combat == null and not fainted and not at_base() and rng.randf() < minf(0.35, spent * 0.05) * abundance():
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
			if neighbor_id != BASE_LOCATION_ID and (neighbor_id < 0 or neighbor_id >= locations.size() or not locations[neighbor_id].discovered or locations[neighbor_id].gone):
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
	# Crianças nunca contam como inimigas
	if not a.is_adult():
		return false
	# Moradores e prisioneiros já conhecem você: a aparência não os torna hostis
	var seen := a.relationship.disposition if a.resident or a.captive else attitude(a)
	if a.hostile or seen <= -60:
		return true
	var f := faction_of(a)
	if f == null or a.slave and not a.resident:
		return false
	# Quem já está na sua base não é afetado por "Against the Heavens"
	return f.rel <= Faction.HOSTILE_AT if a.resident or a.captive else f.is_hostile()

func is_harmful(spell: Dictionary) -> bool:
	return spell.components.any(func(c: Dictionary) -> bool:
		var e := db.effect(StringName(c.effect))
		return e != null and EffectSystem.HARMFUL.has(e.handler))

func training_multiplier() -> float:
	var bonus := 1.0 + 0.5 * minf(2.0, float(base.count_tag(&"treinamento"))) if at_base() else 1.0
	return bonus / rules.time_factor()

func give_xp(amount: int) -> String:
	return "\n".join(Progression.gain_xp(player, roundi(amount * Attributes.xp_multiplier(player, db)), db, rng))

func advance(amount: float) -> void:
	var remaining := amount
	while remaining > 0.0001:
		var dt := minf(STEP_HOURS, remaining)
		var before := day()
		hours += dt
		remaining -= dt
		population.step(dt, player_pos, base.restore_rates(residents().size()), rng, effects)
		effects.tick(player, dt)
		var slow := rules.time_factor()
		var starving := rules.survival and _drain_needs(dt)
		if not (rules.survival and needs.energia <= 0.0):
			player.mana_spent = maxf(0.0, player.mana_spent - player.stat(&"mana_regen", db) * dt / slow)
		var heal := player.stat(&"hp_regen", db) + (3.0 * minf(2.0, float(base.count_tag(&"medicina"))) if at_base() else 0.0)
		if not starving:
			player.damage = maxf(0.0, player.damage - heal * dt / slow)
		if day() != before:
			_new_day()
		if combat != null:
			break  # uma emboscada interrompe o que você fazia
		if fainted:
			break

func _new_day() -> void:
	for def in base.defs():
		produce_progress += int(def.produces.get("materials", 0)) / rules.time_factor()
	var produced := int(produce_progress + 0.0001)
	materials += produced
	produce_progress -= produced
	player.age += 1.0 / DAYS_PER_YEAR
	for npc in population.actors:
		if npc.dead:
			continue
		npc.age += 1.0 / DAYS_PER_YEAR
		npc.relationship.daily.clear()
		npc.damage = maxf(0.0, npc.damage - 30.0 / rules.time_factor())
		npc.mana_spent *= 1.0 - 1.0 / rules.time_factor()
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
	for text in Traps.new(self).daily():
		message.emit(text)
	for text in FactionSociety.new(self).daily():
		message.emit(text)
	for text in FactionPolitics.new(self).daily():
		message.emit(text)
	for text in Vendetta.new(self).daily():
		message.emit(text)
	if rules.decay:
		WorldDecay.new(self).daily()
	if hazards:
		_roll_raid()
	day_passed.emit(day())

## Invasão da base: defesa (tag defesa) reduz a chance e protege os materiais.
func _roll_raid() -> void:
	var defense := base.defense_power()
	if combat != null or rng.randf() >= maxf(0.02, 0.12 - 0.02 * defense) * abundance():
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
	pregnancies.append({"due_day": day() + gestation_days(), "a": player.id, "b": npc.id})
	return "Vocês esperam uma criança. Chega em %d dias." % gestation_days()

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
	_born_different(child)
	return child

## Chance pequena de atavismo (traço de um antepassado) ou mutação: uma parte que
## nenhum dos pais tem, mesmo que eles sejam fisicamente idênticos.
func _born_different(child: Actor) -> void:
	if rng.randf() >= rules.atavism_chance / 100.0:
		return
	var parents: Array = child.parents.map(func(id: int) -> Actor: return actor_by_id(id)).filter(func(p: Actor) -> bool: return p != null)
	var differs := func(part: BodyPartDef) -> bool:
		return parents.all(func(p: Actor) -> bool: return p.body.parts.get(part.slot, &"") != part.id)
	var options: Array = []
	for id: int in child.ancestors:
		var old := actor_by_id(id)
		if old == null or child.parents.has(id):
			continue
		for part_id: StringName in old.body.parts.values():
			var part := db.part(part_id)
			if part and differs.call(part):
				options.append(part)
	var atavism := not options.is_empty()
	if not atavism:
		options = db.all(&"BodyPartDef").filter(func(part: BodyPartDef) -> bool:
			return not part.slot in [&"cabelo", &"olhos"] and differs.call(part))
	if options.is_empty():
		return
	var chosen: BodyPartDef = options[rng.randi() % options.size()]
	child.body.parts[chosen.slot] = chosen.id
	child.genome = Genetics.genome_from_body(child.body, db)
	child.body.flags["born_different"] = "atavismo" if atavism else "mutação"

func _birth(p: Dictionary) -> void:
	var child := make_child(actor_by_id(int(p.a)), actor_by_id(int(p.b)))
	child.resident = true
	population.add(child, BASE_POS)
	var odd: String = child.body.flags.get("born_different", "")
	message.emit("Nasceu: %s!%s" % [child.name, " Veio diferente dos pais (%s)." % odd if odd != "" else ""])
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
	if hazards and combat == null and not fainted and pos.distance_to(BASE_POS) > 8.0 and rng.randf() < minf(0.4, spent * 0.05) * abundance():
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
		if not loc.discovered or loc.gone:
			continue
		var distance := player_pos.distance_to(loc.pos)
		if distance <= nearest_distance:
			nearest_distance = distance
			nearest_id = loc.id
	current_location_id = nearest_id

## Esperar com risco de emboscada fora da base.
func wait(amount: float) -> void:
	var left := amount
	while left > 0.0001 and combat == null and not fainted:
		var chunk := minf(6.0, left)
		advance(chunk)
		left -= chunk
		if combat == null and hazards and not fainted and not at_base() and rng.randf() < 0.08 * (chunk / 6.0) * (1.0 + current_area().danger) * abundance():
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
		for m in Progression.on_cast(player, SpellBuilder.cost_of(spell, db, player), harmful):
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
		item.data.erase("unknown")  # provar revela o que era
		label = item.full_name(db)
		player.take_item(item, 1)
		if toxic and Attributes.resist(player, db) > 0.0 and rng.randf() < Attributes.resist(player, db):
			return "%s era tóxica, mas seu corpo resiste." % label
		if toxic:
			player.damage = minf(player.stat(&"max_hp", db), player.damage + 10.0)
			return "%s estava tóxica! Você passa mal (-10 de vida)." % label
		player.damage = maxf(0.0, player.damage - def.heal_amount)
		return "Você usa %s (+%d de vida).%s" % [label, def.heal_amount, _eat(def)]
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
	Progression.train(player, "ingenuity", 1.0)
	return "Instalado: " + item.describe(db) + _save_materials(m.material_cost)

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
	Progression.train(player, "ingenuity", 2.0)
	return "Construção concluída: %s." % def.display_name + _save_materials(def.material_cost)

# --- combate e consequências sociais --------------------------------------

func start_combat(units: Array, by_player: bool, intro: String) -> String:
	if combat != null:
		return ""
	if rules.horde and not by_player:
		var extra := _horde(units)
		if not extra.is_empty():
			units = units + extra
			intro += "\nUma horda se junta ao ataque: mais %d inimigos!" % extra.size()
	combat = Combat.new(self, units, by_player)
	combat.finished.connect(_on_combat_finished)
	if rng.randf() < Attributes.advantage(player, db):
		combat.advantage = true
		intro += "\nVocê os percebe antes e sai em vantagem."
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
		# Quem é rival da facção gosta de vê-la apanhar
		for rival_id: int in f.relations:
			if factions.has(rival_id) and int(f.relations[rival_id]) < 0:
				factions[rival_id].change(3)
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
	_recover_needs()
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
		if u.animal.young:
			Vendetta.new(self).start(u.animal.species, 0)
			out.append("Era um filhote. Os adultos da espécie não vão esquecer seu cheiro.")
		Vendetta.new(self).defeated(u.animal.species)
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
		for text in FactionPolitics.new(self).atrocity(0, "assassinato"):
			message.emit(text)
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

# --- regras do mundo --------------------------------------------------------

## Liga/desliga uma regra ou ajusta um valor. Use sempre isto, para os efeitos colaterais valerem.
func set_rule(key: String, value: Variant) -> void:
	if key == "survival" and value and not rules.survival:
		needs = {"saciedade": 100.0, "hidratacao": 100.0, "energia": 100.0}
	rules.set(key, value)
	apply_rules()

func apply_rules() -> void:
	for f: Faction in factions.values():
		f.forced_hostile = rules.heavens or FactionPolitics.new(self).allied_against(f.id, 0)
## 1 no mundo inteiro, 0 quando o Decaying World já levou tudo.
func abundance() -> float:
	return 1.0 - decay_level

func gestation_days() -> int:
	return roundi(GESTATION_DAYS * rules.time_factor())

## Consome as barras; devolve true se fome ou sede estão ferindo o jogador.
func _drain_needs(dt: float) -> bool:
	var hurt := 0.0
	var rates := {"saciedade": rules.hunger_rate, "hidratacao": rules.thirst_rate, "energia": rules.energy_rate}
	for key: String in rates:
		if key == "energia" and sleeping:
			continue
		needs[key] = maxf(0.0, needs[key] - rates[key] * dt)
	if needs.saciedade <= 0.0:
		hurt += 2.0
	if needs.hidratacao <= 0.0:
		hurt += 3.0
	if hurt <= 0.0:
		return false
	player.damage = minf(player.stat(&"max_hp", db), player.damage + hurt * dt)
	if player.hp(db) <= 0.0:
		fainted = true
	return true

func _recover_needs() -> void:
	fainted = false
	for key: String in needs:
		needs[key] = maxf(needs[key], 40.0)

## Desmaio por fome/sede: você acorda na base, mais pobre.
func collapse() -> String:
	combat = null
	var lost := materials / 10
	materials -= lost
	player.damage = player.stat(&"max_hp", db) * 0.5
	player_pos = BASE_POS
	current_location_id = BASE_LOCATION_ID
	sightings.clear()
	_recover_needs()
	return "Você desmaia de fome e sede... Alguém o arrasta até a base (-%d materiais)." % lost

## Multiplicador de força no corpo a corpo (exaustão enfraquece).
func vigor() -> float:
	return 0.7 if rules.survival and needs.energia < LOW_NEED else 1.0

func _eat(def: ItemDef) -> String:
	if not rules.survival or not (def.category in [&"food", &"fruit"]):
		return ""
	var food := 25.0 if def.category == &"food" else 15.0
	# Uma cozinha (ou taverna) faz a comida render mais
	if at_base() and base.defs().any(func(d: BuildingDef) -> bool: return d.restores.has("fome")):
		food *= 1.6
	var water := 25.0 if def.id == &"leite" else 8.0 if def.category == &"fruit" else 0.0
	needs.saciedade = minf(100.0, needs.saciedade + food)
	needs.hidratacao = minf(100.0, needs.hidratacao + water)
	return " Saciedade %d%%." % int(needs.saciedade)

## "" se dá para beber aqui, senão o motivo.
func drink_block() -> String:
	if at_base():
		return "" if base.has_tag(&"agua") else "A base não tem água. Construa um poço."
	var loc := current_location()
	if loc == null or current_area().water_scarcity > 0.25:
		return "Não há água potável aqui."
	return ""

func drink() -> String:
	var error := drink_block()
	if error != "":
		return error
	var full := at_base() or current_area().water_scarcity <= 0.05
	needs.hidratacao = 100.0 if full else minf(100.0, needs.hidratacao + 50.0)
	advance(0.25)
	return "Você bebe água. Hidratação %d%%." % int(needs.hidratacao)

## 8 horas de sono. Um abrigo na base recupera tudo; fora dela o descanso é ruim e arriscado.
func sleep() -> String:
	var gain := 40.0
	if at_base():
		gain = 100.0 if base.has_tag(&"descanso") else 60.0
	var start := hours
	sleeping = true
	wait(8.0)
	sleeping = false
	needs.energia = minf(100.0, needs.energia + gain * minf(1.0, (hours - start) / 8.0))
	return "Você dorme %.0f h. Energia %d%%." % [hours - start, int(needs.energia)]

## Reforços da regra Horde: feras se quem ataca é um animal, gente nos outros casos.
func _horde(units: Array) -> Array:
	var count := roundi((rng.randi_range(rules.horde_min, maxi(rules.horde_min, rules.horde_max)) + int(player.level / 4.0)) * abundance())
	if count <= 0 or units.is_empty():
		return []
	if (units[0] as CombatUnit).animal:
		return EnemyFactory.beasts(self, count, current_area())
	return EnemyFactory.group(self, count)

# --- atributos ----------------------------------------------------------------

## Engenho alto recupera parte do material gasto.
func _save_materials(cost: int) -> String:
	var chance := Attributes.save_chance(player, db)
	if chance <= 0.0 or rng.randf() >= chance:
		return ""
	var back := ceili(cost / 2.0)
	materials += back
	return " Com cuidado, você poupa %d materiais." % back

## Preço de algo pago numa troca, já com o desconto Social.
func price(base_price: int) -> int:
	return ceili(base_price * (1.0 - Attributes.trade_discount(player, db)))

## Conhecimento necessário para reconhecer a espécie.
func knows_animal(a: Animal) -> bool:
	var def := db.species(a.species)
	return identified.has(String(a.species)) or def == null or player.stat(&"knowledge", db) >= 7.0 + 3.0 * float(def.tame_difficulty)

## Plantas tóxicas são mais difíceis de reconhecer.
func knows_plant(toxicity: float) -> bool:
	return player.stat(&"knowledge", db) >= (13.0 if toxicity > 0.5 else 10.0)

## Reavalia o que continua desconhecido (o Mental pode ter subido, ou o animal foi capturado).
func refresh_identification() -> void:
	for a: Animal in livestock:
		a.known = true
		identified[String(a.species)] = true
	for a: Animal in sightings:
		a.known = a.known or knows_animal(a)
	for item in player.inventory:
		if item.data.has("unknown") and knows_plant(float(item.data.get("toxicity", 0.0))):
			item.data.erase("unknown")

## "" se dá para mediar entre as duas facções, senão o motivo.
func negotiate_block(a_id: int, b_id: int) -> String:
	if player.stat(&"diplomacy", db) < rules.negotiate_social:
		return "Exige Diplomacia %d (atual %d)." % [rules.negotiate_social, player.stat(&"diplomacy", db)]
	if a_id == b_id or not factions.has(a_id) or not factions.has(b_id) or not factions[a_id].known or not factions[b_id].known:
		return "Escolha duas facções diferentes que você conheça."
	if day() < int(negotiations.get("%d-%d" % [mini(a_id, b_id), maxi(a_id, b_id)], 0)):
		return "Espere alguns dias antes de reunir essas duas de novo."
	return ""

func negotiate(a_id: int, b_id: int) -> String:
	var error := negotiate_block(a_id, b_id)
	if error != "":
		return error
	var a: Faction = factions[a_id]
	var b: Faction = factions[b_id]
	var value := FactionPolitics.new(self).relation(a, b)
	negotiations["%d-%d" % [mini(a_id, b_id), maxi(a_id, b_id)]] = day() + 7
	advance(8.0)
	player.note(&"talk")
	var chance := clampf(0.35 + (player.stat(&"diplomacy", db) - rules.negotiate_social) * 0.04 + (a.rel + b.rel) / 400.0, 0.1, 0.9)
	var trained := Progression.train(player, "diplomacy", 6.0, training_multiplier())
	var tail := "\n" + trained if trained != "" else ""
	if rng.randf() >= chance:
		a.change(-3)
		b.change(-3)
		return "A conversa azeda. %s e %s saem irritados com você.%s" % [a.name, b.name, tail]
	a.relations[b_id] = mini(60, value + 20)
	b.relations[a_id] = a.relations[b_id]
	return "Você media um acordo: %s e %s agora se toleram mais (%d).%s" % [a.name, b.name, a.relations[b_id], tail]
