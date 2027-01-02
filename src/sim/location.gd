class_name Location extends RefCounted
## Lugar do mundo: área natural ou base de facção.
var id: int = 0
## "area" | "faction_base" | "base" (base do jogador, id especial -1 no grafo)
var kind: StringName = &"area"
var name: String = ""
var pos := Vector2.ZERO
var area_id: StringName
var faction_id: int = -1
var discovered: bool = false
var explored: int = 0
## Levado pelo Decaying World
var gone := false
## Base de facção: construções (formato BaseGrid.to_dict)
var layout: Dictionary = {}
## IDs de Location vizinhas (grafo não-direcionado). A base do jogador
## é representada pelo id virtual World.BASE_LOCATION_ID (-1).
var neighbors: Array[int] = []

func to_dict() -> Dictionary:
	return {
		"id": id, "kind": kind, "name": name, "pos": [pos.x, pos.y],
		"area_id": area_id, "faction_id": faction_id,
		"discovered": discovered, "explored": explored, "gone": gone,
		"layout": layout.duplicate(true),
		"neighbors": neighbors.duplicate(),
	}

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
	l.gone = bool(d.get("gone", false))
	l.layout = d.layout.duplicate(true) if d.has("layout") else {}
	for n in d.get("neighbors", []):
		l.neighbors.append(int(n))
	return l

## true se este lugar é vizinho direto de `other_id` (ou da base se other_id == -1).
func is_neighbor(other_id: int) -> bool:
	return neighbors.has(other_id)
