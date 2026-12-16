class_name ItemInstance extends RefCounted

var def_id: StringName
var mods: Dictionary = {}   # slot -> id de ModDef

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
	return "%s [%s]" % [full_name(db), ", ".join(parts)]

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
	return {"def": def_id, "mods": mods.duplicate()}

static func from_dict(d: Dictionary) -> ItemInstance:
	var it := ItemInstance.new(StringName(d.def))
	for slot: String in d.mods:
		it.mods[StringName(slot)] = StringName(d.mods[slot])
	return it
