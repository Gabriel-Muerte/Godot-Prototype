class_name AsciiArt extends RefCounted
## Retratos, ícones e mapa ASCII do mundo.
## Variante com BBCode colorido (para o histórico) e versão pura (para os menus).

const SKIN := {
	"clara": "#f5d0b0", "bronzeada": "#d4a574", "morena": "#9e6b47",
	"negra": "#5c3d2e", "oliva": "#ad9e6b", "azulada": "#7fa0d9", "branco": "#e8e0d0",
}
const HAIR := {
	"preto": "#1f1f1f", "castanho": "#6b4423", "ruivo": "#c45c26", "loiro": "#e8c547",
	"branco": "#e8e8e8", "azul": "#4a90d9", "verde": "#3d9b6a", "roxo": "#8b5cf6",
}
const EYE := {
	"castanho": "#8b5a2b", "azul": "#4a90d9", "verde": "#3d9b6a", "cinza": "#9ca3af",
	"vermelho": "#dc2626", "amarelo": "#eab308", "roxo": "#8b5cf6",
}

# Símbolos por tipo de área (mapa e listas)
const AREA_GLYPH := {
	&"floresta": "♣", &"deserto": "░", &"lago": "≈", &"montanha": "▲",
	&"pantano": "≈", &"tundra": "❄", &"ruinas": "⌂", &"ilha": "○",
	&"planicie": "·", &"caverna": "⌂",
}

# ═══════════════════════════════════════════════════════════════
#  RETRATO DE PERSONAGEM (mais detalhado)
# ═══════════════════════════════════════════════════════════════

static func portrait(actor: Actor, db: ContentDB, colored := false) -> String:
	var body := actor.body
	var skin_k := String(body.colors.get("skin", "clara"))
	var hair_k := String(body.colors.get("hair", "castanho"))
	var eye_k := String(body.colors.get("eyes", "castanho"))
	var skin_c: String = SKIN.get(skin_k, "#ccc")
	var hair_c: String = HAIR.get(hair_k, "#888")
	var eye_c: String = EYE.get(eye_k, "#444")

	var tags := body.tags(db)
	var has_horns := _has(body, db, &"chifres") or tags.has(&"chifrudo")
	var has_wings := _has(body, db, &"asas") or tags.has(&"alado")
	var has_tail := _has(body, db, &"cauda")
	var has_gills := tags.has(&"aquatico")
	var has_scales := tags.has(&"escamoso")
	var has_claws := tags.has(&"garras")
	var has_feline := tags.has(&"felino")
	var hair_style := _hair_style(body, db)
	var eye_char := _eye_char(body, db)
	var ear_l := _ear(body, db, true)
	var ear_r := _ear(body, db, false)

	var L: PackedStringArray = []

	# 0 — chifres
	if has_horns:
		L.append(_c("    /\\  /\\   ", colored, hair_c))
	else:
		L.append("              ")

	# 1-2 — cabelo
	match hair_style:
		"longo", "trancas":
			L.append(_c("   ,,,,,,,,   ", colored, hair_c))
			L.append(_c("  /||||||||\\  ", colored, hair_c))
		"moicano":
			L.append(_c("      ||      ", colored, hair_c))
			L.append(_c("     /||\\     ", colored, hair_c))
		"raspado":
			L.append("              ")
			L.append(_c("   ........   ", colored, hair_c))
		_:
			L.append(_c("   ,,,,,,,,   ", colored, hair_c))
			L.append(_c("  /        \\  ", colored, hair_c))

	# 3 — orelhas + fronte
	L.append(_c("%s/  %s  %s\\%s" % [ear_l, "  ", "  ", ear_r], colored, skin_c))

	# 4 — olhos
	var eyes_line := " |  %s  %s  | " % [eye_char, eye_char]
	if colored:
		eyes_line = "[color=%s] |  [/color][color=%s]%s[/color][color=%s]  [/color][color=%s]%s[/color][color=%s]  | [/color]" % [
			skin_c, eye_c, eye_char, skin_c, eye_c, eye_char, skin_c]
	L.append(eyes_line)

	# 5 — nariz
	L.append(_c(" |    >     | ", colored, skin_c))

	# 6 — boca + escamas/brânquias
	var mouth := "  \\  ---   /  "
	if has_gills:
		mouth = " )\\  ---  /(  "
	elif has_scales:
		mouth = "  \\ ~---~ /  "
	L.append(_c(mouth, colored, skin_c))

	# 7 — queixo
	L.append(_c("   '-----'    ", colored, skin_c))

	# 8 — ombros / asas / garras
	if has_wings:
		L.append(_c("  /|       |\\ ", colored, "#a78bfa"))
		L.append(_c(" / |       | \\", colored, "#a78bfa"))
	elif has_claws:
		L.append(_c("  /\\       /\\ ", colored, skin_c))
		L.append(_c(" /  \\     /  \\", colored, skin_c))
	else:
		L.append(_c("  /         \\ ", colored, skin_c))
		L.append("              ")

	# 9 — cauda
	if has_tail:
		var tail_c: String = hair_c if has_feline else skin_c
		L.append(_c("         ~~\\  ", colored, tail_c))
	else:
		L.append("              ")

	# rótulo
	var label := actor.name.substr(0, 12)
	L.append("  %s" % label)

	return "\n".join(L)


