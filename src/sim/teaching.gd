class_name Teaching extends RefCounted
## Aprender habilidades e treinar com NPCs (inclusive prisioneiros) ou sozinho.
var w: World

func _init(world: World) -> void:
	w = world

func trainable_text() -> String:
	var names: PackedStringArray = []
	for k: String in Progression.STEPS:
		names.append("%s (%s)" % [k, Attributes.label(StringName(k))])
	return ", ".join(names)

func train_self(stat: String) -> String:
	if not Progression.STEPS.has(stat):
		return "Atributos treináveis: " + trainable_text()
	w.advance(4.0)
	var mult := w.training_multiplier()
	var text := Progression.train(w.player, stat, 6.0, mult)
	return text if text != "" else "Você treina por horas (progresso em %s)." % Attributes.label(StringName(stat))

## Cada NPC é melhor em um atributo (onde mais cresceu).
func specialty(npc: Actor) -> String:
	var best := ""
	var best_points := 0.0
	for k: String in npc.growth:
		if Progression.STEPS.has(k):
			var points := float(npc.growth[k]) / float(Progression.STEPS[k])
			if points > best_points:
				best_points = points
				best = k
	return best

func train_with(npc: Actor, stat: String) -> String:
	if not Progression.STEPS.has(stat):
		return "Atributos treináveis: " + trainable_text()
	if npc.captive:
		return "Prisioneiros só ensinam habilidades ('aprender')."
	if npc.relationship.disposition < 20 and not npc.resident:
		return "%s não quer treinar com você (%d/20)." % [npc.name, npc.relationship.disposition]
	var spec := specialty(npc)
	var mult := (3.0 if stat == spec else 1.5) * w.training_multiplier()
	w.advance(4.0)
	w.player.note(&"talk", 0.5)
	npc.relationship.change(Attributes.relation_gain(w.player, npc.relationship.diminishing("train", 2), w.db))
	var text := Progression.train(w.player, stat, 8.0, mult)
	var tail := "%s é especialista nisso." % npc.name if stat == spec else "%s é melhor em %s." % [npc.name, Attributes.label(StringName(spec)) if spec != "" else "nada em especial"]
	return (text + "\n" if text != "" else "Você treina com %s por horas.\n" % npc.name) + tail

func skills_text(npc: Actor) -> String:
	if npc.skills.is_empty():
		return "%s não tem nada para ensinar." % npc.name
	var lines: PackedStringArray = ["%s sabe:" % npc.name]
	for i in npc.skills.size():
		var cost := "" if npc.captive else " — custo %d materiais" % w.price(10 * int(npc.skills[i].tier))
		lines.append("  %d. %s%s" % [i + 1, Progression.describe_skill(npc.skills[i], w.db), cost])
	return "\n".join(lines)

func learn(npc: Actor, index: int) -> String:
	if npc.dead:
		return "Os mortos não ensinam."
	if npc.skills.is_empty() or index < 0 or index >= npc.skills.size():
		return skills_text(npc)
	if not npc.captive and npc.relationship.disposition < 30:
		return "%s não confia o bastante para ensinar (%d/30)." % [npc.name, npc.relationship.disposition]
	var skill: Dictionary = npc.skills[index]
	if Progression.skill_known(w.player, skill):
		return "Você já conhece algo igual ou melhor."
	var cost := 0 if npc.captive else w.price(10 * int(skill.tier))
	if w.materials < cost:
		return "Faltam materiais (%d)." % cost
	w.materials -= cost
	if cost > 0:
		Progression.train(w.player, "bargaining", 2.0)
	w.advance(6.0)
	Progression.learn_skill(w.player, skill)
	w.player.note(&"talk")
	return "Você aprende %s com %s." % [Progression.describe_skill(skill, w.db), npc.name]
