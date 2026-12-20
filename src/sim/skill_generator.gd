class_name SkillGenerator extends RefCounted
## Gera habilidades personalizadas combinando moldes (SkillTemplateDef) com as
## mutações/corpo e os hábitos do personagem. Não existe lista pronta de habilidades.
## [masc. sing., fem. sing., masc. plural, fem. plural] — o molde escolhe com {adj}, {adjf}, {adjp}, {adjfp}
const ADJECTIVES: Array[Array] = [["Afiado", "Afiada", "Afiados", "Afiadas"], ["Selvagem", "Selvagem", "Selvagens", "Selvagens"],
	["Antigo", "Antiga", "Antigos", "Antigas"], ["Silencioso", "Silenciosa", "Silenciosos", "Silenciosas"],
	["Ardente", "Ardente", "Ardentes", "Ardentes"], ["Persistente", "Persistente", "Persistentes", "Persistentes"],
	["Sombrio", "Sombria", "Sombrios", "Sombrias"], ["Radiante", "Radiante", "Radiantes", "Radiantes"],
	["Implacável", "Implacável", "Implacáveis", "Implacáveis"], ["Sereno", "Serena", "Serenos", "Serenas"],
	["Errante", "Errante", "Errantes", "Errantes"], ["Obstinado", "Obstinada", "Obstinados", "Obstinadas"]]
const TIER_TITLES: Array[String] = ["", "", "Maior", "Superior", "Mestre", "Supremo"]

## Pontos que o corpo e as mutações do ator oferecem (tags de peças + ids de mutação).
static func body_keys(actor: Actor, db: ContentDB) -> Array[StringName]:
	var out: Array[StringName] = actor.body.tags(db)
	for m in actor.body.mutations:
		out.append(m)
	return out

static func weight_of(t: SkillTemplateDef, actor: Actor, keys: Array[StringName]) -> float:
	var w := t.weight
	if not t.affinity.is_empty():
		var match_found := false
		for a in t.affinity:
			if keys.has(a):
				match_found = true
		w *= 4.0 if match_found else 0.15
	if t.habit != &"":
		w *= 1.0 + minf(float(actor.habits.get(String(t.habit), 0.0)) / 8.0, 4.0)
	return w

static func tier_for(actor: Actor, rng: RandomNumberGenerator) -> int:
	return clampi(1 + int(actor.level / 3.0) + (1 if rng.randf() < 0.25 else 0), 1, 5)

static func generate_one(db: ContentDB, actor: Actor, rng: RandomNumberGenerator, exclude: Array = []) -> Dictionary:
	var keys := body_keys(actor, db)
	var pool: Array = []
	var total := 0.0
	for t: SkillTemplateDef in db.all(&"SkillTemplateDef"):
		if exclude.has(t.id):
			continue
		var w := weight_of(t, actor, keys)
		pool.append([t, w])
		total += w
	if pool.is_empty():
		return {}
	var roll := rng.randf() * total
	var chosen: SkillTemplateDef = pool[0][0]
	for entry: Array in pool:
		roll -= float(entry[1])
		if roll <= 0.0:
			chosen = entry[0]
			break
	return build(db, chosen, tier_for(actor, rng), rng)

static func build(db: ContentDB, t: SkillTemplateDef, tier: int, rng: RandomNumberGenerator) -> Dictionary:
	var pattern := t.names[rng.randi() % t.names.size()] if not t.names.is_empty() else t.display_name
	var title := String(TIER_TITLES[tier]) if tier < TIER_TITLES.size() else ""
	var adj: Array = ADJECTIVES[rng.randi() % ADJECTIVES.size()]
	var skill_name := pattern.replace("{adjfp}", adj[3]).replace("{adjp}", adj[2]).replace("{adjf}", adj[1]).replace("{adj}", adj[0])
	if title != "":
		skill_name += " " + title
	var skill := {"id": "%s_%d_%d" % [t.id, tier, rng.randi() % 100000], "name": skill_name, "kind": String(t.kind),
		"template": String(t.id), "tier": tier}
	if t.kind == &"spell":
		var b := SpellBuilder.new(db)
		b.spell_name = skill_name
		var magnitude := t.base_magnitude + t.magnitude_per_tier * (tier - 1)
		var e := db.effect(t.effect)
		if e == null:
			return {}
		magnitude = clampi(magnitude, e.min_magnitude, e.max_magnitude)
		var error := b.add(t.effect, magnitude, clampi(t.duration + tier - 1, 1, maxi(e.max_duration, 1)), clampi(t.area, 0, e.max_area), t.spell_range)
		if error != "":
			return {}
		skill["spell"] = b.build()
	else:
		skill["stat"] = String(t.stat)
		skill["percent"] = t.percent
		skill["value"] = snappedf(t.base_value + t.per_tier * (tier - 1), 0.01)
	return skill

## Três opções diferentes entre si (por molde).
static func offers(db: ContentDB, actor: Actor, rng: RandomNumberGenerator, count := 3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var used: Array = []
	for t in actor.skills:
		if int(t.tier) >= 5:
			used.append(StringName(t.template))
	for i in count:
		var skill := generate_one(db, actor, rng, used)
		if skill.is_empty():
			break
		out.append(skill)
		used.append(StringName(skill.template))
	return out

## Habilidades iniciais de um NPC conforme o nível, arquétipo e corpo.
static func assign_to_npc(db: ContentDB, npc: Actor, rng: RandomNumberGenerator) -> void:
	var arch := db.archetype(npc.archetype)
	if arch:
		for h in arch.habits:
			npc.note(h, rng.randf_range(2.0, 8.0))
	var count := clampi(rng.randi_range(0, 1) + int(npc.level / 3.0), 0, 3)
	var used: Array = []
	for i in count:
		var skill := generate_one(db, npc, rng, used)
		if skill.is_empty():
			break
		used.append(StringName(skill.template))
		Progression.learn_skill(npc, skill)
