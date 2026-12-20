class_name Breeding extends RefCounted
## Cruzamento seletivo, igual para animais e plantas: média dos pais + variação + viés do objetivo.
const GOAL_GAIN := 0.12
const GOAL_COST := 0.03

static func blend(a: Dictionary, b: Dictionary, goal: String, rng: RandomNumberGenerator) -> Dictionary:
	var out: Dictionary = {}
	var keys: Array = []
	for k: String in a:
		keys.append(k)
	for k: String in b:
		if not keys.has(k):
			keys.append(k)
	for k: String in keys:
		var v := (float(a.get(k, 1.0)) + float(b.get(k, 1.0))) / 2.0 + rng.randfn(0.0, 0.05)
		if goal != "":
			v += GOAL_GAIN if k == goal else -GOAL_COST
		out[k] = snappedf(clampf(v, 0.3, 3.0), 0.01)
	return out