# ═══════════════════════════════════════════════════════════════
#  ÍCONES DE ITENS
# ═══════════════════════════════════════════════════════════════

static func item_icon(def: ItemDef, colored := false) -> String:
	if def == null:
		return " ?"
	var cat := String(def.category)
	var core := "·"
	var tint := "#94a3b8"
	match cat:
		"weapon":
			if def.tags.has(&"bow") or def.tags.has(&"ranged"):
				core = "}>"; tint = "#94a3b8"
			elif String(def.id).contains("cajado") or def.tags.has(&"staff"):
				core = "|*"; tint = "#c084fc"
			elif def.tags.has(&"heavy"):
				core = "T "; tint = "#f87171"
			else:
				core = "/\\"; tint = "#f87171"
		"armor":
			core = "[]"; tint = "#60a5fa"
		"head":
			core = "()"; tint = "#fbbf24"
		"boots":
			core = "uu"; tint = "#a3e635"
		"consumable", "food", "fruit":
			core = "o "; tint = "#4ade80"
		"medical":
			core = "+ "; tint = "#f472b6"
		"gift":
			core = "* "; tint = "#fbbf24"
		"material":
			core = "# "; tint = "#a8a29e"
		_:
			core = def.display_name.substr(0, 1).to_upper() + " "
	var lines := [
		" .----. ",
		"|  %s  |" % core.substr(0, 2),
		" '----' ",
	]
	if colored:
		return "[color=%s]%s[/color]" % [tint, "\n".join(lines)]
	return "\n".join(lines)


static func item_glyph(def: ItemDef) -> String:
	if def == null:
		return "·"
	match String(def.category):
		"weapon":
			if def.tags.has(&"bow") or def.tags.has(&"ranged"):
				return "↣"
			return "⚔"
		"armor": return "⛨"
		"head": return "⬡"
		"boots": return "ʖ"
		"consumable", "food", "fruit": return "◉"
		"medical": return "✚"
		"gift": return "✦"
		"material": return "▦"
		_: return "·"


# ═══════════════════════════════════════════════════════════════
#  ÍCONES DE CONSTRUÇÕES
# ═══════════════════════════════════════════════════════════════

static func building_icon(def: BuildingDef, colored := false) -> String:
	if def == null:
		return "?"
	var sym := def.symbol if def.symbol != "" else def.display_name.substr(0, 1).to_upper()
	var tint := "#94a3b8"
	if def.tags.has(&"defesa"): tint = "#f87171"
	elif def.tags.has(&"comida") or def.tags.has(&"agricultura"): tint = "#4ade80"
	elif def.tags.has(&"magia") or def.tags.has(&"pesquisa"): tint = "#c084fc"
	elif def.tags.has(&"descanso") or def.tags.has(&"social"): tint = "#60a5fa"
	elif def.tags.has(&"pecuaria"): tint = "#fbbf24"
	elif def.tags.has(&"prisao"): tint = "#64748b"
	elif def.tags.has(&"medicina"): tint = "#f472b6"
	elif def.tags.has(&"producao") or def.tags.has(&"armazenamento"): tint = "#a8a29e"

	var w := clampi(def.size.x, 1, 4)
	var top := "┌" + "─".repeat(w + 1) + "┐"
	var mid := "│ " + sym.lpad(w).substr(0, w) + " │"
	var bot := "└" + "─".repeat(w + 1) + "┘"
	if colored:
		return "[color=%s]%s\n%s\n%s[/color]" % [tint, top, mid, bot]
	return "%s\n%s\n%s" % [top, mid, bot]


static func building_glyph(def: BuildingDef) -> String:
	if def == null:
		return "?"
	return def.symbol if def.symbol != "" else def.display_name.substr(0, 1).to_upper()


# ═══════════════════════════════════════════════════════════════
#  MAPA ASCII DOS LUGARES CONHECIDOS
# ═══════════════════════════════════════════════════════════════

