extends Node
## Godot --path game --fixed-fps 60 res://tests/menu_perf.tscn
## Одинаковый шаг симуляции, реальное время на кадр без ограничения FPS.

func _ready() -> void:
	seed(17)
	Engine.max_fps = 0
	for scenario in ["heads_3","shotgun","heads_2"]:
		var menu := preload("res://scenes/menu.tscn").instantiate()
		add_child(menu)
		var poster = menu.action
		for i in 20:
			await get_tree().process_frame
		var start := Time.get_ticks_usec()
		for frame in 390:
			if frame == 30:
				var targets := [Vector2(1100,377),Vector2(1295,364),Vector2(1458,415)]
				for i in (2 if scenario == "heads_2" else 3):
					poster.click(Vector2(770,467) if scenario == "shotgun" else targets[i])
			await get_tree().process_frame
			if frame%30==29:
				var now := Time.get_ticks_usec()
				print(scenario," frame=",frame+1," ms=",snappedf((now-start)/30000.0,0.1),
					" draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
					" drops=",poster.drops.size()," active=",poster.moving)
				start=now
		menu.free()
	await preload("res://tests/test_exit.gd").quit(get_tree(),0,null)
