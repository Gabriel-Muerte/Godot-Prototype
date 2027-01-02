class_name EffectSystem extends RefCounted
## Aplica componentes de magia por "handler". Novos tipos: register("nome", callable).
signal effect_applied(caster: Actor, target: Actor, effect: SpellEffectDef, magnitude: float)
signal effect_expired(target: Actor, effect_id: String)

var db: ContentDB
var _handlers: Dictionary = {}
## Definido pelo World; sem ele ninguém resiste
var rng: RandomNumberGenerator

func _init(content: ContentDB) -> void:
	db = content
	register(&"damage", _damage)
	register(&"heal", _heal)
	register(&"buff", _buff)
	register(&"mutate", _mutate)
	register(&"debuff", _debuff)
	register(&"drain", _drain)
	register(&"regen", _regen)

## Efeitos que ferem ou alteram o alvo (proibidos em crianças, geram mágoa).
const HARMFUL: Array[StringName] = [&"damage", &"mutate", &"debuff", &"drain"]

func register(handler: StringName, callable: Callable) -> void:
	_handlers[handler] = callable

## `area_targets` = atores próximos, já filtrados pelo mundo.
func cast(caster: Actor, spell: Dictionary, target: Actor, area_targets: Array = []) -> String:
	var cost := SpellBuilder.cost_of(spell, db, caster)
	if caster.mana(db) < cost:
		return "Mana insuficiente (%d necessária)." % cost
	caster.mana_spent += cost
	var power := 1.0 + (caster.stat(&"spell_power", db) - 10.0) * 0.03
	for original: Dictionary in spell.components:
		var c: Dictionary = original.duplicate()
		c["magnitude"] = maxi(1, roundi(float(c.magnitude) * power))
		var e := db.effect(StringName(c.effect))
		if e == null or not _handlers.has(e.handler):
			continue
		var victims: Array = [caster] if c.range == "self" else [target]
		if int(c.area) > 0 and c.range != "self":
			victims.append_array(area_targets)
		for v: Actor in victims:
			if v != caster and _resists(v, e):
				continue
			var before := v.damage
			_handlers[e.handler].call(v, e, c)
			# Dreno devolve vida ao conjurador
			if e.handler == &"drain" and v != caster:
				caster.damage = maxf(0.0, caster.damage - (v.damage - before))
			effect_applied.emit(caster, v, e, float(c.magnitude))
	return ""

func _damage(target: Actor, _e: SpellEffectDef, c: Dictionary) -> void:
	var amount := maxf(1.0, float(c.magnitude) - target.stat(&"armor", db))
	target.damage = minf(target.stat(&"max_hp", db), target.damage + amount)

func _heal(target: Actor, _e: SpellEffectDef, c: Dictionary) -> void:
	target.damage = maxf(0.0, target.damage - float(c.magnitude))

func _buff(target: Actor, e: SpellEffectDef, c: Dictionary) -> void:
	# Reaplicar o mesmo efeito renova em vez de acumular
	target.effects = target.effects.filter(func(x: Dictionary) -> bool: return x.id != String(e.id))
	target.effects.append({"id": String(e.id), "stat": String(e.param), "magnitude": c.magnitude, "hours": float(c.duration)})

func _drain(target: Actor, e: SpellEffectDef, c: Dictionary) -> void:
	_damage(target, e, c)

func _debuff(target: Actor, e: SpellEffectDef, c: Dictionary) -> void:
	var weakened := c.duplicate()
	weakened.magnitude = -float(c.magnitude)
	_buff(target, e, weakened)

## Cura `magnitude` de vida por hora enquanto durar.
func _regen(target: Actor, e: SpellEffectDef, c: Dictionary) -> void:
	target.effects = target.effects.filter(func(x: Dictionary) -> bool: return x.id != String(e.id))
	target.effects.append({"id": String(e.id), "regen": c.magnitude, "hours": float(c.duration)})

func _mutate(target: Actor, e: SpellEffectDef, _c: Dictionary) -> void:
	target.body.add_mutation(e.param, db)

func tick(actor: Actor, hours: float) -> void:
	for i in range(actor.effects.size() - 1, -1, -1):
		if actor.effects[i].has("regen"):
			var active := minf(hours, float(actor.effects[i].hours))
			actor.damage = maxf(0.0, actor.damage - float(actor.effects[i].regen) * active)
		actor.effects[i].hours = float(actor.effects[i].hours) - hours
		if actor.effects[i].hours <= 0.0:
			var id: String = actor.effects[i].id
			actor.effects.remove_at(i)
			effect_expired.emit(actor, id)

## Físico alto resiste a efeitos negativos como envenenamento.
func _resists(target: Actor, e: SpellEffectDef) -> bool:
	if rng == null or not (e.id == &"veneno" or e.handler in [&"debuff", &"mutate"]):
		return false
	var chance := Attributes.resist(target, db)
	return chance > 0.0 and rng.randf() < chance
