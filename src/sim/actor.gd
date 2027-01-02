class_name Actor extends RefCounted
## Jogador e NPCs usam a MESMA classe, logo os mesmos sistemas de corpo, item e magia.
const ADULT_AGE := 18
const PLAYER_ID := 0
## Categorias que se vestem e repassam armadura ao portador.
const WORN_CATEGORIES: Array[StringName] = [&"armor", &"head", &"boots"]
const EQUIP_CATEGORIES: Array[StringName] = [&"weapon", &"armor", &"head", &"boots"]

var id: int = PLAYER_ID
var name: String = "Viajante"
var age: float = 25.0
var archetype: StringName
var body := Body.new()
var genome: Dictionary = {}
var inventory: Array[ItemInstance] = []
var equipped: Dictionary = {}       # "weapon"/"armor" -> ItemInstance (também está no inventário)
var spells: Array[Dictionary] = []  # ver SpellBuilder
var effects: Array[Dictionary] = [] # efeitos ativos com duração
var damage: float = 0.0
var mana_spent: float = 0.0
var relationship := Relationship.new()
var parents: Array[int] = []
var ancestors: Array[int] = []  # pais, avós... (impede romance entre parentes)
var partner_id: int = -1
var resident: bool = false
var level: int = 1
var xp: int = 0
## estatística -> bônus permanente (nível, treino)
var growth: Dictionary = {}
## estatística -> progresso até o próximo ponto de treino
var training: Dictionary = {}
## hábito -> contagem (molda as habilidades geradas)
var habits: Dictionary = {}
## habilidades conhecidas (ver SkillGenerator)
var skills: Array[Dictionary] = []
## escolhas pendentes ao subir de nível: cada item é uma lista de opções
var skill_offers: Array[Dictionary] = []
var faction_id: int = -1
var dead: bool = false
## Lealdade à facção (-100..100): define o que ela lhe dá e se é rejeitado
var standing := 0
## Escravizado pela própria facção: sem equipamento e não luta por ela
var slave := false
## Facção que o expulsou ou de onde fugiu (-1 = nenhuma)
var former_faction := -1
## O jogador já viu esta pessoa
var seen := false
## Preso na base do jogador
var captive: bool = false
## Inimigo: ataca o jogador ao vê-lo
var hostile: bool = false
var thief: bool = false

func is_adult() -> bool:
	return age >= ADULT_AGE

func modifiers(db: ContentDB) -> Array:
	var out := body.modifiers(db)
	for it: ItemInstance in equipped.values():
		# Armaduras repassam estatísticas ao portador; armas guardam as próprias.
		if db.item(it.def_id).category in WORN_CATEGORIES:
			out.append(Stats.make(&"armor", it.stat(&"armor", db)))
	for e in effects:
		if e.has("stat"):
			out.append(Stats.make(StringName(e.stat), float(e.magnitude)))
	for k: String in growth:
		out.append(Stats.make(StringName(k), float(growth[k])))
	for sk in skills:
		if sk.kind == "passive":
			out.append(Stats.make(StringName(sk.stat), float(sk.value), StatModifier.Op.PERCENT if sk.percent else StatModifier.Op.ADD))
	return out

func stat(stat_name: StringName, db: ContentDB) -> float:
	var base: Dictionary = {&"max_hp": 100.0, &"max_mana": 100.0, &"armor": 0.0, &"strength": 10.0, &"speed": 10.0, &"charisma": 10.0,
		&"spell_power": 10.0, &"mana_regen": 10.0, &"hp_regen": 2.0, &"perception": 10.0, &"animal_handling": 10.0, &"green_thumb": 10.0}
	return Stats.resolve(float(base.get(stat_name, 0.0)), stat_name, modifiers(db))

func hp(db: ContentDB) -> float:
	return maxf(0.0, stat(&"max_hp", db) - damage)

func mana(db: ContentDB) -> float:
	return maxf(0.0, stat(&"max_mana", db) - mana_spent)

## Soma `amount` a um hábito (usado para gerar habilidades personalizadas).
func note(habit: StringName, amount := 1.0) -> void:
	habits[String(habit)] = float(habits.get(String(habit), 0.0)) + amount

## Guarda o item, juntando pilhas de itens iguais.
func add_item(item: ItemInstance, db: ContentDB) -> void:
	if item.stackable(db):
		for other in inventory:
			if other.can_stack_with(item, db):
				other.qty += item.qty
				return
	inventory.append(item)

## Tira `n` unidades de um item (remove da lista se acabar). Devolve o item retirado.
func take_item(item: ItemInstance, n := 1) -> ItemInstance:
	if item.qty > n:
		item.qty -= n
		var part := ItemInstance.new(item.def_id)
		part.qty = n
		part.data = item.data.duplicate(true)
		return part
	inventory.erase(item)
	for slot: String in equipped.keys():
		if equipped[slot] == item:
			equipped.erase(slot)
	return item

