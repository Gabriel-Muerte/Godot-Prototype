extends Control

var commands: Commands
var _log: RichTextLabel
var _input: LineEdit

func _ready() -> void:
	var box := VBoxContainer.new()
	add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_log)
	_input = LineEdit.new()
	_input.placeholder_text = "Digite um comando (ajuda)"
	_input.keep_editing_on_text_submit = true
	_input.text_submitted.connect(_submit)
	box.add_child(_input)
	commands = Commands.new(ContentDB.create_default(), randi())
	_print(Commands.HELP_CREATE)
	_input.grab_focus()

func _print(text: String) -> void:
	# `[` vem de listas de estatísticas; escapamos para não virar BBCode
	_log.append_text(text.replace("[", "[lb]") + "\n")

func _submit(line: String) -> void:
	_input.clear()
	_log.append_text("[color=#8fb8ff]> %s[/color]\n" % line.replace("[", "[lb]"))
	var out := commands.execute(line)
	if out:
		_print(out)
	if not commands.ai_request.is_empty():
		var request := commands.ai_request
		commands.ai_request = {}
		_input.editable = false
		var npc: Actor = request.npc
		var world := commands.world
		var said := await commands.ai.reply(self, world, npc, request.text)
		npc.relationship.set_flag(&"conheceu")
		_log.append_text("%s: \"%s\"\n" % [npc.name, said])  # já escapado pelo AIService
		_input.editable = true
		_input.grab_focus()
