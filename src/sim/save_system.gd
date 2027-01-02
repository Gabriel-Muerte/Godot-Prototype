class_name SaveSystem extends RefCounted
## Save em JSON (seguro: não executa código, ao contrário de carregar .tres de terceiros).
## Vários slots em user://saves/<nome>.json. Saves das versões 1 e 2 ainda carregam.
const VERSION := 3
const DIR := "user://saves"
const LEGACY_PATH := "user://save.json"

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
		"current_location_id": w.current_location_id,
		"rules": w.rules.to_dict(), "traps": w.traps.duplicate(true), "alliances": w.alliances.duplicate(true), "vendettas": w.vendettas.duplicate(true), "identified": w.identified.duplicate(), "negotiations": w.negotiations.duplicate(), "needs": w.needs.duplicate(), "decay_level": w.decay_level, "produce_progress": w.produce_progress,
		"base": w.base.to_dict(), "pregnancies": w.pregnancies.duplicate(true), "npcs": npcs,
		"locations": w.locations.map(func(l: Location) -> Dictionary: return l.to_dict()),
		"factions": w.factions.values().map(func(f: Faction) -> Dictionary: return f.to_dict()),
		"sightings": w.sightings.map(func(a: Animal) -> Dictionary: return a.to_dict()),
		"livestock": w.livestock.map(func(a: Animal) -> Dictionary: return a.to_dict()),
		"breeding": w.breeding.duplicate(true),
		"plots": w.plots.map(func(p: Plant) -> Dictionary: return p.to_dict()),
		"stash": w.stash.map(func(i: ItemInstance) -> Dictionary: return i.to_dict())}

static func from_dict(d: Dictionary, db: ContentDB) -> World:
	if int(d.get("version", 0)) not in [1, 2, VERSION]:
		return null
	var w := World.new(db)
	w.hours = float(d.hours)
	w.materials = int(d.materials)
	w.rng.state = String(d.rng_state).to_int()
	w.player = Actor.from_dict(d.player, db)
	w.player_pos = Vector2(d.player_pos[0], d.player_pos[1])
	w.base.load_dict(d.base)
	w.rules.load_dict(d.get("rules", {}))
	for key: String in w.needs:
		w.needs[key] = float(d.get("needs", {}).get(key, 100.0))
	w.decay_level = float(d.get("decay_level", 0.0))
	w.produce_progress = float(d.get("produce_progress", 0.0))
	for p: Dictionary in d.pregnancies:
		w.pregnancies.append({"due_day": int(p.due_day), "a": int(p.a), "b": int(p.b)})
	for raw: Dictionary in d.npcs:
		w.population.add(Actor.from_dict(raw.actor, db), Vector2(raw.pos[0], raw.pos[1]))
		var i := w.population.actors.size() - 1
		var n := w.population.need_ids.size()
		for k in n:
			w.population.needs[i * n + k] = float(raw.needs.get(w.population.need_ids[k], 80.0))
	for raw: Dictionary in d.get("locations", []):
		w.locations.append(Location.from_dict(raw))
	for raw: Dictionary in d.get("factions", []):
		var f := Faction.from_dict(raw)
		w.factions[f.id] = f
	if d.has("current_location_id"):
		w.current_location_id = int(d.current_location_id)
	else:
		w.current_location_id = World.BASE_LOCATION_ID
		if w.player_pos.distance_to(World.BASE_POS) > 8.0:
			w.current_location_id = World.UNKNOWN_LOCATION_ID
			var nearest_distance := 8.0
			for loc in w.locations:
				if not loc.discovered:
					continue
				var distance := w.player_pos.distance_to(loc.pos)
				if distance <= nearest_distance:
					nearest_distance = distance
					w.current_location_id = loc.id
	if w.current_location_id < World.UNKNOWN_LOCATION_ID or w.current_location_id >= w.locations.size():
		w.current_location_id = World.BASE_LOCATION_ID
	if not w.locations.is_empty() and w.locations.any(func(loc: Location) -> bool: return loc.neighbors.is_empty()):
		WorldGenerator._build_graph(w)
	for raw: Dictionary in d.get("sightings", []):
		w.sightings.append(Animal.from_dict(raw))
	for raw: Dictionary in d.get("livestock", []):
		w.livestock.append(Animal.from_dict(raw))
	for raw: Dictionary in d.get("breeding", []):
		w.breeding.append({"due_day": int(raw.due_day), "child": raw.child.duplicate(true)})
	for raw: Dictionary in d.get("plots", []):
		w.plots.append(Plant.from_dict(raw))
	for raw: Dictionary in d.get("stash", []):
		if db.item(StringName(raw.def)):
			w.stash.append(ItemInstance.from_dict(raw))
	w.traps.assign(d.get("traps", []))
	w.alliances.assign(d.get("alliances", []))
	w.vendettas.assign(d.get("vendettas", []))
	w.identified = d.get("identified", {}).duplicate()
	w.negotiations = d.get("negotiations", {}).duplicate()
	for f: Faction in w.factions.values():
		if f.part_tiers.is_empty():
			f.build_tiers(db)
	w.reanchor()
	w.apply_rules()
	return w

