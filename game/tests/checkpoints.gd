extends SceneTree
## Run with --script res://tests/checkpoints.gd -- --mission=4 --fight (or 3, 5, scooter, wreck).
var game
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func settle():
	for i in 20:
		await process_frame
	game.player.invulnerable_until = INF   # the grannies must not kill him before the test does
	for i in 900:
		if game.map.is_nav_ready:
			return
		await physics_frame

func retry(label: String):
	var snapshot: Dictionary = game.respawn.duplicate()
	if snapshot.is_empty():
		check(false, "missing checkpoint")
		return
	var pos := Vector3(snapshot.x, snapshot.y, snapshot.z)
	var deaths: int = game.deaths
	game.player.fail("checkpoint test")
	game.restart()
	await scene_changed
	await settle()
	check(game.deaths == deaths + 1 and game.director.wp_index == snapshot.wp, label + " stage and death count")
	check(game.player.global_position.distance_to(pos) < 2.0, label + " location")
	check((game.player.vehicle != null) == snapshot.get("riding", false), label + " vehicle")

## The rage tasks end at the wreck, 145 m from their route point: he comes back there, not to the duel's square.
func after_wreck():
	game = root.get_node("Game")
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await settle()
	load("res://scripts/story_start.gd").rage(game.director)
	await physics_frame
	var wreck: Vector3 = game.player.global_position
	game.director.finish_mission()
	check(game.respawn.wp == 7 and not game.respawn.reached, "the way to the store begins")
	await retry("after the tasks")
	check(game.player.global_position.distance_to(wreck) < 5.0, "back at the wreck")
	print("CHECKPOINT FAILURES ", failures)
	await load("res://tests/test_exit.gd").quit(self, failures, game.player)

func run():
	var launch := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mission="):
			launch = arg.trim_prefix("--mission=")
	if launch == "wreck":
		await after_wreck()
		return
	var stages := {"1": 0, "2": 1, "3": 2, "4": 3, "5": 4, "scooter": 5, "6": 6, "7": 6, "yarche": 7}
	if not stages.has(launch):
		printerr("Specify a route mission")
		quit(2)
		return
	game = root.get_node("Game")
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await settle()
	var d = game.director
	var idx: int = d.wp_index
	check(idx == stages[launch], "selected mission loaded")
	check(not game.respawn.is_empty(), "direct launch creates a checkpoint")
	if OS.get_cmdline_user_args().has("--mission=scooter"):
		check(game.player.vehicle != null and idx == 5, "scooter start")
		await retry("scooter at bar")
		d = game.director
		game.player.global_position = MapBuilder.v3(d.map.waypoints[idx].pos) + Vector3.UP * 0.1
		d._route_logic()
		check(d.wp_index == 6 and game.respawn.get("riding", false), "Ilyich reached on scooter")
		await retry("after Ilyich")
	elif idx == 0:
		var center := MapBuilder.v3(d.map.waypoints[0].pos)
		game.player.global_position = center + Vector3.UP * 0.1
		d._route_logic()
		check(d.arena_active and game.respawn.reached, "first fight reached")
		game.player.global_position = center + Vector3.RIGHT * 80.0
		for enemy in d._living.duplicate():
			enemy.take_hit("Head", 1000.0, Vector3.FORWARD, enemy.global_position + Vector3.UP)
		d.arena_budget = 0
		d._route_logic()
		check(d.wp_index == 1, "first fight completed")
		await retry("distant last kill")
		check(game.player.global_position.distance_to(center) < 20.0, "near cleared point")
	elif idx in [2, 3, 4]:
		if OS.get_cmdline_user_args().has("--fight"):
			check(d.arena_active or (idx == 4 and d.mission.state > 0), "fight shortcut active")
		await retry("first retry")
		d = game.director
		check(not d.arena_active and not game.player.mount and game.player.global_position.y > -0.5, "shortcut not replayed")
		if idx in [2, 3]:
			# Isolate checkpoint transitions from combat. Finish at the actual turn-in.
			var end: Vector3 = d.mission.center if idx == 2 else d.mission.ildar_pos
			var approach: Vector3 = Vector3.RIGHT if idx == 2 else d.mission._front
			game.player.global_position = end + approach * 2.0 + Vector3.UP * 0.1
			d.finish_mission()
			check(game.respawn.wp == idx + 1 and not game.respawn.reached, "next objective, previous location")
			game.player.global_position += Vector3.RIGHT * 45.0
			await retry("on the road")
			d = game.director
			var target: Vector3 = d.mission.ildar_pos if idx == 2 else d.mission._kit.door_out
			game.player.global_position = target + Vector3.UP * 0.1 + (d.mission._front * 5.0 if idx == 2 else d.mission._kit.out * 5.0)
			d.mission.tick(0.0)
			check(game.respawn.reached, "arrival replaces completion")
			await retry("after arrival")
			check(game.player.global_position.distance_to(target) < 9.0, "near new mission")
	else:
		await retry("direct start")
	print("CHECKPOINT FAILURES ", failures)
	await load("res://tests/test_exit.gd").quit(self, failures, game.player)
