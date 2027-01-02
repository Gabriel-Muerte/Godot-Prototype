class_name Progression extends RefCounted
## Nível, experiência, treino por uso e aprendizado de habilidades.
## Estatística -> ganho por ponto de treino.
const STEPS := {"max_hp": 5.0, "max_mana": 5.0, "strength": 0.5, "speed": 0.25, "charisma": 0.5,
	"spell_power": 0.5, "mana_regen": 0.5, "hp_regen": 0.25, "armor": 0.25,
	"physical": 0.5, "mental": 0.5, "social": 0.5,
	"resistance": 0.5, "dexterity": 0.5, "perception": 0.5, "focus": 0.5, "aim": 0.5, "learning": 0.5, "ingenuity": 0.5,
	"knowledge": 0.5, "green_thumb": 0.5, "empathy": 0.5, "animal_handling": 0.5, "bargaining": 0.5, "diplomacy": 0.5}
const LEVEL_GROWTH := {"max_hp": 8.0, "max_mana": 5.0, "spell_power": 0.5, "strength": 0.5,
	"physical": 0.5, "mental": 0.5, "social": 0.5}
static func xp_needed(level: int) -> int:
	return 60 * level + 20 * level * level / 4

## Devolve mensagens (vazio se nada aconteceu). Só o jogador recebe escolhas de habilidade.
static func gain_xp(actor: Actor, amount: int, db: ContentDB, rng: RandomNumberGenerator, is_player := true) -> PackedStringArray:
	var out: PackedStringArray = []
	actor.xp += amount
	while actor.xp >= xp_needed(actor.level):
		actor.xp -= xp_needed(actor.level)
		out.append(level_up(actor, db, rng, is_player))
	return out

static func level_up(actor: Actor, db: ContentDB, rng: RandomNumberGenerator, is_player := true) -> String:
	actor.level += 1
	for k: String in LEVEL_GROWTH:
		actor.growth[k] = float(actor.growth.get(k, 0.0)) + float(LEVEL_GROWTH[k])
	var text := "%s sobe para o nível %d!" % [actor.name, actor.level]
	if is_player:
		var options := SkillGenerator.offers(db, actor, rng, 3)
		if not options.is_empty():
			actor.skill_offers.append({"level": actor.level, "options": options})
			text += " Há uma nova habilidade para escolher (use 'habilidades')."
	return text

## Treino por uso. `multiplier` vem de estruturas de treino, mestres etc.
static func train(actor: Actor, stat: String, amount: float, multiplier := 1.0) -> String:
	if not STEPS.has(stat):
		return ""
	var progress := float(actor.training.get(stat, 0.0)) + amount * multiplier
	var step := float(STEPS[stat])
	var message := ""
	while true:
		# Cada ponto exige um pouco mais que o anterior
		var points := float(actor.growth.get(stat, 0.0)) / step
		var needed := 20.0 * pow(1.12, points)
		if progress < needed:
			break
		progress -= needed
		actor.growth[stat] = snappedf(float(actor.growth.get(stat, 0.0)) + step, 0.01)
		message = "%s aumentou %s (+%s)." % [actor.name, String(Attributes.label(StringName(stat))).to_lower(), String.num(step)]
	actor.training[stat] = progress
	return message

## Registra o uso de uma magia: custos altos treinam regeneração de mana e potência.
static func on_cast(actor: Actor, cost: int, harmful: bool) -> PackedStringArray:
	var out: PackedStringArray = []
	actor.note(&"cast")
	if harmful:
		actor.note(&"hurt")
	for message in [train(actor, "mana_regen", cost / 10.0), train(actor, "spell_power", cost / 25.0), train(actor, "max_mana", cost / 20.0), train(actor, "focus", cost / 15.0)]:
		if message != "":
			out.append(message)
	return out

static func skill_known(actor: Actor, skill: Dictionary) -> bool:
	for s in actor.skills:
		if s.template == skill.template and int(s.tier) >= int(skill.tier):
			return true
	return false

## Adiciona a habilidade (substitui versão de tier menor). Habilidades de magia viram magias.
static func learn_skill(actor: Actor, skill: Dictionary) -> void:
	for i in range(actor.skills.size() - 1, -1, -1):
		if actor.skills[i].template == skill.template:
			if actor.skills[i].kind == "spell":
				_drop_spell(actor, String(actor.skills[i].spell.name))
			actor.skills.remove_at(i)
	actor.skills.append(skill.duplicate(true))
	if skill.kind == "spell":
		var spell: Dictionary = skill.spell.duplicate(true)
		spell["skill"] = true
		actor.spells.append(spell)

static func _drop_spell(actor: Actor, spell_name: String) -> void:
	for i in range(actor.spells.size() - 1, -1, -1):
		if actor.spells[i].name == spell_name:
			actor.spells.remove_at(i)

static func describe_skill(skill: Dictionary, db: ContentDB) -> String:
	if skill.kind == "passive":
		return "%s (nível %d): %s %s%s" % [skill.name, int(skill.tier), "+" if float(skill.value) >= 0 else "", String.num(float(skill.value)) + ("%" if skill.percent else ""),
			" " + Attributes.label(StringName(skill.stat)).to_lower()]
	var e := db.effect(StringName(skill.spell.components[0].effect))
	return "%s (nível %d): magia de %s, custo %d mana" % [skill.name, int(skill.tier), e.display_name if e else "?", SpellBuilder.cost_of(skill.spell, db)]
