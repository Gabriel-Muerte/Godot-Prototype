class_name Commands extends RefCounted
## Traduz texto em chamadas à simulação. Nenhuma regra de jogo mora aqui.
var db: ContentDB
var world: World
var creating := true
var builder: SpellBuilder
var ai := AIService.new()
const DEFAULT_SAVE := "user://saves/save.json"
## Local usado por versões anteriores.
const LEGACY_SAVE := "user://save.json"
var save_path := DEFAULT_SAVE
## Menu aberto (ver Menus). A interface só lê; os comandos escrevem.
var page := ""
var arg := ""
var focus_npc := 0
var focus_item: ItemInstance
var focus_spell := -1
var focus_building: StringName
var build_rotated := false
## Efeito sendo ajustado na criação de magia.
var draft: Dictionary = {}
## Pedido para a interface: "pasta:<nome>" ou "pausa"
var ui_request := ""
var _saved_state := ""
## Pedido assíncrono de IA para a cena resolver: {npc, text}
var ai_request: Dictionary = {}
var _messages: PackedStringArray = []

const HELP_CREATE := """CRIAÇÃO DE PERSONAGEM
  nome <texto> | idade <18-90> | ver | aleatorio
  slots | opcoes <slot> | parte <slot> <id|nenhum>
  cor <skin|hair|eyes> <cor> | medida <height|build> <valor>
  (os mesmos comandos estão nos botões ao lado)
  mutacoes | mutacao <id>   (liga/desliga)
  confirmar | carregar"""

const HELP_GAME := """MUNDO    olhar | npcs | ver <npc> | ir <npc|base|local n> | esperar <horas> | status | corpo | locais | faccoes
EXPLORAR explorar  (aleatorio | conhecida <n> | pessoas | inimigos [aleatorio|feras|<tipo>|faccao <id>|tipos])
COMBATE  atacar <n|npc> | lancar <magia#> <n|npc> | fugir | usar <item#>
SOCIAL   conversar <npc> | falar <npc> <texto> | presentear <npc> <item#> | ajudar <npc> [item#]
         recrutar <npc> | namorar <npc> | filho <npc> | moradores
ITENS    inv | usar <item#> | mods | modificar <item#> <mod> | guardar <item#> [qtd] | armazem | retirar <n> [qtd]
MAGIA    efeitos | magias | lancar <magia#> [npc]
         magia nova [nome] | magia nome <nome> | magia add <efeito> <mag> [dur] [area] [self|touch|target]
         magia salvar | magia cancelar
BASE     predios | base | construir <id> <x> <y> [girar] | demolir <x> <y>
ANIMAIS  animais | observar <n> | cacar <n> | capturar <n> [item#] | armadilha colocar/recolher | negociar <facção> <facção> | domesticar c<n> [item#]
         cruzar animal c<a> c<b> [atributo] | abater c<n> | soltar c<n>
PLANTAS  plantas | plantar <item#> | colher <n> | cruzar planta <a> <b> [atributo]
EVOLUIR  habilidades | escolher <n> | treinar <atributo> | treinar <npc> <atributo> | aprender <npc> [n]
         prisioneiros | libertar <npc>
REGRAS   regras | regra <nome> <on|off> | regra <valor> <número> | regra padrao | beber | dormir (Survival)
MENU     voltar | pausa (ou Esc) | pasta <saves|mods|logs|dados>
SISTEMA  salvar [nome] | saves | carregar [n|nome] | renomear <n|nome> <novo> | apagar <n|nome>
         ia <off|player2|local|http> [url] [modelo] | ajuda"""

const COMBAT_ALLOWED: Array[String] = ["atacar", "lancar", "fugir", "capturar", "usar", "inv", "status", "magias", "ver", "ajuda", "corpo", "habilidades", "olhar"]

const INTRO := """Bem-vindo à sua base.
Você começa com um terreno vazio, alguns itens e 100 materiais. Há pessoas por perto.
Objetivo livre: construa sua base, conheça gente, ganhe confiança, recrute moradores e forme família.
Use o menu à direita: ele sempre mostra o que você pode fazer agora. Também dá para digitar comandos ('ajuda')."""

func _init(content: ContentDB, seed_value := 1) -> void:
	db = content
	_attach(World.new(db, seed_value))

func _attach(w: World) -> void:
	world = w
	world.hazards = true
	world.message.connect(_on_message)

func _on_message(text: String) -> void:
	_messages.append(text)