## Gera um mapa texto centrado na base/jogador.
## size = células de lado (recomendado 21–31, ímpar).
static func world_map(world: World, size := 25, colored := false) -> String:
	var half := size / 2
	var grid: Array = []
	for y in size:
		var row: Array = []
		row.resize(size)
		row.fill(".")
		grid.append(row)

	var origin := world.player_pos
	var scale := Population.WORLD_SIZE / float(size)

	# Base
	var bx := _cell(World.BASE_POS.x, origin.x, half, scale, size)
	var by := _cell(World.BASE_POS.y, origin.y, half, scale, size)
	if _in(bx, by, size):
		grid[by][bx] = "B"

	# Jogador (se não estiver na base)
	if not world.at_base():
		var px := half
		var py := half
		grid[py][px] = "@"

	# Locais descobertos
	var legend: PackedStringArray = []
	var known := Exploration.new(world).known_locations()
	for i in known.size():
		var loc: Location = known[i]
		var cx := _cell(loc.pos.x, origin.x, half, scale, size)
		var cy := _cell(loc.pos.y, origin.y, half, scale, size)
		if not _in(cx, cy, size):
			continue
		var glyph := "?"
		var area := world.db.area(loc.area_id)
		if loc.kind == &"faction_base":
			glyph = "F"
		elif area:
			glyph = AREA_GLYPH.get(area.id, area.display_name.substr(0, 1).to_upper())
		if grid[cy][cx] in [".", "?"]:
			grid[cy][cx] = glyph
		var num := i + 1
		var extra := ""
		if loc.kind == &"faction_base":
			var f: Faction = world.factions.get(loc.faction_id)
			extra = " (%s)" % f.stance() if f else ""
		legend.append("%d:%s %s%s" % [num, glyph, loc.name, extra])

	# Monta o desenho
	var border := "┌" + "─".repeat(size) + "┐"
	var lines: PackedStringArray = [border]
	for y in size:
		var row := ""
		for x in size:
			var ch: String = grid[y][x]
			if colored:
				match ch:
					"B": row += "[color=#60a5fa]B[/color]"
					"@": row += "[color=#fbbf24]@[/color]"
					"F": row += "[color=#f87171]F[/color]"
					"♣": row += "[color=#4ade80]♣[/color]"
					"▲": row += "[color=#a8a29e]▲[/color]"
					"≈": row += "[color=#38bdf8]≈[/color]"
					"░": row += "[color=#fbbf24]░[/color]"
					"❄": row += "[color=#e0f2fe]❄[/color]"
					"⌂": row += "[color=#94a3b8]⌂[/color]"
					"○": row += "[color=#38bdf8]○[/color]"
					_: row += ch
			else:
				row += ch
		lines.append("│" + row + "│")
	lines.append("└" + "─".repeat(size) + "┘")

	lines.append("B=base  @=você  F=facção  nº=lugar conhecido")
	if not legend.is_empty():
		var shown := legend.slice(0, mini(8, legend.size()))
		lines.append(" ".join(shown))
		if legend.size() > 8:
			lines.append("(+%d mais — veja a lista abaixo)" % (legend.size() - 8))

	return "\n".join(lines)


static func places_list(world: World) -> String:
	var known := Exploration.new(world).known_locations()
	if known.is_empty():
		return "Nenhum lugar conhecido ainda."
	var lines: PackedStringArray = []
	for i in known.size():
		var loc: Location = known[i]
		var glyph := "?"
		var area := world.db.area(loc.area_id)
		if loc.kind == &"faction_base":
			glyph = "F"
		elif area:
			glyph = AREA_GLYPH.get(area.id, "?")
		var hours := world.travel_hours(loc.pos)
		var extra := ""
		if loc.kind == &"faction_base":
			var f: Faction = world.factions.get(loc.faction_id)
			extra = " · %s" % f.stance() if f else ""
		else:
			extra = " · %s" % (area.display_name if area else "")
		lines.append(" %2d %s  %s (%.1fh)%s" % [i + 1, glyph, loc.name, hours, extra])
	return "\n".join(lines)


# ═══════════════════════════════════════════════════════════════
#  helpers
# ═══════════════════════════════════════════════════════════════

static func _c(text: String, colored: bool, hex: String) -> String:
	if colored:
		return "[color=%s]%s[/color]" % [hex, text]
	return text


static func _has(body: Body, db: ContentDB, slot: StringName) -> bool:
	return body.effective_part(slot, db) != &""


static func _hair_style(body: Body, db: ContentDB) -> String:
	var id := String(body.effective_part(&"cabelo", db))
	if id.contains("longo") or id.contains("tranca"):
		return "longo"
	if id.contains("moicano"):
		return "moicano"
	if id.contains("raspado"):
		return "raspado"
	return "curto"


static func _eye_char(body: Body, db: ContentDB) -> String:
	var id := String(body.effective_part(&"olhos", db))
	if id.contains("compostos"):
		return "◎"
	if id.contains("fenda"):
		return "▾"
	if id.contains("luminosos"):
		return "◉"
	return "•"


static func _ear(body: Body, db: ContentDB, left: bool) -> String:
	var id := String(body.effective_part(&"orelhas", db))
	if id.contains("elficas") or id.contains("longas") or id.contains("felinas"):
		return "^"
	return " "


