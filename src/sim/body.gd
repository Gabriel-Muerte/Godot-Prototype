class_name Body extends RefCounted
## Corpo = peças por slot + cores + valores numéricos + mutações + flags.
## `parts` guarda a anatomia natural; mutações sobrepõem sem apagar (são reversíveis).

var parts: Dictionary = {}     # slot -> id de BodyPartDef
var colors: Dictionary = {}    # nome -> cor (String)
var values: Dictionary = {}    # nome -> float
var mutations: Array[StringName] = []
var flags: Dictionary = {}

func effective_part(slot: StringName, db: ContentDB) -> StringName:
	var result: StringName = parts.get(slot, &"")
	for id in mutations:
		var def := db.mutation(id)
		if def and def.part_overrides.has(slot):
			result = def.part_overrides[slot]
	return result

func slots(db: ContentDB) -> Array:
	var found: Dictionary = parts.duplicate()
	for id in mutations:
		var def := db.mutation(id)
		if def:
			found.merge(def.part_overrides)
	var list := found.keys()
	list.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a) < String(b))
	return list

func tags(db: ContentDB) -> Array[StringName]:
	var out: Array[StringName] = []
	for slot in slots(db):
		var def := db.part(effective_part(slot, db))
		if def:
			out.append_array(def.tags)
	for id in mutations:
		var def := db.mutation(id)
		if def:
			out.append_array(def.grants_tags)
	return out

## Retorna "" se ok, senão o motivo.
func add_mutation(id: StringName, db: ContentDB) -> String:
	var def := db.mutation(id)
	if def == null:
		return "Mutação desconhecida: %s" % id
	if mutations.has(id):
		return "Já possui %s." % def.display_name
	for other in mutations:
		var o := db.mutation(other)
		if def.conflicts_with.has(other) or (o and o.conflicts_with.has(id)):
			return "%s conflita com %s." % [def.display_name, o.display_name if o else String(other)]
	mutations.append(id)
	return ""

## "" se a mutação pode ser adicionada, senão o motivo. Não altera nada.
func mutation_block(id: StringName, db: ContentDB) -> String:
	var probe := Body.new()
	probe.mutations = mutations.duplicate()
	return probe.add_mutation(id, db)

func remove_mutation(id: StringName) -> void:
	mutations.erase(id)

func modifiers(db: ContentDB) -> Array:
	var out: Array = []
	for slot in slots(db):
		var def := db.part(effective_part(slot, db))
		if def:
			out.append_array(def.modifiers)
	for id in mutations:
		var def := db.mutation(id)
		if def:
			out.append_array(def.modifiers)
	return out

func describe(db: ContentDB) -> String:
	var lines: PackedStringArray = []
	lines.append("Altura %d cm, porte %.2f" % [roundi(values.get("height", 170.0)), values.get("build", 0.5)])
	lines.append("Pele %s, cabelo %s, olhos %s" % [colors.get("skin", "?"), colors.get("hair", "?"), colors.get("eyes", "?")])
	for slot in slots(db):
		var def := db.part(effective_part(slot, db))
		if def:
			lines.append("  %s: %s" % [slot, def.display_name])
	if not mutations.is_empty():
		var names: PackedStringArray = []
		for id in mutations:
			var def := db.mutation(id)
			names.append(def.display_name if def else String(id))
		lines.append("Mutações: " + ", ".join(names))
	return "\n".join(lines)

## Lista ordenada de camadas para a futura apresentação 2D.
func visual_layers(db: ContentDB) -> Array:
	var out: Array = []
	for slot in slots(db):
		var def := db.part(effective_part(slot, db))
		if def and def.visual_layer != &"":
			var tint: String = colors.get("hair" if slot == &"cabelo" else "eyes" if slot == &"olhos" else "skin", "branco")
			out.append({"layer": def.visual_layer, "z": def.z_order, "tint": tint})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.z < b.z)
	return out

func to_dict() -> Dictionary:
	return {"parts": parts.duplicate(), "colors": colors.duplicate(), "values": values.duplicate(),
		"mutations": mutations.duplicate(), "flags": flags.duplicate()}

static func from_dict(d: Dictionary) -> Body:
	var b := Body.new()
	for k: String in d.parts:
		b.parts[StringName(k)] = StringName(d.parts[k])
	b.colors = d.colors.duplicate()
	b.values = d.values.duplicate()
	for m: String in d.mutations:
		b.mutations.append(StringName(m))
	b.flags = d.flags.duplicate()
	return b