func execute(line: String) -> String:
	var args := line.strip_edges().split(" ", false)
	if args.is_empty():
		return ""
	var cmd := args[0].to_lower()
	args.remove_at(0)
	var out := ""
	if cmd == "carregar":
		out = _load(" ".join(args))
	elif cmd == "saves":
		out = _slots_text()
	elif cmd == "renomear":
		out = _rename(args)
	elif cmd == "apagar":
		out = _delete(" ".join(args))
	elif cmd in ["menu", "voltar"]:
		out = _navigate(cmd, args)
	elif cmd == "regras":
		out = _rules_text()
	elif cmd == "regra":
		out = _set_rule(_arg(args, 0), _arg(args, 1))
	elif cmd == "pausa":
		ui_request = "pausa"
	elif cmd == "pasta":
		ui_request = "pasta:" + _arg(args, 0, "dados")
	elif creating:
		out = _create(cmd, args)
	else:
		out = _play(cmd, args)
	world.refresh_identification()
	if world.fainted:
		out += "\n" + world.collapse()
	if not _messages.is_empty():
		out = "\n".join(_messages) + ("\n" + out if out else "")
		_messages.clear()
	return out

func at_base() -> bool:
	return world.player_pos.distance_to(World.BASE_POS) <= World.TALK_RADIUS

## Pasta dos saves = a pasta do slot atual (`save_path`).
func _dir() -> String:
	return save_path.get_base_dir()

func has_save() -> bool:
	return not SaveSystem.list_saves(_dir()).is_empty()

func current_slot() -> String:
	return save_path.get_file().get_basename()

func _state() -> String:
	return JSON.stringify(SaveSystem.to_dict(world))

func has_unsaved_changes() -> bool:
	return creating or builder != null or _state() != _saved_state

func _reset_menus() -> void:
	page = ""
	arg = ""
	focus_npc = 0
	focus_item = null
	focus_spell = -1
	focus_building = &""
	draft = {}
	builder = null

func _navigate(cmd: String, args: PackedStringArray) -> String:
	if builder:
		return "Termine a magia antes: 'magia salvar' ou 'magia cancelar'."
	if cmd == "voltar":
		match page:
			"item": page = "inventario"
			"lancar": page = "" if world.combat != null else "magias"
			_: page = ""
		return ""
	var target := _arg(args, 0)
	var value := _arg(args, 1)
	if target == "girar":
		build_rotated = not build_rotated
		return ""
	page = target
	arg = value
	match target:
		"npc": focus_npc = value.to_int()
		"item": focus_item = _item(value)
		"lancar": focus_spell = value.to_int() - 1
		"construir": focus_building = StringName(value)
	return ""

func _rules_text() -> String:
	var lines: PackedStringArray = ["REGRAS DO MUNDO"]
	for t: Array in WorldRules.TOGGLES:
		lines.append("  %s (%s): %s" % [t[1], t[0], "ligada" if world.rules.get(t[0]) else "desligada"])
	lines.append("  Mundo perdido: %d%%" % int(world.decay_level * 100.0))
	for row: Array in WorldRules.VALUES:
		lines.append("  %s (%s): %s" % [row[1], row[0], String.num(world.rules.get(row[0]))])
	lines.append("  (regra <nome> <on|off> | regra <valor> <número> | regra padrao)")
	return "\n".join(lines)

func _set_rule(key: String, value: String) -> String:
	if key == "padrao":
		world.rules.reset_values()
		return "Valores de balanceamento restaurados."
	key = {"lentidao": "slow_factor", "prazo": "decay_days"}.get(key, key)
	var row := WorldRules.value_row(key)
	if not row.is_empty() and value.is_valid_float():
		world.rules.set_value(key, value.to_float())
		return "%s: %s." % [row[1], String.num(world.rules.get(key))]
	if not WorldRules.is_toggle(key) or value not in ["on", "off"]:
		return _rules_text()
	world.set_rule(key, value == "on")
	var label: String = WorldRules.TOGGLES.filter(func(t: Array) -> bool: return t[0] == key)[0][1]
	return "%s %s." % [label, "ligado" if value == "on" else "desligado"]

func _slots_text() -> String:
	var saves := SaveSystem.list_saves(_dir())
	if saves.is_empty():
		return "Nenhum save."
	var lines: PackedStringArray = ["SAVES"]
	for i in saves.size():
		lines.append("  %d. %s  (%s, dia %d)%s" % [i + 1, saves[i].slot, saves[i].player, saves[i].day, "  <- atual" if saves[i].path == save_path else ""])
	return "\n".join(lines)

