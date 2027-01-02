class_name Describe extends RefCounted
## Gera explicações a partir dos próprios Resources, então valem também para mods.

const STATS := {
	"physical": "Físico", "mental": "Mental", "social": "Social", "resistance": "Resistência", "dexterity": "Destreza", "focus": "Concentração",
	"aim": "Pontaria", "learning": "Aprendizado", "ingenuity": "Engenho", "knowledge": "Conhecimento", "empathy": "Empatia", "bargaining": "Barganha", "diplomacy": "Diplomacia", "max_hp": "Vida máx.", "max_mana": "Mana máx.", "armor": "Armadura", "strength": "Força",
	"speed": "Velocidade", "charisma": "Carisma", "damage": "Dano", "range": "Alcance",
	"noise": "Ruído", "ammo": "Munição", "spell_power": "Potência mágica", "mana_regen": "Regen. de mana",
	"hp_regen": "Regen. de vida", "perception": "Percepção", "animal_handling": "Trato com animais", "green_thumb": "Mão verde",
}
const STAT_HELP := """COMO OS ATRIBUTOS FUNCIONAM
Físico, Mental e Social são os principais. Cada um se divide em subatributos, e é o sub que faz efeito no jogo.
Treinar um principal melhora todos os subs dele um pouco; treinar um sub melhora só aquele.
Nível, corpo, itens e habilidades também somam. Em 10, um sub está no normal."""

const SLOTS := {
	"torso": "Torso", "pernas": "Pernas", "maos": "Mãos", "pescoco": "Pescoço", "cabelo": "Cabelo",
	"olhos": "Olhos", "orelhas": "Orelhas", "pele": "Pele", "cauda": "Cauda", "chifres": "Chifres", "asas": "Asas",
}
const CHANNELS := {"skin": "Pele", "hair": "Cabelo", "eyes": "Olhos"}
const SCHOOLS := {"destruicao": "Destruição", "restauracao": "Restauração", "alteracao": "Alteração", "ilusao": "Ilusão"}
const CATEGORIES := {"weapon": "Arma", "armor": "Corpo", "head": "Cabeça", "boots": "Pés", "consumable": "Consumível", "gift": "Presente",
	"material": "Material", "food": "Comida", "fruit": "Fruta/semente", "consumable_tool": "Ferramenta", "medical": "Médico"}
const RANGES := {"self": "em mim", "touch": "toque", "target": "à distância"}
const NEEDS := {"fome": "Fome", "descanso": "Descanso", "social": "Social"}

static func label(table: Dictionary, key: Variant) -> String:
	return table.get(String(key), String(key).capitalize())

static func modifiers(list: Array) -> String:
	var out: PackedStringArray = []
	for m: StatModifier in list:
		var name := label(STATS, m.stat)
		match m.op:
			StatModifier.Op.ADD: out.append("%+d %s" % [int(m.value), name])
			StatModifier.Op.PERCENT: out.append("%+d%% %s" % [roundi(m.value * 100.0), name])
			StatModifier.Op.OVERRIDE: out.append("%s = %d" % [name, int(m.value)])
	return ", ".join(out)

static func _has_any(a: Array, b: Array) -> bool:
	return a.any(func(t: Variant) -> bool: return b.has(t))

## O que um conjunto de características corporais libera.
static func unlocks(db: ContentDB, tags: Array) -> String:
	var out: PackedStringArray = []
	for e: SpellEffectDef in db.all(&"SpellEffectDef"):
		if _has_any(e.body_required_tags, tags):
			out.append("magia %s" % e.display_name)
	for i: ItemDef in db.all(&"ItemDef"):
		if _has_any(i.body_required_tags, tags):
			out.append("equipar %s" % i.display_name)
	return ", ".join(out)

static func blocks(db: ContentDB, tags: Array) -> String:
	var out: PackedStringArray = []
	for i: ItemDef in db.all(&"ItemDef"):
		if _has_any(i.body_forbidden_tags, tags):
			out.append("equipar %s" % i.display_name)
	return ", ".join(out)

static func portrait(actor: Actor, db: ContentDB, colored := false) -> String:
	return AsciiArt.portrait(actor, db, colored)

static func item_icon(def: ItemDef, colored := false) -> String:
	return AsciiArt.item_icon(def, colored)

static func building_icon(def: BuildingDef, colored := false) -> String:
	return AsciiArt.building_icon(def, colored)

static func world_map(world: World, size := 23, colored := false) -> String:
	return AsciiArt.world_map(world, size, colored)

static func _lines(description: String, stats: String, free: String, locked: String) -> PackedStringArray:
	var out: PackedStringArray = []
	if description:
		out.append(description)
	out.append("Atributos: " + (stats if stats else "não altera"))
	if free:
		out.append("Libera: " + free)
	if locked:
		out.append("Bloqueia: " + locked)
	return out

static func part(db: ContentDB, p: BodyPartDef) -> String:
	return "\n".join(_lines(p.description, modifiers(p.modifiers), unlocks(db, p.tags), blocks(db, p.tags)))

