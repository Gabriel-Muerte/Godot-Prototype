class_name Exploration extends RefCounted
## Explorar: aleatório, área conhecida, pessoas, inimigos. Devolve texto e pode iniciar combate.
var w: World

const MENU := """EXPLORAR
  explorar aleatorio          - vagar sem rumo (pode achar lugares, bichos, plantas, gente, problemas)
  explorar aqui               - explorar a área atual e procurar caminhos vizinhos
  explorar conhecida <n>      - viajar por caminhos conhecidos e explorar (veja 'locais')
  explorar pessoas            - procurar gente
  explorar inimigos           - menu de busca por inimigos:
      explorar inimigos aleatorio | explorar inimigos <tipo> | explorar inimigos tipos
  locais                      - lista de lugares conhecidos   |   ir local <n> (só viajar)"""

func _init(world: World) -> void:
	w = world

func _strong_or_weak() -> bool:
	var p := w.player
	return p.hp(w.db) < p.stat(&"max_hp", w.db) * 0.6 or not p.equipped.has("weapon")

# --- lugares ---------------------------------------------------------------

func known_locations() -> Array[Location]:
	var out: Array[Location] = []
	for l in w.locations:
		if l.discovered and not l.gone:
			out.append(l)
	return out

func locations_text() -> String:
	var known := known_locations()
	var lines: PackedStringArray = ["  0. Sua base  (%.0f h de viagem)" % w.travel_hours(World.BASE_POS)]
	for i in known.size():
		var l := known[i]
		var extra := ""
		if l.kind == &"faction_base":
			var f: Faction = w.factions.get(l.faction_id)
			extra = " — %s, %s" % [f.name, f.stance()] if f else ""
		else:
			extra = " — %s" % w.db.area(l.area_id).display_name
		lines.append("  %d. %s%s  (%.1f h)" % [i + 1, l.name, extra, w.travel_hours(l.pos)])
	return "\n".join(lines)

func go_to(index: int) -> String:
	var destination_id := World.BASE_LOCATION_ID
	if index != 0:
		var known := known_locations()
		if index < 1 or index > known.size():
			return "Local inválido. Veja 'locais'."
		destination_id = known[index - 1].id
	if w.current_location_id == destination_id:
		if destination_id == World.BASE_LOCATION_ID:
			return "Você já está na base."
		return "Você já está em %s." % w.locations[destination_id].name
	var err := w.can_travel_to(destination_id)
	if err == "":
		return w.travel_to_location(destination_id)
	var path := w.path_between(w.current_location_id, destination_id)
	if path.is_empty():
		return err + " (sem rota conhecida no mapa)."
	var log: PackedStringArray = ["Rota: " + w.describe_path(path)]
	for step_id in path:
		log.append(w.travel_to_location(step_id))
		if w.combat != null or w.fainted:
			break
	return "\n".join(log)

## Explora o local atual (ou revela um vizinho a partir da base).
func explore_here() -> String:
	var loc := w.current_location()
	if loc == null:
		if not w.at_base():
			return "Você está entre lugares conhecidos. Volte à base ou viaje para um local do mapa."
		return _scout_from_base()
	loc.explored += 1
	w.player.note(&"explore")
	w.advance(w.rng.randf_range(1.5, 3.0))
	var area := w.db.area(loc.area_id)
	var text := "Você explora %s...\n" % loc.name
	var hidden_neighbors: Array[Location] = []
	for neighbor_id in loc.neighbors:
		if neighbor_id >= 0 and neighbor_id < w.locations.size() and not w.locations[neighbor_id].discovered and not w.locations[neighbor_id].gone:
			hidden_neighbors.append(w.locations[neighbor_id])
	if not hidden_neighbors.is_empty() and w.rng.randf() < 0.45:
		var found: Location = hidden_neighbors[w.rng.randi() % hidden_neighbors.size()]
		text += _discover_adjacent(found)
	text += explore_area(area) if area else ""
	return text