## Aceita número da lista ou nome do slot.
func _find_save(text: String) -> Dictionary:
	var saves := SaveSystem.list_saves(_dir())
	if text.is_valid_int() and text.to_int() >= 1 and text.to_int() <= saves.size():
		return saves[text.to_int() - 1]
	for sv in saves:
		if SaveSystem.slug(sv.slot) == SaveSystem.slug(text):
			return sv
	return {}

func _load(arg := "") -> String:
	var saves := SaveSystem.list_saves(_dir())
	if saves.is_empty():
		return "Nenhum save válido."
	var chosen: Dictionary = {}
	if arg == "":
		if saves.size() > 1:
			return _slots_text() + "\nUse: carregar <n|nome>"
		chosen = saves[0]
	else:
		chosen = _find_save(arg)
		if chosen.is_empty():
			return "Save não encontrado.\n" + _slots_text()
	var w := SaveSystem.load_world(db, chosen.path)
	if w == null:
		return "Nenhum save válido."
	_attach(w)
	creating = false
	_reset_menus()
	# Saves do formato antigo (user://save.json) passam a ser regravados no slot padrão
	if chosen.path != LEGACY_SAVE:
		save_path = chosen.path
	_saved_state = _state()
	return "Jogo carregado (dia %d)." % world.day()

func _rename(args: PackedStringArray) -> String:
	if args.size() < 2:
		return "Uso: renomear <n|nome> <novo nome>"
	var sv := _find_save(args[0])
	if sv.is_empty():
		return "Save não encontrado.\n" + _slots_text()
	var new_name := " ".join(args.slice(1))
	var error := SaveSystem.rename(sv.path, new_name, _dir())
	if error != "":
		return error
	if sv.path == save_path:
		save_path = SaveSystem.path_for(new_name, _dir())
	return "Renomeado para '%s'." % new_name

func _delete(first: String) -> String:
	var sv := _find_save(first)
	if sv.is_empty():
		return "Save não encontrado.\n" + _slots_text()
	return "Save '%s' apagado." % sv.slot if SaveSystem.delete(sv.path) else "Falha ao apagar."

func _arg(args: PackedStringArray, i: int, fallback := "") -> String:
	return args[i] if i < args.size() else fallback

func _ok(error: String, success: String) -> String:
	return error if error != "" else success

func _create(cmd: String, args: PackedStringArray) -> String:
	var editor := BodyEditor.new(world.player, db)
	var first := _arg(args, 0)
	match cmd:
		"ajuda": return HELP_CREATE
		"nome":
			var chosen := " ".join(args).left(30).replace("[", "(")
			if chosen == "":
				return "Uso: nome <texto>"
			world.player.name = chosen
			return "Nome: " + chosen
		"idade":
			var years := first.to_int()
			if years < Actor.ADULT_AGE or years > 90:
				return "O personagem deve ter entre 18 e 90 anos."
			world.player.age = years
			return "Idade: %d" % years
		"ver": return "%s, %d anos\n%s" % [world.player.name, int(world.player.age), world.player.body.describe(db)]
		"aleatorio":
			world.player.body = Genetics.express(Genetics.random_genome(db, world.rng), db, world.rng)
			return world.player.body.describe(db)
		"slots": return ", ".join(editor.all_slots())
		"opcoes":
			var lines: PackedStringArray = []
			for id in editor.options(StringName(first)):
				lines.append("%s - %s" % [id, Describe.part(db, db.part(id)).replace("\n", " | ")])
			if editor.is_optional(StringName(first)):
				lines.append("nenhum")
			return "\n".join(lines) if lines else "Slot desconhecido (veja 'slots')."
		"parte": return _ok(editor.set_part(StringName(first), StringName(_arg(args, 1))), "Feito.")
		"cor": return _ok(editor.set_color(first, _arg(args, 1)), "Feito.")
		"medida": return _ok(editor.set_value(first, _arg(args, 1).to_float()), "Feito.")
		"mutacoes":
			var lines: PackedStringArray = []
			for m: MutationDef in db.all(&"MutationDef"):
				if m.selectable_at_creation:
					lines.append("%s - %s: %s" % [m.id, m.display_name, Describe.mutation(db, m).replace("\n", " | ")])
			page = "mutacoes"
			return "\n".join(lines)
		"mutacao": return _ok(editor.toggle_mutation(StringName(first)), "Feito.")
		"confirmar":
			editor.commit()
			world.start()
			creating = false
			_reset_menus()
			return INTRO
	return "Comando de criação desconhecido. Digite 'ajuda'."

