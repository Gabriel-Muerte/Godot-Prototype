extends Control
## Apresentação: histórico à esquerda, menu contextual à direita, menu principal e pausa por cima.
## Os botões apenas executam os mesmos comandos que podem ser digitados.

const ACCENT := Color("#8fb8ff")
const DIM := Color("#a9adb8")
## Navegação de menus não polui o histórico.
const SILENT := ["menu ", "voltar", "magia efeito ", "magia ajustar "]
const CREATE_INTRO := "Antes de começar, crie seu personagem usando o menu à direita.\nDigite 'ajuda' se preferir usar comandos."
const HOW_TO_PLAY := """COMO JOGAR
• Crie seu personagem: corpo e mutações mudam atributos e liberam ou bloqueiam coisas.
• À direita fica sempre um menu com o que você pode fazer agora. Botões apagados dizem o motivo.
• À esquerda fica o histórico do que aconteceu; você também pode digitar comandos ('ajuda').
• Na base: construa, converse, recrute moradores, crie magias e modifique itens.
• Esc abre a pausa: regras do mundo, salvar, carregar, menu principal, pastas e sair."""

var db: ContentDB
var commands: Commands
var _log: RichTextLabel
var _line: LineEdit
var _status: Label
var _needs_row: HBoxContainer
var _need_bars: Dictionary = {}
var _nav: HFlowContainer
var _scroll: ScrollContainer
var _menu_box: VBoxContainer
var _overlay: Control
var _overlay_box: VBoxContainer
var _shown := ""          # "" (jogando), "titulo", "pausa" ou "confirmar"
var _last_menu := ""
var _waiting_ai := false
## Para onde o Esc/Voltar leva dentro das telas de saves
var _overlay_back := Callable()

func _ready() -> void:
	Folders.ensure()
	db = ContentDB.create_default()
	_build_layout()
	_start_session()
	show_title()

func _build_layout() -> void:
	var root := VBoxContainer.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	var top := HBoxContainer.new()
	root.add_child(top)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	top.add_child(_status)
	var pause := _button("Pausa (Esc)", show_pause)
	pause.size_flags_horizontal = Control.SIZE_SHRINK_END
	pause.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(pause)

	_needs_row = HBoxContainer.new()
	root.add_child(_needs_row)
	for need: Array in [["saciedade", "Fome", "#e0a050"], ["hidratacao", "Sede", "#50a8e0"], ["energia", "Energia", "#d8d060"]]:
		_needs_row.add_child(_text(need[1], 13, DIM))
		# O Label quebraria letra a letra dentro da linha
		(_needs_row.get_child(-1) as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
		var bar := ProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.modulate = Color(need[2])
		_needs_row.add_child(bar)
		_need_bars[need[0]] = bar

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	root.add_child(split)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(left)
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_log)
	_line = LineEdit.new()
	_line.placeholder_text = "Digite um comando (ajuda)"
	_line.keep_editing_on_text_submit = true
	_line.text_submitted.connect(_submit)
	left.add_child(_line)

	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 540
	split.add_child(panel)
	var right := VBoxContainer.new()
	panel.add_child(right)
	_nav = HFlowContainer.new()
	right.add_child(_nav)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(_scroll)
	_menu_box = VBoxContainer.new()
	_menu_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_menu_box)

	_overlay = ColorRect.new()
	_overlay.color = Color(0.07, 0.08, 0.11, 0.96)
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_box = VBoxContainer.new()
	_overlay_box.custom_minimum_size.x = 520
	_overlay_box.add_theme_constant_override("separation", 8)
	center.add_child(_overlay_box)

# ------------------------------------------------------------ sessão

func _start_session() -> void:
	commands = Commands.new(db, randi())
	_log.clear()
	_print(CREATE_INTRO)
	_last_menu = ""
	_waiting_ai = false
	_line.editable = true

func new_game() -> void:
	_start_session()
	close_overlay()

func load_game() -> void:
	var saves := SaveSystem.list_saves(commands.save_path.get_base_dir())
	if saves.size() > 1:
		show_saves(show_pause if _shown == "pausa" else show_title)
		return
	_load_slot("")

func _load_slot(slot: String) -> void:
	if _waiting_ai:
		_start_session()  # abandona a resposta de IA pendente
	close_overlay()
	_submit("carregar " + slot if slot != "" else "carregar")

func reload_mods() -> void:
	db = ContentDB.create_default()
	_start_session()
	show_title("Mods recarregados.")

func _quit() -> void:
	get_tree().quit()

# ------------------------------------------------------------ menu principal e pausa

