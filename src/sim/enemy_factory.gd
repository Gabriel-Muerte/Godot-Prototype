class_name EnemyFactory extends RefCounted
## Cria inimigos aleatórios. Alguns vêm com tag de facção (itens, corpo e magias seguem a facção).
## Inimigos "avulsos" não pertencem à população: têm id -1 e somem ao serem derrotados.
const FACTION_CHANCE := 0.45

static func hostile_archetypes(db: ContentDB) -> Array:
	return db.all(&"ArchetypeDef").filter(func(a: ArchetypeDef) -> bool: return a.hostile)

static func pick_faction(world: World, only_hostile := true) -> Faction:
	var list: Array = world.factions.values().filter(func(f: Faction) -> bool: return f.is_hostile() or not only_hostile)
	return list[world.rng.randi() % list.size()] if not list.is_empty() else null

static func make(world: World, archetype: StringName, faction: Faction) -> Actor:
	var level := maxi(1, world.player.level + world.rng.randi_range(-1, 0))
	var npc := NpcGenerator.generate(world.db, world.rng, archetype, faction, level)
	npc.id = -1
	npc.hostile = true
	npc.age = maxf(npc.age, Actor.ADULT_AGE + 2)
	npc.relationship.disposition = -50
	if archetype == &"" and faction == null:
		npc.thief = true
	return npc

## Um grupo de inimigos. `archetype` vazio = sorteia; `faction` null = pode ou não ter facção.
static func group(world: World, count: int, archetype := &"", faction: Faction = null, allow_faction := true) -> Array[CombatUnit]:
	var out: Array[CombatUnit] = []
	var arch_list := hostile_archetypes(world.db)
	var chosen_faction := faction
	if chosen_faction == null and allow_faction and world.rng.randf() < FACTION_CHANCE:
		chosen_faction = pick_faction(world)
	for i in count:
		var a := archetype
		if a == &"" and not arch_list.is_empty():
			a = arch_list[world.rng.randi() % arch_list.size()].id
		var npc := make(world, a, chosen_faction)
		out.append(CombatUnit.of_actor(npc, world.db))
	if chosen_faction != null:
		chosen_faction.known = true
	return out

static func beasts(world: World, count: int, area: AreaDef) -> Array[CombatUnit]:
	var out: Array[CombatUnit] = []
	var predators: Array = []
	for s: AnimalSpeciesDef in world.db.all(&"AnimalSpeciesDef"):
		if TagTree.any_is_a(world.db, s.tags, &"carnivoro"):
			predators.append(s)
	if predators.is_empty():
		return out
	for i in count:
		var sp: AnimalSpeciesDef = predators[world.rng.randi() % predators.size()]
		var animal := AnimalGenerator.generate(world.db, sp.id, area, world.rng)
		out.append(CombatUnit.of_animal(animal, world.db))
	return out

## Descrição curta de um grupo.
static func describe_group(units: Array) -> String:
	var names: PackedStringArray = []
	for u: CombatUnit in units:
		names.append(u.display_name())
	return ", ".join(names)
