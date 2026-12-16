class_name SaveSystem extends RefCounted
## Save em JSON (seguro: não executa código, ao contrário de carregar .tres de terceiros).
const VERSION := 1

static func to_dict(w: World) -> Dictionary:
	var npcs: Array = []
	for a in w.population.actors:
		var i := a.id - 1
		var n := w.population.need_ids.size()
		var need_values: Dictionary = {}
		for k in n:
			need_values[w.population.need_ids[k]] = w.population.needs[i * n + k]
		npcs.append({"actor": a.to_dict(), "pos": [w.population.positions[i].x, w.population.positions[i].y], "needs": need_values})
	return {"version": VERSION, "hours": w.hours, "materials": w.materials, "rng_state": str(w.rng.state),
		"player": w.player.to_dict(), "player_pos": [w.player_pos.x, w.player_pos.y],
		"base": w.base.to_dict(), "pregnancies": w.pregnancies.duplicate(true), "npcs": npcs}

static func from_dict(d: Dictionary, db: ContentDB) -> World:
	if int(d.get("version", 0)) != VERSION:
		return null
	var w := World.new(db)
	w.hours = float(d.hours)
	w.materials = int(d.materials)
	w.rng.state = String(d.rng_state).to_int()
	w.player = Actor.from_dict(d.player, db)
	w.player_pos = Vector2(d.player_pos[0], d.player_pos[1])
	w.base.load_dict(d.base)
	for p: Dictionary in d.pregnancies:
		w.pregnancies.append({"due_day": int(p.due_day), "a": int(p.a), "b": int(p.b)})
	for raw: Dictionary in d.npcs:
		w.population.add(Actor.from_dict(raw.actor, db), Vector2(raw.pos[0], raw.pos[1]))
		var i := w.population.actors.size() - 1
		var n := w.population.need_ids.size()
		for k in n:
			w.population.needs[i * n + k] = float(raw.needs.get(w.population.need_ids[k], 80.0))
	return w

static func save(w: World, path := "user://save.json") -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(to_dict(w)))
	return OK

static func load_world(db: ContentDB, path := "user://save.json") -> World:
	if not FileAccess.file_exists(path):
		return null
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return from_dict(data, db) if data is Dictionary else null
