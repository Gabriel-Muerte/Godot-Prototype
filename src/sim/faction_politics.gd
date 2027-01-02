class_name FactionPolitics extends RefCounted
## Facções agindo sozinhas: cruzadas ideológicas, conquistas, escravos e alianças contra atrocidades.
## O jogador é o "id 0" nas alianças.
const RIVAL_AT := -30
const CRIMES := {"matar_crianca": "o assassinato de uma criança", "escravizar_crianca": "a escravização de uma criança",
	"assassinato": "o assassinato de um inocente", "escravizar": "a escravização de um povo"}

var w: World

func _init(world: World) -> void:
	w = world

## Relação entre duas facções; calculada da ideologia na primeira vez.
func relation(a: Faction, b: Faction) -> int:
	if not a.relations.has(b.id):
		var value := int(clampf(10.0 - absf(_hostility(a) - _hostility(b)) * 1.5 + _opinion(a, b) + _opinion(b, a)
			+ w.rng.randi_range(-15, 15), -80.0, 60.0))
		a.relations[b.id] = value
		b.relations[a.id] = value
	return int(a.relations[b.id])

func _hostility(f: Faction) -> float:
	var total := 0.0
	for t in f.traits:
		var def := w.db.faction_trait(t)
		if def:
			total += def.hostility
	return total

## O que `a` acha das peças principais de `b`.
func _opinion(a: Faction, b: Faction) -> float:
	var total := 0.0
	for t in a.traits:
		var def := w.db.faction_trait(t)
		if def == null:
			continue
		for id: String in b.part_tiers:
			if int(b.part_tiers[id]) != Faction.TIER_MAIN:
				continue
			var part := w.db.part(StringName(id))
			for key: String in def.opinions:
				if key == id or part.tags.has(StringName(key)):
					total += float(def.opinions[key])
	return total

func abhors(f: Faction, crime: String) -> bool:
	if crime == "matar_crianca":
		return true
	if crime == "escravizar_crianca":
		return not f.traits.has(&"saqueadores")
	return f.traits.has(&"pacifistas") or f.traits.has(&"curandeiros")

func allied_against(faction_id: int, target: int) -> bool:
	return w.alliances.any(func(al: Dictionary) -> bool:
		return int(al.against) == target and al.members.any(func(m: Variant) -> bool: return int(m) == faction_id))

func _allied(a: int, b: int) -> bool:
	return w.alliances.any(func(al: Dictionary) -> bool:
		var ids: Array = al.members.map(func(m: Variant) -> int: return int(m))
		return ids.has(a) and ids.has(b))