func _scout_from_base() -> String:
	w.advance(w.rng.randf_range(1.0, 2.5))
	w.player.note(&"explore")
	var hidden: Array[Location] = []
	for loc in w.locations:
		if loc.neighbors.has(World.BASE_LOCATION_ID) and not loc.discovered and not loc.gone:
			hidden.append(loc)
	if not hidden.is_empty() and w.rng.randf() < 0.5:
		return _discover_adjacent(hidden[w.rng.randi() % hidden.size()])
	return "Você patrulha os arredores da base, mas não encontra um novo caminho."

func _discover_adjacent(loc: Location) -> String:
	loc.discovered = true
	w.player.note(&"explore", 2.0)
	var text := "Descoberta: caminho para %s!\n" % loc.name
	if loc.kind == &"faction_base":
		var faction: Faction = w.factions.get(loc.faction_id)
		if faction:
			faction.known = true
			text += faction.describe(w.db) + "\n"
	else:
		var area := w.db.area(loc.area_id)
		if area:
			text += "Terreno: %s.\n" % area.display_name
	var xp := w.give_xp(8)
	if xp != "":
		text += xp + "\n"
	return text

# --- explorar --------------------------------------------------------------

func random() -> String:
	var rng := w.rng
	var roll := rng.randf()
	if roll < 0.4:
		return explore_here()
	if roll < 0.85:
		var area := w.current_area()
		w.advance(rng.randf_range(2.0, 4.0))
		w.player.note(&"explore")
		return "Você vaga por terras de %s...\n%s" % [area.display_name.to_lower(), explore_area(area)]
	if roll < 0.93:
		return people()
	return enemies("")

func _layout_tags(l: Location) -> String:
	var grid := BaseGrid.new(w.db)
	grid.load_dict(l.layout)
	var s := grid.tag_summary()
	return s if s != "" else "nada de especial"

func _patrol_attack(f: Faction, l: Location) -> String:
	var members := w.faction_members(f.id).filter(func(a: Actor) -> bool: return not a.captive and not a.resident and not a.slave and a.is_adult())
	members.shuffle()
	var units: Array = []
	for a: Actor in members.slice(0, w.rng.randi_range(1, 3)):
		units.append(CombatUnit.of_actor(a, w.db, true))
	if units.is_empty():
		units = EnemyFactory.group(w, 2, &"", f, false)
	return w.start_combat(units, false, "Uma patrulha de %s os avista e ataca!" % f.name)

func known(index: int) -> String:
	var list := known_locations()
	if index < 1 or index > list.size():
		return "Local inválido. Veja 'locais'."
	var l := list[index - 1]
	var route := go_to(index)
	if w.current_location_id != l.id or w.fainted:
		return route
	if w.combat != null:
		return route
	l.explored += 1
	w.player.note(&"explore")
	if l.kind == &"faction_base":
		var f: Faction = w.factions[l.faction_id]
		var text := "%s\n%s\nConstruções: %s" % [route, f.describe(w.db), _layout_tags(l)]
		if f.is_hostile():
			text += "\n" + _patrol_attack(f, l)
		else:
			text += "\nOs moradores continuam suas tarefas. Use 'olhar' para ver quem está por perto."
		return text
	w.advance(w.rng.randf_range(1.5, 3.0))
	return "%s\n%s" % [route, explore_area(w.db.area(l.area_id), l)]

## Resultado da exploração de uma área: 1 a 2 acontecimentos sorteados pelas propriedades da área.
func explore_area(area: AreaDef, loc: Location = null) -> String:
	var out: PackedStringArray = []
	var rng := w.rng
	var perception := w.player.stat(&"perception", w.db) / 10.0
	w.sightings.clear()
	for i in rng.randi_range(1, 2):
		if w.combat != null:
			break
		var left := w.abundance()
		var events := {"animal": 0.30 * left, "plant": 0.22 * perception * left, "resource": 0.22 * perception * left, "enemy": area.danger * 0.8 * left,
			"people": area.people_chance * left, "loot": 0.0 if area.loot.is_empty() else 0.22 * perception * left, "nothing": 0.08 + w.decay_level}
		var pick := AnimalGenerator._weighted_key(events, rng)
		match pick:
			&"animal": out.append(_animal_event(area))
			&"plant": out.append(_plant_event(area))
			&"resource": out.append(_resource_event(area, perception))
			&"enemy": out.append(_enemy_event(area))
			&"people": out.append(_people_event())
			&"loot": out.append(_loot_event(area))
			_: out.append("Nada de especial por aqui.")
	return "\n".join(PackedStringArray(Array(out).filter(func(s: String) -> bool: return s != "")))

