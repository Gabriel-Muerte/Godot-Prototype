class_name Combat extends RefCounted
## Combate por rodadas: o jogador age, depois cada inimigo vivo age.
## Inimigos podem ser Actors (facção, saqueadores, NPCs atacados) ou animais.
signal finished

## Referência fraca: o World guarda o Combat, então uma forte formaria um ciclo (vazamento).
var _world_ref: WeakRef
var world: World:
	get: return _world_ref.get_ref() as World
var enemies: Array[CombatUnit] = []
## O jogador começou a luta (atacar quem não era hostil gera penalidade social).
var player_started := false
var over := false
## O jogador percebeu o inimigo antes: a primeira ação não tem revide
var advantage := false
var _penalized: Array[Actor] = []

func _init(w: World, units: Array, started_by_player: bool) -> void:
	_world_ref = weakref(w)
	player_started = started_by_player
	for u: CombatUnit in units:
		enemies.append(u)

## Atacantes humanos pegam mais leve que a conta bruta (ajuste fino de dificuldade).
const ENEMY_POWER := 0.65

## Armadura reduz o dano em proporção (5% por ponto, até 80%), então nunca zera o golpe.
static func mitigate(raw: float, armor: float) -> float:
	return maxf(1.0, raw * (1.0 - minf(0.8, armor * 0.05)))

static func weapon_damage(a: Actor, db: ContentDB) -> float:
	var w: ItemInstance = a.equipped.get("weapon")
	return w.stat(&"damage", db) if w else 3.0

static func melee_power(a: Actor, db: ContentDB) -> float:
	return weapon_damage(a, db) + a.stat(&"strength", db) * 0.5

static func is_ranged(a: Actor, db: ContentDB) -> bool:
	var w: ItemInstance = a.equipped.get("weapon")
	return w != null and w.tags(db).has(&"ranged") or w != null and w.tags(db).has(&"gun")

func living() -> Array[CombatUnit]:
	var out: Array[CombatUnit] = []
	for u in enemies:
		if u.alive():
			out.append(u)
	return out

func describe() -> String:
	var lines: PackedStringArray = []
	for i in enemies.size():
		var u := enemies[i]
		lines.append("  %d. %s  vida %d/%d%s" % [i + 1, u.display_name(), int(u.hp()), int(u.max_hp()), u.status()])
	return "\n".join(lines)

func _target(index: int) -> CombatUnit:
	var alive_units := living()
	if alive_units.is_empty():
		return null
	return enemies[index] if index >= 0 and index < enemies.size() and enemies[index].alive() else alive_units[0]

func _rand_factor() -> float:
	return world.rng.randf_range(0.85, 1.15)

# --- ações do jogador -------------------------------------------------------

func player_attack(index: int) -> String:
	var u := _target(index)
	if u == null:
		return _end()
	var p := world.player
	var out: PackedStringArray = []
	var ranged := Combat.is_ranged(p, world.db)
	var chance := Attributes.hit_chance(p, ranged, world.rules.miss_base, world.db)
	if chance < 1.0 and world.rng.randf() >= chance:
		out.append("Você erra %s." % u.display_name())
	else:
		var dealt := u.take(Combat.melee_power(p, world.db) * world.vigor() * _rand_factor())
		out.append("Você %s %s (%d de dano)." % ["alveja" if ranged else "golpeia", u.display_name(), int(dealt)])
	p.note(&"melee")
	for m in [Progression.train(p, "strength", 1.5, world.training_multiplier()),
			Progression.train(p, "aim" if ranged else "dexterity", 1.0, world.training_multiplier())]:
		if m != "":
			out.append(m)
	out.append(_after_player_hit(u))
	return _finish_turn(out)

## Magia contra um inimigo. Alvos Actor usam o EffectSystem; animais só sofrem efeitos de dano.
func player_cast(spell_index: int, target_index: int) -> String:
	var p := world.player
	if spell_index < 0 or spell_index >= p.spells.size():
		return "Magia inválida."
	var u := _target(target_index)
	if u == null:
		return _end()
	var spell: Dictionary = p.spells[spell_index]
	var out: PackedStringArray = []
	var harmful := world.is_harmful(spell)
	if u.actor:
		var around: Array = []
		for other in living():
			if other != u and other.actor:
				around.append(other.actor)
		var error := world.effects.cast(p, spell, u.actor, around)
		if error != "":
			return error
	else:
		var cost := SpellBuilder.cost_of(spell, world.db, p)
		if p.mana(world.db) < cost:
			return "Mana insuficiente (%d necessária)." % cost
		p.mana_spent += cost
		for c: Dictionary in spell.components:
			var e := world.db.effect(StringName(c.effect))
			if e and e.handler == &"damage":
				var power := 1.0 + (p.stat(&"spell_power", world.db) - 10.0) * 0.03
				var dealt := u.take(float(c.magnitude) * power)
				out.append("%s atinge %s (%d)." % [e.display_name, u.display_name(), int(dealt)])
	if harmful:
		out.append(_after_player_hit(u))
	for m in Progression.on_cast(p, SpellBuilder.cost_of(spell, world.db, p), harmful):
		out.append(m)
	return _finish_turn(out)

