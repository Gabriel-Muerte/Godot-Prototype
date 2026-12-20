class_name Location extends RefCounted
## Lugar do mundo: área natural (floresta, lago...) ou base de facção. Descoberto explorando.
var id: int = 0
## "area" | "faction_base"
var kind: StringName = &"area"
var name: String = ""
var pos := Vector2.ZERO
var area_id: StringName
var faction_id: int = -1
var discovered: bool = false
var explored: int = 0
## Base de facção: construções (formato BaseGrid.to_dict)
var layout: Dictionary = {}

func to_dict() -> Dictionary:
	return {"id": id, "kind": kind, "name": name, "pos": [pos.x, pos.y], "area_id": area_id, "faction_id": faction_id,
		"discovered": discovered, "explored": explored, "layout": layout.duplicate(true)}

static func from_dict(d: Dictionary) -> Location:
	var l := Location.new()
	l.id = int(d.id)
	l.kind = StringName(d.kind)
	l.name = String(d.name)
	l.pos = Vector2(d.pos[0], d.pos[1])
	l.area_id = StringName(d.area_id)
	l.faction_id = int(d.faction_id)
	l.discovered = bool(d.discovered)
	l.explored = int(d.explored)
	l.layout = d.layout.duplicate(true)
	return l
