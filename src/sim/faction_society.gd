class_name FactionSociety extends RefCounted
## Vida interna das facções: famílias, rejeição (exílio, morte, escravidão) e facções de exilados.
## Há crianças entre os descendentes. Elas nunca lutam, não usam equipamento e não podem ser atacadas.
const MIN_MEMBERS := 3
const MAX_MEMBERS := 12
const MAX_CHILDREN := 4
## Chance de a fuga de pais e filho falhar, quando o destino seria morte ou escravidão
const FLIGHT_FAILS := 0.25

var w: World

func _init(world: World) -> void:
	w = world

## Geração do mundo: cria algumas famílias e julga todo mundo.
func setup() -> void:
	for f: Faction in w.factions.values():
		for i in w.rng.randi_range(1, 3):
			_new_child(f, w.rng.randi_range(0, 20))
	for f: Faction in w.factions.values():
		for a in _free(f):
			judge(a, f)
	_form_exile_factions()

func daily() -> PackedStringArray:
	var out: PackedStringArray = []
	for a in w.population.actors:
		if a.resident:
			a.slave = false
	# Quem atinge a maioridade recebe o equipamento da facção
	for a in w.population.actors:
		var f := w.faction_of(a)
		if f and not a.dead and not a.slave and not a.resident and a.is_adult() and a.age < Actor.ADULT_AGE + 1 and a.inventory.is_empty():
			FactionGenerator.equip_by_standing(w.db, w.rng, f, a)
	var every := w.rules.birth_days
	if every <= 0 or w.decay_level > 0.0 or w.day() % every != 0:
		return out
	for f: Faction in w.factions.values():
		if _free(f).size() < MAX_MEMBERS and w.rng.randf() < 0.5:
			var child := _new_child(f, 0)
			if child != null:
				var fate := judge(child, f)
				if fate != "" and f.known:
					out.append("%s: %s" % [f.name, fate])
	out.append_array(_form_exile_factions())
	return out

## Membros soltos e livres da facção.
func _free(f: Faction) -> Array:
	return w.faction_members(f.id).filter(func(a: Actor) -> bool: return not a.resident and not a.captive and not a.slave)

func _new_child(f: Faction, age: int) -> Actor:
	if f.location_id < 0:
		return null
	if _free(f).filter(func(a: Actor) -> bool: return not a.is_adult()).size() >= MAX_CHILDREN:
		return null
	var members := _free(f).filter(func(a: Actor) -> bool: return a.is_adult())
	members.sort_custom(func(a: Actor, b: Actor) -> bool: return a.age > b.age)
	if members.size() < 2 or members[0].is_related_to(members[1]):
		return null
	var a: Actor = members[0]
	var b: Actor = members[1]
	var child := NpcGenerator.generate(w.db, w.rng, &"", f)
	var inherited := w.make_child(a, b)
	child.genome = inherited.genome
	child.body = inherited.body
	child.parents = inherited.parents
	child.ancestors = inherited.ancestors
	child.age = age
	a.age = maxf(a.age, child.age + 20.0)
	b.age = maxf(b.age, child.age + 20.0)
	child.standing = clampi(w.rng.randi_range(-5, 25) + f.standing_for(child.body, w.db), -100, 100)
	if child.is_adult():
		FactionGenerator.equip_by_standing(w.db, w.rng, f, child)
	else:
		child.inventory.clear()
		child.equipped.clear()
		child.spells.clear()
		child.level = 1
		child.hostile = false
		child.thief = false
	var base := w.locations[f.location_id].pos
	w.population.add(child, base + Vector2(w.rng.randf_range(-4, 4), w.rng.randf_range(-4, 4)))
	w.population.set_anchor(child.id, base, 6.0)
	return child

## O que a facção faz com quem rejeita, conforme os traços dela.
func fate_of(f: Faction) -> StringName:
	if f.traits.has(&"saqueadores"):
		return &"escravidao"
	var hostility := 0
	for t in f.traits:
		var def := w.db.faction_trait(t)
		if def:
			hostility += def.hostility
	return &"morte" if hostility >= 10 else &"exilio"

