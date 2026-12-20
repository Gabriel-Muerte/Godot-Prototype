class_name Population extends RefCounted
## Dados "quentes" (posição, necessidades, LOD) em arrays compactos; dados "frios" no Actor.
## Nenhum NPC é um Node. Índice = actor.id - 1.
const NEAR := 30.0
const MID := 90.0
const INTERVALS: Array[int] = [1, 4, 16]  # passos entre atualizações por LOD
const WORLD_SIZE := 200.0

var db: ContentDB
var actors: Array[Actor] = []
var positions := PackedVector2Array()
var targets := PackedVector2Array()
## Membros de facção ficam perto de um ponto (a base); raio 0 = vagueia livremente
var anchors := PackedVector2Array()
var anchor_radius := PackedFloat32Array()
var needs := PackedFloat32Array()   # [npc * need_count + n]
var pending := PackedFloat32Array() # horas acumuladas desde a última atualização
var lod := PackedByteArray()
var need_ids: Array[String] = []
var decay := PackedFloat32Array()
var hash := SpatialHash.new()
var tick_count: int = 0

func _init(content: ContentDB) -> void:
	db = content
	for n: NeedDef in db.all(&"NeedDef"):
		need_ids.append(String(n.id))
		decay.append(n.decay_per_hour)

func add(actor: Actor, pos: Vector2) -> void:
	actor.id = actors.size() + 1
	actors.append(actor)
	positions.append(pos)
	targets.append(pos)
	anchors.append(pos)
	anchor_radius.append(0.0)
	pending.append(0.0)
	lod.append(2)
	for i in need_ids.size():
		needs.append(80.0)
	hash.update(actor.id, pos)

func set_anchor(id: int, pos: Vector2, radius: float) -> void:
	anchors[id - 1] = pos
	anchor_radius[id - 1] = radius

func get_actor(id: int) -> Actor:
	return actors[id - 1] if id >= 1 and id <= actors.size() else null

func nearby(pos: Vector2, radius: float) -> Array[Actor]:
	var out: Array[Actor] = []
	for id in hash.query(pos, radius):
		if positions[id - 1].distance_to(pos) <= radius and not actors[id - 1].dead:
			out.append(actors[id - 1])
	out.sort_custom(func(a: Actor, b: Actor) -> bool: return positions[a.id - 1].distance_squared_to(pos) < positions[b.id - 1].distance_squared_to(pos))
	return out

func need(id: int, need_name: String) -> float:
	return needs[(id - 1) * need_ids.size() + need_ids.find(need_name)]

func happiness(id: int) -> float:
	var total := 0.0
	for n in need_ids.size():
		total += needs[(id - 1) * need_ids.size() + n]
	return total / maxi(need_ids.size(), 1)

## Ponto quente: candidato a GDExtension se o profiler exigir.
func step(hours: float, focus: Vector2, base_rates: Dictionary, rng: RandomNumberGenerator, effects: EffectSystem) -> void:
	tick_count += 1
	var count := need_ids.size()
	var rates := PackedFloat32Array()
	for n in need_ids:
		rates.append(float(base_rates.get(n, 0.0)))
	for i in actors.size():
		pending[i] += hours
		var d := positions[i].distance_squared_to(focus)
		var level := 0 if d < NEAR * NEAR else (1 if d < MID * MID else 2)
		lod[i] = level
		# O deslocamento por `i` espalha o custo entre os passos
		if (tick_count + i) % INTERVALS[level] != 0:
			continue
		var dt := pending[i]
		pending[i] = 0.0
		var actor := actors[i]
		if actor.dead:
			continue
		for n in count:
			var k := i * count + n
			var v := needs[k] - decay[n] * dt
			if actor.resident:
				v += rates[n] * dt
			elif v < 30.0:
				v = 80.0  # NPCs do mundo se viram sozinhos (versão simplificada)
			needs[k] = clampf(v, 0.0, 100.0)
		if not actor.effects.is_empty():
			effects.tick(actor, dt)
		if level < 2 and not actor.resident and not actor.captive:
			if positions[i].distance_squared_to(targets[i]) < 1.0:
				if anchor_radius[i] > 0.0:
					var r := anchor_radius[i]
					targets[i] = (anchors[i] + Vector2(rng.randf_range(-r, r), rng.randf_range(-r, r))).clampf(0.0, WORLD_SIZE)
				else:
					targets[i] = (positions[i] + Vector2(rng.randf_range(-8, 8), rng.randf_range(-8, 8))).clampf(0.0, WORLD_SIZE)
			positions[i] = positions[i].move_toward(targets[i], 4.0 * dt)
			hash.update(i + 1, positions[i])

func move_to(id: int, pos: Vector2) -> void:
	positions[id - 1] = pos
	targets[id - 1] = pos
	hash.update(id, pos)