## "" se o alvo pode ser capturado agora, senão o motivo.
func capture_block(u: CombatUnit) -> String:
	if u == null or u.animal == null:
		return "Só dá para capturar animais."
	if u.hp() > u.max_hp() * world.rules.capture_hp / 100.0:
		return "Ainda está forte demais: enfraqueça até %d%% da vida." % world.rules.capture_hp
	if world.livestock.size() + world.breeding.size() >= Ranch.new(world).capacity():
		return "Sem espaço: construa um curral."
	return ""

## Tenta levar um animal enfraquecido para o curral. Errar gasta a rodada.
func player_capture(index: int, tool_item: ItemInstance) -> String:
	var u := _target(index)
	var error := capture_block(u)
	if error != "":
		return error
	var bonus := 0.15
	if tool_item != null:
		var def := world.db.item(tool_item.def_id)
		if def.capture_bonus <= 0.0:
			return "Isso não ajuda a capturar."
		bonus += def.capture_bonus
		world.player.take_item(tool_item, 1)
	world.player.note(&"tame")
	if world.rng.randf() >= Ranch.new(world).capture_chance(u.animal, bonus):
		return _finish_turn(PackedStringArray(["%s se debate e escapa do seu alcance." % u.display_name()]))
	u.captured = true
	u.animal.captive = true
	u.animal.tame = maxf(u.animal.tame, 5.0)
	world.livestock.append(u.animal)
	return _finish_turn(PackedStringArray(["Capturado! %s foi para o curral." % u.display_name(), world.give_xp(10)]))

func player_flee() -> String:
	var p := world.player
	var avg := 0.0
	var alive_units := living()
	for u in alive_units:
		avg += u.speed()
	avg /= maxf(1.0, float(alive_units.size()))
	var chance := clampf(0.45 + (p.stat(&"speed", world.db) - avg) * 0.04, 0.15, 0.9)
	if world.rng.randf() < chance:
		over = true
		finished.emit()
		return "Você escapa!"
	return _finish_turn(PackedStringArray(["Você tenta fugir, mas não consegue."]))

## Consumir um item gasta a rodada.
func item_used(text: String) -> String:
	return _finish_turn(PackedStringArray([text]))

# --- consequências sociais e rendição --------------------------------------

func _after_player_hit(u: CombatUnit) -> String:
	if u.actor == null:
		return ""
	var a := u.actor
	if not _penalized.has(a) and not world.is_hostile(a):
		_penalized.append(a)
		world.player_hurt(a)
	# NPCs que não são inimigos se rendem quando estão muito feridos
	if not world.is_hostile(a) and u.hp() > 0.0 and u.hp() < u.max_hp() * 0.3 and not u.surrendered:
		u.surrendered = true
		return "%s se rende, ferido demais para continuar." % a.name
	return ""

# --- fim da rodada ----------------------------------------------------------

func _finish_turn(out: PackedStringArray) -> String:
	out = PackedStringArray(Array(out).filter(func(s: String) -> bool: return s != ""))
	if living().is_empty():
		out.append(_end())
		return "\n".join(out)
	if advantage:
		advantage = false
		out.append("Eles ainda não reagiram: sem revide nesta rodada.")
	else:
		out.append(enemy_phase())
	if not over and living().is_empty():
		out.append(_end())
	return "\n".join(PackedStringArray(Array(out).filter(func(s: String) -> bool: return s != "")))

func enemy_phase() -> String:
	var out: PackedStringArray = []
	var p := world.player
	for u in living():
		if u.fleeing:
			u.fled = true
			out.append("%s foge com o que roubou!" % u.display_name())
			continue
		if u.animal:
			out.append(_animal_attack(u))
		else:
			out.append(_actor_turn(u))
		if p.hp(world.db) <= 0.0:
			out.append(world.player_defeated())
			over = true
			finished.emit()
			return "\n".join(out)
	return "\n".join(PackedStringArray(Array(out).filter(func(s: String) -> bool: return s != "")))

