class_name PaperDoll extends Node2D
## Monta um personagem por camadas.
## 1) Tenta PNG em res://art/<camada>.png
## 2) Se não existir, desenha um fallback colorido (quads + detalhes de mutação).

func show_actor(actor: Actor, db: ContentDB) -> void:
	for child in get_children():
		child.queue_free()

	var layers := actor.body.visual_layers(db)
	for item: ItemInstance in actor.equipped.values():
		for layer in item.visual_layers(db):
			layers.append({"layer": layer, "z": 10, "tint": ""})

	var has_any_png := false
	for info: Dictionary in layers:
		var path := "res://art/%s.png" % info.layer
		if ResourceLoader.exists(path):
			has_any_png = true
			var sprite := Sprite2D.new()
			sprite.texture = load(path)
			sprite.z_index = info.z
			sprite.modulate = NpcRenderer.TINTS.get(info.tint, Color.WHITE)
			add_child(sprite)

	if not has_any_png:
		_draw_fallback(actor, db)


func _draw_fallback(actor: Actor, db: ContentDB) -> void:
	var skin_key: String = actor.body.colors.get("skin", "clara")
	var skin: Color = NpcRenderer.TINTS.get(skin_key, Color(0.9, 0.75, 0.6))
	var tags := actor.body.tags(db)

	# Corpo
	add_child(_quad(Vector2(0, 6), Vector2(16, 22), skin, 0))

	# Cabeça
	add_child(_quad(Vector2(0, -10), Vector2(13, 13), skin, 1))

	# Olhos
	var eye := Color(0.15, 0.12, 0.1)
	var eye_id := String(actor.body.effective_part(&"olhos", db))
	if eye_id.contains("luminosos"):
		eye = Color(0.4, 0.8, 1.0)
	elif eye_id.contains("fenda"):
		eye = Color(0.9, 0.7, 0.1)
	add_child(_quad(Vector2(-3.5, -11), Vector2(3, 2.5), eye, 2))
	add_child(_quad(Vector2(3.5, -11), Vector2(3, 2.5), eye, 2))

	# Cabelo
	var hair_key: String = actor.body.colors.get("hair", "castanho")
	var hair_col := Color(0.35, 0.2, 0.1)
	match hair_key:
		"preto": hair_col = Color(0.1, 0.1, 0.1)
		"loiro": hair_col = Color(0.9, 0.78, 0.3)
		"ruivo": hair_col = Color(0.75, 0.3, 0.1)
		"branco": hair_col = Color(0.9, 0.9, 0.9)
		"azul": hair_col = Color(0.3, 0.5, 0.85)
		"verde": hair_col = Color(0.25, 0.6, 0.35)
		"roxo": hair_col = Color(0.55, 0.3, 0.8)
	var hair_id := String(actor.body.effective_part(&"cabelo", db))
	if hair_id.contains("moicano"):
		add_child(_quad(Vector2(0, -18), Vector2(5, 8), hair_col, 3))
	elif hair_id.contains("raspado"):
		add_child(_quad(Vector2(0, -15), Vector2(12, 3), hair_col.darkened(0.3), 3))
	else:
		add_child(_quad(Vector2(0, -16), Vector2(15, 6), hair_col, 3))
		if hair_id.contains("longo") or hair_id.contains("tranca"):
			add_child(_quad(Vector2(-8, -4), Vector2(4, 14), hair_col, 3))
			add_child(_quad(Vector2(8, -4), Vector2(4, 14), hair_col, 3))

	# Asas
	if actor.body.effective_part(&"asas", db) != &"" or tags.has(&"alado"):
		var wing := Color(0.7, 0.55, 0.95, 0.85)
		add_child(_quad(Vector2(-16, 2), Vector2(12, 18), wing, -1))
		add_child(_quad(Vector2(16, 2), Vector2(12, 18), wing, -1))

	# Chifres
	if actor.body.effective_part(&"chifres", db) != &"" or tags.has(&"chifrudo"):
		var horn := Color(0.85, 0.78, 0.6)
		add_child(_quad(Vector2(-5, -21), Vector2(3.5, 7), horn, 4))
		add_child(_quad(Vector2(5, -21), Vector2(3.5, 7), horn, 4))

	# Escamas
	if tags.has(&"escamoso"):
		add_child(_quad(Vector2(0, 8), Vector2(14, 10), skin.darkened(0.25), 1))

	# Cauda
	if actor.body.effective_part(&"cauda", db) != &"":
		var tail_col := hair_col if tags.has(&"felino") else skin.darkened(0.1)
		add_child(_quad(Vector2(10, 18), Vector2(4, 10), tail_col, -1))

	# Nome
	var label := Label.new()
	label.text = actor.name
	label.position = Vector2(-22, 32)
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.95))
	add_child(label)


func _quad(pos: Vector2, size: Vector2, color: Color, z: int) -> Polygon2D:
	var p := Polygon2D.new()
	var half := size * 0.5
	p.polygon = PackedVector2Array([
		pos + Vector2(-half.x, -half.y),
		pos + Vector2(half.x, -half.y),
		pos + Vector2(half.x, half.y),
		pos + Vector2(-half.x, half.y),
	])
	p.color = color
	p.z_index = z
	return p
