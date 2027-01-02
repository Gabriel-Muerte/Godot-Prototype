class_name Plant extends RefCounted
## Planta cultivada na base. Os atributos (yield, growth, hardiness, quality) são herdáveis.
var species: StringName
var attrs: Dictionary = {}
var toxicity: float = 0.0
var generation: int = 0
var age_days: int = 0
var pollinated: bool = false
## Fração de dia acumulada (Slow World)
var progress := 0.0

func days_to_ripen(db: ContentDB) -> int:
	var def := db.plant(species)
	return maxi(1, ceili(float(def.growth_days) / maxf(0.3, float(attrs.get("growth", 1.0))))) if def else 1

func ripe(db: ContentDB) -> bool:
	return age_days >= days_to_ripen(db)

func describe(db: ContentDB) -> String:
	var def := db.plant(species)
	var state := "madura" if ripe(db) else "crescendo (%d/%d dias)" % [age_days, days_to_ripen(db)]
	return "%s ger.%d, %s | rendimento %.2f, crescimento %.2f, resistência %.2f, qualidade %.2f%s" % [
		def.display_name if def else String(species), generation, state, float(attrs.get("yield", 1.0)),
		float(attrs.get("growth", 1.0)), float(attrs.get("hardiness", 1.0)), float(attrs.get("quality", 1.0)),
		" | TÓXICA" if toxicity > 0.5 else ""]

func to_dict() -> Dictionary:
	return {"species": species, "attrs": attrs.duplicate(), "toxicity": toxicity, "generation": generation,
		"age_days": age_days, "pollinated": pollinated, "progress": progress}

static func from_dict(d: Dictionary) -> Plant:
	var p := Plant.new()
	p.species = StringName(d.species)
	p.attrs = d.attrs.duplicate()
	p.toxicity = float(d.toxicity)
	p.generation = int(d.generation)
	p.age_days = int(d.age_days)
	p.pollinated = bool(d.pollinated)
	p.progress = float(d.get("progress", 0.0))
	return p

## Planta selvagem: atributos sorteados em torno da média da espécie.
static func wild(db: ContentDB, species_id: StringName, rng: RandomNumberGenerator) -> Plant:
	var def := db.plant(species_id)
	var p := Plant.new()
	p.species = species_id
	for k: String in def.attributes:
		p.attrs[k] = snappedf(maxf(0.3, rng.randfn(float(def.attributes[k]), 0.15)), 0.01)
	if rng.randf() < def.toxic_chance:
		p.toxicity = snappedf(rng.randf_range(0.6, 1.0), 0.01)
	return p

## Dados guardados no item (fruta/semente) para poder plantá-lo depois.
func to_item_data() -> Dictionary:
	return {"plant": String(species), "attrs": attrs.duplicate(), "toxicity": toxicity, "generation": generation}

static func from_item_data(d: Dictionary) -> Plant:
	var p := Plant.new()
	p.species = StringName(d.plant)
	p.attrs = d.attrs.duplicate()
	p.toxicity = float(d.toxicity)
	p.generation = int(d.generation)
	return p
