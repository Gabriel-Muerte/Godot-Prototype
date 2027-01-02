class_name NpcGenerator extends RefCounted
## Gera NPCs usando os mesmos sistemas do jogador (genes, mutações, mods, magias).

## `faction`: se informada, o NPC é membro dela. `level`: 0 = sorteia (1-4).
static func generate(db: ContentDB, rng: RandomNumberGenerator, archetype_id: StringName = &"", faction: Faction = null, level := 0) -> Actor:
	var list: Array = db.all(&"ArchetypeDef").filter(func(a: ArchetypeDef) -> bool: return not a.hostile)
	var arch: ArchetypeDef = db.archetype(archetype_id) if archetype_id != &"" else list[rng.randi() % list.size()]
	var npc := Actor.new()
	npc.archetype = arch.id
	npc.name = arch.names[rng.randi() % arch.names.size()]
	npc.age = rng.randi_range(Actor.ADULT_AGE + 2, 60)
	npc.genome = Genetics.random_genome(db, rng)
	npc.body = Genetics.express(npc.genome, db, rng)
	if not arch.mutation_pool.is_empty() and rng.randf() < arch.mutation_chance:
		npc.body.add_mutation(arch.mutation_pool[rng.randi() % arch.mutation_pool.size()], db)
	if not arch.item_pool.is_empty():
		give_random_item(npc, arch.item_pool[rng.randi() % arch.item_pool.size()], db, rng)
	if not arch.spell_effect_pool.is_empty() and rng.randf() < arch.spell_chance:
		var spell := random_spell(arch, npc, db, rng)
		if not spell.is_empty():
			npc.spells.append(spell)
	npc.relationship.disposition = rng.randi_range(arch.min_disposition, arch.max_disposition)
	npc.hostile = arch.hostile
	npc.thief = rng.randf() < arch.thief_chance
	if faction != null:
		FactionGenerator.apply(db, rng, faction, npc)
		if faction.is_hostile():
			npc.hostile = true
			npc.relationship.disposition = mini(npc.relationship.disposition, -20)
		else:
			npc.relationship.disposition += faction.rel / 4
	# Nível e crescimento (mesmas regras do jogador, sem escolhas)
	npc.level = level if level > 0 else rng.randi_range(1, 4)
	if faction != null:
		npc.standing = clampi(rng.randi_range(-5, 25) + faction.standing_for(npc.body, db), -100, 100)
		npc.level = maxi(1, npc.level + (1 if npc.standing >= 40 and level <= 0 else -1 if npc.standing <= -20 else 0))
	for i in npc.level - 1:
		for k: String in Progression.LEVEL_GROWTH:
			npc.growth[k] = float(npc.growth.get(k, 0.0)) + float(Progression.LEVEL_GROWTH[k])
	SkillGenerator.assign_to_npc(db, npc, rng)
	if faction != null:
		FactionGenerator.equip_by_standing(db, rng, faction, npc)
	if faction == null or npc.standing > -20:
		FactionGenerator.give_extras(db, rng, npc)
	return npc

static func give_random_item(npc: Actor, item_id: StringName, db: ContentDB, rng: RandomNumberGenerator) -> void:
	var item := ItemInstance.new(item_id)
	for m: ModDef in db.all(&"ModDef"):
		if rng.randf() < 0.35 and not item.mods.has(m.slot):
			item.attach(m.id, db)  # recusa sozinho se incompatível
	npc.add_item(item, db)
	var category := db.item(item_id).category
	if npc.equip_block(item_id, db) == "":
		npc.equipped[String(category)] = item

static func random_spell(arch: ArchetypeDef, npc: Actor, db: ContentDB, rng: RandomNumberGenerator) -> Dictionary:
	return spell_for(db.effect(arch.spell_effect_pool[rng.randi() % arch.spell_effect_pool.size()]), npc, rng, db)

static func spell_for(effect: SpellEffectDef, npc: Actor, rng: RandomNumberGenerator, db: ContentDB) -> Dictionary:
	if effect == null:
		return {}
	var builder := SpellBuilder.new(db)
	builder.caster = npc
	builder.spell_name = "%s de %s" % [effect.display_name, npc.name]
	var error := builder.add(effect.id, rng.randi_range(effect.min_magnitude, mini(effect.max_magnitude, 20)),
		rng.randi_range(1, effect.max_duration), rng.randi_range(0, effect.max_area),
		"self" if effect.handler in [&"buff", &"regen", &"heal"] else "target")
	# Efeitos que exigem uma característica corporal que o NPC não tem são recusados
	return builder.build() if error == "" else {}
