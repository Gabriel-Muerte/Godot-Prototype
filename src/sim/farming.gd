class_name Farming extends RefCounted
## Plantio e melhoramento de plantas. Plantas atraem animais (e os predadores deles).
var w: World

func _init(world: World) -> void:
	w = world

func capacity() -> int:
	return w.base.capacity_of(&"agricultura")

func list() -> String:
	if w.plots.is_empty():
		return "Nenhuma planta. Construa uma horta (agricultura) e use 'plantar <item#>' com uma fruta ou semente."
	var lines: PackedStringArray = ["Canteiros %d/%d:" % [w.plots.size(), capacity()]]
	for i in w.plots.size():
		lines.append("  %d. %s" % [i + 1, w.plots[i].describe(w.db)])
	return "\n".join(lines)

func plant(item: ItemInstance) -> String:
	if not item.data.has("plant"):
		return "Isso não pode ser plantado."
	if w.plots.size() >= capacity():
		return "Sem canteiros livres. Construa uma horta (tag agricultura)."
	var p := Plant.from_item_data(item.data)
	if w.db.plant(p.species) == null:
		return "Espécie desconhecida."
	w.player.take_item(item, 1)
	w.plots.append(p)
	w.player.note(&"farm")
	w.advance(0.5)
	return "Você planta %s." % w.db.plant(p.species).display_name.to_lower()

func harvest(index: int) -> String:
	if index < 0 or index >= w.plots.size():
		return "Canteiro inválido (veja 'plantas')."
	var p: Plant = w.plots[index]
	if not p.ripe(w.db):
		return "Ainda não está madura (%d/%d dias)." % [p.age_days, p.days_to_ripen(w.db)]
	var def := w.db.plant(p.species)
	var thumb := 1.0 + (w.player.stat(&"green_thumb", w.db) - 10.0) * 0.03
	var n := maxi(1, roundi(def.base_yield * float(p.attrs.get("yield", 1.0)) * thumb))
	var fruit := ItemInstance.new(def.fruit_item)
	fruit.qty = n
	fruit.data = p.to_item_data()
	w.player.add_item(fruit, w.db)
	p.age_days = 0
	p.pollinated = false
	w.player.note(&"farm")
	w.advance(0.5)
	var text := "Você colhe %d: %s." % [n, fruit.describe(w.db)]
	return text + "\n" + w.give_xp(3)

## Cruza duas plantas maduras da mesma espécie; rende sementes (a fruta) com atributos misturados.
## `goal`: yield | growth | hardiness | quality | "" ; "toxicidade" reduz a toxina.
func cross(a_index: int, b_index: int, goal: String) -> String:
	if a_index == b_index or a_index < 0 or b_index < 0 or a_index >= w.plots.size() or b_index >= w.plots.size():
		return "Escolha dois canteiros diferentes (veja 'plantas')."
	var a: Plant = w.plots[a_index]
	var b: Plant = w.plots[b_index]
	if a.species != b.species:
		return "Só dá para cruzar plantas da mesma espécie."
	if not a.ripe(w.db) or not b.ripe(w.db):
		return "As duas plantas precisam estar maduras."
	if a.pollinated or b.pollinated:
		return "Uma delas já foi cruzada neste ciclo; colha primeiro."
	var def := w.db.plant(a.species)
	var tox_goal := goal == "toxicidade"
	var attr_goal := "" if tox_goal else goal
	if attr_goal != "" and not def.attributes.has(attr_goal):
		return "Atributos: %s, toxicidade." % ", ".join(PackedStringArray(def.attributes.keys()))
	var attrs := Breeding.blend(a.attrs, b.attrs, attr_goal, w.rng)
	var toxicity := (a.toxicity + b.toxicity) / 2.0
	if tox_goal:
		toxicity *= 0.5
	var seed := ItemInstance.new(def.fruit_item)
	seed.qty = 1 + (1 if w.base.has_tag(&"pesquisa") else 0) + (1 if w.rng.randf() < 0.5 else 0)
	seed.data = {"plant": String(a.species), "attrs": attrs, "toxicity": snappedf(toxicity, 0.01), "generation": maxi(a.generation, b.generation) + 1}
	w.player.add_item(seed, w.db)
	a.pollinated = true
	b.pollinated = true
	w.player.note(&"farm", 2.0)
	w.advance(1.0)
	return "O cruzamento rende %d: %s." % [seed.qty, seed.describe(w.db)]

## Passa um dia: crescimento e animais atraídos pelas plantas. Devolve mensagens.
func daily() -> PackedStringArray:
	var out: PackedStringArray = []
	for p: Plant in w.plots:
		p.progress += 1.0 / w.rules.time_factor()
		if p.progress > 0.999:
			p.age_days += 1
			p.progress -= 1.0
	var visits := 0
	for p: Plant in w.plots:
		if visits >= 2:
			break
		var def := w.db.plant(p.species)
		if def == null or def.attracts.is_empty():
			continue
		if w.rng.randf() < (0.18 + (0.12 if p.ripe(w.db) else 0.0)) * w.abundance():
			var candidates: Array = []
			for s: AnimalSpeciesDef in w.db.all(&"AnimalSpeciesDef"):
				for diet in def.attracts:
					if TagTree.any_is_a(w.db, s.tags, diet):
						candidates.append(s)
						break
			if candidates.is_empty():
				continue
			visits += 1
			var species: AnimalSpeciesDef = candidates[w.rng.randi() % candidates.size()]
			out.append(_visit(species, def))
	return out

func _visit(species: AnimalSpeciesDef, plant_def: PlantSpeciesDef) -> String:
	var area := w.db.area(&"planicie")
	var visitor := AnimalGenerator.generate(w.db, species.id, area, w.rng)
	w.add_sighting(visitor)
	visitor.known = w.knows_animal(visitor)
	var text := "%s foi atraído pelo seu cultivo de %s." % [visitor.display_name(w.db), plant_def.display_name.to_lower()]
	# Predadores seguem as presas
	for s: AnimalSpeciesDef in w.db.all(&"AnimalSpeciesDef"):
		if s.prey_species.has(species.id) and w.rng.randf() < 0.35:
			var hunter := AnimalGenerator.generate(w.db, s.id, area, w.rng)
			w.add_sighting(hunter)
			text += "\nAtrás dele veio %s, farejando a presa." % hunter.display_name(w.db)
			var defense := w.base.defense_power()
			if w.livestock.size() > 0 and w.rng.randf() < 0.45 - defense * 0.1:
				var lost: Animal = w.livestock[w.rng.randi() % w.livestock.size()]
				w.livestock.erase(lost)
				text += "\nO predador ataca o curral e leva %s!" % lost.display_name(w.db)
			elif defense > 0:
				text += "\nAs defesas da base mantêm o predador afastado."
			break
	# Against the Heavens: o visitante não vem em paz
	if w.rules.heavens and w.hazards and w.combat == null and w.at_base():
		w.sightings.erase(visitor)
		text += "\n" + w.start_combat([CombatUnit.of_animal(visitor, w.db)], false, "%s avança contra você!" % visitor.display_name(w.db))
	return text
