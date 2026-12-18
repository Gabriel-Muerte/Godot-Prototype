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

const HELP_GAME := """MUNDO    olhar | npcs | ver <npc> | ir <npc|base> | esperar <horas> | status | corpo
SOCIAL   conversar <npc> | falar <npc> <texto> | presentear <npc> <item#>
         recrutar <npc> | namorar <npc> | filho <npc> | moradores
ITENS    inv | usar <item#> | mods | modificar <item#> <mod>
MAGIA    efeitos | magias | lancar <magia#> [npc]
         magia nova [nome] | magia nome <nome> | magia add <efeito> <mag> [dur] [area] [self|touch|target]
         magia salvar | magia cancelar
BASE     predios | base | construir <id> <x> <y> [girar] | demolir <x> <y>
MENU     voltar | pausa (ou Esc) | pasta <saves|mods|logs|dados>
SISTEMA  salvar | carregar | ia <off|player2|local|http> [url] [modelo] | ajuda"""

const INTRO := """Bem-vindo à sua base.
Você começa com um terreno vazio, alguns itens e 100 materiais. Há pessoas por perto.
Objetivo livre: construa sua base, conheça gente, ganhe confiança, recrute moradores e forme família.
Use o menu à direita: ele sempre mostra o que você pode fazer agora. Também dá para digitar comandos ('ajuda')."""

func _init(content: ContentDB, seed_value := 1) -> void:
	db = content
	_attach(World.new(db, seed_value))

func _attach(w: World) -> void:
	world = w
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
		out = _load()
	elif cmd in ["menu", "voltar"]:
		out = _navigate(cmd, args)
	elif cmd == "pausa":
		ui_request = "pausa"
	elif cmd == "pasta":
		ui_request = "pasta:" + _arg(args, 0, "dados")
	elif creating:
		out = _create(cmd, args)
	else:
		out = _play(cmd, args)
	if not _messages.is_empty():
		out = "\n".join(_messages) + ("\n" + out if out else "")
		_messages.clear()
	return out

func at_base() -> bool:
	return world.player_pos.distance_to(World.BASE_POS) <= World.TALK_RADIUS

func _existing_save() -> String:
	if FileAccess.file_exists(save_path):
		return save_path
	return LEGACY_SAVE if save_path == DEFAULT_SAVE and FileAccess.file_exists(LEGACY_SAVE) else ""

func has_save() -> bool:
	return _existing_save() != ""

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
			"lancar": page = "magias"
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

func _load() -> String:
	var w := SaveSystem.load_world(db, _existing_save())
	if w == null:
		return "Nenhum save válido."
	_attach(w)
	creating = false
	_reset_menus()
	_saved_state = _state()
	return "Jogo carregado (dia %d)." % world.day()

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
	if must_reach and not world.can_reach(npc):
		return "%s está longe. Use: ir %d" % [npc.name, npc.id]
	return npc

func _item(text: String) -> ItemInstance:
	var i := text.to_int() - 1
	return world.player.inventory[i] if i >= 0 and i < world.player.inventory.size() else null

func _summary(npc: Actor) -> String:
	var arch := db.archetype(npc.archetype)
	return "  #%d %s (%s, %d anos) disposição %d%s" % [npc.id, npc.name, arch.display_name if arch else "nascido na base",
		int(npc.age), npc.relationship.disposition, " [morador]" if npc.resident else ""]

const PAGE_OF := {
	"olhar": "pessoas", "npcs": "pessoas", "moradores": "moradores", "inv": "inventario",
	"efeitos": "magias", "magias": "magias", "predios": "construir", "base": "construir",
	"construir": "construir", "demolir": "construir", "status": "personagem", "corpo": "personagem",
}

