class_name CombatUnit extends RefCounted
## Um lado do combate: um Actor (NPC/inimigo) ou um Animal.
var actor: Actor
var animal: Animal
var db: ContentDB
var fled := false
var fleeing := false     # fugirá na próxima rodada (ladrão que já roubou)
var surrendered := false
## Animal levado para o curral no meio da luta
var captured := false
var stolen: Array[ItemInstance] = []
## Veio da população do mundo (não é um inimigo "avulso")
var from_population := false

static func of_actor(a: Actor, content: ContentDB, population_member := false) -> CombatUnit:
	var u := CombatUnit.new()
	u.actor = a
	u.db = content
	u.from_population = population_member
	return u

static func of_animal(a: Animal, content: ContentDB) -> CombatUnit:
	var u := CombatUnit.new()
	u.animal = a
	u.db = content
	return u

func display_name() -> String:
	return actor.name if actor else animal.display_name(db)

func hp() -> float:
	return actor.hp(db) if actor else animal.hp(db)

func max_hp() -> float:
	return actor.stat(&"max_hp", db) if actor else animal.max_hp(db)

func alive() -> bool:
	return hp() > 0.0 and not fled and not surrendered and not captured

func armor() -> float:
	return actor.stat(&"armor", db) if actor else animal.armor(db)

func speed() -> float:
	return actor.stat(&"speed", db) if actor else 8.0 + float(animal.attrs.get("vigor", 1.0)) * 2.0

func attack_power() -> float:
	return Combat.melee_power(actor, db) if actor else animal.attack(db)

## Aplica dano (já reduzido pela armadura). Devolve o dano real.
func take(amount: float) -> float:
	var real := Combat.mitigate(amount, armor())
	if actor:
		actor.damage = minf(actor.stat(&"max_hp", db), actor.damage + real)
	else:
		animal.damage = minf(animal.max_hp(db), animal.damage + real)
	return real

func status() -> String:
	if captured:
		return " [capturado]"
	if fled:
		return " [fugiu]"
	if surrendered:
		return " [rendido]"
	return " [%s]" % ", ".join(PackedStringArray(Array(_tags())))

func _tags() -> Array[String]:
	var out: Array[String] = []
	if actor:
		if actor.thief:
			out.append("ladrão")
		if actor.faction_id >= 0:
			out.append("facção")
	else:
		out.append("animal")
	return out
