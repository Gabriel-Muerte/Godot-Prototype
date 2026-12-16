class_name NpcRenderer extends MultiMeshInstance2D
## Desenha todos os NPCs em uma única chamada, lendo os arrays da Population.
const TINTS := {"clara": Color(0.96, 0.82, 0.71), "bronzeada": Color(0.83, 0.6, 0.4), "morena": Color(0.62, 0.42, 0.28),
	"negra": Color(0.36, 0.24, 0.18), "oliva": Color(0.68, 0.62, 0.42), "azulada": Color(0.5, 0.62, 0.85)}
var world: World
var scale_px := 5.0

func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(6, 6)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_colors = true
	multimesh.mesh = quad

func _process(_delta: float) -> void:
	if world == null:
		return
	var population := world.population
	var count := population.actors.size()
	if multimesh.instance_count != count:
		multimesh.instance_count = count
	for i in count:
		var actor := population.actors[i]
		var size := 1.0 if actor.is_adult() else 0.6
		multimesh.set_instance_transform_2d(i, Transform2D(0.0, Vector2(size, size), 0.0, population.positions[i] * scale_px))
		var tint: Color = TINTS.get(actor.body.colors.get("skin", ""), Color.WHITE)
		multimesh.set_instance_color(i, Color.GOLD if actor.resident else tint)