func condemned(a: Actor, f: Faction) -> bool:
	return a.standing <= w.rules.outcast_limit and f.standing_for(a.body, w.db) < 0

## Aplica o destino a um membro rejeitado. Devolve o relato ("" se nada acontece).
func judge(a: Actor, f: Faction) -> String:
	if a.dead or a.slave or a.resident or a.captive or a.faction_id != f.id or not condemned(a, f) or _free(f).size() <= MIN_MEMBERS:
		return ""
	var fate := fate_of(f)
	var parents: Array = a.parents.map(func(id: int) -> Actor: return w.population.get_actor(id)).filter(
		func(p: Actor) -> bool: return p != null and not p.dead and not p.resident and not p.captive and not p.slave and p.faction_id == f.id)
	var text := ""
	# No exílio os pais podem ir junto; de morte ou escravidão eles sempre fogem com o filho
	if not parents.is_empty() and w.rng.randf() >= (0.3 if fate == &"exilio" else FLIGHT_FAILS):
		var names := PackedStringArray(parents.map(func(p: Actor) -> String: return p.name))
		for p: Actor in parents:
			_exile(p, f)
		_exile(a, f)
		text = "%s %s com %s" % [", ".join(names), "partiu" if fate == &"exilio" else "fugiu", a.name]
	else:
		match fate:
			&"morte":
				a.dead = true
				text = "%s foi morto" % _who(a)
			&"escravidao":
				a.slave = true
				a.hostile = false
				a.equipped.clear()
				a.inventory.clear()
				text = "%s foi escravizado" % _who(a)
			_:
				_exile(a, f)
				text = "%s foi exilado" % a.name
	f.history.append(text)
	if not a.is_adult() and (a.dead or a.slave):
		var crime := "matar_crianca" if a.dead else "escravizar_crianca"
		for line in FactionPolitics.new(w).atrocity(f.id, crime):
			w.message.emit(line)
	return text

func _exile(a: Actor, f: Faction) -> void:
	a.faction_id = -1
	a.former_faction = f.id
	a.hostile = false
	var pos := Vector2(w.rng.randf_range(8.0, Population.WORLD_SIZE - 8.0), w.rng.randf_range(8.0, Population.WORLD_SIZE - 8.0))
	w.population.move_to(a.id, pos)
	w.population.set_anchor(a.id, pos, 0.0)
	var refuge := _refuge_of(f.id)
	if refuge != null:
		_join(a, refuge)

func _refuge_of(origin: int) -> Faction:
	for f: Faction in w.factions.values():
		if f.origin_id == origin:
			return f
	return null

func _join(a: Actor, f: Faction) -> void:
	var base := w.locations[f.location_id].pos
	a.faction_id = f.id
	a.standing = 30
	w.population.move_to(a.id, base + Vector2(w.rng.randf_range(-4, 4), w.rng.randf_range(-4, 4)))
	w.population.set_anchor(a.id, base, 6.0)

## Exilados demais da mesma origem se juntam numa facção rival dela.
func _form_exile_factions() -> PackedStringArray:
	var out: PackedStringArray = []
	for origin: Faction in w.factions.values():
		if _refuge_of(origin.id) != null:
			continue
		var exiles := w.population.actors.filter(func(a: Actor) -> bool:
			return not a.dead and not a.resident and not a.captive and a.faction_id < 0 and a.former_faction == origin.id)
		if exiles.size() < w.rules.exile_size:
			continue
		var f := Faction.new()
		f.id = 1
		for id: int in w.factions:
			f.id = maxi(f.id, id + 1)
		f.name = "Exilados de %s" % origin.name
		f.origin_id = origin.id
		f.known = origin.known
		f.relations[origin.id] = -60
		origin.relations[f.id] = -60
		f.forced_hostile = w.rules.heavens
		w.factions[f.id] = f
		f.location_id = WorldGenerator.add_faction_base(w, f)
		for a: Actor in exiles:
			_join(a, f)
		out.append("Os exilados de %s formaram a própria facção." % origin.name)
	return out

func _who(a: Actor) -> String:
	return a.name if a.is_adult() else "%s (criança)" % a.name
