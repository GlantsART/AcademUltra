extends SceneTree
## Run with --script res://tests/loading.gd. Exercises the actual menu and retry paths.

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var game = root.get_node("Game")
	var audio = root.get_node("Audio")
	var ring = audio.get_stream("phone_ring")
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	current_scene._start(false)
	await scene_changed
	assert(current_scene.scene_file_path.ends_with("difficulty.tscn") and game.loading == null)
	current_scene._choose(1)
	while not game.loading:
		await process_frame
	for attempt in 2:
		var last := -1
		var seen := 0
		while game.loading:
			assert(paused)
			var progress := int(game.loading.percent.text.trim_suffix("%"))
			assert(progress >= last and progress <= 100)
			if progress != last:
				seen += 1
				last = progress
			for p in audio._pool2d:
				assert(not p.playing or p.stream != ring)
			await process_frame
		assert(last == 100 and seen > 5 and not paused)
		for frame in 4:
			await process_frame
		assert(audio._pool2d.any(func(p): return p.playing and p.stream == ring))
		print("PASS loading and phone, attempt ", attempt, ", updates ", seen)
		if attempt == 0:
			game.player.fail("loading test")
			game.restart()
			await process_frame
	await load("res://tests/test_exit.gd").quit(self, 0, game.player)
