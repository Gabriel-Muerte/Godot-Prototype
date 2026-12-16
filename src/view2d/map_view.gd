extends Node2D
## Protótipo 2D (rode com F6): mesma simulação, outra apresentação.
var world: World
var renderer := NpcRenderer.new()

func _ready() -> void:
	world = World.new(ContentDB.create_default(), randi())
	world.start(500)
	renderer.world = world
	add_child(renderer)

func _process(delta: float) -> void:
	var move := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	world.player_pos += move * 30.0 * delta
	world.advance(delta * 0.5)  # 1 s real = 30 min de jogo
	queue_redraw()

func _draw() -> void:
	draw_circle(world.player_pos * renderer.scale_px, 6.0, Color.RED)
	draw_arc(World.BASE_POS * renderer.scale_px, 20.0, 0.0, TAU, 32, Color.GOLD, 2.0)
