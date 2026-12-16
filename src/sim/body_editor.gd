class_name BodyEditor extends RefCounted
## Editor validado. Usado na criação; pode ser reutilizado em "cirurgia", espelho mágico etc.

var actor: Actor
var db: ContentDB

func _init(target: Actor, content: ContentDB) -> void:
	actor = target
	db = content

func options(slot: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for p: BodyPartDef in db.all(&"BodyPartDef"):
		if p.slot == slot and p.selectable_at_creation:
			out.append(p.id)
	return out

func all_slots() -> Array[StringName]:
	var out: Array[StringName] = []
	for p: BodyPartDef in db.all(&"BodyPartDef"):
		if not out.has(p.slot):
			out.append(p.slot)
	return out

func set_part(slot: StringName, id: StringName) -> String:
	if id == &"nenhum":
		if not is_optional(slot):
			return "O slot %s não pode ficar vazio." % slot
		actor.body.parts.erase(slot)
		return ""
	if not options(slot).has(id):
		return "Opção inválida para %s. Use: opcoes %s" % [slot, slot]
	actor.body.parts[slot] = id
	return ""

func is_optional(slot: StringName) -> bool:
	for g: GeneDef in db.all(&"GeneDef"):
		if g.target == "part:" + slot:
			return g.alleles.has("nenhum")
	return false

func set_color(channel: String, color: String) -> String:
	for g: GeneDef in db.all(&"GeneDef"):
		if g.target == "color:" + channel:
			if not g.alleles.has(color):
				return "Cores para %s: %s" % [channel, ", ".join(g.alleles.keys())]
			actor.body.colors[channel] = color
			return ""
	return "Canal de cor inválido (skin, hair, eyes)."

func set_value(name: String, value: float) -> String:
	for g: GeneDef in db.all(&"GeneDef"):
		if g.target == "value:" + name:
			if value < g.min_value or value > g.max_value:
				return "%s deve ficar entre %s e %s." % [name, g.min_value, g.max_value]
			actor.body.values[name] = value
			return ""
	return "Medida inválida (height, build)."

func toggle_mutation(id: StringName) -> String:
	if actor.body.mutations.has(id):
		actor.body.remove_mutation(id)
		return ""
	var def := db.mutation(id)
	if def == null or not def.selectable_at_creation:
		return "Mutação não disponível na criação."
	return actor.body.add_mutation(id, db)

func commit() -> void:
	actor.genome = Genetics.genome_from_body(actor.body, db)