static func _cell(world_coord: float, origin: float, half: int, scale: float, size: int) -> int:
	return clampi(half + int(round((world_coord - origin) / scale)), 0, size - 1)


static func _in(x: int, y: int, size: int) -> bool:
	return x >= 0 and y >= 0 and x < size and y < size


# ═══════════════════════════════════════════════════════════════
#  MAPA COM CONEXÕES (grafo de áreas)
# ═══════════════════════════════════════════════════════════════

## Mapa centrado no jogador, mostrando locais conhecidos e arestas
## entre vizinhos descobertos. `size` deve ser ímpar (21–31).
static func world_map_connected(world: World, size := 23, colored := false) -> String:
	var half := size / 2
	var grid: Array = []
	for y in size:
		var row: Array = []
		row.resize(size)
		row.fill(" ")
		grid.append(row)

	var origin := world.player_pos
	var scale := Population.WORLD_SIZE / float(size)

	# Desenha arestas primeiro (pontilhadas)
	var known := Exploration.new(world).known_locations()
	var id_to_cell: Dictionary = {}  # location_id -> Vector2i(cx,cy)
	# Base
	var bcell := Vector2i(_cell(World.BASE_POS.x, origin.x, half, scale, size), _cell(World.BASE_POS.y, origin.y, half, scale, size))
	id_to_cell[World.BASE_LOCATION_ID] = bcell

	for l in known:
		var cx := _cell(l.pos.x, origin.x, half, scale, size)
		var cy := _cell(l.pos.y, origin.y, half, scale, size)
		id_to_cell[l.id] = Vector2i(cx, cy)

	# Arestas entre nós conhecidos (e base)
	for l in known:
		for nid in l.neighbors:
			if not id_to_cell.has(nid):
				continue
			var a: Vector2i = id_to_cell[l.id]
			var b: Vector2i = id_to_cell[nid]
			_draw_line(grid, a.x, a.y, b.x, b.y, size)

	# Símbolos por cima das arestas
	if _in(bcell.x, bcell.y, size):
		grid[bcell.y][bcell.x] = "B"

	for l in known:
		var cell: Vector2i = id_to_cell[l.id]
		if not _in(cell.x, cell.y, size):
			continue
		var glyph: String = "F" if l.kind == &"faction_base" else AREA_GLYPH.get(l.area_id, "?")
		grid[cell.y][cell.x] = glyph

	# Jogador
	if world.at_base():
		if _in(bcell.x, bcell.y, size):
			grid[bcell.y][bcell.x] = "@"  # você na base
	else:
		var px := half
		var py := half
		grid[py][px] = "@"

	# Moldura
	var border := "┌" + "─".repeat(size) + "┐"
	var lines: PackedStringArray = [border]
	for y in size:
		var row := ""
		for x in size:
			var ch: String = grid[y][x]
			if colored:
				match ch:
					"B": row += "[color=#60a5fa]B[/color]"
					"@": row += "[color=#fbbf24]@[/color]"
					"F": row += "[color=#f87171]F[/color]"
					"♣": row += "[color=#4ade80]♣[/color]"
					"▲": row += "[color=#a8a29e]▲[/color]"
					"≈": row += "[color=#38bdf8]≈[/color]"
					"░": row += "[color=#fbbf24]░[/color]"
					"❄": row += "[color=#e0f2fe]❄[/color]"
					"⌂": row += "[color=#94a3b8]⌂[/color]"
					"○": row += "[color=#38bdf8]○[/color]"
					"·": row += "[color=#475569]·[/color]"
					_: row += ch
			else:
				row += ch if ch != " " else "·"
		lines.append("│" + row + "│")
	lines.append("└" + "─".repeat(size) + "┘")

	# Legenda + posição atual
	var here := "na base"
	if not world.at_base():
		var cur := world.current_location()
		here = cur.name if cur else "no mundo"
	lines.append("@ = você (%s)   B = base   F = facção   · = caminho" % here)

	# Lista numerada de vizinhos (destinos imediatos)
	var nb := world.reachable_neighbors() if world.has_method("reachable_neighbors") else []
	if not nb.is_empty():
		var dests: PackedStringArray = []
		for n in nb:
			if n.get("discovered", true):
				dests.append("%s (%.1fh)" % [n.name, n.hours])
		if not dests.is_empty():
			lines.append("Vizinhos: " + ", ".join(dests))

	return "\n".join(lines)


static func _draw_line(grid: Array, x0: int, y0: int, x1: int, y1: int, size: int) -> void:
	# Bresenham simples; só marca células vazias
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	var x := x0
	var y := y0
	while true:
		if _in(x, y, size) and grid[y][x] == " ":
			grid[y][x] = "·"
		if x == x1 and y == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x += sx
		if e2 <= dx:
			err += dx
			y += sy
