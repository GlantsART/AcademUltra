extends Node3D
## godot --headless --fixed-fps 60 --path game res://tests/crowd_regression.tscn
## Compare with the original scan (including order) and corpse lifetime, without loading the city.
const TestExit := preload("res://tests/test_exit.gd")

class CrowdDirector extends Director:
	func _ready() -> void:
		set_physics_process(false)

var d := CrowdDirector.new()
var failures := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		if failures <= 5:
			printerr("CROWD FAIL ", label)


func _compare() -> void:
	for g: Granny in d.grannies:
		var p := g.global_position
		for r: float in [Granny.SEP_RADIUS, 10.0]:
			var expected := []
			for other: Granny in d.grannies:
				if other.is_alive() and other.global_position.distance_squared_to(p) < r * r:
					expected.append(other)
			_check(d.nearby_grannies(p, r) == expected, "neighbours at %s, radius %s" % [p, r])


func _ready() -> void:
	Models.prepare_grannies()
	add_child(d)
	Game.director = d
	var floor_body := StaticBody3D.new()   # a body only settles once it lies on something
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(cs)
	add_child(floor_body)
	await get_tree().physics_frame
	for i in 35:
		var g := d.spawn_granny(Vector3(i % 5 - 2, i % 3, floorf(i / 5.0) - 3), i % 3 + 1)
		for part in g.parts:
			if part != "Torso":
				_check(g.boxes[part] == Models.local_aabb(g.parts[part]), "debris bounds " + part)
	_compare()
	for g: Granny in d.grannies:
		g.global_position += Vector3((g.spawn_order % 3 - 1) * 4, 0, 4)
	_compare()
	var body: Granny = d.grannies[0]
	body._die(Vector3.FORWARD, false)
	_compare()
	for g: Granny in d.grannies.slice(1):
		g.queue_free()
	for i in 60:
		await get_tree().physics_frame
		if body.state == Granny.S.DEAD:
			break
	_check(d.alive_count() == 0 and d.grannies.size() == 1 and d._cells.is_empty(), "despawn")
	var y := body.model.position.y
	get_tree().paused = true
	for i in 5:
		await get_tree().process_frame
	get_tree().paused = false
	await get_tree().physics_frame  # before the first resumed physics step
	for tick in range(1, 1261):
		await get_tree().physics_frame
		if not is_instance_valid(body):
			_check(tick == 1260, "corpse removed on tick %d" % tick)
			break
		if tick == 1079 or tick == 1080:
			_check((body.model.position.y < y) == (tick == 1080), "first sinking step")
	_check(not is_instance_valid(body) and d.grannies.is_empty(), "corpse expiry")
	print("CROWD failures=", failures)
	TestExit.quit(get_tree(), int(failures != 0), null)
