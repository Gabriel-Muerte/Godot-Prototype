class_name WorldDecay extends RefCounted
## Decaying World: a cada dia somem gente, lugares e facções, dos mais distantes para os mais próximos.
## A base, os moradores, os prisioneiros, o parceiro e tudo o que foi juntado ficam.
var w: World

func _init(world: World) -> void:
	w = world

func daily() -> void:
	if w.decay_level >= 1.0:
		return
	var days_left := maxf(1.0, (1.0 - w.decay_level) * w.rules.decay_days)
	w.decay_level = minf(1.0, w.decay_level + 1.0 / w.rules.decay_days)
	if w.decay_level > 0.9999:
		w.decay_level = 1.0
		days_left = 1.0
	_fade_people(days_left)
	_fade_places()
	_fade_factions()
	if w.decay_level >= 1.0:
		w.message.emit("Não resta mais nada lá fora. Só a sua base e o que você conseguiu juntar.")

## Lugares na ordem em que se chega a eles a partir da base. Apagar do fim nunca isola os que ficam.
func _from_base() -> Array[int]:
	var order: Array[int] = []
	for loc in w.locations:
		if loc.neighbors.has(World.BASE_LOCATION_ID):
			order.append(loc.id)
	var i := 0
	while i < order.size():
		for n in w.locations[order[i]].neighbors:
			if n >= 0 and n < w.locations.size() and not order.has(n):
				order.append(n)
		i += 1
	return order

func _fade_people(days_left: float) -> void:
	var free: Array = w.population.actors.filter(func(a: Actor) -> bool:
		return not a.dead and not a.resident and not a.captive and a.id != w.player.partner_id)
	if free.is_empty():
		return
	free.sort_custom(func(a: Actor, b: Actor) -> bool:
		return w.population.positions[a.id - 1].distance_squared_to(World.BASE_POS) > w.population.positions[b.id - 1].distance_squared_to(World.BASE_POS))
	var share := free.size() / days_left
	var count := int(share) + (1 if w.rng.randf() < share - int(share) else 0)
	for a: Actor in free.slice(0, count):
		a.dead = true

func _fade_places() -> void:
	var order := _from_base()
	var target := int(order.size() * w.decay_level + 0.0001)
	for i in target:
		var loc := w.locations[order[order.size() - 1 - i]]
		# O lugar onde você está só some depois que você sair
		if loc.gone or loc.id == w.current_location_id:
			continue
		loc.gone = true
		if loc.discovered:
			w.message.emit("%s se perdeu para sempre." % loc.name)

func _fade_factions() -> void:
	for f: Faction in w.factions.values():
		var home_gone := f.location_id < 0 or w.locations[f.location_id].gone
		if home_gone and not w.faction_members(f.id).any(func(a: Actor) -> bool: return not a.resident and not a.captive):
			w.factions.erase(f.id)
			if f.known:
				w.message.emit("A facção %s deixou de existir." % f.name)
