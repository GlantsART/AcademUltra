extends Node
## The ambush at the altar (mission 3) runs in through the passages of the courtyard, never out of thin air.
##   godot --headless --fixed-fps 60 --path game res://tests/altar_passages.tscn
const TestExit := preload("res://tests/test_exit.gd")
const DevMode := preload("res://scripts/dev_mode.gd")

var errors := 0
var d: Director
var p: Player
var m: MissionAltar


func _ready() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
	print("PASS " if ok else "FAIL ", message)


func phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func put(at: Vector3, yaw := 0.0) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.set_look(yaw, 0.0)


func clear() -> void:
	for g in d._living.duplicate():
		g.queue_free()
	await phys(2)


func run() -> void:
	seed(21)
	Game.dev = DevMode.new()
	Game.dev.god = true
	Game.dev.random_spawns = false
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	while Game.director == null or not Game.map.is_nav_ready:
		await get_tree().process_frame
		OS.delay_msec(2)
	d = Game.director
	p = Game.player
	d.skip_intro(2)
	await phys(3)
	m = d.mission as MissionAltar
	m._guards_done = true
	p.set_physics_process(false)
	put(m.center + Vector3(2.5, 0.1, 0))
	await clear()
	m._start_ambush()
	d.arena_hold = INF   # the packs are placed by hand here
	await clear()

	var used := {}
	var placed := 0
	var seen := 0
	var near := 0
	var behind := 0
	var twice := 0
	var last := -1
	for i in 48:
		put(m.center + Vector3(9.0, 0.1, 0).rotated(Vector3.UP, i * 1.3), TAU * i / 48.0)
		if m._spawn_one(float(i)):
			placed += 1
			var g: Granny = d._living[-1]
			seen += int(d._visible_from_player(g.global_position))
			near += int(Director._flat_dist(g.global_position, m.center) < MissionAltar.OUTSIDE_R)
			behind += int((p.forward() * Vector3(1, 0, 1)).normalized().dot(m.mouth_dir(m.passage)) < MissionAltar.FRONT_COS)
			twice += int(m.passage == last)
			last = m.passage
			used[m.passage] = true
			g.queue_free()
		await phys(1)
	check(placed == 48 and used.size() == 4, "every pack is placed, all four passages are used: %d, %d" % [placed, used.size()])
	check(seen == 0 and near == 0, "none appears in his sight or in the yard: %d, %d" % [seen, near])
	check(behind == 0, "none comes from behind his back: %d" % behind)
	check(twice < 12, "seldom the same passage twice in a row: %d" % twice)
	await clear()

	# from every corner she runs in through that passage
	put(m.center + Vector3(2.5, 0.1, 0))
	for i in MissionAltar.PASSAGES.size():
		for corner: Vector2 in MissionAltar.PASSAGES[i][1]:
			m._pack_base = -1.0
			m._pack_from = [corner]
			var ok := m._spawn_one(-1.0)
			var g: Granny = d._living[-1] if ok else null
			var mouth := INF
			var t := 0
			while ok and t < 60 * 25 and Director._flat_dist(g.global_position, m.center) > 25.0:
				await phys(1)
				t += 1
				var at: Vector2 = MissionAltar.PASSAGES[i][0]
				mouth = minf(mouth, Vector2(g.global_position.x, g.global_position.z).distance_to(at))
			check(ok and t < 60 * 25 and mouth < (4.0 if i < 2 else 22.0), "passage %d from %s: in the yard after %.1f s, %.1f m from its middle" % [i, corner, t / 60.0, mouth])
			await clear()

	# he has gone out to the corner himself
	var out: Vector2 = MissionAltar.PASSAGES[0][1][0]
	put(Vector3(out.x, 0.1, out.y), atan2(1.0, 0.0))
	var bad := 0
	for i in 12:
		if not m._spawn_one(100.0 + i):
			bad += 1
			continue
		var g: Granny = d._living[-1]
		bad += int(g.global_position.distance_to(p.global_position) < MissionAltar.CLEAR_R or d._visible_from_player(g.global_position))
		g.queue_free()
		await phys(1)
	check(bad == 0, "he stands at a corner: they come from the others: %d" % bad)
	TestExit.quit(get_tree(), errors, p)