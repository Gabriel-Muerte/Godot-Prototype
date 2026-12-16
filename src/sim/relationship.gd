class_name Relationship extends RefCounted
## Relação de um NPC com o jogador.
const MAX_MEMORIES := 12

var disposition: int = 0
var flags: Dictionary = {}
var memories: Array = []   # {type, day}
var daily: Dictionary = {} # ação -> vezes hoje (retornos decrescentes)

func change(amount: int) -> void:
	disposition = clampi(disposition + amount, -100, 100)

func remember(type: StringName, day: int) -> void:
	memories.append({"type": String(type), "day": day})
	if memories.size() > MAX_MEMORIES:
		memories.pop_front()

func recalls(type: StringName) -> bool:
	for m: Dictionary in memories:
		if m.type == String(type):
			return true
	return false

## Devolve o ganho reduzido pela repetição no mesmo dia.
func diminishing(action: String, base: int) -> int:
	var times: int = daily.get(action, 0)
	daily[action] = times + 1
	return base >> times if base > 0 else base

func has_flag(f: StringName) -> bool:
	return flags.has(String(f))

func set_flag(f: StringName) -> void:
	flags[String(f)] = true

func to_dict() -> Dictionary:
	return {"disposition": disposition, "flags": flags.duplicate(), "memories": memories.duplicate(true), "daily": daily.duplicate()}

static func from_dict(d: Dictionary) -> Relationship:
	var r := Relationship.new()
	r.disposition = int(d.disposition)
	r.flags = d.flags.duplicate()
	for m: Dictionary in d.memories:
		r.memories.append({"type": m.type, "day": int(m.day)})
	for k: String in d.daily:
		r.daily[k] = int(d.daily[k])
	return r
