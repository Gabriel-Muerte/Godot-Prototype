class_name Exploration extends RefCounted
## Explorar: aleatório, área conhecida, pessoas, inimigos. Devolve texto e pode iniciar combate.
var w: World

const MENU := """EXPLORAR
  explorar aleatorio          - vagar sem rumo (pode achar lugares, bichos, plantas, gente, problemas)
  explorar conhecida <n>      - ir a um lugar descoberto e explorá-lo (veja 'locais')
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
		if l.discovered:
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
	if index == 0:
		return "Você volta à base (%.1f h)." % w.travel(World.BASE_POS)
	var known := known_locations()
	if index < 1 or index > known.size():
		return "Local inválido. Veja 'locais'."
	var l := known[index - 1]
	var spent := w.travel(l.pos)
	return "Você chega a %s (%.1f h)." % [l.name, spent]

# --- explorar --------------------------------------------------------------

func random() -> String:
	var rng := w.rng
	var roll := rng.randf()
	var undiscovered := w.locations.filter(func(l: Location) -> bool: return not l.discovered)
	if roll < 0.4 and not undiscovered.is_empty():
		return _discover(undiscovered[rng.randi() % undiscovered.size()])
	if roll < 0.85:
		var areas: Array = w.db.all(&"AreaDef")
		var area: AreaDef = areas[rng.randi() % areas.size()]
		w.advance(rng.randf_range(2.0, 4.0))
		w.player.note(&"explore")
		return "Você vaga por terras de %s...\n%s" % [area.display_name.to_lower(), explore_area(area)]
	if roll < 0.93:
		return people()
	return enemies("")

func _discover(l: Location) -> String:
	var spent := w.travel(l.pos)
	l.discovered = true
	w.player.note(&"explore", 2.0)
	var text := ""
	if l.kind == &"faction_base":
		var f: Faction = w.factions[l.faction_id]
		f.known = true
		text = "Descoberta: %s! (%.1f h)\n%s" % [l.name, spent, f.describe(w.db)]
		text += "\nA base tem: %s" % _layout_tags(l)
		if f.is_hostile() and w.rng.randf() < 0.6:
			text += "\n" + _patrol_attack(f, l)
	else:
		text = "Descoberta: %s, %s (%.1f h)." % [l.name, w.db.area(l.area_id).display_name.to_lower(), spent]
		text += "\n" + explore_area(w.db.area(l.area_id), l)
	text += "\n" + w.give_xp(8)
	return text.strip_edges()

func _layout_tags(l: Location) -> String:
	var grid := BaseGrid.new(w.db)
	grid.load_dict(l.layout)
	var s := grid.tag_summary()
	return s if s != "" else "nada de especial"

func _patrol_attack(f: Faction, l: Location) -> String:
	var members := w.faction_members(f.id).filter(func(a: Actor) -> bool: return not a.captive)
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
	var spent := w.travel(l.pos)
	l.explored += 1
	w.player.note(&"explore")
	if l.kind == &"faction_base":
		var f: Faction = w.factions[l.faction_id]
		var text := "Você se aproxima de %s (%.1f h).\n%s\nConstruções: %s" % [l.name, spent, f.describe(w.db), _layout_tags(l)]
		if f.is_hostile():
			text += "\n" + _patrol_attack(f, l)
		else:
			text += "\nOs moradores continuam suas tarefas. Use 'olhar' para ver quem está por perto."
		return text
	w.advance(w.rng.randf_range(2.0, 4.0))
	return "Você explora %s (%.1f h de viagem).\n%s" % [l.name, spent, explore_area(w.db.area(l.area_id), l)]

## Resultado da exploração de uma área: 1 a 2 acontecimentos sorteados pelas propriedades da área.
func explore_area(area: AreaDef, loc: Location = null) -> String:
	var out: PackedStringArray = []
	var rng := w.rng
	var perception := w.player.stat(&"perception", w.db) / 10.0
	w.sightings.clear()
	for i in rng.randi_range(1, 2):
		if w.combat != null:
			break
		var events := {"animal": 0.30, "plant": 0.22 * perception, "resource": 0.22 * perception, "enemy": area.danger * 0.8,
			"people": area.people_chance, "loot": 0.0 if area.loot.is_empty() else 0.22 * perception, "nothing": 0.08}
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
	var hunger := (area.food_scarcity + area.water_scarcity) / 2.0
	var attitude := animal.attitude(w.db, _strong_or_weak(), hunger)
	var text := "Você avista %s [%s]." % [animal.display_name(w.db), animal.temper_summary(w.db)]
	match attitude:
		&"ataca":
			return text + "\n" + w.start_combat([CombatUnit.of_animal(animal, w.db)], false, "Ele parte para cima de você!")
		&"foge":
			return text + " Assim que percebe você, foge."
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
	item.qty = w.rng.randi_range(1, 3)
	item.data = plant.to_item_data()
	w.player.add_item(item, w.db)
	return "Você encontra %s e colhe %d: %s." % [def.display_name.to_lower(), item.qty, item.describe(w.db)]

func _resource_event(area: AreaDef, perception: float) -> String:
	var n := int(w.rng.randi_range(area.materials_min, area.materials_max) * perception)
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
	w.player_pos = w.population.positions[npc.id - 1]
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
		var members := w.faction_members(f.id).filter(func(a: Actor) -> bool: return not a.captive)
		members.shuffle()
		for a: Actor in members.slice(0, count):
			units.append(CombatUnit.of_actor(a, w.db, true))
		if units.is_empty():
			units = EnemyFactory.group(w, count, &"", f, false)
		else:
			w.player_pos = w.population.positions[units[0].actor.id - 1]
	elif w.db.archetype(StringName(kind_clean)) and w.db.archetype(StringName(kind_clean)).hostile:
		units = EnemyFactory.group(w, count, StringName(kind_clean))
	else:
		return "Tipo desconhecido. Veja 'explorar inimigos tipos'."
	if units.is_empty() or rng.randf() < 0.2:
		return "Você procura por horas, mas não encontra inimigos desse tipo desta vez."
	return w.start_combat(units, true, "Você encontra: %s." % EnemyFactory.describe_group(units))
