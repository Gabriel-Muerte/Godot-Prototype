class_name FactionGenerator extends RefCounted
const PREFIXES: Array[String] = ["Clã", "Irmandade", "Ordem", "Bando", "Legião", "Corte", "Tribo", "Colônia"]
const MAX_PART_CHANCE := 0.85
const GENERIC_WORDS: Array[String] = ["do Cinza", "da Aurora", "do Vale Frio", "da Maré", "do Ferro Velho", "dos Quatro Ventos", "da Brasa"]

static func _weighted_pick(items: Array, weights: Array, rng: RandomNumberGenerator) -> Variant:
	var total := 0.0
	for w: float in weights:
		total += w
	var roll := rng.randf() * total
	for i in items.size():
		roll -= float(weights[i])
		if roll <= 0.0:
			return items[i]
	return items.back()

## `want`: &"hostil", &"neutra" ou &"" (sorteia). As tags de hostilidade entram no sorteio.
static func generate(db: ContentDB, rng: RandomNumberGenerator, id: int, want: StringName, used_names: Array) -> Faction:
	var f := Faction.new()
	f.id = id
	var pool: Array = db.all(&"FactionTraitDef")
	var picked: Array[FactionTraitDef] = []
	var count := rng.randi_range(2, 3)
	for i in count:
		var weights: Array = []
		for t: FactionTraitDef in pool:
			var w := 0.0 if picked.has(t) else 1.0
			# Tags de hostilidade opostas não se misturam (Pacifistas + Saqueadores)
			var so_far := 0
			for already in picked:
				so_far += already.hostility
			if t.hostility * so_far < 0 and (absi(t.hostility) >= 20 or absi(so_far) >= 20):
				w = 0.0
			if want == &"hostil":
				w *= 1.0 + maxf(0.0, float(t.hostility) / 10.0)
			elif want == &"neutra":
				w *= 1.0 + maxf(0.0, -float(t.hostility) / 10.0)
			weights.append(w)
		picked.append(_weighted_pick(pool, weights, rng))
	var hostility := 0
	for t in picked:
		f.traits.append(t.id)
		hostility += t.hostility
		f.spell_chance_bonus += t.spell_chance_bonus
		f.thief_bonus += t.thief_bonus
		for k: String in t.item_weights:
			f.item_weights[k] = float(f.item_weights.get(k, 1.0)) * float(t.item_weights[k])
		for k: String in t.effect_weights:
			f.effect_weights[k] = float(f.effect_weights.get(k, 1.0)) * float(t.effect_weights[k])
		for k: String in t.building_weights:
			f.building_weights[k] = float(f.building_weights.get(k, 0.0)) + float(t.building_weights[k])
		for k: String in t.part_chances:
			# "Todos" vale 100%; senão a chance varia um pouco de facção para facção
			var chance := 1.0 if t.all_members else clampf(float(t.part_chances[k]) * rng.randf_range(0.8, 1.2), 0.05, 0.95)
			f.part_chances[k] = maxf(float(f.part_chances.get(k, 0.0)), chance)
		for k: String in t.mutation_chances:
			f.mutation_chances[k] = maxf(float(f.mutation_chances.get(k, 0.0)), clampf(float(t.mutation_chances[k]) * rng.randf_range(0.8, 1.2), 0.05, 1.0))
	f.build_tiers(db)
	match want:
		&"hostil": f.rel = rng.randi_range(-70, -45)
		&"neutra": f.rel = rng.randi_range(-15, 25)
		_: f.rel = clampi(rng.randi_range(-30, 30) - hostility, -80, 60)
	# Nome: prefixo + palavra de uma das tags (ou genérica), sem repetir
	for attempt in 20:
		var word: String = GENERIC_WORDS[rng.randi() % GENERIC_WORDS.size()]
		var source := picked[rng.randi() % picked.size()]
		if not source.name_words.is_empty() and rng.randf() < 0.8:
			word = source.name_words[rng.randi() % source.name_words.size()]
		f.name = "%s %s" % [PREFIXES[rng.randi() % PREFIXES.size()], word]
		if not used_names.has(f.name):
			break
	return f

static func _item_weight(f: Faction, item: ItemDef) -> float:
	var w := float(f.item_weights.get(String(item.id), 1.0)) * float(f.item_weights.get(String(item.category), 1.0))
	for t in item.tags:
		w *= float(f.item_weights.get(String(t), 1.0))
	return w

static func _pick_item(db: ContentDB, f: Faction, category: StringName, rng: RandomNumberGenerator) -> ItemDef:
	var items: Array = []
	var weights: Array = []
	for it: ItemDef in db.all(&"ItemDef"):
		if it.category == category:
			items.append(it)
			weights.append(_item_weight(f, it))
	return _weighted_pick(items, weights, rng) if not items.is_empty() else null

