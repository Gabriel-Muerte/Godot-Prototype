class_name TagTree extends RefCounted
## Tags mãe/filhas (herbivoro -> frutivoro). Os traits de uma tag incluem os dos ancestrais.
const TRAITS: Array[String] = ["aggression", "fear", "curiosity", "tactics", "territory", "sociability", "docility"]
const BASE_TRAITS := {"aggression": 0.2, "fear": 0.3, "curiosity": 0.3, "tactics": 0.1, "territory": 0.1, "sociability": 0.3, "docility": 0.4}

## A tag e todos os ancestrais, da mais específica para a mais geral.
static func lineage(db: ContentDB, tag: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	var current := tag
	while current != &"" and not out.has(current):
		out.append(current)
		var def := db.tag(current)
		current = def.parent if def else &""
	return out

static func is_a(db: ContentDB, tag: StringName, ancestor: StringName) -> bool:
	return lineage(db, tag).has(ancestor)

## Algum dos `tags` é (ou descende de) `ancestor`?
static func any_is_a(db: ContentDB, tags: Array, ancestor: StringName) -> bool:
	for t: StringName in tags:
		if is_a(db, t, ancestor):
			return true
	return false

## Todas as tags mais seus ancestrais (sem repetição).
static func expand(db: ContentDB, tags: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for t: StringName in tags:
		for l in lineage(db, t):
			if not out.has(l):
				out.append(l)
	return out

## Temperamento resultante da mistura de tags (0..1 em cada eixo).
static func resolve_traits(db: ContentDB, tags: Array) -> Dictionary:
	var out: Dictionary = BASE_TRAITS.duplicate()
	for t in expand(db, tags):
		var def := db.tag(t)
		if def == null:
			continue
		for k: String in def.traits:
			out[k] = float(out.get(k, 0.0)) + float(def.traits[k])
	for k: String in out:
		out[k] = clampf(float(out[k]), 0.0, 1.0)
	return out
