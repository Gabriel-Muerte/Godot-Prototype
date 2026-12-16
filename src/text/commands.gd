class_name Commands extends RefCounted
## Traduz texto em chamadas à simulação. Nenhuma regra de jogo mora aqui.
var db: ContentDB
var world: World
var creating := true
var builder: SpellBuilder
var ai := AIService.new()
var save_path := "user://save.json"
## Pedido assíncrono de IA para a cena resolver: {npc, text}
var ai_request: Dictionary = {}
var _messages: PackedStringArray = []

const HELP_CREATE := """CRIAÇÃO DE PERSONAGEM
  nome <texto> | idade <18-90> | ver | aleatorio
  slots | opcoes <slot> | parte <slot> <id|nenhum>
  cor <skin|hair|eyes> <cor> | medida <height|build> <valor>
  mutacoes | mutacao <id>   (liga/desliga)
  confirmar | carregar"""

const HELP_GAME := """MUNDO    olhar | npcs | ver <npc> | ir <npc|base> | esperar <horas> | status | corpo
SOCIAL   conversar <npc> | falar <npc> <texto> | presentear <npc> <item#>
         recrutar <npc> | namorar <npc> | filho <npc> | moradores
ITENS    inv | usar <item#> | mods | modificar <item#> <mod>
MAGIA    efeitos | magia nova <nome> | magia add <efeito> <mag> [dur] [area] [self|touch|target]
         magia salvar | magias | lancar <magia#> [npc]
BASE     predios | base | construir <id> <x> <y> [girar] | demolir <x> <y>
SISTEMA  salvar | carregar | ia <off|player2|local|http> [url] [modelo] | ajuda"""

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
	elif creating:
		out = _create(cmd, args)
	else:
		out = _play(cmd, args)
	if not _messages.is_empty():
		out = "\n".join(_messages) + ("\n" + out if out else "")
		_messages.clear()
	return out

func _load() -> String:
	var w := SaveSystem.load_world(db, save_path)
	if w == null:
		return "Nenhum save válido."
	_attach(w)
	creating = false
	builder = null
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
		"opcoes": return ", ".join(editor.options(StringName(first))) + (", nenhum" if editor.is_optional(StringName(first)) else "")
		"parte": return _ok(editor.set_part(StringName(first), StringName(_arg(args, 1))), "Feito.")
		"cor": return _ok(editor.set_color(first, _arg(args, 1)), "Feito.")
		"medida": return _ok(editor.set_value(first, _arg(args, 1).to_float()), "Feito.")
		"mutacoes": return _list(&"MutationDef", func(m: MutationDef) -> bool: return m.selectable_at_creation)
		"mutacao": return _ok(editor.toggle_mutation(StringName(first)), "Feito.")
		"confirmar":
			editor.commit()
			world.start()
			creating = false
			return "Você chega à sua base vazia.\n" + HELP_GAME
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

func _play(cmd: String, args: PackedStringArray) -> String:
	var first := _arg(args, 0)
	var p := world.player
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
				var npc: Variant = _npc(args[1])
				if npc is String:
					return npc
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
		"salvar": return "Salvo." if SaveSystem.save(world, save_path) == OK else "Falha ao salvar."
		"ia": return ai.configure(first, _arg(args, 1), _arg(args, 2))
	return "Comando desconhecido. Digite 'ajuda'."

func _spell(args: PackedStringArray) -> String:
	match _arg(args, 0):
		"nova":
			args.remove_at(0)
			builder = SpellBuilder.new(db)
			builder.spell_name = " ".join(args).replace("[", "(")
			return "Criando '%s'. Use: magia add ..." % builder.spell_name
		"add":
			if builder == null:
				return "Comece com: magia nova <nome>"
			var error := builder.add(StringName(_arg(args, 1)), _arg(args, 2).to_int(), _arg(args, 3, "1").to_int(),
				_arg(args, 4, "0").to_int(), _arg(args, 5, "target"))
			return _ok(error, "Custo atual: %d mana." % SpellBuilder.cost_of({"components": builder.components}, db))
		"salvar":
			var spell := builder.build() if builder else {}
			if spell.is_empty():
				return "A magia precisa de nome e ao menos um efeito."
			world.player.spells.append(spell)
			builder = null
			return "Magia '%s' aprendida." % spell.name
	return "Uso: magia nova|add|salvar"
