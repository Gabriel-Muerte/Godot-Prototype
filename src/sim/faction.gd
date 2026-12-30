class_name Faction extends RefCounted
## Facção gerada proceduralmente. As tags (FactionTraitDef) sorteadas moldam itens, corpo e magias dos membros.
const HOSTILE_AT := -40
const ALLIED_AT := 40

var id: int = 0
var name: String = ""
var traits: Array[StringName] = []
## Relação com o jogador (-100..100)
var rel: int = 0
## Já foi encontrada pelo jogador
var known: bool = false
var location_id: int = -1
# Resultado da mistura das tags (calculado na geração):
var item_weights: Dictionary = {}      # tag/categoria/id de item -> multiplicador
var part_chances: Dictionary = {}      # id de peça -> chance (1.0 = todos os membros)
var mutation_chances: Dictionary = {}
var effect_weights: Dictionary = {}
var spell_chance_bonus: float = 0.0
var thief_bonus: float = 0.0
var building_weights: Dictionary = {}

func stance() -> StringName:
	if rel <= HOSTILE_AT:
		return &"hostil"
	return &"aliada" if rel >= ALLIED_AT else &"neutra"

func is_hostile() -> bool:
	return rel <= HOSTILE_AT

## Quanto a aparência de um corpo agrada a facção (-40..40). Usa tags e ids das peças,
## já considerando mutações. Cada característica conta uma vez por traço.
func appearance_opinion(body: Body, db: ContentDB) -> int:
	var found := {}
	for tag in body.tags(db):
		found[String(tag)] = true
	for slot: Variant in body.slots(db):
		found[String(body.effective_part(slot, db))] = true
	var total := 0
	for t in traits:
		var def := db.faction_trait(t)
		if def == null:
			continue
		for key: String in def.opinions:
			if found.has(key):
				total += int(def.opinions[key])
	return clampi(total, -40, 40)

func change(amount: int) -> void:
	rel = clampi(rel + amount, -100, 100)

func describe(db: ContentDB) -> String:
	var tag_names: PackedStringArray = []
	for t in traits:
		var def := db.faction_trait(t)
		tag_names.append(def.display_name if def else String(t))
	var lines: PackedStringArray = ["%s [%s, relação %d] — tags: %s" % [name, stance(), rel, ", ".join(tag_names)]]
	var everyone: PackedStringArray = []
	var some: PackedStringArray = []
	for p: String in part_chances:
		var def := db.part(StringName(p))
		var label := def.display_name if def else p
		if float(part_chances[p]) >= 0.999:
			everyone.append(label)
		else:
			some.append("%s (%d%%)" % [label, int(float(part_chances[p]) * 100.0)])
	if not everyone.is_empty():
		lines.append("  Todos os membros têm: " + ", ".join(everyone))
	if not some.is_empty():
		lines.append("  Comum entre os membros: " + ", ".join(some))
	var favored: PackedStringArray = []
	for k: String in item_weights:
		if float(item_weights[k]) > 1.0:
			favored.append(k)
	if not favored.is_empty():
		lines.append("  Preferem itens: " + ", ".join(favored))
	return "\n".join(lines)

func to_dict() -> Dictionary:
	var t: Array = []
	for x in traits:
		t.append(String(x))
	return {"id": id, "name": name, "traits": t, "rel": rel, "known": known, "location_id": location_id,
		"item_weights": item_weights.duplicate(), "part_chances": part_chances.duplicate(),
		"mutation_chances": mutation_chances.duplicate(), "effect_weights": effect_weights.duplicate(),
		"spell_chance_bonus": spell_chance_bonus, "thief_bonus": thief_bonus, "building_weights": building_weights.duplicate()}

static func from_dict(d: Dictionary) -> Faction:
	var f := Faction.new()
	f.id = int(d.id)
	f.name = String(d.name)
	for t: Variant in d.traits:
		f.traits.append(StringName(t))
	f.rel = int(d.rel)
	f.known = bool(d.known)
	f.location_id = int(d.location_id)
	f.item_weights = d.item_weights.duplicate()
	f.part_chances = d.part_chances.duplicate()
	f.mutation_chances = d.mutation_chances.duplicate()
	f.effect_weights = d.effect_weights.duplicate()
	f.spell_chance_bonus = float(d.spell_chance_bonus)
	f.thief_bonus = float(d.thief_bonus)
	f.building_weights = d.building_weights.duplicate()
	return f