func _list(type: StringName, filter := Callable()) -> String:
	var out: PackedStringArray = []
	for d: GameDef in db.all(type):
		if not filter.is_valid() or filter.call(d):
			out.append("  %s - %s" % [d.id, d.display_name])
	return "\n".join(out)

func _npc(text: String, must_reach := true) -> Variant:
	var npc := world.population.get_actor(text.to_int())
	if npc == null:
		return "NPC inválido. Use o número mostrado em 'olhar' ou 'npcs'."
	if npc.dead:
		return "%s está morto." % npc.name
	if must_reach and not world.can_reach(npc):
		return "%s está longe. Use: ir %d" % [npc.name, npc.id]
	return npc

func _item(text: String) -> ItemInstance:
	var i := text.to_int() - 1
	return world.player.inventory[i] if i >= 0 and i < world.player.inventory.size() else null

## "c3" ou "3" -> índice 2
func _idx(text: String) -> int:
	return text.trim_prefix("c").to_int() - 1

func _summary(npc: Actor) -> String:
	var arch := db.archetype(npc.archetype)
	var f := world.faction_of(npc)
	return "  #%d %s (%s, %d anos, nv %d) disposição %d%s%s%s" % [npc.id, npc.name, arch.display_name if arch else "nascido na base",
		int(npc.age), npc.level, npc.relationship.disposition, " [morador]" if npc.resident else "",
		" [%s]" % f.name if f else "", " [PRISIONEIRO]" if npc.captive else (" [hostil]" if world.is_hostile(npc) else " [escravizado]" if npc.slave else "")]

func _status() -> String:
	var p := world.player
	return Attributes.summary(p, world.rules.miss_base, db) + "\nDia %d, %02d:00 | Nível %d (xp %d/%d) | Vida %d/%d | Mana %d/%d | Força %d | Armadura %d | Materiais %d" % [
		world.day(), int(world.hours) % 24, p.level, p.xp, Progression.xp_needed(p.level), p.hp(db), p.stat(&"max_hp", db),
		p.mana(db), p.stat(&"max_mana", db), p.stat(&"strength", db), p.stat(&"armor", db), world.materials]

func _buildings_text() -> String:
	var out: PackedStringArray = []
	for b: BuildingDef in db.all(&"BuildingDef"):
		out.append("  %s - %s [%s] custo %d, %dx%d" % [b.id, b.display_name, ", ".join(PackedStringArray(b.tags.map(func(t: StringName) -> String: return String(t)))), b.material_cost, b.size.x, b.size.y])
	return "\n".join(out)

func _base_text() -> String:
	var farming := Farming.new(world)
	var ranch := Ranch.new(world)
	return "%s\nTags: %s\nCanteiros %d/%d | Curral %d/%d | Celas %d/%d | Armazém %d/%d | Defesa %d" % [world.base.render(), world.base.tag_summary(),
		world.plots.size(), farming.capacity(), world.livestock.size() + world.breeding.size(), ranch.capacity(), world.prisoners().size(),
		world.base.capacity_of(&"prisao"), world.stash.size(), world.stash_capacity(), world.base.defense_power()]

func _factions_text() -> String:
	var lines: PackedStringArray = []
	for f: Faction in world.factions.values():
		if f.known:
			lines.append(f.describe(db))
	return "\n".join(lines) if not lines.is_empty() else "Você ainda não conhece nenhuma facção. Explore."

func _skills_text() -> String:
	var p := world.player
	var lines: PackedStringArray = []
	if p.skills.is_empty():
		lines.append("Nenhuma habilidade ainda.")
	else:
		lines.append("HABILIDADES")
		for sk in p.skills:
			lines.append("  - " + Progression.describe_skill(sk, db))
	if not p.skill_offers.is_empty():
		var offer: Dictionary = p.skill_offers[0]
		lines.append("ESCOLHA UMA (nível %d) com 'escolher <n>':" % int(offer.level))
		for i in offer.options.size():
			lines.append("  %d. %s" % [i + 1, Progression.describe_skill(offer.options[i], db)])
	var growth: PackedStringArray = []
	for k: String in p.growth:
		growth.append("%s +%s" % [Attributes.label(StringName(k)), String.num(float(p.growth[k]))])
	if not growth.is_empty():
		lines.append("Crescimento: " + ", ".join(growth))
	return "\n".join(lines)