func _open_overlay(kind: String, title: String, text: String, buttons: Array) -> void:
	_shown = kind
	_clear(_overlay_box)
	_overlay_box.add_child(_text(title, 30, ACCENT, true))
	if text:
		_overlay_box.add_child(_text(text, 15, DIM))
	for b: Array in buttons:
		var button := _button(b[0], b[1])
		button.disabled = b.size() > 2 and b[2]
		button.custom_minimum_size.y = 34
		_overlay_box.add_child(button)
	_overlay.show()

func close_overlay() -> void:
	_shown = ""
	_overlay.hide()
	_refresh()

func show_title(message := "") -> void:
	var has_save := commands.has_save()
	_open_overlay("titulo", "Future Game", HOW_TO_PLAY + ("\n\n" + message if message else ""), [
		["Novo jogo", new_game],
		["Carregar jogo salvo" if has_save else "Carregar (nenhum save)", load_game, not has_save],
		["Abrir pasta de saves", _open_folder.bind("saves", show_title)],
		["Abrir pasta de mods", _open_folder.bind("mods", show_title)],
		["Recarregar mods", reload_mods],
		["Abrir pasta de logs", _open_folder.bind("logs", show_title)],
		["Sair do jogo", _quit],
	])

func show_pause(message := "") -> void:
	var no_save := commands.creating
	var has_save := commands.has_save()
	_open_overlay("pausa", "Pausa", message, [
		["Continuar", close_overlay],
		["Regras do mundo…", show_rules],
		["Salvar (%s)" % commands.current_slot() if not no_save else "Salvar (confirme o personagem antes)", _save_from_pause, no_save],
		["Salvar como…", show_save_as, no_save],
		["Carregar", _guard.bind("Carregar descarta o que não foi salvo.", load_game), not has_save],
		["Gerenciar saves (renomear, apagar)", show_saves.bind(show_pause, true), not has_save],
		["Ir para o menu principal", _guard.bind("Você vai sair desta partida.", show_title)],
		["Abrir pasta de mods", _open_folder.bind("mods", show_pause)],
		["Abrir pasta de saves", _open_folder.bind("saves", show_pause)],
		["Sair do jogo", _guard.bind("O jogo será fechado.", _quit)],
	])

## Cada botão executa o mesmo comando que pode ser digitado ('regra ...').
func show_rules() -> void:
	var rules := commands.world.rules
	var buttons: Array = []
	for t: Array in WorldRules.TOGGLES:
		var on: bool = rules.get(t[0])
		buttons.append(["%s %s\n%s" % ["[x]" if on else "[ ]", t[1], t[2]], _apply_rule.bind("regra %s %s" % [t[0], "off" if on else "on"])])
	buttons.append(["Balanceamento (valores)…", show_balance])
	buttons.append(["← Voltar", show_pause])
	_open_overlay("regras", "Regras do mundo", "Valem para esta partida e são salvas junto com ela.", buttons)

## Um campo numérico por valor de WorldRules.VALUES.
func show_balance() -> void:
	_open_overlay("balanco", "Balanceamento", "Digite o valor e aperte Enter, ou use as setas.", [])
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(620, 440)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_overlay_box.add_child(scroll)
	for row: Array in WorldRules.VALUES:
		var line := HBoxContainer.new()
		var label := _text(row[1], 14)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(label)
		var spin := SpinBox.new()
		spin.name = row[0]
		spin.min_value = row[3]
		spin.max_value = row[4]
		spin.step = row[5]
		spin.value = commands.world.rules.get(row[0])
		spin.value_changed.connect(func(v: float) -> void:
			_print(commands.execute("regra %s %s" % [row[0], String.num(v)]))
			_refresh())
		line.add_child(spin)
		list.add_child(line)
	for b: Array in [["Restaurar padrões", func() -> void:
			_apply_rule("regra padrao")
			show_balance()], ["← Voltar", show_rules]]:
		_overlay_box.add_child(_button(b[0], b[1]))

func _apply_rule(line: String) -> void:
	_print(commands.execute(line))
	_refresh()
	show_rules()

func _save_from_pause() -> void:
	var out := commands.save_game()
	_print(out)
	show_pause(out)

## Pede confirmação só quando há algo a perder.
func _guard(warning: String, action: Callable) -> void:
	if not commands.has_unsaved_changes():
		action.call()
		return
	_open_overlay("confirmar", "Há progresso não salvo", warning, [
		["Voltar", show_pause],
		["Continuar sem salvar", action],
	])

func _open_folder(key: String, then: Callable) -> void:
	then.call(Folders.open(key))

