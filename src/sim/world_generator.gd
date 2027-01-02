class_name WorldGenerator extends RefCounted
## Gera áreas, facções e bases de facção. Tudo começa não descoberto: o jogador acha explorando.
const AREA_COUNT := 12
const FACTION_STANCES: Array[StringName] = [&"hostil", &"hostil", &"hostil", &"neutra", &"neutra", &"neutra", &""]
const MIN_SEPARATION := 14.0

static func _free_spot(world: World, rng: RandomNumberGenerator) -> Vector2:
	for attempt in 60:
		var p := Vector2(rng.randf_range(8.0, Population.WORLD_SIZE - 8.0), rng.randf_range(8.0, Population.WORLD_SIZE - 8.0))
		if p.distance_to(World.BASE_POS) < 18.0:
			continue
		var ok := true
		for l in world.locations:
			if l.pos.distance_to(p) < MIN_SEPARATION:
				ok = false
				break
		if ok:
			return p
	return Vector2(rng.randf_range(8.0, 190.0), rng.randf_range(8.0, 190.0))

static func generate(world: World) -> void:
	var db := world.db
	var rng := world.rng
	var areas: Array = db.all(&"AreaDef")
	if areas.is_empty():
		return
	var used_names: Array = []
	for i in AREA_COUNT:
		var def: AreaDef = areas[rng.randi() % areas.size()]
		var loc := Location.new()
		loc.id = world.locations.size()
		loc.kind = &"area"
		loc.area_id = def.id
		loc.pos = _free_spot(world, rng)
		loc.name = _area_name(def, rng, used_names)
		used_names.append(loc.name)
		world.locations.append(loc)
	var faction_names: Array = []
	for stance in FACTION_STANCES:
		var f := FactionGenerator.generate(db, rng, world.factions.size() + 1, stance, faction_names)
		faction_names.append(f.name)
		world.factions[f.id] = f
		var loc := Location.new()
		loc.id = world.locations.size()
		loc.kind = &"faction_base"
		loc.faction_id = f.id
		var terrain: AreaDef = areas[rng.randi() % areas.size()]
		loc.area_id = terrain.id
		loc.pos = _free_spot(world, rng)
		loc.name = "Base %s" % f.name
		loc.layout = _layout(db, f, rng)
		f.location_id = loc.id
		world.locations.append(loc)
		for m in rng.randi_range(4, 7):
			var archetype := &""
			if f.is_hostile() and rng.randf() < 0.6:
				archetype = &"saqueador" if db.archetype(&"saqueador") else &""
			var npc := NpcGenerator.generate(db, rng, archetype, f)
			world.population.add(npc, loc.pos + Vector2(rng.randf_range(-4, 4), rng.randf_range(-4, 4)))
			world.population.set_anchor(npc.id, loc.pos, 6.0)
	_build_graph(world)
	FactionSociety.new(world).setup()

## Base de uma facção surgida durante o jogo, ligada aos dois lugares mais próximos.
static func add_faction_base(world: World, f: Faction) -> int:
	var areas: Array = world.db.all(&"AreaDef")
	var loc := Location.new()
	loc.id = world.locations.size()
	loc.kind = &"faction_base"
	loc.faction_id = f.id
	loc.area_id = areas[world.rng.randi() % areas.size()].id
	loc.pos = _free_spot(world, world.rng)
	loc.name = "Refúgio dos %s" % f.name
	loc.layout = _layout(world.db, f, world.rng)
	var near: Array = world.locations.filter(func(l: Location) -> bool: return not l.gone)
	near.sort_custom(func(a: Location, b: Location) -> bool: return a.pos.distance_squared_to(loc.pos) < b.pos.distance_squared_to(loc.pos))
	world.locations.append(loc)
	for other: Location in near.slice(0, 2):
		loc.neighbors.append(other.id)
		other.neighbors.append(loc.id)
	if near.is_empty():
		loc.neighbors.append(World.BASE_LOCATION_ID)
	return loc.id

