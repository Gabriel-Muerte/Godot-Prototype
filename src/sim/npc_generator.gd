class_name NpcGenerator extends RefCounted
## Gera NPCs usando os mesmos sistemas do jogador (genes, mutações, mods, magias).

static func generate(db: ContentDB, rng: RandomNumberGenerator, archetype_id: StringName = &"") -> Actor:
	var list := db.all(&"ArchetypeDef")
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
	return npc

static func give_random_item(npc: Actor, item_id: StringName, db: ContentDB, rng: RandomNumberGenerator) -> void:
	var item := ItemInstance.new(item_id)
	for m: ModDef in db.all(&"ModDef"):
		if rng.randf() < 0.35 and not item.mods.has(m.slot):
			item.attach(m.id, db)  # recusa sozinho se incompatível
	npc.inventory.append(item)
	var category := db.item(item_id).category
	if npc.equip_block(item_id, db) == "":
		npc.equipped[String(category)] = item

static func random_spell(arch: ArchetypeDef, npc: Actor, db: ContentDB, rng: RandomNumberGenerator) -> Dictionary:
	var effect := db.effect(arch.spell_effect_pool[rng.randi() % arch.spell_effect_pool.size()])
	var builder := SpellBuilder.new(db)
	builder.caster = npc
	builder.spell_name = "%s de %s" % [effect.display_name, npc.name]
	builder.add(effect.id, rng.randi_range(effect.min_magnitude, mini(effect.max_magnitude, 20)),
		rng.randi_range(1, effect.max_duration), rng.randi_range(0, effect.max_area),
		"self" if effect.handler in [&"buff", &"regen", &"heal"] else "target")
	return builder.build()