func _animal_event(area: AreaDef) -> String:
	if area.animals.is_empty():
		return "Há rastros, mas nenhum bicho à vista."
	var species := AnimalGenerator.pick_species(w.db, area, w.rng)
	var animal := AnimalGenerator.generate(w.db, species, area, w.rng)
	if animal == null:
		return ""
	if w.rng.randf() < w.rules.young_chance / 100.0:
		animal.young = true
		animal.attrs["vigor"] = float(animal.attrs.get("vigor", 1.0)) * 0.4
	animal.known = w.knows_animal(animal)
	var hunger := (area.food_scarcity + area.water_scarcity) / 2.0
	var attitude := animal.attitude(w.db, _strong_or_weak(), hunger)
	if w.rules.heavens and not animal.domesticated() and not animal.young:
		attitude = &"ataca"
	var text := "Você avista %s [%s]." % [animal.display_name(w.db), animal.temper_summary(w.db)]
	match attitude:
		&"ataca":
			return text + "\n" + w.start_combat([CombatUnit.of_animal(animal, w.db)], false, "Ele parte para cima de você!")
		&"foge":
			return text + " Assim que percebe você, foge." + Traps.new(w).on_flee(animal)
		&"aproxima":
			w.sightings.append(animal)
			return text + " Aproxima-se com curiosidade. (sighting #%d: 'cacar', 'capturar', 'observar')" % w.sightings.size()
		&"observa":
			w.sightings.append(animal)
			return text + " Observa você de longe, atento. (#%d)" % w.sightings.size()
		_:
			w.sightings.append(animal)
			return text + " Não se importa com você. (#%d)" % w.sightings.size()

func _plant_event(area: AreaDef) -> String:
	if area.plants.is_empty():
		return ""
	var sp := AnimalGenerator._weighted_key(area.plants, w.rng)
	var def := w.db.plant(sp)
	if def == null:
		return ""
	var plant := Plant.wild(w.db, sp, w.rng)
	var item := ItemInstance.new(def.fruit_item)
	item.qty = maxi(1, roundi(w.rng.randi_range(1, 3) * w.abundance()))
	item.data = plant.to_item_data()
	w.player.add_item(item, w.db)
	if not w.knows_plant(float(item.data.get("toxicity", 0.0))):
		item.data["unknown"] = true
		for owned in w.player.inventory:
			if owned.def_id == item.def_id and owned.data.has("unknown"):
				return "Você colhe mais de uma planta que não sabe identificar."
		return "Você colhe %d de uma planta que não sabe identificar." % item.qty
	return "Você encontra %s e colhe %d: %s." % [def.display_name.to_lower(), item.qty, item.describe(w.db)]

func _resource_event(area: AreaDef, perception: float) -> String:
	var n := int(w.rng.randi_range(area.materials_min, area.materials_max) * perception * w.abundance())
	w.materials += n
	return "Você recolhe %d materiais." % n

func _loot_event(area: AreaDef) -> String:
	var id := AnimalGenerator._weighted_key(area.loot, w.rng)
	var def := w.db.item(id)
	if def == null:
		return ""
	var thing := ItemInstance.new(id)
	if def.category in [&"weapon", &"armor"]:
		for m: ModDef in w.db.all(&"ModDef"):
			if w.rng.randf() < 0.25 and not thing.mods.has(m.slot):
				thing.attach(m.id, w.db)
	else:
		thing.qty = w.rng.randi_range(1, 2)
	w.player.add_item(thing, w.db)
	return "Explorando, você encontra: %s." % thing.full_name(w.db)

func _enemy_event(area: AreaDef) -> String:
	var count := w.rng.randi_range(1, 2 + int(w.player.level / 4.0))
	var units := EnemyFactory.group(w, count)
	return w.start_combat(units, false, "Você é emboscado!")

func _people_event() -> String:
	var npc := _random_wanderer()
	if npc == null:
		return "Você ouve vozes ao longe, mas não acha ninguém."
	return _meet(npc)

