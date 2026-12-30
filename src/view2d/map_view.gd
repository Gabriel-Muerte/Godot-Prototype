extends Node2D
## Protótipo 2D (rode com F6): mesma simulação, outra apresentação.
var world: World
var renderer := NpcRenderer.new()
var player_doll: PaperDoll
var map_label: Label
var last_map_text := ""

func _ready() -> void:
	world = World.new(ContentDB.create_default(), randi())
	world.start(500)
	renderer.world = world
	add_child(renderer)
	player_doll = PaperDoll.new()
	player_doll.show_actor(world.player, world.db)
	add_child(player_doll)
	_add_map_overlay()
	_update_map_overlay()

func _add_map_overlay() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(12, 12)
	panel.custom_minimum_size = Vector2(270, 0)
	layer.add_child(panel)
	map_label = Label.new()
	map_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	map_label.clip_text = true
	map_label.add_theme_font_size_override("font_size", 10)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Consolas", "Courier New", "monospace"])
	map_label.add_theme_font_override("font", font)
	panel.add_child(map_label)

func _process(delta: float) -> void:
	var move := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	world.player_pos += move * 30.0 * delta
	world.sync_current_location()
	player_doll.position = world.player_pos * renderer.scale_px
	world.advance(delta * 0.5)  # 1 s real = 30 min de jogo
	_update_map_overlay()
	queue_redraw()

func _update_map_overlay() -> void:
	var map_text := AsciiArt.world_map_connected(world, 17)
	if map_text == last_map_text:
		return
	last_map_text = map_text
	map_label.text = map_text
	map_label.tooltip_text = map_text

func _draw() -> void:
	draw_circle(world.player_pos * renderer.scale_px, 6.0, Color.RED)
	draw_arc(World.BASE_POS * renderer.scale_px, 20.0, 0.0, TAU, 32, Color.GOLD, 2.0)
