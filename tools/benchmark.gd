extends SceneTree
## godot --headless -s res://tools/benchmark.gd
func _init() -> void:
	var db := ContentDB.create_default()
	for count: int in [100, 500, 2000]:
		var w := World.new(db, 1)
		w.start(count)
		var steps := 400
		var start := Time.get_ticks_usec()
		for i in steps:
			w.population.step(0.25, w.player_pos, {}, w.rng, w.effects)
		print("%5d NPCs: %.3f ms por passo de simulação" % [count, (Time.get_ticks_usec() - start) / 1000.0 / steps])
	quit()