const PAGE_OF := {
	"olhar": "pessoas", "npcs": "pessoas", "moradores": "moradores", "inv": "inventario", "armazem": "inventario",
	"efeitos": "magias", "magias": "magias", "predios": "construir", "base": "construir",
	"construir": "construir", "demolir": "construir", "status": "personagem", "corpo": "personagem",
	"locais": "viajar", "faccoes": "viajar", "explorar": "explorar", "animais": "animais", "plantas": "plantas",
	"habilidades": "evoluir", "prisioneiros": "evoluir", "escolher": "evoluir", "treinar": "evoluir",
	"observar": "animais", "cacar": "animais", "capturar": "animais", "negociar": "pessoas", "armadilha": "animais", "domesticar": "animais", "abater": "animais", "soltar": "animais",
	"colher": "plantas", "plantar": "plantas",
}

## Comandos digitados também abrem o menu correspondente.
func _follow(cmd: String, args: PackedStringArray) -> void:
	var first := _arg(args, 0)
	if cmd in ["ver", "conversar", "falar", "presentear", "recrutar", "namorar", "filho", "ir", "ajudar", "aprender", "libertar"] or (cmd in ["atacar", "treinar"] and first.is_valid_int()):
		if world.population.get_actor(first.to_int()):
			page = "npc"
			focus_npc = first.to_int()
		elif first == "base":
			page = ""
		elif cmd == "treinar" and PAGE_OF.has(cmd):
			page = PAGE_OF[cmd]
	elif cmd == "cruzar":
		page = "animais" if first == "animal" else "plantas"
		arg = ""
	elif cmd in ["usar", "modificar"] and _item(first):
		focus_item = _item(first)
		page = "item"
	elif PAGE_OF.has(cmd):
		# Construir pelo mapa mantém a construção escolhida
		if page != PAGE_OF[cmd]:
			focus_building = &""
		page = PAGE_OF[cmd]

