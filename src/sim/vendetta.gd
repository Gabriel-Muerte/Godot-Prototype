class_name Vendetta extends RefCounted
## Quem caça um filhote é perseguido pelos adultos, que às vezes ganham a ajuda de outros predadores.
const DAYS := 10

var w: World

func _init(world: World) -> void:
	w = world

func start(species: StringName, target: int) -> void:
	for v in w.vendettas:
		if StringName(v.species) == species and int(v.target) == target:
			v.until = w.day() + DAYS
			return
	w.vendettas.append({"species": String(species), "target": target, "until": w.day() + DAYS})

## Derrotar um adulto do bando encerra a perseguição ao jogador.
func defeated(species: StringName) -> void:
	for v in w.vendettas.duplicate():
		if int(v.target) == 0 and StringName(v.species) == species and v.get("attacked", false):
			w.vendettas.erase(v)

func pack(species: StringName) -> Array[CombatUnit]:
	var out: Array[CombatUnit] = []
	var area := w.current_area()
	for i in w.rng.randi_range(1, 2):
		out.append(CombatUnit.of_animal(AnimalGenerator.generate(w.db, species, area, w.rng), w.db))
	# Aliança de momento com outro predador
	if w.rng.randf() < 0.3:
		out.append_array(EnemyFactory.beasts(w, 1, area))
	return out

func daily() -> PackedStringArray:
	var out: PackedStringArray = []
	_npc_hunts()
	for v: Dictionary in w.vendettas.duplicate():
		var target := int(v.target)
		var npc := w.actor_by_id(target) if target != 0 else null
		if w.day() >= int(v.until) or (target != 0 and (npc == null or npc.dead)):
			w.vendettas.erase(v)
		elif w.rng.randf() >= 0.35:
			continue
		elif target != 0:
			npc.damage += 60.0
			if npc.hp(w.db) <= 0.0:
				npc.dead = true
				w.vendettas.erase(v)
			if npc.seen:
				out.append("Animais vingativos %s %s." % ["mataram" if npc.dead else "ferem", npc.name])
		elif w.hazards and w.combat == null and not w.at_base():
			v.attacked = true
			w.message.emit(w.start_combat(pack(StringName(v.species)), false, "Os pais do filhote que você caçou encontram o seu rastro!"))
	return out

## De vez em quando um caçador de facção abate um filhote e vira o alvo.
func _npc_hunts() -> void:
	if w.rng.randf() >= 0.05 * w.abundance():
		return
	var hunters := w.population.actors.filter(func(a: Actor) -> bool:
		return not a.dead and a.faction_id >= 0 and a.is_adult() and not a.slave and not a.resident and not a.captive)
	var species: Array = w.db.all(&"AnimalSpeciesDef")
	if not hunters.is_empty() and not species.is_empty():
		start(species[w.rng.randi() % species.size()].id, hunters[w.rng.randi() % hunters.size()].id)
