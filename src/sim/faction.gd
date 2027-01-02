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
## Regra "Against the Heavens": hostil sem mexer em `rel` (não é salvo; vem das regras)
var forced_hostile := false
var location_id: int = -1
# Resultado da mistura das tags (calculado na geração):
var item_weights: Dictionary = {}      # tag/categoria/id de item -> multiplicador
var part_chances: Dictionary = {}      # id de peça -> chance (1.0 = todos os membros)
var mutation_chances: Dictionary = {}
var effect_weights: Dictionary = {}
var spell_chance_bonus: float = 0.0
var thief_bonus: float = 0.0
var building_weights: Dictionary = {}
## Preferência de peças: id -> TIER_MAIN, TIER_OK ou TIER_BAD
var part_tiers: Dictionary = {}
## Relação com outras facções: id -> valor (negativo = rival)
var relations: Dictionary = {}
## Facção de onde vieram os exilados (-1 = não é uma facção de exilados)
var origin_id := -1
## O que aconteceu com membros rejeitados
var history: Array = []
## Combates perdidos contra outras facções
var defeats := 0
const TIER_MAIN := 3
const TIER_OK := 1
const TIER_BAD := -2

## Por slot, a peça mais comum é a principal e as demais são aceitas.
## Peças que as opiniões da facção desprezam ficam no lado negativo.
func build_tiers(db: ContentDB) -> void:
	part_tiers.clear()
	var main := {}
	for id: String in part_chances:
		var def := db.part(StringName(id))
		if def == null:
			continue
		part_tiers[id] = TIER_OK
		if not main.has(def.slot) or float(part_chances[id]) > float(part_chances[main[def.slot]]):
			main[def.slot] = id
	for id: String in main.values():
		part_tiers[id] = TIER_MAIN
	for t in traits:
		var trait_def := db.faction_trait(t)
		if trait_def == null:
			continue
		for key: String in trait_def.opinions:
			for part: Resource in db.all(&"BodyPartDef"):
				if (String(part.id) == key or part.tags.has(StringName(key))) and not part_tiers.has(String(part.id)):
					part_tiers[String(part.id)] = TIER_OK if int(trait_def.opinions[key]) > 0 else TIER_BAD

## Quanto o corpo de um membro pesa na lealdade dele.
func standing_for(body: Body, db: ContentDB) -> int:
	var total := 0.0
	var checked := {}
	for id: String in part_tiers:
		if int(part_tiers[id]) != TIER_MAIN:
			continue
		var slot: StringName = db.part(StringName(id)).slot
		checked[slot] = true
		var has := String(body.effective_part(slot, db))
		var weight := float(part_chances.get(id, 1.0))
		if has == id:
			total += 20.0
		elif int(part_tiers.get(has, 0)) == TIER_OK:
			total += 5.0
		elif has == "":
			total -= 30.0 * weight
		else:
			total -= (45.0 if int(part_tiers.get(has, 0)) == TIER_BAD else 30.0 * weight)
	for slot: Variant in body.slots(db):
		if not checked.has(slot) and int(part_tiers.get(String(body.effective_part(slot, db)), 0)) == TIER_BAD:
			total -= 45.0
	return roundi(total)

func stance() -> StringName:
	if is_hostile():
		return &"hostil"
	return &"aliada" if rel >= ALLIED_AT else &"neutra"

func is_hostile() -> bool:
	return forced_hostile or rel <= HOSTILE_AT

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
	for tier: Array in [[TIER_MAIN, "Principais"], [TIER_OK, "Aceitas"], [TIER_BAD, "Rejeitadas"]]:
		var labels: PackedStringArray = []
		for p: String in part_tiers:
			if int(part_tiers[p]) == tier[0] and db.part(StringName(p)):
				labels.append(db.part(StringName(p)).display_name)
		if not labels.is_empty():
			lines.append("  Partes %s: %s" % [tier[1].to_lower(), ", ".join(labels)])
	if origin_id >= 0:
		lines.append("  Exilados: inimigos de quem os expulsou.")
	if not history.is_empty():
		lines.append("  Destinos recentes: " + "; ".join(PackedStringArray(history.slice(-3))))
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
		"spell_chance_bonus": spell_chance_bonus, "thief_bonus": thief_bonus, "building_weights": building_weights.duplicate(),
		"part_tiers": part_tiers.duplicate(), "relations": relations.duplicate(), "origin_id": origin_id, "history": history.duplicate(), "defeats": defeats}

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
	f.part_tiers = d.get("part_tiers", {}).duplicate()
	for k: Variant in d.get("relations", {}):
		f.relations[int(k)] = int(d.relations[k])
	f.origin_id = int(d.get("origin_id", -1))
	f.history = d.get("history", []).duplicate()
	f.defeats = int(d.get("defeats", 0))
	return f