## Lista os saves: clicar carrega (ou, no modo gerenciar, abre as opções do save).
func show_saves(back: Callable, manage := false) -> void:
	_overlay_back = back
	var saves := SaveSystem.list_saves(commands.save_path.get_base_dir())
	var buttons: Array = []
	for sv: Dictionary in saves:
		var label := "%s  ·  %s, dia %d%s" % [sv.slot, sv.player, sv.day, "  (atual)" if sv.path == commands.save_path else ""]
		if manage:
			buttons.append([label, show_save_options.bind(sv, back)])
		else:
			buttons.append([label, _guard.bind("Carregar descarta o que não foi salvo.", _load_slot.bind(sv.slot)) if _shown == "pausa" else _load_slot.bind(sv.slot)])
	if not manage:
		buttons.append(["Gerenciar saves (renomear, apagar)", show_saves.bind(back, true)])
	buttons.append(["← Voltar", back])
	_open_overlay("saves", "Gerenciar saves" if manage else "Carregar jogo", "Escolha um save." if saves else "Nenhum save.", buttons)

func show_save_options(sv: Dictionary, back: Callable) -> void:
	_open_overlay("saves", sv.slot, "%s, dia %d" % [sv.player, sv.day], [
		["Renomear", _ask_text.bind("Renomear save", "Novo nome para '%s':" % sv.slot, sv.slot, func(name: String) -> void:
			var out := commands.execute("renomear %s %s" % [sv.slot, name])
			_print(out)
			show_saves(back, true), show_saves.bind(back, true))],
		["Apagar", _open_overlay.bind("saves", "Apagar '%s'?" % sv.slot, "Isso não pode ser desfeito.", [
			["Apagar mesmo", func() -> void:
				_print(commands.execute("apagar %s" % sv.slot))
				show_saves(back, true)],
			["Voltar", show_save_options.bind(sv, back)]])],
		["← Voltar", show_saves.bind(back, true)],
	])

func show_save_as() -> void:
	_ask_text("Salvar como…", "Dê um nome ao save. Um nome já usado por outro save pede confirmação.", "", func(name: String) -> void:
		var out := commands.save_game(name)
		_print(out)
		if out.begins_with("Já existe"):
			_open_overlay("confirmar", "Sobrescrever '%s'?" % name, out, [
				["Sobrescrever", func() -> void:
					var again := commands.save_game(name, true)
					_print(again)
					show_pause(again)],
				["Voltar", show_pause]])
		else:
			show_pause(out), show_pause)

## Tela com um campo de texto. `on_ok` recebe o texto digitado.
func _ask_text(title: String, text: String, initial: String, on_ok: Callable, on_cancel: Callable) -> void:
	_overlay_back = on_cancel
	_open_overlay("texto", title, text, [])
	var field := LineEdit.new()
	field.text = initial
	field.select_all_on_focus = true
	field.text_submitted.connect(func(value: String) -> void:
		if value.strip_edges() != "":
			on_ok.call(value.strip_edges()), CONNECT_DEFERRED)
	_overlay_box.add_child(field)
	var row := HBoxContainer.new()
	_overlay_box.add_child(row)
	var ok := _button("OK", func() -> void:
		if field.text.strip_edges() != "":
			on_ok.call(field.text.strip_edges()))
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(ok)
	var cancel := _button("Cancelar", on_cancel)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cancel)
	if field.is_inside_tree():
		field.grab_focus()

## `_input` (e não `_unhandled_input`) para o Esc funcionar com o cursor num campo de texto.
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_escape()

func _escape() -> void:
	match _shown:
		"": show_pause()
		"pausa": close_overlay()
		"confirmar", "regras": show_pause()
		"balanco": show_rules()
		"saves", "texto":
			if _overlay_back.is_valid():
				_overlay_back.call()
			else:
				show_pause()

func _notification(what: int) -> void:
	# Fechar a janela passa pela mesma confirmação
	if what == NOTIFICATION_WM_CLOSE_REQUEST and commands:
		if _shown == "titulo":
			_quit()  # não há partida em andamento
		else:
			_guard("O jogo será fechado.", _quit)

func _enter_tree() -> void:
	get_tree().auto_accept_quit = false

# ------------------------------------------------------------ comandos

func _print(text: String) -> void:
	# `[` vem de listas de estatísticas; escapamos para não virar BBCode
	_log.append_text(text.replace("[", "[lb]") + "\n")

