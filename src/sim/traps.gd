class_name Traps extends RefCounted
## Armadilhas para bichos ariscos: só pegam os que fugiriam em vez de atacar.
## Vale o temperamento natural, então continuam funcionando em "Against the Heavens".
var w: World

func _init(world: World) -> void:
	w = world

## A armadilha deste lugar (vazio se não há).
func here() -> Dictionary:
	for t in w.traps:
		if int(t.location) == w.current_location_id and (w.current_location_id != World.BASE_LOCATION_ID or w.at_base()):
			return t
	return {}

func place_name(location: int) -> String:
	return "sua base" if location == World.BASE_LOCATION_ID else w.locations[location].name

func place_block() -> String:
	if w.current_location() == null and not w.at_base():
		return "Vá até um lugar conhecido para armar a armadilha."
	if not here().is_empty():
		return "Já há uma armadilha aqui."
	if w.traps.size() >= w.rules.trap_limit:
		return "Limite de %d armadilhas." % w.rules.trap_limit
	if w.player.count_of(&"armadilha") == 0 and w.materials < w.rules.trap_cost:
		return "Precisa de uma armadilha no inventário ou %d materiais." % w.rules.trap_cost
	return ""

## Usa uma armadilha do inventário; sem nenhuma, monta uma com materiais.
func place() -> String:
	var error := place_block()
	if error != "":
		return error
	var owned := w.player.inventory.filter(func(i: ItemInstance) -> bool: return i.def_id == &"armadilha")
	if owned.is_empty():
		w.materials -= w.rules.trap_cost
	else:
		w.player.take_item(owned[0], 1)
	w.traps.append({"location": w.current_location_id, "animal": {}})
	w.advance(0.5)
	return "Armadilha armada em %s." % place_name(w.current_location_id)

## Com um animal preso, leva para o curral (a armadilha continua armada); vazia, desmonta.
func collect() -> String:
	var t := here()
	if t.is_empty():
		return "Não há armadilha sua aqui."
	if t.animal.is_empty():
		w.traps.erase(t)
		var back := w.rules.trap_cost / 2
		w.materials += back
		return "Você desmonta a armadilha (+%d materiais)." % back
	if w.livestock.size() + w.breeding.size() >= Ranch.new(w).capacity():
		return "Sem espaço: construa um curral para levar o animal."
	var a := Animal.from_dict(t.animal)
	a.captive = true
	a.tame = maxf(a.tame, 5.0)
	w.livestock.append(a)
	t.animal = {}
	return "%s vai para o curral. A armadilha foi rearmada." % a.display_name(w.db)

## Um animal que acabou de fugir pode cair na armadilha do lugar.
func on_flee(animal: Animal) -> String:
	var t := here()
	if t.is_empty() or not t.animal.is_empty() or w.rng.randf() >= w.rules.trap_chance / 100.0:
		return ""
	t.animal = animal.to_dict()
	return " Na fuga, cai na sua armadilha! (use 'armadilha recolher')"

func daily() -> PackedStringArray:
	var out: PackedStringArray = []
	for t: Dictionary in w.traps.duplicate():
		var location := int(t.location)
		if location >= 0 and w.locations[location].gone:
			w.traps.erase(t)
			continue
		if not t.animal.is_empty() or w.rng.randf() >= w.rules.trap_chance / 100.0 * w.abundance() / w.rules.time_factor():
			continue
		var area := w.db.area(&"planicie") if location < 0 else w.db.area(w.locations[location].area_id)
		var animal := _skittish(area)
		if animal != null:
			t.animal = animal.to_dict()
			out.append("Sua armadilha em %s pegou um animal." % place_name(location))
	return out

func _skittish(area: AreaDef) -> Animal:
	if area == null or area.animals.is_empty():
		return null
	for attempt in 12:
		var animal := AnimalGenerator.generate(w.db, AnimalGenerator.pick_species(w.db, area, w.rng), area, w.rng)
		if animal != null and animal.attitude(w.db, false, (area.food_scarcity + area.water_scarcity) / 2.0) == &"foge":
			return animal
	return null