func count_of(def_id: StringName) -> int:
	var n := 0
	for it in inventory:
		if it.def_id == def_id:
			n += it.qty
	return n

func skill_tier(template: StringName) -> int:
	for sk in skills:
		if sk.template == String(template):
			return int(sk.tier)
	return 0

## Primeira tag de `required` que o corpo não tem (ou "" se tem todas).
func missing_tag(required: Array[StringName], db: ContentDB) -> StringName:
	var own := body.tags(db)
	for t in required:
		if not own.has(t):
			return t
	return &""

## "" se este corpo pode equipar o item, senão o motivo.
func equip_block(item_id: StringName, db: ContentDB) -> String:
	var def := db.item(item_id)
	if not EQUIP_CATEGORIES.has(def.category):
		return "Não é um equipamento."
	var missing := missing_tag(def.body_required_tags, db)
	if missing != &"":
		return "Exige %s." % Tags.label(missing)
	var own := body.tags(db)
	for t in def.body_forbidden_tags:
		if own.has(t):
			return "Seu corpo não permite: %s." % Tags.label(t)
	if stat(&"strength", db) < def.min_strength:
		return "Exige Força %d (atual %d)." % [def.min_strength, stat(&"strength", db)]
	return ""

func is_related_to(other: Actor) -> bool:
	if ancestors.has(other.id) or other.ancestors.has(id):
		return true
	for p in ancestors:
		if other.ancestors.has(p):
			return true
	return false

func to_dict() -> Dictionary:
	var items: Array = []
	var eq: Dictionary = {}
	for i in inventory.size():
		items.append(inventory[i].to_dict())
		for slot: String in equipped:
			if equipped[slot] == inventory[i]:
				eq[slot] = i
	return {"id": id, "name": name, "age": age, "archetype": archetype, "body": body.to_dict(),
		"genome": genome.duplicate(true), "inventory": items, "equipped": eq,
		"spells": spells.duplicate(true), "effects": effects.duplicate(true), "damage": damage,
		"mana_spent": mana_spent, "relationship": relationship.to_dict(), "parents": parents.duplicate(), "ancestors": ancestors.duplicate(),
		"partner_id": partner_id, "resident": resident, "level": level, "xp": xp, "growth": growth.duplicate(),
		"training": training.duplicate(), "habits": habits.duplicate(), "skills": skills.duplicate(true),
		"skill_offers": skill_offers.duplicate(true), "faction_id": faction_id, "dead": dead, "captive": captive,
		"hostile": hostile, "thief": thief, "standing": standing, "slave": slave, "former_faction": former_faction, "seen": seen}

static func from_dict(d: Dictionary, db: ContentDB) -> Actor:
	var a := Actor.new()
	a.id = int(d.id)
	a.name = d.name
	a.age = float(d.age)
	a.archetype = StringName(d.archetype)
	a.body = Body.from_dict(d.body)
	for k: String in d.genome:
		a.genome[StringName(k)] = d.genome[k]
	var by_index: Array = []
	for raw: Dictionary in d.inventory:
		# Itens de um mod removido são descartados sem quebrar o save
		var it: ItemInstance = ItemInstance.from_dict(raw) if db.item(StringName(raw.def)) else null
		by_index.append(it)
		if it:
			a.inventory.append(it)
	for slot: String in d.equipped:
		var it: ItemInstance = by_index[int(d.equipped[slot])]
		if it:
			a.equipped[slot] = it
	a.spells.assign(d.spells)
	a.effects.assign(d.effects)
	a.damage = float(d.damage)
	a.mana_spent = float(d.mana_spent)
	a.relationship = Relationship.from_dict(d.relationship)
	for p: Variant in d.parents:
		a.parents.append(int(p))
	for p: Variant in d.ancestors:
		a.ancestors.append(int(p))
	a.partner_id = int(d.partner_id)
	a.resident = d.resident
	a.level = int(d.get("level", 1))
	a.xp = int(d.get("xp", 0))
	a.growth = d.get("growth", {}).duplicate()
	a.training = d.get("training", {}).duplicate()
	a.habits = d.get("habits", {}).duplicate()
	a.skills.assign(d.get("skills", []))
	a.skill_offers.assign(d.get("skill_offers", []))
	a.faction_id = int(d.get("faction_id", -1))
	a.dead = bool(d.get("dead", false))
	a.standing = int(d.get("standing", 0))
	a.slave = bool(d.get("slave", false))
	a.former_faction = int(d.get("former_faction", -1))
	a.seen = bool(d.get("seen", false))
	a.captive = bool(d.get("captive", false))
	a.hostile = bool(d.get("hostile", false))
	a.thief = bool(d.get("thief", false))
	return a