func _random_wanderer() -> Actor:
	var options: Array = w.population.actors.filter(func(a: Actor) -> bool:
		return not a.dead and not a.captive and not a.resident and not w.can_reach(a))
	if options.is_empty():
		return null
	return options[w.rng.randi() % options.size()]

func _meet(npc: Actor) -> String:
	var spent := w.travel(w.population.positions[npc.id - 1])
	if w.fainted:
		return "Você não aguenta a caminhada."
	w.player_pos = w.population.positions[npc.id - 1]
	w.sync_current_location()
	var faction := w.faction_of(npc)
	var tag := ""
	if faction:
		faction.known = true
		tag = ", %s (%s)" % [faction.name, faction.stance()]
	var text := "Você encontra %s%s (%.1f h)." % [npc.name, tag, spent]
	if w.is_hostile(npc):
		text += "\n" + w.start_combat([CombatUnit.of_actor(npc, w.db, true)], false, "%s o ataca!" % npc.name)
	return text

func people() -> String:
	w.player.note(&"explore")
	if w.rng.randf() < 0.15:
		w.advance(3.0)
		return "Você procura por horas, mas não encontra ninguém."
	var npc := _random_wanderer()
	if npc == null:
		return "Não há ninguém para encontrar."
	return _meet(npc)

# --- inimigos --------------------------------------------------------------

func enemy_types_text() -> String:
	var lines: PackedStringArray = ["TIPOS DE INIMIGO"]
	for a: ArchetypeDef in EnemyFactory.hostile_archetypes(w.db):
		lines.append("  %s - %s" % [a.id, a.display_name])
	lines.append("  feras - animais predadores")
	for f: Faction in w.factions.values():
		if f.known:
			lines.append("  facção %d - %s (%s)" % [f.id, f.name, f.stance()])
	if lines.size() == 2:
		lines.append("  (facções aparecem aqui depois de encontradas)")
	return "\n".join(lines)

## `kind`: "" ou "aleatorio" | id de arquétipo hostil | "feras" | "faccao <id>"
func enemies(kind: String) -> String:
	var rng := w.rng
	w.player.note(&"explore")
	w.advance(rng.randf_range(1.0, 3.0))
	var units: Array[CombatUnit] = []
	var count := rng.randi_range(1, 2 + int(w.player.level / 4.0))
	var kind_clean := kind.strip_edges().to_lower()
	if kind_clean in ["", "aleatorio", "aleatório"]:
		var areas: Array = w.db.all(&"AreaDef")
		if rng.randf() < 0.25 and not areas.is_empty():
			units = EnemyFactory.beasts(w, count, areas[rng.randi() % areas.size()])
		else:
			units = EnemyFactory.group(w, count)
	elif kind_clean == "feras":
		var areas: Array = w.db.all(&"AreaDef")
		units = EnemyFactory.beasts(w, count, areas[rng.randi() % areas.size()])
	elif kind_clean.begins_with("faccao") or kind_clean.begins_with("facção"):
		var f: Faction = w.factions.get(kind_clean.split(" ")[-1].to_int())
		if f == null or not f.known:
			return "Facção desconhecida. Veja 'explorar inimigos tipos'."
		var members := w.faction_members(f.id).filter(func(a: Actor) -> bool: return not a.captive and not a.resident and not a.slave and a.is_adult())
		members.shuffle()
		for a: Actor in members.slice(0, count):
			units.append(CombatUnit.of_actor(a, w.db, true))
		if units.is_empty():
			units = EnemyFactory.group(w, count, &"", f, false)
		else:
			w.player_pos = w.population.positions[units[0].actor.id - 1]
			w.sync_current_location()
	elif w.db.archetype(StringName(kind_clean)) and w.db.archetype(StringName(kind_clean)).hostile:
		units = EnemyFactory.group(w, count, StringName(kind_clean))
	else:
		return "Tipo desconhecido. Veja 'explorar inimigos tipos'."
	if units.is_empty() or rng.randf() < 0.2 or rng.randf() < w.decay_level:
		return "Você procura por horas, mas não encontra inimigos desse tipo desta vez."
	return w.start_combat(units, true, "Você encontra: %s." % EnemyFactory.describe_group(units))