func _submit(line: String) -> void:
	if _waiting_ai:
		return
	_line.clear()
	var silent := SILENT.any(func(prefix: String) -> bool: return line.begins_with(prefix))
	if not silent:
		_log.append_text("[color=#8fb8ff]> %s[/color]\n" % line.replace("[", "[lb]"))
	var out := commands.execute(line)
	if out:
		_print(out)
	var request := commands.ui_request
	commands.ui_request = ""
	if request == "pausa":
		show_pause()
	elif request.begins_with("pasta:"):
		_print(Folders.open(request.get_slice(":", 1)))
	_refresh()
	if not commands.ai_request.is_empty():
		_talk_with_ai()

func _talk_with_ai() -> void:
	var session := commands
	var request := session.ai_request
	session.ai_request = {}
	_waiting_ai = true
	_line.editable = false
	_refresh()
	var npc: Actor = request.npc
	var said := await session.ai.reply(self, session.world, npc, request.text)
	if session != commands:
		return  # o jogador começou outra partida enquanto esperava
	npc.relationship.set_flag(&"conheceu")
	_log.append_text("%s: \"%s\"\n" % [npc.name, said])  # já escapado pelo AIService
	_waiting_ai = false
	_line.editable = true
	_refresh()

# ------------------------------------------------------------ desenho do menu

func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Adiado: a ação pode reconstruir o menu que contém o próprio botão
	b.pressed.connect(action, CONNECT_DEFERRED)
	return b

func _text(text: String, size := 14, color := Color.WHITE, centered := false) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _ascii_text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.clip_text = true
	label.add_theme_font_size_override("font_size", 12)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Consolas", "Courier New", "monospace"])
	label.add_theme_font_override("font", font)
	return label

func _option(option: Dictionary) -> Button:
	var b := _button(option.label, _submit.bind(option.cmd))
	b.disabled = option.reason != "" or _waiting_ai
	b.tooltip_text = option.reason if option.reason else option.hint
	if option.get("selected", false):
		b.add_theme_color_override("font_color", ACCENT)
		b.add_theme_color_override("font_disabled_color", ACCENT.darkened(0.2))
	return b

func _refresh() -> void:
	_status.text = Menus.status_line(commands)
	_needs_row.visible = commands.world.rules.survival and not commands.creating
	for key: String in _need_bars:
		_need_bars[key].value = commands.world.needs[key]
	var menu := Menus.build(commands)
	var key: String = menu.title
	var scroll := _scroll.scroll_vertical if key == _last_menu else 0
	_last_menu = key
	_clear(_nav)
	_clear(_menu_box)
	_nav.visible = not menu.nav.is_empty()
	for option: Dictionary in menu.nav:
		var b := _option(option)
		b.size_flags_horizontal = Control.SIZE_FILL
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		_nav.add_child(b)
	_menu_box.add_child(_text(menu.title, 22, ACCENT))
	if menu.has("ascii_art"):
		_menu_box.add_child(_ascii_text(menu.ascii_art))
	_menu_box.add_child(_text(menu.intro, 14))
	if menu.has("input"):
		var field := LineEdit.new()
		field.placeholder_text = menu.input.placeholder
		field.editable = not _waiting_ai
		var prefix: String = menu.input.prefix
		field.text_submitted.connect(func(value: String) -> void:
			if value.strip_edges() != "":
				_submit(prefix + value), CONNECT_DEFERRED)
		_menu_box.add_child(field)
	if menu.has("grid"):
		_add_grid(menu.grid)
	for s: Dictionary in menu.sections:
		_menu_box.add_child(HSeparator.new())
		if s.title:
			_menu_box.add_child(_text(s.title, 17, ACCENT))
		if s.note:
			_menu_box.add_child(_text(s.note, 13, DIM))
		# Botões curtos sem explicação ficam lado a lado
		var compact: bool = s.options.size() > 2 and s.options.all(func(o: Dictionary) -> bool: return o.hint == "")
		var holder: Container = HFlowContainer.new() if compact else VBoxContainer.new()
		_menu_box.add_child(holder)
		for option: Dictionary in s.options:
			var b := _option(option)
			if compact:
				b.autowrap_mode = TextServer.AUTOWRAP_OFF
				b.size_flags_horizontal = Control.SIZE_FILL
			holder.add_child(b)
			var note: String = option.hint
			if option.reason:
				note = ("Indisponível: " + option.reason) + ("\n" + note if note else "")
			if note and not compact:
				holder.add_child(_text(note, 12, DIM))
	_scroll.set_deferred("scroll_vertical", scroll)

func _add_grid(grid: Dictionary) -> void:
	var g := GridContainer.new()
	g.columns = grid.columns
	_menu_box.add_child(g)
	for cell: Dictionary in grid.cells:
		var b := _option(cell)
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.custom_minimum_size = Vector2(36, 32)
		g.add_child(b)
