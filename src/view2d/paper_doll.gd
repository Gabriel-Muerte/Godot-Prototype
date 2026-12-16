class_name PaperDoll extends Node2D
## Monta um personagem por camadas. Coloque res://art/<camada>.png para substituir o nada.
func show_actor(actor: Actor, db: ContentDB) -> void:
	for child in get_children():
		child.queue_free()
	var layers := actor.body.visual_layers(db)
	for item: ItemInstance in actor.equipped.values():
		for layer in item.visual_layers(db):
			layers.append({"layer": layer, "z": 10, "tint": ""})
	for info: Dictionary in layers:
		var path := "res://art/%s.png" % info.layer
		if ResourceLoader.exists(path):
			var sprite := Sprite2D.new()
			sprite.texture = load(path)
			sprite.z_index = info.z
			sprite.modulate = NpcRenderer.TINTS.get(info.tint, Color.WHITE)
			add_child(sprite)