func _animal_attack(u: CombatUnit) -> String:
	var p := world.player
	if u.animal.domesticated() or not world.rules.heavens and float(u.animal.traits.fear) > 0.7 and world.rng.randf() < 0.5:
		return "%s hesita." % u.display_name()
	if _dodged():
		Progression.train(world.player, "dexterity", 0.5)
		return "Você esquiva de %s." % u.display_name()
	var dealt := Combat.mitigate(u.attack_power() * _rand_factor() * world.rules.enemy_damage / 100.0, p.stat(&"armor", world.db))
	p.damage = minf(p.stat(&"max_hp", world.db), p.damage + dealt)
	p.note(&"hurt", 0.2)
	Progression.train(p, "max_hp", 1.0)
	return "%s ataca você (%d de dano)." % [u.display_name(), int(dealt)]

func _actor_turn(u: CombatUnit) -> String:
	var p := world.player
	var a := u.actor
	var rng := world.rng
	# Ladrão: tenta roubar em vez de atacar
	if a.thief and u.stolen.is_empty() and rng.randf() < 0.4 and not p.inventory.is_empty():
		var loose := p.inventory.filter(func(i: ItemInstance) -> bool: return not p.equipped.values().has(i))
		var pool: Array = loose if not loose.is_empty() else p.inventory
		var item: ItemInstance = pool[rng.randi() % pool.size()]
		var taken := p.take_item(item, 1)
		u.stolen.append(taken)
		a.add_item(taken, world.db)
		u.fleeing = true
		return "%s rouba %s de você e tenta fugir!" % [a.name, taken.full_name(world.db)]
	# Curar-se se estiver ferido
	if u.hp() < u.max_hp() * 0.4:
		for s: Dictionary in a.spells:
			var e := world.db.effect(StringName(s.components[0].effect))
			if e and e.handler == &"heal" and a.mana(world.db) >= SpellBuilder.cost_of(s, world.db):
				var err := world.effects.cast(a, s, a, [])
				if err == "":
					return "%s se cura." % a.name
	# Magia ofensiva
	if rng.randf() < 0.35:
		for s: Dictionary in a.spells:
			if world.is_harmful(s) and a.mana(world.db) >= SpellBuilder.cost_of(s, world.db):
				var before := p.damage
				if world.effects.cast(a, s, p, []) == "":
					p.damage = clampf(before + (p.damage - before) * world.rules.enemy_damage / 100.0, 0.0, p.stat(&"max_hp", world.db))
					p.note(&"hurt", 0.2)
					return "%s lança %s! (%d de dano)" % [a.name, s.name, int(p.damage - before)]
	if _dodged():
		Progression.train(world.player, "dexterity", 0.5)
		return "Você esquiva de %s." % u.display_name()
	var dealt := Combat.mitigate(u.attack_power() * ENEMY_POWER * _rand_factor() * world.rules.enemy_damage / 100.0, p.stat(&"armor", world.db))
	p.damage = minf(p.stat(&"max_hp", world.db), p.damage + dealt)
	p.note(&"hurt", 0.2)
	for m in [Progression.train(p, "max_hp", 1.0), Progression.train(p, "armor", 0.5)]:
		if m != "":
			world.message.emit(m)
	return "%s ataca você (%d de dano)." % [a.name, int(dealt)]

# --- fim do combate ---------------------------------------------------------

func _end() -> String:
	if over:
		return ""
	over = true
	var out: PackedStringArray = []
	var xp := 0
	for u in enemies:
		if u.fled:
			if not u.stolen.is_empty():
				out.append("%s escapou levando: %s." % [u.display_name(), ", ".join(PackedStringArray(u.stolen.map(func(i: ItemInstance) -> String: return i.full_name(world.db))))])
			continue
		if u.surrendered or u.captured:
			continue
		if u.hp() > 0.0:
			continue
		xp += world.resolve_defeat(u, player_started, out)
	if xp > 0:
		for m in Progression.gain_xp(world.player, xp, world.db, world.rng):
			out.append(m)
		out.append("Você ganha %d de experiência." % xp)
	finished.emit()
	return "\n".join(out)

func _dodged() -> bool:
	var chance := Attributes.dodge(world.player, world.db)
	return chance > 0.0 and world.rng.randf() < chance
