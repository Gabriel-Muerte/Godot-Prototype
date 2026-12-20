class_name AnimalGenerator extends RefCounted
## Gera indivíduos. O temperamento depende da espécie (predador/presa) e das propriedades da área.
const INDIVIDUAL_TAGS: Array[StringName] = [&"amigavel", &"curioso", &"agressivo", &"calmo", &"nervoso"]

static func pick_species(db: ContentDB, area: AreaDef, rng: RandomNumberGenerator) -> StringName:
	return _weighted_key(area.animals, rng)

static func _weighted_key(weights: Dictionary, rng: RandomNumberGenerator) -> StringName:
	var total := 0.0
	for k: Variant in weights:
		total += float(weights[k])
	if total <= 0.0:
		return &""
	var roll := rng.randf() * total
	for k: Variant in weights:
		roll -= float(weights[k])
		if roll <= 0.0:
			return StringName(k)
	return StringName(weights.keys().back())

static func generate(db: ContentDB, species_id: StringName, area: AreaDef, rng: RandomNumberGenerator) -> Animal:
	var def := db.species(species_id)
	if def == null:
		return null
	var a := Animal.new()
	a.species = species_id
	a.tags = def.tags.duplicate()
	var predator := TagTree.any_is_a(db, a.tags, &"carnivoro")
	var prey := TagTree.any_is_a(db, a.tags, &"herbivoro")
	var scarcity := 0.3
	var cold := false
	if area != null:
		scarcity = (area.water_scarcity + area.food_scarcity) / 2.0
		cold = area.tags.has(&"frio")
	# Predadores começam arredios; presas, acuadas
	if predator and not a.tags.has(&"arisco"):
		a.tags.append(&"arisco")
	if prey and not predator and not a.tags.has(&"acuado"):
		a.tags.append(&"acuado")
	# Presa em lugar que predador mal alcança perde o medo do desconhecido
	if prey and area != null and area.predator_access < 0.4 and not predator:
		a.tags.erase(&"acuado")
		a.tags.append(&"ingenuo")
	# Predador em área fria ou com pouca água/comida poupa energia: só ataca presa fraca
	if predator:
		var chance := 0.1 + (0.45 if cold else 0.0) + scarcity * 0.5
		if rng.randf() < chance and not a.tags.has(&"tatico"):
			a.tags.append(&"tatico")
	# Indivíduo fora do padrão da espécie
	if rng.randf() < 0.35:
		var extra := INDIVIDUAL_TAGS[rng.randi() % INDIVIDUAL_TAGS.size()]
		if not a.tags.has(extra):
			a.tags.append(extra)
	a.traits = TagTree.resolve_traits(db, a.tags)
	for k: String in TagTree.TRAITS:
		a.traits[k] = clampf(float(a.traits[k]) + rng.randfn(0.0, 0.06), 0.0, 1.0)
	for k: String in def.attributes:
		a.attrs[k] = snappedf(maxf(0.3, rng.randfn(float(def.attributes[k]), 0.12)), 0.01)
	for k in ["meat", "hide", "docility", "fertility", "vigor"]:
		if not a.attrs.has(k):
			a.attrs[k] = snappedf(maxf(0.3, rng.randfn(1.0, 0.12)), 0.01)
	a.age_days = rng.randi_range(60, 900)
	return a

## Filhote de dois animais; `goal` empurra um atributo para cima (com custo nos demais).
static func offspring(db: ContentDB, a: Animal, b: Animal, goal: String, rng: RandomNumberGenerator) -> Animal:
	var kid := Animal.new()
	kid.species = a.species
	kid.tags = a.tags.duplicate()
	kid.generation = maxi(a.generation, b.generation) + 1
	kid.attrs = Breeding.blend(a.attrs, b.attrs, goal, rng)
	kid.traits = a.traits.duplicate()
	for k: String in TagTree.TRAITS:
		kid.traits[k] = clampf((float(a.traits.get(k, 0.3)) + float(b.traits.get(k, 0.3))) / 2.0, 0.0, 1.0)
	# Cada geração em cativeiro é mais mansa
	kid.traits.aggression = maxf(0.0, float(kid.traits.aggression) - 0.08)
	kid.traits.fear = maxf(0.0, float(kid.traits.fear) - 0.08)
	kid.traits.docility = minf(1.0, float(kid.traits.docility) + 0.08)
	kid.tame = minf(100.0, 60.0 + kid.generation * 10.0)
	kid.captive = true
	return kid
