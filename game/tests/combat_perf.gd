extends SceneTree
## Run with --script res://tests/combat_perf.gd -- --mission=4 --fight
## Or -- --skipintro --grannies=16 for a street fight. No progression is saved.
var game
var frames: Array[int] = []
var ticks: Array[int] = []
var physics_start := 0
var last := 0
var elapsed := 0.0
var raid := false
var ready_time := -1.0

func _initialize() -> void:
	game = root.get_node("Game")
	raid = "--mission=4" in OS.get_cmdline_user_args()
	if not (raid and "--fight" in OS.get_cmdline_user_args()) and not "--skipintro" in OS.get_cmdline_user_args():
		printerr("Specify -- --mission=4 --fight or -- --skipintro --grannies=16")
		quit(1)
		return
	change_scene_to_file("res://scenes/main.tscn")
	physics_frame.connect(_start_tick)
	process_frame.connect(_end_tick)

func _start_tick() -> void:
	_end_tick()
	physics_start = Time.get_ticks_usec()

func _end_tick() -> void:
	if physics_start and ready_time >= 0.0:
		ticks.append(Time.get_ticks_usec() - physics_start)
	physics_start = 0

func _stats(samples: Array[int]) -> String:
	if samples.is_empty():
		return "n/a"
	samples.sort()
	return "%.2f/%.2f/%.2f" % [float(samples.reduce(func(a, b): return a + b)) / samples.size() / 1000.0,
		samples[int(samples.size() * 0.95)] / 1000.0, samples[int(samples.size() * 0.99)] / 1000.0]

func _process(delta: float) -> bool:
	if not is_instance_valid(game.director):
		return false
	if elapsed == 0.0:
		seed(734)
	var d = game.director
	var p = game.player
	p.invulnerable_until = 1.0e9
	elapsed += delta
	if raid and elapsed > 6 and d.mission and d.arena_active:
		Input.action_press("fire")
		var best := INF
		var target = null
		for a in d.grannies:
			if is_instance_valid(a) and a.is_alive():
				var dist: float = a.global_position.distance_to(p.global_position)
				if dist < best and dist > 4:
					best = dist
					target = a
		if target:
			d.mission.minigun.aim_at(target.global_position + Vector3.UP * 1.3)
	if ready_time < 0:
		if game.map.is_nav_ready and elapsed >= 1:
			ready_time = elapsed
		elif elapsed > 90:
			printerr("Navigation timeout")
			quit(2)
		return false
	var now := Time.get_ticks_usec()
	if last:
		frames.append(now - last)
	last = now
	if elapsed >= ready_time + 5:
		print("BENCH t=%.1f living=%d total=%d kills=%d draws=%d ms(avg/p95/p99) frame=%s physics=%s" %
			[elapsed, d.alive_count(), d.grannies.size(), game.kills, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			_stats(frames), _stats(ticks)])
		frames.clear()
		ticks.clear()
		last = 0
		ready_time = elapsed
		return elapsed >= (35 if raid else 15)
	return false
