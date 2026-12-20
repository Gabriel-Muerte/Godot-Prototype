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
	var defs: Array = db.all(&"BuildingDef")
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