static func mutation(db: ContentDB, m: MutationDef) -> String:
	var tags: Array = m.grants_tags.duplicate()
	var imposed: PackedStringArray = []
	var replaced: PackedStringArray = []
	for slot: StringName in m.part_overrides:
		var p := db.part(m.part_overrides[slot])
		if p == null:
			continue
		tags.append_array(p.tags)
		var stats := modifiers(p.modifiers)
		imposed.append(p.display_name + (" (%s)" % stats if stats else ""))
		replaced.append(label(SLOTS, slot))
	var locked: PackedStringArray = []
	var equipment := blocks(db, tags)
	if equipment:
		locked.append(equipment)
	if not replaced.is_empty():
		locked.append("sua escolha de " + ", ".join(replaced))
	var rivals: PackedStringArray = []
	for other: MutationDef in db.all(&"MutationDef"):
		if m.conflicts_with.has(other.id) or other.conflicts_with.has(m.id):
			rivals.append(other.display_name)
	if not rivals.is_empty():
		locked.append("mutações " + ", ".join(rivals))
	var out := _lines(m.description, modifiers(m.modifiers), unlocks(db, tags), "; ".join(locked))
	if not imposed.is_empty():
		out.insert(2, "Peças impostas: " + ", ".join(imposed))
	out.append("Herdada pelos filhos: " + ("%d%% de chance" % roundi(m.inherit_chance * 100) if m.heritable else "não"))
	return "\n".join(out)

static func effect_action(db: ContentDB, e: SpellEffectDef, magnitude: int, duration: int) -> String:
	match e.handler:
		&"damage": return "Causa %d de dano (menos a armadura do alvo)" % magnitude
		&"heal": return "Cura %d de vida" % magnitude
		&"buff": return "+%d %s por %d h" % [magnitude, label(STATS, e.param), duration]
		&"debuff": return "-%d %s do alvo por %d h" % [magnitude, label(STATS, e.param), duration]
		&"drain": return "Causa %d de dano e devolve o dano a você como cura" % magnitude
		&"regen": return "Cura %d de vida por hora durante %d h" % [magnitude, duration]
		&"mutate":
			var m := db.mutation(e.param)
			return "Aplica a mutação %s (permanente)" % (m.display_name if m else String(e.param))
	return e.display_name

static func effect(db: ContentDB, e: SpellEffectDef) -> String:
	var limits: PackedStringArray = ["força %d a %d" % [e.min_magnitude, e.max_magnitude]]
	if e.max_duration > 1:
		limits.append("até %d h" % e.max_duration)
	limits.append("área até %d" % e.max_area if e.max_area > 0 else "sem área")
	var out: PackedStringArray = [e.description, "%s · %s · custo base %.1f" % [label(SCHOOLS, e.school), ", ".join(limits), e.base_cost]]
	if not e.body_required_tags.is_empty():
		out.append("Exige no corpo: " + ", ".join(PackedStringArray(e.body_required_tags.map(Tags.label))))
	return "\n".join(out)

static func mod(db: ContentDB, m: ModDef) -> String:
	var out: PackedStringArray = [m.description]
	var stats := modifiers(m.modifiers)
	out.append("Atributos: " + (stats if stats else "não altera"))
	if not m.requires_mods.is_empty():
		out.append("Precisa antes de: " + ", ".join(PackedStringArray(m.requires_mods.map(
			func(id: StringName) -> String: return db.mod(id).display_name if db.mod(id) else String(id)))))
	if not m.adds_tags.is_empty():
		out.append("Adiciona característica: " + ", ".join(PackedStringArray(m.adds_tags)))
	return "\n".join(out)

static func item(db: ContentDB, i: ItemDef) -> String:
	var out: PackedStringArray = ["%s%s" % [label(CATEGORIES, i.category) + ". ", i.description]]
	var needs: PackedStringArray = []
	if i.min_strength > 0:
		needs.append("Força %d" % i.min_strength)
	needs.append_array(PackedStringArray(i.body_required_tags.map(Tags.label)))
	if not needs.is_empty():
		out.append("Exige: " + ", ".join(needs))
	if not i.body_forbidden_tags.is_empty():
		out.append("Não serve em quem tem: " + ", ".join(PackedStringArray(i.body_forbidden_tags.map(Tags.label))))
	if i.grants_mutation != &"" and db.mutation(i.grants_mutation):
		var m := db.mutation(i.grants_mutation)
		out.append("Ao usar, aplica %s (permanente).\n%s" % [m.display_name, mutation(db, m)])
	return "\n".join(out)

static func item_stats(db: ContentDB, it: ItemInstance) -> String:
	var out: PackedStringArray = []
	for key: String in db.item(it.def_id).base_stats:
		out.append("%s %d" % [label(STATS, key), roundi(it.stat(StringName(key), db))])
	return ", ".join(out)

static func building(b: BuildingDef) -> String:
	var out: PackedStringArray = ["Símbolo %s · tamanho %dx%d · custa %d materiais" % [b.symbol, b.size.x, b.size.y, b.material_cost]]
	if b.beds > 0:
		out.append("+%d camas (necessárias para recrutar)" % b.beds)
	for need: String in b.restores:
		out.append("Moradores recuperam %s (até %d de cada vez)" % [label(NEEDS, need), b.capacity])
	for resource: String in b.produces:
		out.append("Produz %d %s por dia" % [int(b.produces[resource]), "materiais" if resource == "materials" else resource])
	if not b.tags.is_empty():
		out.append("Tags: " + ", ".join(PackedStringArray(b.tags.map(func(t: StringName) -> String: return String(t)))))
	if b.capacity > 0 and b.restores.is_empty():
		out.append("Capacidade: %d" % b.capacity)
	if b.power > 0:
		out.append("Defesa %d (reduz invasões e ataques de predadores)" % b.power)
	if b.description:
		out.insert(0, b.description)
	return "\n".join(out)