func _play(cmd: String, args: PackedStringArray) -> String:
	var first := _arg(args, 0)
	var p := world.player
	if world.combat != null and not COMBAT_ALLOWED.has(cmd):
		return "Você está em combate!\n" + world.combat.describe() + "\n(atacar <n> | lancar <magia#> <n> | usar <item#> | fugir)"
	_follow(cmd, args)
	match cmd:
		"ajuda": return HELP_GAME
		"negociar":
			if args.size() < 2:
				return "Uso: negociar <id da facção> <id da facção>"
			return world.negotiate(first.to_int(), _arg(args, 1).to_int())
		"beber": return world.drink() if world.rules.survival else "Só no modo Survival."
		"dormir": return world.sleep() if world.rules.survival else "Só no modo Survival."
		"status": return _status()
		"corpo": return p.body.describe(db)
		"olhar", "npcs", "moradores":
			var list: Array[Actor] = world.nearby() if cmd == "olhar" else world.residents() if cmd == "moradores" else world.population.actors.filter(func(a: Actor) -> bool: return not a.dead).slice(0, 20)
			var out := "Ninguém." if list.is_empty() else "\n".join(PackedStringArray(list.map(_summary)))
			if cmd == "olhar" and not world.sightings.is_empty():
				out += "\nAnimais à vista: %d (use 'animais')" % world.sightings.size()
			return out
		"ver":
			var npc: Variant = _npc(first)
			if npc is String:
				return npc
			var items: PackedStringArray = []
			for it: ItemInstance in npc.inventory:
				items.append(it.describe(db))
			var spells: PackedStringArray = []
			for s: Dictionary in npc.spells:
				spells.append(s.name)
			var skill_names: PackedStringArray = []
			for sk in npc.skills:
				skill_names.append(sk.name)
			return "%s\n%s\nCarrega: %s\nMagias: %s\nHabilidades: %s" % [_summary(npc), npc.body.describe(db), "; ".join(items) if items else "nada",
				"; ".join(spells) if spells else "nenhuma", "; ".join(skill_names) if skill_names else "nenhuma"]
		"ir":
			if first == "base":
				return "Você volta à base (%.1f h)." % world.travel(World.BASE_POS)
			if first == "local":
				return Exploration.new(world).go_to(_arg(args, 1).to_int())
			var npc: Variant = _npc(first, false)
			if npc is String:
				return npc
			var spent := world.travel(world.population.positions[npc.id - 1])
			if world.fainted:
				return "Você não aguenta a caminhada."
			# O alvo pode ter andado durante a viagem; você o alcança
			world.player_pos = world.population.positions[npc.id - 1]
			world.sync_current_location()
			return "Você encontra %s (%.1f h)." % [npc.name, spent]
		"esperar":
			var amount := clampf(first.to_float(), 0.25, 24.0 * 60)
			world.wait(amount)
			return "Passaram-se %.1f horas. Dia %d." % [amount, world.day()]
		"locais": return Exploration.new(world).locations_text()
		"faccoes", "facções": return _factions_text()
		"explorar": return _explore(args)
		# --- combate ---
		"atacar":
			if world.combat != null:
				return world.combat.player_attack(maxi(0, first.to_int() - 1))
			var npc: Variant = _npc(first)
			if npc is String:
				return npc
			return world.begin_attack(npc)
		"fugir":
			return world.combat.player_flee() if world.combat != null else "Não há do que fugir."
		"conversar", "falar", "presentear", "recrutar", "namorar", "filho", "ajudar":
			var npc: Variant = _npc(first)
			if npc is String:
				return npc
			if npc.captive and cmd != "ajudar":
				return "%s está preso. Use 'prisioneiros', 'aprender' ou 'libertar'." % npc.name
			match cmd:
				"conversar":
					var text := world.social.talk(npc, p, world.day(), world.appearance_bonus(npc))
					p.note(&"talk")
					world.advance(0.25)
					var look := world.appearance_bonus(npc)
					if look != 0:
						text += "\n%s %s da sua aparência (%+d)." % [npc.name, "gosta" if look > 0 else "desconfia", look]
					return "%s (disposição %d)" % [text, world.attitude(npc)]
				"falar":
					args.remove_at(0)
					if args.is_empty():
						return "Uso: falar <npc> <texto>"
					ai_request = {"npc": npc, "text": " ".join(args)}
					return ""
				"presentear":
					var item := _item(_arg(args, 1))
					if item == null:
						return "Item inválido (veja 'inv')."
					var given := p.take_item(item, 1)
					var text := world.social.give(npc, p, given, world.day())
					var f := world.faction_of(npc)
					if f:
						f.change(1)
					return text
				"ajudar": return world.help(npc, _item(_arg(args, 1)))
				"recrutar": return world.recruit(npc)
				"namorar": return world.romance(npc)
				"filho": return world.plan_child(npc)
		"inv":
			var out: PackedStringArray = []
			for i in p.inventory.size():
				var it := p.inventory[i]
				out.append("  %d. %s%s" % [i + 1, it.describe(db), " (equipado)" if p.equipped.values().has(it) else ""])
			return "\n".join(out) if out else "Inventário vazio."
		"usar":
			var item := _item(first)
			if item == null:
				return "Item inválido."
			var text := world.use_item(item)
			if world.combat != null:
				return world.combat.item_used(text)
			return text
		"guardar":
			var item := _item(first)
			return world.store(item, _arg(args, 1, "1").to_int()) if item else "Item inválido."
		"armazem", "armazém":
			var out: PackedStringArray = ["ARMAZÉM %d/%d" % [world.stash.size(), world.stash_capacity()]]
			for i in world.stash.size():
				out.append("  %d. %s" % [i + 1, world.stash[i].describe(db)])
			return "\n".join(out)
		"retirar": return world.retrieve(first.to_int() - 1, _arg(args, 1, "1").to_int())
		"mods": return _list(&"ModDef")
		"modificar":
			var item := _item(first)
			return world.mod_item(item, StringName(_arg(args, 1))) if item else "Item inválido."
		"efeitos": return _list(&"SpellEffectDef")
		"magia": return _spell(args)
		"magias":
			var out: PackedStringArray = []
			for i in p.spells.size():
				out.append("  %d. %s (%d mana)" % [i + 1, p.spells[i].name, SpellBuilder.cost_of(p.spells[i], db, p)])
			return "\n".join(out) if out else "Nenhuma magia."
		"lancar":
			var i := first.to_int() - 1
			if i < 0 or i >= p.spells.size():
				return "Magia inválida."
			if world.combat != null:
				return world.combat.player_cast(i, maxi(0, _arg(args, 1, "1").to_int() - 1))
			var target: Actor = p
			if args.size() > 1:
				var npc: Variant = _npc(args[1], false)
				if npc is String:
					return npc
				if not world.in_spell_reach(p.spells[i], npc):
					return "%s está fora do alcance da magia. Use: ir %d" % [npc.name, npc.id]
				target = npc
			# Magia nociva contra alguém começa um combate (e tem as consequências sociais dele)
			if target != p and world.is_harmful(p.spells[i]):
				var started := world.begin_attack(target)
				if world.combat == null:
					return started
				return started + "\n" + world.combat.player_cast(i, 0)
			return _ok(world.cast(p.spells[i], target), "Magia lançada.")
		"predios": return _buildings_text()
		"base": return _base_text()
		"construir":
			if args.size() < 3:
				return "Uso: construir <id> <x> <y> [girar]"
			var result := world.build(StringName(first), args[1].to_int(), args[2].to_int(), _arg(args, 3) == "girar")
			if result.begins_with("Construção concluída"):
				p.note(&"build")
			return result
		"demolir":
			var removed := world.base.remove_at(Vector2i(first.to_int(), _arg(args, 1).to_int()))
			return "Demolido." if removed else "Nada ali."
		# --- animais e plantas ---
		"animais": return Ranch.new(world).list()
		"observar": return Ranch.new(world).observe(first.to_int() - 1)
		"cacar", "caçar": return Ranch.new(world).hunt(first.to_int() - 1)
		"capturar":
			if world.combat != null:
				return world.combat.player_capture(first.to_int() - 1, _item(_arg(args, 1)))
			return Ranch.new(world).capture(first.to_int() - 1, _item(_arg(args, 1)))
		"armadilha":
			match first:
				"colocar": return Traps.new(world).place()
				"recolher": return Traps.new(world).collect()
			return "Uso: armadilha colocar | armadilha recolher"
		"domesticar": return Ranch.new(world).domesticate(_idx(first), _item(_arg(args, 1)))
		"abater": return Ranch.new(world).slaughter(_idx(first))
		"soltar": return Ranch.new(world).release(_idx(first))
		"plantas": return Farming.new(world).list()
		"plantar":
			var item := _item(first)
			return Farming.new(world).plant(item) if item else "Item inválido."
		"colher": return Farming.new(world).harvest(first.to_int() - 1)
		"cruzar":
			match first:
				"animal": return Ranch.new(world).breed(_idx(_arg(args, 1)), _idx(_arg(args, 2)), _arg(args, 3))
				"planta": return Farming.new(world).cross(_arg(args, 1).to_int() - 1, _arg(args, 2).to_int() - 1, _arg(args, 3))
			return "Uso: cruzar animal c<a> c<b> [atributo] | cruzar planta <a> <b> [atributo]"
		# --- evolução ---
		"habilidades": return _skills_text()
		"escolher":
			if p.skill_offers.is_empty():
				return "Nenhuma escolha pendente."
			var options: Array = p.skill_offers[0].options
			var n := first.to_int() - 1
			if n < 0 or n >= options.size():
				return "Escolha de 1 a %d." % options.size()
			Progression.learn_skill(p, options[n])
			p.skill_offers.remove_at(0)
			return "Você aprende " + Progression.describe_skill(options[n], db)
		"treinar":
			var teaching := Teaching.new(world)
			if Progression.STEPS.has(first):
				return teaching.train_self(first)
			var npc: Variant = _npc(first)
			if npc is String:
				return npc if first.is_valid_int() else teaching.train_self(first)
			return teaching.train_with(npc, _arg(args, 1))
		"aprender":
			var npc: Variant = _npc(first, false)
			if npc is String:
				return npc
			if not npc.captive and not world.can_reach(npc):
				return "%s está longe. Use: ir %d" % [npc.name, npc.id]
			var teaching := Teaching.new(world)
			return teaching.learn(npc, _arg(args, 1).to_int() - 1) if args.size() > 1 else teaching.skills_text(npc)
		"prisioneiros":
			var jail := world.prisoners()
			return "Nenhum prisioneiro." if jail.is_empty() else "\n".join(PackedStringArray(jail.map(_summary)))
		"libertar":
			var npc: Variant = _npc(first, false)
			return npc if npc is String else world.release(npc)
		"salvar":
			var overwrite := args.size() > 0 and args[args.size() - 1] == "sobrescrever"
			var name := " ".join(args.slice(0, args.size() - (1 if overwrite else 0)))
			return save_game(name, overwrite)
		"ia": return ai.configure(first, _arg(args, 1), _arg(args, 2))
	return "Comando desconhecido. Digite 'ajuda'."

