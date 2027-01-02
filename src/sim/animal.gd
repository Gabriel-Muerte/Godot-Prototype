class_name Animal extends RefCounted
## Um indivíduo: espécie + tags (dieta, comportamento, temperamento, individuais) + atributos.
## Selvagem, capturado ou domesticado (`generation` > 0).
var species: StringName
var tags: Array[StringName] = []
var traits: Dictionary = {}       # aggression, fear, ... (ver TagTree)
var attrs: Dictionary = {}        # meat, hide, docility, fertility, vigor
var damage: float = 0.0
var tame: float = 0.0             # 0..100, progresso de domesticação
var generation: int = 0           # 0 = nascido selvagem; >0 = domesticado
var captive: bool = false
var age_days: int = 0
var nickname: String = ""
## Filhote selvagem: caçá-lo faz os adultos perseguirem quem caçou
var young := false
## Falso enquanto o jogador não reconhece a espécie
var known := true

func max_hp(db: ContentDB) -> float:
	var def := db.species(species)
	return float(def.base_hp) * float(def.size) * float(attrs.get("vigor", 1.0)) if def else 20.0

func hp(db: ContentDB) -> float:
	return maxf(0.0, max_hp(db) - damage)

func attack(db: ContentDB) -> float:
	var def := db.species(species)
	return float(def.base_damage) * (0.6 + 0.4 * float(attrs.get("vigor", 1.0))) if def else 3.0

func armor(db: ContentDB) -> float:
	var def := db.species(species)
	return float(def.base_armor) if def else 0.0

func display_name(db: ContentDB) -> String:
	if not known:
		return "Filhote desconhecido" if young else "Criatura desconhecida"
	var def := db.species(species)
	var base := def.display_name if def else String(species)
	if young:
		base = "Filhote de %s" % base
	return "%s (%s)" % [nickname, base] if nickname != "" else base

func is_predator(db: ContentDB) -> bool:
	return TagTree.any_is_a(db, tags, &"carnivoro")

func is_prey(db: ContentDB) -> bool:
	return TagTree.any_is_a(db, tags, &"herbivoro")

func domesticated() -> bool:
	return generation > 0 or tame >= 100.0

func temper_summary(db: ContentDB) -> String:
	var names: PackedStringArray = []
	for t in tags:
		var def := db.tag(t)
		names.append(def.display_name if def else String(t))
	return ", ".join(names)

func describe(db: ContentDB) -> String:
	return "%s [%s] vida %d/%d%s" % [display_name(db), temper_summary(db) if known else "temperamento desconhecido", int(hp(db)), int(max_hp(db)),
		" | domesticado (ger. %d)" % generation if domesticated() else (" | domesticação %d%%" % int(tame) if tame > 0.0 else "")]

## Como reage ao jogador ao avistá-lo: ataca, foge, aproxima, ignora.
## `player_weak`: jogador ferido ou desarmado; um animal tático só ataca se ele parecer fraco.
func attitude(db: ContentDB, player_weak: bool, hunger: float) -> StringName:
	if domesticated():
		return &"aproxima"
	if young:
		return &"observa"
	var drive: float = float(traits.aggression) + float(traits.territory) * 0.4 + hunger * 0.3
	if is_predator(db):
		if float(traits.tactics) >= 0.5:
			return &"ataca" if (player_weak and drive > 0.45) else (&"observa" if drive > 0.3 else &"foge")
		if drive > 0.55:
			return &"ataca"
		if float(traits.fear) > 0.55:
			return &"foge"
		return &"observa"
	if float(traits.aggression) > 0.6:
		return &"ataca"
	if float(traits.fear) > 0.5:
		return &"foge"
	if float(traits.curiosity) > 0.5 and float(traits.fear) < 0.4:
		return &"aproxima"
	return &"ignora"

func to_dict() -> Dictionary:
	var t: Array = []
	for x in tags:
		t.append(String(x))
	return {"species": species, "tags": t, "traits": traits.duplicate(), "attrs": attrs.duplicate(), "damage": damage,
		"tame": tame, "generation": generation, "captive": captive, "age_days": age_days, "nickname": nickname, "young": young, "known": known}

static func from_dict(d: Dictionary) -> Animal:
	var a := Animal.new()
	a.species = StringName(d.species)
	for t: Variant in d.tags:
		a.tags.append(StringName(t))
	a.traits = d.traits.duplicate()
	a.attrs = d.attrs.duplicate()
	a.damage = float(d.damage)
	a.tame = float(d.tame)
	a.generation = int(d.generation)
	a.captive = bool(d.captive)
	a.age_days = int(d.age_days)
	a.nickname = String(d.nickname)
	a.young = bool(d.get("young", false))
	a.known = bool(d.get("known", true))
	return a
