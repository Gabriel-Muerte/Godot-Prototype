class_name WorldRules extends RefCounted
## Regras opcionais de partida ("Regras do mundo" na pausa). Ficam salvas junto com o jogo.
const TOGGLES := [
	["survival", "Survival", "Fome, sede e energia. Cresça a base para se manter."],
	["heavens", "Against the Heavens", "Todas as facções e animais selvagens são hostis."],
	["horde", "Horde", "Sempre que você é atacado, chega um grande grupo de inimigos."],
	["slow", "Slow World", "Recuperação, cultivo, animais, produção e treino ficam mais lentos."],
	["decay", "Decaying World", "Facções, lugares e recursos somem aos poucos, até restar só a base."],
]
## Valores que o jogador ajusta: [chave, rótulo, padrão, mínimo, máximo, passo]
const VALUES := [
	["slow_factor", "Slow World: vezes mais lento", 2.0, 1.0, 10.0, 0.5],
	["decay_days", "Decaying World: dias até sumir tudo", 120, 10, 1000, 10],
	["hunger_rate", "Survival: fome perdida por hora", 2.0, 0.0, 10.0, 0.5],
	["thirst_rate", "Survival: sede perdida por hora", 3.0, 0.0, 10.0, 0.5],
	["energy_rate", "Survival: energia perdida por hora", 4.0, 0.0, 10.0, 0.5],
	["horde_min", "Horde: mínimo de reforços", 4, 0, 30, 1],
	["horde_max", "Horde: máximo de reforços", 6, 0, 30, 1],
	["enemy_damage", "Dano dos inimigos (%)", 100, 10, 400, 10],
	["capture_hp", "Capturar em combate com vida até (%)", 35, 5, 100, 5],
	["capture_bonus", "Bônus na chance de captura (%)", 0, -50, 50, 5],
	["trap_cost", "Armadilha: custo em materiais", 10, 0, 200, 1],
	["trap_chance", "Armadilha: chance por dia (%)", 35, 0, 100, 5],
	["trap_limit", "Armadilhas ao mesmo tempo", 5, 1, 30, 1],
	["outcast_limit", "Facções: lealdade que leva à rejeição", -30, -100, 0, 5],
	["exile_size", "Facções: exilados para formar uma facção", 3, 1, 30, 1],
	["birth_days", "Facções: dias entre nascimentos (0 = nunca)", 10, 0, 200, 1],
	["atavism_chance", "Nascer diferente dos pais (%)", 8, 0, 100, 1],
	["war_days", "Facções: dias entre conflitos (0 = nunca)", 15, 0, 200, 1],
	["defeat_limit", "Facções: derrotas até desaparecer", 4, 1, 20, 1],
	["alliance_days", "Facções: duração das alianças (dias)", 20, 1, 200, 1],
	["miss_base", "Combate: chance de errar com atributo 10 (%)", 10, 0, 60, 1],
	["negotiate_social", "Diplomacia para negociar entre facções", 15, 10, 50, 1],
	["young_chance", "Animais: chance de avistar filhote (%)", 15, 0, 100, 1],
]

var survival := false
var heavens := false
var horde := false
var slow := false
var decay := false
var slow_factor := 2.0
var decay_days := 120
var hunger_rate := 2.0
var thirst_rate := 3.0
var energy_rate := 4.0
var horde_min := 4
var horde_max := 6
var enemy_damage := 100
var capture_hp := 35
var capture_bonus := 0
var trap_cost := 10
var trap_chance := 35
var trap_limit := 5
var outcast_limit := -30
var exile_size := 3
var birth_days := 10
var atavism_chance := 8
var war_days := 15
var defeat_limit := 4
var alliance_days := 20
var young_chance := 15
var miss_base := 10
var negotiate_social := 15

func time_factor() -> float:
	return slow_factor if slow else 1.0

static func is_toggle(key: String) -> bool:
	return TOGGLES.any(func(t: Array) -> bool: return t[0] == key)

static func value_row(key: String) -> Array:
	for row: Array in VALUES:
		if row[0] == key:
			return row
	return []

func set_value(key: String, value: float) -> void:
	var row := value_row(key)
	var v := clampf(value, row[3], row[4])
	set(key, roundi(v) if typeof(row[2]) == TYPE_INT else v)

func reset_values() -> void:
	for row: Array in VALUES:
		set(row[0], row[2])

func to_dict() -> Dictionary:
	var d := {}
	for t: Array in TOGGLES:
		d[t[0]] = get(t[0])
	for row: Array in VALUES:
		d[row[0]] = get(row[0])
	return d

func load_dict(d: Dictionary) -> void:
	for t: Array in TOGGLES:
		set(t[0], bool(d.get(t[0], false)))
	for row: Array in VALUES:
		set_value(row[0], float(d.get(row[0], row[2])))
