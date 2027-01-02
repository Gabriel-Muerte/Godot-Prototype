class_name Ranch extends RefCounted
## Caça, captura, domesticação e criação de animais.
const BREED_DAYS := 8
var w: World

func _init(world: World) -> void:
	w = world

func capacity() -> int:
	return w.base.capacity_of(&"pecuaria")

func list() -> String:
	var lines: PackedStringArray = []
	if not w.sightings.is_empty():
		lines.append("Avistados (use 'observar <n>', 'cacar <n>', 'capturar <n> [item#]'):")
		for i in w.sightings.size():
			lines.append("  %d. %s" % [i + 1, w.sightings[i].describe(w.db)])
	lines.append("Curral %d/%d:" % [w.livestock.size() + w.breeding.size(), capacity()])
	if w.livestock.is_empty():
		lines.append("  (vazio)")
	for i in w.livestock.size():
		lines.append("  c%d. %s" % [i + 1, w.livestock[i].describe(w.db)])
	for b: Dictionary in w.breeding:
		lines.append("  filhote a caminho (nasce no dia %d)" % int(b.due_day))
	return "\n".join(lines)

func observe(index: int) -> String:
	var a := _sighting(index)
	if a == null:
		return "Nenhum animal assim (veja 'animais')."
	var t := a.traits
	return "%s\n  agressividade %.2f | medo %.2f | curiosidade %.2f | tática %.2f | territorial %.2f | sociável %.2f | docilidade %.2f\n  carne %.2f | couro %.2f | fertilidade %.2f | vigor %.2f" % [
		a.describe(w.db), t.aggression, t.fear, t.curiosity, t.tactics, t.territory, t.sociability, t.docility,
		a.attrs.get("meat", 1.0), a.attrs.get("hide", 1.0), a.attrs.get("fertility", 1.0), a.attrs.get("vigor", 1.0)]

func _sighting(index: int) -> Animal:
	return w.sightings[index] if index >= 0 and index < w.sightings.size() else null

func hunt(index: int) -> String:
	var a := _sighting(index)
	if a == null:
		return "Nenhum animal assim (veja 'animais')."
	w.sightings.erase(a)
	w.player.note(&"hunt")
	return w.start_combat([CombatUnit.of_animal(a, w.db)], true, "Você parte para a caçada: %s." % a.display_name(w.db))

func capture_chance(a: Animal, bonus: float) -> float:
	var def := w.db.species(a.species)
	var t := a.traits
	var chance := 0.6 + (w.player.stat(&"animal_handling", w.db) - 10.0) * 0.025 + bonus
	chance += float(t.curiosity) * 0.2 + float(t.docility) * 0.2 - float(t.fear) * 0.35 - float(t.aggression) * 0.3 - float(t.territory) * 0.1
	chance -= (def.size - 1.0) * 0.1
	chance += w.rules.capture_bonus / 100.0
	chance += (a.damage / maxf(1.0, a.max_hp(w.db))) * 0.4
	return clampf(chance, 0.05, 0.95)

func capture(index: int, tool_item: ItemInstance) -> String:
	var a := _sighting(index)
	if a == null:
		return "Nenhum animal assim (veja 'animais')."
	if w.livestock.size() + w.breeding.size() >= capacity():
		return "Sem espaço: construa um curral (tag pecuaria) para guardar animais."
	var bonus := 0.0
	if tool_item != null:
		var def := w.db.item(tool_item.def_id)
		bonus = def.capture_bonus
		if bonus <= 0.0 and not _feeds(tool_item, a):
			return "Isso não ajuda a capturar."
		if _feeds(tool_item, a):
			bonus += 0.1
		w.player.take_item(tool_item, 1)
	w.advance(1.0)
	w.player.note(&"tame")
	if w.rng.randf() < capture_chance(a, bonus):
		w.sightings.erase(a)
		a.captive = true
		a.tame = maxf(a.tame, 5.0)
		w.livestock.append(a)
		return "Capturado! %s está no curral. Use 'domesticar' para torná-lo dócil.\n%s" % [a.display_name(w.db), w.give_xp(10)]
	w.sightings.erase(a)
	if float(a.traits.aggression) > 0.45 or w.rng.randf() < 0.3:
		return "A captura falha e o animal reage!\n" + w.start_combat([CombatUnit.of_animal(a, w.db)], false, "")
	return "O animal escapa."

func _feeds(item: ItemInstance, a: Animal) -> bool:
	var def := w.db.item(item.def_id)
	for f in def.feeds:
		if TagTree.any_is_a(w.db, a.tags, f):
			return true
	return false