func _explore(args: PackedStringArray) -> String:
	var ex := Exploration.new(world)
	match _arg(args, 0):
		"aqui": return ex.explore_here()
		"aleatorio", "aleatório": return ex.random()
		"conhecida", "conhecido": return ex.known(_arg(args, 1).to_int())
		"pessoas": return ex.people()
		"inimigos":
			var kind := _arg(args, 1)
			if kind == "":
				return ex.enemy_types_text() + "\n  (use: explorar inimigos aleatorio | explorar inimigos <tipo>)"
			if kind == "tipos":
				return ex.enemy_types_text()
			return ex.enemies(" ".join(args.slice(1)))
	return Exploration.MENU


## `slot` vazio regrava o slot atual; com nome, grava num slot novo (exige `overwrite` se já existir outro com esse nome).
func save_game(slot := "", overwrite := false) -> String:
	if creating:
		return "Confirme o personagem antes de salvar."
	if world.combat != null:
		return "Não dá para salvar durante um combate."
	var path := save_path
	if slot != "":
		path = SaveSystem.path_for(slot, _dir())
		if path == "" or SaveSystem.slug(slot) == "":
			return "Nome inválido."
		if FileAccess.file_exists(path) and path != save_path and not overwrite:
			return "Já existe um save '%s'. Para sobrescrever: salvar %s sobrescrever" % [slot, slot]
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if SaveSystem.save(world, path, slot) != OK:
		return "Falha ao salvar."
	save_path = path
	_saved_state = _state()
	return "Salvo." + (" (A magia em criação não é salva.)" if builder else "")

