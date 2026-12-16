class_name SpatialHash extends RefCounted
## Grade esparsa para consultas de vizinhança em O(itens próximos).
var cell_size: float
var _cells: Dictionary = {}   # Vector2i -> {id: true}
var _where: Dictionary = {}   # id -> Vector2i

func _init(size := 16.0) -> void:
	cell_size = size

func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / cell_size), floori(p.y / cell_size))

func update(id: int, pos: Vector2) -> void:
	var c := _cell(pos)
	var old: Variant = _where.get(id)
	if old == c:
		return
	if old != null:
		_cells[old].erase(id)
		if _cells[old].is_empty():
			_cells.erase(old)
	if not _cells.has(c):
		_cells[c] = {}
	_cells[c][id] = true
	_where[id] = c

## Candidatos das células que tocam o raio (o chamador filtra a distância exata).
func query(pos: Vector2, radius: float) -> Array[int]:
	var out: Array[int] = []
	var a := _cell(pos - Vector2(radius, radius))
	var b := _cell(pos + Vector2(radius, radius))
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			for id: int in _cells.get(Vector2i(x, y), {}):
				out.append(id)
	return out
