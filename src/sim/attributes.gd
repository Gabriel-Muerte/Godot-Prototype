class_name Attributes extends RefCounted
## Três atributos principais (Físico, Mental, Social), cada um dividido em subatributos.
## O principal soma em todos os seus subs; cada sub também pode ser treinado sozinho,
## e é o sub que comanda a função no jogo.
const PRIMARY: Array[StringName] = [&"physical", &"mental", &"social"]
const BASE := 10.0
## principal -> subatributo -> [valor base, ganho por ponto do principal, nome, para que serve]
const TREE := {
	&"physical": {
		&"max_hp": [100.0, 4.0, "Vida máxima", "quanto dano você aguenta"],
		&"hp_regen": [2.0, 0.1, "Regeneração", "vida recuperada por hora"],
		&"armor": [0.0, 0.15, "Armadura", "reduz o dano recebido"],
		&"resistance": [10.0, 1.0, "Resistência", "resistir a veneno e efeitos negativos"],
		&"strength": [10.0, 0.5, "Força", "dano corpo a corpo e armas pesadas"],
		&"speed": [10.0, 0.3, "Velocidade", "viagens e fuga"],
		&"dexterity": [10.0, 1.0, "Destreza", "acerto corpo a corpo e esquiva"],
		&"perception": [10.0, 0.3, "Percepção", "achar coisas e agir primeiro"],
	},
	&"mental": {
		&"spell_power": [10.0, 0.6, "Potência mágica", "força das magias"],
		&"max_mana": [100.0, 3.0, "Mana máxima", "combustível das magias"],
		&"mana_regen": [10.0, 0.5, "Regen. de mana", "mana recuperada por hora"],
		&"focus": [10.0, 1.0, "Concentração", "magias gastam menos mana"],
		&"aim": [10.0, 1.0, "Pontaria", "acerto à distância"],
		&"learning": [10.0, 1.0, "Aprendizado", "ganho de experiência"],
		&"ingenuity": [10.0, 1.0, "Engenho", "poupar materiais"],
		&"knowledge": [10.0, 1.0, "Conhecimento", "identificar animais e plantas"],
		&"green_thumb": [10.0, 1.0, "Mão verde", "cultivo"],
	},
	&"social": {
		&"charisma": [10.0, 1.0, "Carisma", "convencer a morar na sua base"],
		&"empathy": [10.0, 1.0, "Empatia", "ganhar relacionamento mais rápido"],
		&"animal_handling": [10.0, 1.0, "Trato com animais", "capturar e domesticar"],
		&"bargaining": [10.0, 1.0, "Barganha", "vantagem em trocas"],
		&"diplomacy": [10.0, 1.0, "Diplomacia", "mediar entre facções"],
	},
}
const PRIMARY_NAMES := {&"physical": "Físico", &"mental": "Mental", &"social": "Social"}

## Principal de um subatributo (&"" se não for um).
static func parent_of(stat_name: StringName) -> StringName:
	for primary: StringName in TREE:
		if TREE[primary].has(stat_name):
			return primary
	return &""

static func label(stat_name: StringName) -> String:
	var primary := parent_of(stat_name)
	return TREE[primary][stat_name][2] if primary != &"" else String(PRIMARY_NAMES.get(stat_name, stat_name))

## Pontos acima de 10.
static func over(a: Actor, primary: StringName, db: ContentDB) -> float:
	return a.stat(primary, db) - BASE

static func _chance(a: Actor, stat_name: StringName, per_point: float, cap: float, db: ContentDB) -> float:
	return clampf((a.stat(stat_name, db) - BASE) * per_point, 0.0, cap)

# --- físico -----------------------------------------------------------------
static func dodge(a: Actor, db: ContentDB) -> float:
	return _chance(a, &"dexterity", 0.01, 0.3, db)

## Chance de resistir a veneno, fraqueza e transformação forçada.
static func resist(a: Actor, db: ContentDB) -> float:
	return _chance(a, &"resistance", 0.03, 0.6, db)

## Chance de perceber o inimigo antes e agir sem revide na primeira rodada.
static func advantage(a: Actor, db: ContentDB) -> float:
	return clampf(0.05 + (a.stat(&"perception", db) - BASE) * 0.08, 0.0, 0.6)

## `miss_base` = % de erro com o sub em 10. Corpo a corpo usa Destreza; à distância, Pontaria.
static func hit_chance(a: Actor, ranged: bool, miss_base: float, db: ContentDB) -> float:
	var bonus := (a.stat(&"aim" if ranged else &"dexterity", db) - BASE) * (0.015 if ranged else 0.01)
	return clampf(1.0 - miss_base / 100.0 + bonus, 0.4, 1.0)

# --- mental -----------------------------------------------------------------
static func xp_multiplier(a: Actor, db: ContentDB) -> float:
	return maxf(0.5, 1.0 + (a.stat(&"learning", db) - BASE) * 0.02)

## Chance de recuperar metade do material ao construir ou modificar.
static func save_chance(a: Actor, db: ContentDB) -> float:
	return _chance(a, &"ingenuity", 0.03, 0.6, db)

static func mana_discount(a: Actor, db: ContentDB) -> float:
	return _chance(a, &"focus", 0.015, 0.4, db)

# --- social -----------------------------------------------------------------
static func relation_multiplier(a: Actor, db: ContentDB) -> float:
	return maxf(0.5, 1.0 + (a.stat(&"empathy", db) - BASE) * 0.03)

static func relation_gain(a: Actor, amount: int, db: ContentDB) -> int:
	return roundi(amount * relation_multiplier(a, db)) if amount > 0 else amount

static func trade_discount(a: Actor, db: ContentDB) -> float:
	return _chance(a, &"bargaining", 0.025, 0.5, db)

## A árvore de atributos, com o efeito atual ao lado das chances.
static func summary(a: Actor, miss_base: float, db: ContentDB) -> String:
	var percent := func(v: float) -> String: return "%d%%" % roundi(v * 100.0)
	var effect := {
		&"resistance": percent.call(resist(a, db)),
		&"dexterity": "acerto %s, esquiva %s" % [percent.call(hit_chance(a, false, miss_base, db)), percent.call(dodge(a, db))],
		&"perception": "agir primeiro %s" % percent.call(advantage(a, db)),
		&"focus": "-%s" % percent.call(mana_discount(a, db)),
		&"aim": "acerto %s" % percent.call(hit_chance(a, true, miss_base, db)),
		&"learning": "%s de XP" % percent.call(xp_multiplier(a, db)),
		&"ingenuity": percent.call(save_chance(a, db)),
		&"empathy": "%s de ganho" % percent.call(relation_multiplier(a, db)),
		&"bargaining": "-%s" % percent.call(trade_discount(a, db)),
	}
	var lines: PackedStringArray = []
	for primary: StringName in TREE:
		lines.append("%s %d" % [String(PRIMARY_NAMES[primary]).to_upper(), a.stat(primary, db)])
		for key: StringName in TREE[primary]:
			var extra: String = " [%s]" % effect[key] if effect.has(key) else ""
			lines.append("  %s %s — %s%s" % [TREE[primary][key][2], String.num(a.stat(key, db), 1), TREE[primary][key][3], extra])
	return "\n".join(lines)
