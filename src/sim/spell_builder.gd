class_name SpellBuilder extends RefCounted
## Compõe magias a partir de SpellEffectDef. Uma magia é só um Dictionary (salvável).
const RANGES := {"self": 1.0, "touch": 1.0, "target": 1.4}

var db: ContentDB
var spell_name: String = ""
var components: Array = []
## Se definido, efeitos que exigem uma característica corporal são validados contra ele.
var caster: Actor

func _init(content: ContentDB) -> void:
	db = content

func add(effect_id: StringName, magnitude: int, duration := 1, area := 0, spell_range := "target") -> String:
	var e := db.effect(effect_id)
	if e == null:
		return "Efeito desconhecido: %s" % effect_id
	if caster:
		var missing := caster.missing_tag(e.body_required_tags, db)
		if missing != &"":
			return "%s exige %s." % [e.display_name, Tags.label(missing)]
	if magnitude < e.min_magnitude or magnitude > e.max_magnitude:
		return "Magnitude deve ficar entre %d e %d." % [e.min_magnitude, e.max_magnitude]
	if duration < 1 or duration > e.max_duration:
		return "Duração deve ficar entre 1 e %d horas." % e.max_duration
	if area < 0 or area > e.max_area:
		return "Área deve ficar entre 0 e %d." % e.max_area
	if not RANGES.has(spell_range):
		return "Alcance: self, touch ou target."
	components.append({"effect": String(effect_id), "magnitude": magnitude, "duration": duration, "area": area, "range": spell_range})
	return ""

static func component_cost(c: Dictionary, content: ContentDB) -> float:
	var e := content.effect(StringName(c.effect))
	if e == null:
		return 0.0
	return e.base_cost * pow(float(c.magnitude), 1.1) * pow(float(c.duration), 0.6) \
		* (1.0 + 0.25 * float(c.area)) * float(RANGES[c.range])

## Com `user`, aplica o desconto do atributo Mental dele.
static func cost_of(spell: Dictionary, content: ContentDB, user: Actor = null) -> int:
	var total := 0.0
	for c: Dictionary in spell.components:
		total += component_cost(c, content)
	if user:
		total *= 1.0 - Attributes.mana_discount(user, content)
	return ceili(total)

func build() -> Dictionary:
	if components.is_empty() or spell_name.strip_edges() == "":
		return {}
	return {"name": spell_name.strip_edges(), "components": components.duplicate(true)}