## Quem considera o ato hediondo se une contra o autor, mesmo sendo inimigos entre si.
func atrocity(perpetrator: int, crime: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var offended: Array = w.factions.values().filter(func(f: Faction) -> bool: return f.id != perpetrator and abhors(f, crime))
	for f: Faction in offended:
		if perpetrator == 0:
			f.change(-10)
		elif w.factions.has(perpetrator):
			var value := maxi(-80, relation(f, w.factions[perpetrator]) - 25)
			f.relations[perpetrator] = value
			w.factions[perpetrator].relations[f.id] = value
	# Só há aliança se existirem ao menos duas para se unir
	if offended.size() < 2 or w.alliances.any(func(al: Dictionary) -> bool: return int(al.against) == perpetrator):
		return out
	w.alliances.append({"members": offended.map(func(f: Faction) -> int: return f.id), "against": perpetrator, "until": w.day() + w.rules.alliance_days})
	w.apply_rules()
	var names := PackedStringArray(offended.map(func(f: Faction) -> String: return f.name))
	if perpetrator == 0:
		out.append("Aliança contra VOCÊ após %s: %s." % [CRIMES[crime], ", ".join(names)])
	elif w.factions.has(perpetrator) and (w.factions[perpetrator].known or offended.any(func(f: Faction) -> bool: return f.known)):
		out.append("Após %s, %s se aliam contra %s." % [CRIMES[crime], ", ".join(names), w.factions[perpetrator].name])
	return out

func daily() -> PackedStringArray:
	var out: PackedStringArray = []
	var before := w.alliances.size()
	for i in range(w.alliances.size() - 1, -1, -1):
		var al: Dictionary = w.alliances[i]
		if w.day() >= int(al.until) or (int(al.against) != 0 and not w.factions.has(int(al.against))):
			w.alliances.remove_at(i)
	if before != w.alliances.size():
		w.apply_rules()
	_raid_player()
	var every := w.rules.war_days
	if every <= 0 or w.day() % every != 0:
		return out
	out.append_array(_alliance_crusades())
	var list: Array = w.factions.values()
	var wars: Array = []
	for i in list.size():
		for j in range(i + 1, list.size()):
			if relation(list[i], list[j]) <= RIVAL_AT and not _allied(list[i].id, list[j].id):
				wars.append([list[i], list[j]])
	if not wars.is_empty() and w.rng.randf() < 0.7:
		var war: Array = wars[w.rng.randi() % wars.size()]
		# Quem é mais agressivo parte em cruzada
		if _hostility(war[1]) > _hostility(war[0]):
			war.reverse()
		out.append_array(battle([war[0]], war[1]))
	return out

func _raid_player() -> void:
	for al: Dictionary in w.alliances:
		if int(al.against) != 0 or not w.hazards or w.combat != null or w.rng.randf() >= 0.25 * w.abundance():
			continue
		var id := int(al.members[w.rng.randi() % al.members.size()])
		if w.factions.has(id):
			var units := EnemyFactory.group(w, w.rng.randi_range(2, 4), &"", w.factions[id])
			w.message.emit(w.start_combat(units, false, "Uma expedição da aliança encontra você!"))

func _alliance_crusades() -> PackedStringArray:
	var out: PackedStringArray = []
	for al: Dictionary in w.alliances:
		var target := int(al.against)
		if target == 0 or not w.factions.has(target):
			continue
		var army: Array = []
		for m: Variant in al.members:
			if w.factions.has(int(m)):
				army.append(w.factions[int(m)])
		if not army.is_empty():
			out.append_array(battle(army, w.factions[target]))
	return out

## Só adultos livres lutam.
func fighters(f: Faction) -> Array:
	return w.faction_members(f.id).filter(func(a: Actor) -> bool: return a.is_adult() and not a.slave and not a.resident and not a.captive)

func _power(a: Actor) -> float:
	return Combat.melee_power(a, w.db) + a.stat(&"max_hp", w.db) / 10.0 + a.level * 2.0

func battle(attackers: Array, defender: Faction) -> PackedStringArray:
	var out: PackedStringArray = []
	var army: Array = []
	for f: Faction in attackers:
		army.append_array(fighters(f))
	var defense := fighters(defender)
	if army.is_empty():
		return out
	var attack := 0.0
	for a: Actor in army:
		attack += _power(a)
	var resist := 0.0
	for a: Actor in defense:
		resist += _power(a) * 1.1
	var attack_wins := attack * w.rng.randf_range(0.6, 1.4) > resist * w.rng.randf_range(0.6, 1.4)
	var winner: Faction = attackers[0] if attack_wins else defender
	var losers: Array = [defender] if attack_wins else attackers
	for loser: Faction in losers:
		loser.defeats += 1
		var alive := fighters(loser)
		for i in mini(w.rng.randi_range(1, 2), alive.size()):
			var victim: Actor = alive[w.rng.randi() % alive.size()]
			alive.erase(victim)
			if victim.id == w.player.partner_id:
				continue
			if winner.traits.has(&"saqueadores"):
				_enslave(victim, winner)
			else:
				victim.dead = true
		if winner.known or loser.known:
			out.append("Cruzada: %s derrota %s (%d/%d derrotas)." % [winner.name, loser.name, loser.defeats, w.rules.defeat_limit])
		if loser.defeats >= w.rules.defeat_limit or fighters(loser).is_empty():
			out.append_array(destroy(loser, winner))
	return out

func _enslave(a: Actor, master: Faction) -> void:
	var child := not a.is_adult()
	a.former_faction = a.faction_id
	a.faction_id = master.id
	a.slave = true
	a.hostile = false
	a.inventory.clear()
	a.equipped.clear()
	if master.location_id >= 0:
		var base := w.locations[master.location_id].pos
		w.population.move_to(a.id, base + Vector2(w.rng.randf_range(-4, 4), w.rng.randf_range(-4, 4)))
		w.population.set_anchor(a.id, base, 4.0)
	if child:
		for line in atrocity(master.id, "escravizar_crianca"):
			w.message.emit(line)

## A facção some. Quem o jogador já viu tende a reaparecer como escravo da vencedora.
func destroy(loser: Faction, winner: Faction) -> PackedStringArray:
	var out: PackedStringArray = []
	var taken: PackedStringArray = []
	var survivors := w.faction_members(loser.id).filter(func(a: Actor) -> bool: return not a.resident and not a.captive)
	w.factions.erase(loser.id)
	for other: Faction in w.factions.values():
		other.relations.erase(loser.id)
	for a: Actor in survivors:
		if a.seen and w.rng.randf() < 0.8:
			a.faction_id = loser.id
			_enslave(a, winner)
			taken.append(a.name)
		else:
			# Os demais se espalham
			a.former_faction = loser.id
			a.faction_id = -1
			a.slave = false
			a.hostile = false
			w.population.set_anchor(a.id, w.population.positions[a.id - 1], 0.0)
	if loser.location_id >= 0:
		var loc := w.locations[loser.location_id]
		loc.kind = &"area"
		loc.faction_id = -1
		loc.name = "Ruínas de %s" % loser.name
		loc.layout = {}
	if loser.known or winner.known or not taken.is_empty():
		out.append("A facção %s desapareceu.%s" % [loser.name, " Levados como escravos de %s: %s." % [winner.name, ", ".join(taken)] if not taken.is_empty() else ""])
	if not taken.is_empty():
		out.append_array(atrocity(winner.id, "escravizar"))
	w.apply_rules()
	return out
