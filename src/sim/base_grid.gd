class_name BaseGrid extends RefCounted

var width: int = 12
var height: int = 8
var placed: Array[Dictionary] = []   # {def, x, y, rot}
var db: ContentDB

func _init(content: ContentDB) -> void:
	db = content

func footprint(def: BuildingDef, x: int, y: int, rot: bool) -> Rect2i:
	return Rect2i(Vector2i(x, y), Vector2i(def.size.y, def.size.x) if rot else def.size)

func check(def_id: StringName, x: int, y: int, rot := false) -> String:
	var def := db.building(def_id)
	if def == null:
		return "Construção desconhecida."
	var area := footprint(def, x, y, rot)
	if not Rect2i(0, 0, width, height).encloses(area):
		return "Fora da área da base."
	for b in placed:
		var other := db.building(StringName(b.def))
		if other and area.intersects(footprint(other, b.x, b.y, b.rot)):
			return "Sobrepõe %s." % other.display_name
	return ""

func place(def_id: StringName, x: int, y: int, rot := false) -> String:
	var error := check(def_id, x, y, rot)
	if error == "":
		placed.append({"def": String(def_id), "x": x, "y": y, "rot": rot})
	return error

func remove_at(cell: Vector2i) -> Dictionary:
	for i in placed.size():
		var b := placed[i]
		var def := db.building(StringName(b.def))
		if def and footprint(def, b.x, b.y, b.rot).has_point(cell):
			placed.remove_at(i)
			return b
	return {}

func defs() -> Array[BuildingDef]:
	var out: Array[BuildingDef] = []
	for b in placed:
		var d := db.building(StringName(b.def))
		if d:
			out.append(d)
	return out

## Quantas construções têm a tag.
func count_tag(tag: StringName) -> int:
	var n := 0
	for d in defs():
		if d.tags.has(tag):
			n += 1
	return n

func has_tag(tag: StringName) -> bool:
	return count_tag(tag) > 0

## Soma da capacidade das construções com a tag (celas, canteiros, currais, espaço de armazém).
func capacity_of(tag: StringName) -> int:
	var n := 0
	for d in defs():
		if d.tags.has(tag):
			n += d.capacity
	return n

## Soma da força de defesa.
func defense_power() -> int:
	var n := 0
	for d in defs():
		if d.tags.has(&"defesa"):
			n += d.power
	return n

## Resumo de tags da base: "social x1, comida x2".
func tag_summary() -> String:
	var counts: Dictionary = {}
	for d in defs():
		for t in d.tags:
			counts[String(t)] = int(counts.get(String(t), 0)) + 1
	var parts: PackedStringArray = []
	var keys := counts.keys()
	keys.sort()
	for k: String in keys:
		parts.append("%s x%d" % [k, counts[k]])
	return ", ".join(parts)

func beds() -> int:
	var n := 0
	for d in defs():
		n += d.beds
	return n

## necessidade -> restauração média por hora para cada residente
func restore_rates(residents: int) -> Dictionary:
	var total: Dictionary = {}
	for d in defs():
		for need: String in d.restores:
			total[need] = total.get(need, 0.0) + float(d.restores[need]) * mini(d.capacity, residents) / maxi(residents, 1)
	return total

func render() -> String:
	var rows: Array = []
	for y in height:
		var row: Array = []
		row.resize(width)
		row.fill(".")
		rows.append(row)
	for b in placed:
		var d := db.building(StringName(b.def))
		if d:
			var r := footprint(d, b.x, b.y, b.rot)
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					rows[y][x] = d.symbol
	var lines: PackedStringArray = []
	for row: Array in rows:
		lines.append(" ".join(PackedStringArray(row)))
	return "\n".join(lines)

func to_dict() -> Dictionary:
	return {"width": width, "height": height, "placed": placed.duplicate(true)}

func load_dict(d: Dictionary) -> void:
	width = int(d.width)
	height = int(d.height)
	placed.clear()
	for b: Dictionary in d.placed:
		placed.append({"def": b.def, "x": int(b.x), "y": int(b.y), "rot": bool(b.rot)})