## Comandos digitados também abrem o menu correspondente.
func _follow(cmd: String, args: PackedStringArray) -> void:
	var first := _arg(args, 0)
	if cmd in ["ver", "conversar", "falar", "presentear", "recrutar", "namorar", "filho", "ir"]:
		if world.population.get_actor(first.to_int()):
			page = "npc"
			focus_npc = first.to_int()
		elif first == "base":
			page = ""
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
	_follow(cmd, args)
	match cmd:
		"ajuda": return HELP_GAME
		"status":
			return "Dia %d, %02d:00 | Vida %d/%d | Mana %d/%d | Força %d | Armadura %d | Materiais %d" % [
				world.day(), int(world.hours) % 24, p.hp(db), p.stat(&"max_hp", db), p.mana(db), p.stat(&"max_mana", db),
				p.stat(&"strength", db), p.stat(&"armor", db), world.materials]
		"corpo": return p.body.describe(db)
		"olhar", "npcs", "moradores":
			var list: Array[Actor] = world.nearby() if cmd == "olhar" else world.residents() if cmd == "moradores" else world.population.actors.slice(0, 20)
			return "Ninguém." if list.is_empty() else "\n".join(PackedStringArray(list.map(_summary)))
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
			return "%s\n%s\nCarrega: %s\nMagias: %s" % [_summary(npc), npc.body.describe(db), "; ".join(items) if items else "nada", "; ".join(spells) if spells else "nenhuma"]
		"ir":
			if first == "base":
				return "Você volta à base (%.1f h)." % world.travel(World.BASE_POS)
			var npc: Variant = _npc(first, false)
			if npc is String:
				return npc
			var spent := world.travel(world.population.positions[npc.id - 1])
			# O alvo pode ter andado durante a viagem; você o alcança
			world.player_pos = world.population.positions[npc.id - 1]
			return "Você encontra %s (%.1f h)." % [npc.name, spent]
		"esperar":
			var amount := clampf(first.to_float(), 0.25, 24.0 * 60)
			world.advance(amount)
			return "Passaram-se %.1f horas. Dia %d." % [amount, world.day()]
		"conversar", "falar", "presentear", "recrutar", "namorar", "filho":
			var npc: Variant = _npc(first)
			if npc is String:
				return npc
			match cmd:
				"conversar":
					var text := world.social.talk(npc, p, world.day())
					world.advance(0.25)
					return "%s (disposição %d)" % [text, npc.relationship.disposition]
				"falar":
					args.remove_at(0)
					if args.is_empty():
						return "Uso: falar <npc> <texto>"
					ai_request = {"npc": npc, "text": " ".join(args)}
					return ""
				"presentear":
					var item := _item(_arg(args, 1))
					return world.social.give(npc, p, item, world.day()) if item else "Item inválido (veja 'inv')."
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
			return world.use_item(item) if item else "Item inválido."
		"mods": return _list(&"ModDef")
		"modificar":
			var item := _item(first)
			return world.mod_item(item, StringName(_arg(args, 1))) if item else "Item inválido."
		"efeitos": return _list(&"SpellEffectDef")
		"magia": return _spell(args)
		"magias":
			var out: PackedStringArray = []
			for i in p.spells.size():
				out.append("  %d. %s (%d mana)" % [i + 1, p.spells[i].name, SpellBuilder.cost_of(p.spells[i], db)])
			return "\n".join(out) if out else "Nenhuma magia."
		"lancar":
			var i := first.to_int() - 1
			if i < 0 or i >= p.spells.size():
				return "Magia inválida."
			var target: Actor = p
			if args.size() > 1:
				var npc: Variant = _npc(args[1], false)
				if npc is String:
					return npc
				if not world.in_spell_reach(p.spells[i], npc):
					return "%s está fora do alcance da magia. Use: ir %d" % [npc.name, npc.id]
				target = npc
			return _ok(world.cast(p.spells[i], target), "Magia lançada.")
		"predios": return _list(&"BuildingDef")
		"base": return world.base.render()
		"construir":
			if args.size() < 3:
				return "Uso: construir <id> <x> <y> [girar]"
			return world.build(StringName(first), args[1].to_int(), args[2].to_int(), _arg(args, 3) == "girar")
		"demolir":
			var removed := world.base.remove_at(Vector2i(first.to_int(), _arg(args, 1).to_int()))
			return "Demolido." if removed else "Nada ali."
		"salvar": return save_game()
		"ia": return ai.configure(first, _arg(args, 1), _arg(args, 2))
	return "Comando desconhecido. Digite 'ajuda'."

func save_game() -> String:
	if creating:
		return "Confirme o personagem antes de salvar."
	DirAccess.make_dir_recursive_absolute(save_path.get_base_dir())
	if SaveSystem.save(world, save_path) != OK:
		return "Falha ao salvar."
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
			return _ok(error, "Custo atual: %d mana." % SpellBuilder.cost_of({"components": builder.components}, db))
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