## Conecta os locais mais próximos e liga alguns deles à base.
static func _build_graph(world: World) -> void:
	var locs := world.locations
	if locs.is_empty():
		return
	for loc in locs:
		loc.neighbors.clear()

	const K := 3
	for i in locs.size():
		var distances: Array = []
		for j in locs.size():
			if i != j:
				distances.append([locs[i].pos.distance_to(locs[j].pos), j])
		distances.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for entry: Array in distances.slice(0, mini(K, distances.size())):
			var neighbor_id := int(entry[1])
			if not locs[i].neighbors.has(neighbor_id):
				locs[i].neighbors.append(neighbor_id)
			if not locs[neighbor_id].neighbors.has(i):
				locs[neighbor_id].neighbors.append(i)

	var to_base: Array = []
	for loc in locs:
		to_base.append([loc.pos.distance_to(World.BASE_POS), loc.id])
	to_base.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in mini(4, to_base.size()):
		var location_id := int(to_base[i][1])
		if i >= 3 and float(to_base[i][0]) > 35.0:
			break
		locs[location_id].neighbors.append(World.BASE_LOCATION_ID)

	_ensure_connected(locs)

## Une qualquer componente isolada ao nó já alcançável mais próximo.
static func _ensure_connected(locs: Array[Location]) -> void:
	var reachable: Dictionary = {}
	while reachable.size() < locs.size() + 1:
		reachable.clear()
		var queue: Array[int] = [World.BASE_LOCATION_ID]
		reachable[World.BASE_LOCATION_ID] = true
		while not queue.is_empty():
			var node: int = queue.pop_front()
			var neighbors: Array[int] = []
			if node == World.BASE_LOCATION_ID:
				for loc in locs:
					if loc.neighbors.has(World.BASE_LOCATION_ID):
						neighbors.append(loc.id)
			elif node >= 0 and node < locs.size():
				neighbors = locs[node].neighbors
			for neighbor_id in neighbors:
				if not reachable.has(neighbor_id):
					reachable[neighbor_id] = true
					queue.append(neighbor_id)
		if reachable.size() >= locs.size() + 1:
			return

		var best_distance := INF
		var best_from := World.BASE_LOCATION_ID
		var best_to := -1
		for loc in locs:
			if reachable.has(loc.id):
				continue
			for node in reachable:
				var from_pos := World.BASE_POS if int(node) == World.BASE_LOCATION_ID else locs[int(node)].pos
				var distance := loc.pos.distance_to(from_pos)
				if distance < best_distance:
					best_distance = distance
					best_from = int(node)
					best_to = loc.id
		if best_to < 0:
			return
		locs[best_to].neighbors.append(best_from)
		if best_from != World.BASE_LOCATION_ID:
			locs[best_from].neighbors.append(best_to)

static func _area_name(def: AreaDef, rng: RandomNumberGenerator, used: Array) -> String:
	for attempt in 12:
		var tail := def.name_pool[rng.randi() % def.name_pool.size()] if not def.name_pool.is_empty() else str(rng.randi() % 100)
		var n := "%s %s" % [def.display_name, tail]
		if not used.has(n):
			return n
	return "%s %d" % [def.display_name, rng.randi() % 1000]

## Monta a base da facção sorteando construções pelas tags que a facção valoriza.
static func _layout(db: ContentDB, f: Faction, rng: RandomNumberGenerator) -> Dictionary:
	var grid := BaseGrid.new(db)
	# O poço só existe para o jogador (Survival); fora do sorteio, o mundo gerado não muda
	var defs: Array = db.all(&"BuildingDef").filter(func(d: BuildingDef) -> bool: return not d.tags.has(&"agua"))
	var beds_placed := false
	for attempt in 40:
		if grid.placed.size() >= 9:
			break
		var weights: Array = []
		for d: BuildingDef in defs:
			var w := 1.0
			for t in d.tags:
				w += float(f.building_weights.get(String(t), 0.0))
			weights.append(w)
		var def: BuildingDef = FactionGenerator._weighted_pick(defs, weights, rng)
		if not beds_placed and rng.randf() < 0.5:
			for d: BuildingDef in defs:
				if d.beds > 0:
					def = d
		var rot := rng.randf() < 0.5
		if grid.place(def.id, rng.randi_range(0, grid.width - 1), rng.randi_range(0, grid.height - 1), rot) == "":
			if def.beds > 0:
				beds_placed = true
	return grid.to_dict()
