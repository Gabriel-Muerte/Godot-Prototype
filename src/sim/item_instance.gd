class_name ItemInstance extends RefCounted

var def_id: StringName
var mods: Dictionary = {}   # slot -> id de ModDef
## Itens empilháveis (materiais, comida, frutas) usam `qty`.
var qty: int = 1
## Dados livres do item (ex.: atributos de uma fruta plantável).
var data: Dictionary = {}

const STACKABLE: Array[StringName] = [&"material", &"food", &"fruit", &"consumable_tool", &"medical"]

func stackable(db: ContentDB) -> bool:
	var def := db.item(def_id)
	return def != null and STACKABLE.has(def.category) and mods.is_empty()

func can_stack_with(other: ItemInstance, db: ContentDB) -> bool:
	return other != self and other.def_id == def_id and stackable(db) and other.stackable(db) and data == other.data

func _init(id: StringName = &"") -> void:
	def_id = id

func tags(db: ContentDB) -> Array[StringName]:
	var out: Array[StringName] = db.item(def_id).tags.duplicate()
	for id: StringName in mods.values():
		var m := db.mod(id)
		if m:
			out.append_array(m.adds_tags)
	return out

## "" se compatível, senão o motivo.
func check_mod(mod_id: StringName, db: ContentDB) -> String:
	var m := db.mod(mod_id)
	var item := db.item(def_id)
	if m == null:
		return "Mod desconhecido."
	if not item.mod_slots.has(m.slot):
		return "%s não tem slot '%s'." % [item.display_name, m.slot]
	# Avalia sem contar o mod que será substituído
	var others: Array[StringName] = []
	var current_tags: Array[StringName] = item.tags.duplicate()
	for slot: StringName in mods:
		if slot != m.slot:
			var other := db.mod(mods[slot])
			others.append(mods[slot])
			if other:
				current_tags.append_array(other.adds_tags)
	for t in m.required_tags:
		if not current_tags.has(t):
			return "Requer a característica '%s'." % t
	for t in m.forbidden_tags:
		if current_tags.has(t):
			return "Incompatível com '%s'." % t
	for r in m.requires_mods:
		if not others.has(r):
			return "Requer o mod %s." % r
	for o in others:
		var other := db.mod(o)
		if m.conflicts_with.has(o) or (other and other.conflicts_with.has(mod_id)):
			return "Conflita com %s." % o
	return ""

func attach(mod_id: StringName, db: ContentDB) -> String:
	var error := check_mod(mod_id, db)
	if error != "":
		return error
	var slot := db.mod(mod_id).slot
	var previous: Dictionary = mods.duplicate()
	mods[slot] = mod_id
	# Trocar um mod não pode deixar outro sem seus pré-requisitos
	for other: StringName in mods.values():
		var o := db.mod(other)
		if o and other != mod_id and check_mod(other, db) != "":
			mods = previous
			return "A troca invalidaria o mod %s; remova-o antes." % o.display_name
	return ""

func stat(name: StringName, db: ContentDB) -> float:
	var list: Array = []
	for id: StringName in mods.values():
		var m := db.mod(id)
		if m:
			list.append_array(m.modifiers)
	return Stats.resolve(float(db.item(def_id).base_stats.get(String(name), 0.0)), name, list)

func full_name(db: ContentDB) -> String:
	if data.has("unknown"):
		return "Planta desconhecida"
	var prefixes: PackedStringArray = []
	for slot in db.item(def_id).mod_slots:
		var m := db.mod(mods.get(slot, &""))
		if m and m.name_prefix != "":
			prefixes.append(m.name_prefix)
	var base := db.item(def_id).display_name
	return base if prefixes.is_empty() else "%s (%s)" % [base, ", ".join(prefixes)]

func describe(db: ContentDB) -> String:
	var parts: PackedStringArray = []
	for key: String in db.item(def_id).base_stats:
		parts.append("%s %.1f" % [key, stat(StringName(key), db)])
	var label := "%s [%s]" % [full_name(db), ", ".join(parts)] if not parts.is_empty() else full_name(db)
	if qty > 1:
		label += " x%d" % qty
	if data.has("plant") and not data.has("unknown"):
		label += " (rend. %.2f, qual. %.2f%s)" % [float(data.attrs.get("yield", 1.0)), float(data.attrs.get("quality", 1.0)),
			", TÓXICA" if float(data.get("toxicity", 0.0)) > 0.5 else ""]
	return label

func visual_layers(db: ContentDB) -> Array[StringName]:
	var out: Array[StringName] = []
	if db.item(def_id).visual_layer != &"":
		out.append(db.item(def_id).visual_layer)
	for slot in db.item(def_id).mod_slots:
		var m := db.mod(mods.get(slot, &""))
		if m and m.visual_layer != &"":
			out.append(m.visual_layer)
	return out

func to_dict() -> Dictionary:
	return {"def": def_id, "mods": mods.duplicate(), "qty": qty, "data": data.duplicate(true)}

static func from_dict(d: Dictionary) -> ItemInstance:
	var it := ItemInstance.new(StringName(d.def))
	it.qty = int(d.get("qty", 1))
	it.data = d.get("data", {}).duplicate(true)
	for slot: String in d.mods:
		it.mods[StringName(slot)] = StringName(d.mods[slot])
	return it