# --- slots -----------------------------------------------------------------

## Nome seguro para arquivo (letras, números, - e _).
static func slug(text: String) -> String:
	var out := ""
	for ch in text.strip_edges().to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch in ["-", "_"] else ("_" if ch in [" ", "."] else "")
	return out.left(40)

static func path_for(slot: String, dir := DIR) -> String:
	return dir.path_join(slug(slot) + ".json")

## Lista os saves: [{slot, path, player, day, saved_at}], mais recente primeiro.
static func list_saves(dir := DIR) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var paths: Array[String] = []
	var d := DirAccess.open(dir)
	if d:
		for f in d.get_files():
			if f.ends_with(".json"):
				paths.append(dir.path_join(f))
	if dir == DIR and FileAccess.file_exists(LEGACY_PATH):
		paths.append(LEGACY_PATH)
	for path in paths:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not data is Dictionary or not data.has("version") or not data.has("player"):
			continue
		var meta: Dictionary = data.get("meta", {})
		out.append({"slot": String(meta.get("slot", path.get_file().get_basename())), "path": path,
			"player": String(meta.get("player", data.get("player", {}).get("name", "?"))), "day": int(meta.get("day", int(float(data.get("hours", 0)) / 24.0))),
			"saved_at": int(meta.get("saved_at", FileAccess.get_modified_time(path)))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.saved_at > b.saved_at)
	return out

static func save(w: World, path: String, slot_name := "") -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	var data := to_dict(w)
	data["meta"] = {"slot": slot_name if slot_name != "" else path.get_file().get_basename(), "player": w.player.name,
		"day": w.day(), "saved_at": int(Time.get_unix_time_from_system())}
	f.store_string(JSON.stringify(data))
	return OK

static func load_world(db: ContentDB, path: String) -> World:
	if not FileAccess.file_exists(path):
		return null
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return null
	var w := from_dict(data, db)
	if w:
		w.generate_content()  # saves antigos ganham áreas e facções
	return w

## Renomeia o slot (arquivo e nome interno). Devolve "" se ok, senão o erro.
static func rename(path: String, new_name: String, dir := DIR) -> String:
	var clean := slug(new_name)
	if clean == "":
		return "Nome inválido."
	var target := path_for(clean, dir)
	if target == path:
		return ""
	if FileAccess.file_exists(target):
		return "Já existe um save com esse nome."
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return "Save ilegível."
	var meta: Dictionary = data.get("meta", {})
	meta["slot"] = new_name.strip_edges()
	data["meta"] = meta
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(target, FileAccess.WRITE)
	if f == null:
		return "Falha ao escrever."
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.remove_absolute(path)
	return ""

static func delete(path: String) -> bool:
	return DirAccess.remove_absolute(path) == OK