func domesticate(index: int, food: ItemInstance) -> String:
	if index < 0 or index >= w.livestock.size():
		return "Animal inválido (veja 'animais', use c<n>)."
	var a: Animal = w.livestock[index]
	var def := w.db.species(a.species)
	if not def.domesticable:
		return "%s não pode ser domesticado." % def.display_name
	if a.domesticated():
		return "%s já é domesticado." % a.display_name(w.db)
	Progression.train(w.player, "animal_handling", 1.0)
	var gain := 6.0 + w.player.stat(&"animal_handling", w.db) * 0.4
	if food != null:
		if not _feeds(food, a):
			return "Esse alimento não serve para esse animal."
		gain *= 1.6
		w.player.take_item(food, 1)
	gain *= (0.5 + float(a.traits.docility)) / def.tame_difficulty / w.rules.time_factor()
	a.tame = minf(100.0, a.tame + gain)
	a.traits.aggression = maxf(0.0, float(a.traits.aggression) - 0.02)
	a.traits.fear = maxf(0.0, float(a.traits.fear) - 0.03)
	w.player.note(&"tame")
	w.advance(1.0)
	var text := "%s: domesticação em %d%%." % [a.display_name(w.db), int(a.tame)]
	if a.tame >= 100.0:
		a.generation = 1
		text = "%s agora é domesticado!\n%s" % [a.display_name(w.db), w.give_xp(15)]
	return text

## Cruza dois animais domesticados da mesma espécie; `goal`: meat | hide | docility | fertility | vigor.
func breed(a_index: int, b_index: int, goal: String) -> String:
	if a_index == b_index or a_index < 0 or b_index < 0 or a_index >= w.livestock.size() or b_index >= w.livestock.size():
		return "Escolha dois animais diferentes (use c<n>)."
	var a: Animal = w.livestock[a_index]
	var b: Animal = w.livestock[b_index]
	if a.species != b.species:
		return "Só dá para cruzar animais da mesma espécie."
	if not a.domesticated() or not b.domesticated():
		return "Os dois precisam estar domesticados."
	if goal != "" and not a.attrs.has(goal):
		return "Atributos: %s." % ", ".join(PackedStringArray(a.attrs.keys()))
	if w.livestock.size() + w.breeding.size() >= capacity():
		return "Sem espaço no curral para o filhote."
	var days := roundi((BREED_DAYS - (2 if w.base.has_tag(&"pesquisa") else 0)) * w.rules.time_factor())
	var kid := AnimalGenerator.offspring(w.db, a, b, goal, w.rng)
	w.breeding.append({"due_day": w.day() + days, "child": kid.to_dict()})
	w.player.note(&"tame", 2.0)
	return "Os dois se acasalam. O filhote nasce em %d dias." % days

func slaughter(index: int) -> String:
	if index < 0 or index >= w.livestock.size():
		return "Animal inválido (use c<n>)."
	var a: Animal = w.livestock[index]
	w.livestock.remove_at(index)
	w.player.note(&"hunt")
	return "Você abate %s.\n%s" % [a.display_name(w.db), w.collect_drops(a, 1.2)]

func release(index: int) -> String:
	if index < 0 or index >= w.livestock.size():
		return "Animal inválido (use c<n>)."
	var a: Animal = w.livestock[index]
	w.livestock.remove_at(index)
	return "Você solta %s." % a.display_name(w.db)

## Passa um dia: idade, produtos do rebanho e nascimentos.
func daily() -> PackedStringArray:
	var out: PackedStringArray = []
	for a: Animal in w.livestock:
		a.age_days += 1
		if not a.domesticated():
			continue
		var def := w.db.species(a.species)
		for item_id: String in def.products:
			var qty := roundi(float(def.products[item_id]) * float(a.attrs.get("fertility", 1.0)) * (1.0 if w.rng.randf() < 0.7 / w.rules.time_factor() else 0.0))
			if qty > 0:
				var it := ItemInstance.new(StringName(item_id))
				it.qty = qty
				w.store_or_carry(it)
	for i in range(w.breeding.size() - 1, -1, -1):
		if w.day() >= int(w.breeding[i].due_day):
			var kid := Animal.from_dict(w.breeding[i].child)
			w.livestock.append(kid)
			w.breeding.remove_at(i)
			out.append("Nasceu um filhote: %s (geração %d)!" % [kid.display_name(w.db), kid.generation])
	return out