func _new_builder(name: String) -> void:
	builder = SpellBuilder.new(db)
	builder.caster = world.player
	builder.spell_name = name.left(30).replace("[", "(")
	draft = {}
	page = "magias"

func _spell(args: PackedStringArray) -> String:
	var action := _arg(args, 0)
	var rest := " ".join(args.slice(1))
	if action == "nova":
		if builder:
			return "Já há uma magia em criação. Use 'magia salvar' ou 'magia cancelar'."
		_new_builder(rest)
		return "Criação de magia aberta. Escolha os efeitos no menu (ou use: magia add ...)."
	if action not in ["add", "salvar", "cancelar", "nome", "efeito", "ajustar", "incluir", "remover"]:
		return "Uso: magia nova|nome|add|salvar|cancelar"
	if builder == null:
		return "Comece com: magia nova"
	match action:
		"nome":
			builder.spell_name = rest.left(30).replace("[", "(")
			return "Nome da magia: " + builder.spell_name
		"add":
			var error := builder.add(StringName(_arg(args, 1)), _arg(args, 2).to_int(), _arg(args, 3, "1").to_int(),
				_arg(args, 4, "0").to_int(), _arg(args, 5, "target"))
			return _ok(error, "Custo atual: %d mana." % SpellBuilder.cost_of({"components": builder.components}, db, world.player))
		"efeito":
			var e := db.effect(StringName(_arg(args, 1)))
			if e == null:
				return "Efeito desconhecido."
			var missing := world.player.missing_tag(e.body_required_tags, db)
			if missing != &"":
				return "%s exige %s." % [e.display_name, Tags.label(missing)]
			var helpful := e.handler in [&"buff", &"heal", &"regen"]
			draft = {"effect": String(e.id), "magnitude": clampi(10, e.min_magnitude, e.max_magnitude),
				"duration": mini(4, e.max_duration), "area": 0, "range": "self" if helpful else "target"}
			return ""
		"ajustar":
			if draft.is_empty():
				return "Escolha um efeito primeiro."
			var field := _arg(args, 1)
			var value := _arg(args, 2)
			var e := db.effect(StringName(draft.effect))
			match field:
				"magnitude": draft.magnitude = clampi(draft.magnitude + value.to_int(), e.min_magnitude, e.max_magnitude)
				"duration": draft.duration = clampi(draft.duration + value.to_int(), 1, e.max_duration)
				"area": draft.area = clampi(draft.area + value.to_int(), 0, e.max_area)
				"range":
					if not SpellBuilder.RANGES.has(value):
						return "Alcance: self, touch ou target."
					draft.range = value
				_: return "Campo: magnitude, duration, area ou range."
			return ""
		"incluir":
			if draft.is_empty():
				return "Escolha um efeito primeiro."
			var error := builder.add(StringName(draft.effect), draft.magnitude, draft.duration, draft.area, draft.range)
			if error == "":
				draft = {}
			return _ok(error, "Efeito adicionado.")
		"remover":
			var i := _arg(args, 1).to_int() - 1
			if i < 0 or i >= builder.components.size():
				return "Efeito inválido."
			builder.components.remove_at(i)
			return "Efeito removido."
		"cancelar":
			builder = null
			draft = {}
			return "Criação de magia cancelada."
		"salvar":
			var spell := builder.build()
			if spell.is_empty():
				return "A magia precisa de nome e ao menos um efeito."
			world.player.spells.append(spell)
			builder = null
			draft = {}
			return "Magia '%s' aprendida." % spell.name
	return ""