## Aplica a facção a um NPC já gerado: itens, corpo, mutações e magias.
static func apply(db: ContentDB, rng: RandomNumberGenerator, f: Faction, npc: Actor) -> void:
	npc.faction_id = f.id
	# Corpo: por slot, tenta a peça principal e depois as aceitas. Quem não pega
	# nenhuma fica com a anatomia dos próprios genes (ou sem a peça).
	var by_slot := {}
	for part_id: String in f.part_chances:
		var def := db.part(StringName(part_id))
		if def:
			if not by_slot.has(def.slot):
				by_slot[def.slot] = []
			by_slot[def.slot].append(part_id)
	for slot: StringName in by_slot:
		var ids: Array = by_slot[slot]
		ids.sort_custom(func(a: String, b: String) -> bool: return int(f.part_tiers.get(a, 0)) > int(f.part_tiers.get(b, 0)))
		for part_id: String in ids:
			# Mesmo o traço "de todos" admite alguns que nascem diferentes
			if rng.randf() < minf(float(f.part_chances[part_id]), MAX_PART_CHANCE):
				npc.body.parts[slot] = StringName(part_id)
				break
	for m_id: String in f.mutation_chances:
		if rng.randf() < float(f.mutation_chances[m_id]):
			npc.body.add_mutation(StringName(m_id), db)
	npc.genome = Genetics.genome_from_body(npc.body, db)
	# Itens: a facção escolhe de TODOS os itens, com peso pelas tags preferidas
	npc.inventory.clear()
	npc.equipped.clear()
	for category in [&"weapon", &"armor", &"head", &"boots"]:
		if category == &"armor" and rng.randf() < 0.25:
			continue
		if category in [&"head", &"boots"] and rng.randf() < 0.6:
			continue
		var def := _pick_item(db, f, category, rng)
		if def:
			NpcGenerator.give_random_item(npc, def.id, db, rng)
	# Magias
	var spell_chance := 0.12 + f.spell_chance_bonus
	var arch := db.archetype(npc.archetype)
	if arch and not arch.spell_effect_pool.is_empty():
		spell_chance += arch.spell_chance * 0.5
	if rng.randf() < spell_chance:
		var effects: Array = db.all(&"SpellEffectDef")
		var weights: Array = []
		effects = effects.filter(func(e: SpellEffectDef) -> bool: return npc.missing_tag(e.body_required_tags, db) == &"")
		for e: SpellEffectDef in effects:
			weights.append(float(f.effect_weights.get(String(e.id), 1.0)) * float(f.effect_weights.get(String(e.school), 1.0)))
		if not effects.is_empty():
			var effect: SpellEffectDef = _weighted_pick(effects, weights, rng)
			var spell := NpcGenerator.spell_for(effect, npc, rng, db)
			if not spell.is_empty():
				npc.spells.append(spell)
	npc.thief = npc.thief or rng.randf() < f.thief_bonus

## Itens extras que o NPC carrega (viram saque ao ser derrotado).
static func give_extras(db: ContentDB, rng: RandomNumberGenerator, npc: Actor) -> void:
	var extras: Array = []
	for it: ItemDef in db.all(&"ItemDef"):
		if it.category in [&"food", &"medical", &"material", &"consumable_tool"]:
			extras.append(it)
	if extras.is_empty():
		return
	for i in rng.randi_range(0, 3):
		var def: ItemDef = extras[rng.randi() % extras.size()]
		var item := ItemInstance.new(def.id)
		item.qty = rng.randi_range(1, 3)
		npc.add_item(item, db)

## Quem é bem visto recebe mais e melhor; quem é mal visto perde equipamento.
static func equip_by_standing(db: ContentDB, rng: RandomNumberGenerator, f: Faction, npc: Actor) -> void:
	if npc.standing >= 40:
		for category in [&"weapon", &"armor", &"head", &"boots"]:
			if npc.equipped.has(String(category)):
				for m: ModDef in db.all(&"ModDef"):
					var item: ItemInstance = npc.equipped[String(category)]
					if not item.mods.has(m.slot):
						item.attach(m.id, db)
						break
			else:
				var def := _pick_item(db, f, category, rng)
				if def:
					NpcGenerator.give_random_item(npc, def.id, db, rng)
		give_extras(db, rng, npc)
	elif npc.standing <= -20:
		for category: String in ["armor", "head", "boots"]:
			if npc.equipped.has(category):
				npc.take_item(npc.equipped[category], 1)
