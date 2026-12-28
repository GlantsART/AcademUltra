extends Node
## Marks (bullet and pellet holes, knife cuts and stabs) on the real main.tscn:
## pool limit and reuse, placement and orientation, cut along `along`, a removed car body,
## blood untouched, no marks on the map boundary, people or hitboxes; those on a fence go away with it.
##   godot --headless --fixed-fps 60 --path game res://tests/marks.tscn -- --skipintro
## Exit: 0 PASS, 1 a check failed, 2 wall-clock limit.

const TestExit := preload("res://tests/test_exit.gd")
const MAX_WALL_MS := 120000

var _checks := 0
var _failed := PackedStringArray()
var _done := false
var _t0 := 0
var _wall: StaticBody3D


func _ready() -> void:
	process_priority = -1000
	Input.use_accumulated_input = false
	_t0 = Time.get_ticks_msec()
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	_run.call_deferred()


func _process(_delta: float) -> void:
	if not _done and Time.get_ticks_msec() - _t0 > MAX_WALL_MS:
		_failed.append("wall-clock limit")
		_finish(2)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed.append(what)


func _finish(code: int) -> void:
	if _done:
		return
	_done = true
	if _failed.is_empty():
		print("MARKS PASS (%d checks)" % _checks)
	else:
		for f in _failed:
			print("MARKS FAIL: %s" % f)
		print("MARKS FAIL: %d of %d checks" % [_failed.size(), _checks])
	await TestExit.quit(get_tree(), code, Game.player)


## Empties the pool (the old decals are freed, so the test starts with nothing on the wall).
func _reset_marks() -> void:
	for d in Effects._marks:
		if is_instance_valid(d):
			d.queue_free()
	Effects._marks.clear()
	Effects._mark_next = 0


func _body(layer: int, at: Vector3, parent: Node) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = layer
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 4, 1)
	cs.shape = box
	b.add_child(cs)
	parent.add_child(b)
	b.global_position = at
	return b


func _run() -> void:
	for i in 30:
		await get_tree().physics_frame
	if not is_instance_valid(Effects.root):
		_check(false, "Effects.root is set by main")
		_finish(1)
		return
	_check(Effects.MAX_MARKS == 220, "pool size 220")

	# texture build time (first level load pays it once)
	var t := Time.get_ticks_usec()
	Effects._build_marks()
	print("MARKS textures built in %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	_check(Effects._mark_tex.size() == 2 and Effects._mark_tex[0].size() == 4, "texture table 2 x 4 kinds")

	_wall = _body(Game.LAYER_WORLD, Vector3(0, 80, 0), self)
	var wall := _wall
	var n := Vector3.BACK
	var p0 := Vector3(0, 80, 0.5)

	# --- pool limit and reuse
	_reset_marks()
	for i in Effects.MAX_MARKS + 40:
		Effects.bullet_mark(p0 + Vector3(0.02 * i - 2.0, 0, 0), n, wall, i % 3 == 0)
	_check(Effects._marks.size() == Effects.MAX_MARKS, "pool stops at MAX_MARKS (%d)" % Effects._marks.size())
	_check(Effects._mark_next == 40, "ring index after MAX+40 placements")
	var ids := Effects._marks.map(func(x): return x.get_instance_id())
	for i in Effects.MAX_MARKS:
		Effects.bullet_mark(p0, n, wall)
	var ids2 := Effects._marks.map(func(x): return x.get_instance_id())
	ids.sort()
	ids2.sort()
	_check(ids == ids2 and Effects._marks.size() == Effects.MAX_MARKS, "a full pool reuses its decals (no new nodes)")

	# --- placement, orientation, cull and textures
	_reset_marks()
	Effects.bullet_mark(p0, n, wall)
	var d: Decal = Effects._marks[0]
	_check(d.global_position.distance_to(p0 + n * Effects.MARK_LIFT) < 1e-4, "bullet decal at the hit point")
	_check(d.global_basis.y.dot(n) > 0.9999, "decal Y is the normal")
	_check(absf(d.global_basis.x.dot(n)) < 1e-4, "decal X lies on the surface")
	_check(absf(d.size.x - Effects.BULLET_SIZE) < 1e-5 and absf(d.size.z - Effects.BULLET_SIZE) < 1e-5, "bullet size")
	_check(d.cull_mask == (1 | BarSet.VIS_IN), "still geometry: no MOVING bit")
	_check(d.distance_fade_enabled and d.distance_fade_begin == Effects.MARK_FADE_BEGIN, "distance fade on")
	_check(Effects._mark_tex[0][Effects.MARK_BULLET].has(d.texture_albedo), "concrete bullet texture")
	Effects.bullet_mark(p0, n, wall, true)
	d = Effects._marks[1]
	_check(absf(d.size.x - Effects.PELLET_SIZE) < 1e-5, "pellet size")
	_check(Effects._mark_tex[0][Effects.MARK_PELLET].has(d.texture_albedo), "pellet texture")
	Effects.bullet_mark(Vector3(0, 0.05, 0), Vector3.UP, wall)
	d = Effects._marks[2]
	_check(Effects._mark_tex[1][Effects.MARK_BULLET].has(d.texture_albedo), "snow bullet texture on the ground")
	_check(d.global_basis.y.dot(Vector3.UP) > 0.9999, "snow decal Y is up")

	# --- knife: cut along the blade's projected direction, stab
	Effects.knife_mark(Vector3(0, 80, 1.0), n, wall, Vector3(1, 1, 1))
	d = Effects._marks[3]
	var want := Vector3(1, 1, 0).normalized()
	_check(d.global_basis.x.dot(want) > 0.9999, "cut runs along the projected blade direction")
	_check(d.size.x >= 0.45 and d.size.x <= 0.6 and absf(d.size.z - Effects.CUT_WIDTH) < 1e-5, "cut length 0.45-0.6 m")
	_check(Effects._mark_tex[0][Effects.MARK_CUT].has(d.texture_albedo), "cut texture")
	Effects.knife_mark(Vector3(0, 80, 1.0), n, wall, Vector3(0, 0, 0), false)   # no direction: any tangent, still flat
	d = Effects._marks[4]
	_check(absf(d.global_basis.x.dot(n)) < 1e-4 and d.size.x >= 0.45, "cut without a direction still lies flat")
	Effects.knife_mark(Vector3(0, 80, 1.0), n, wall, Vector3(0, 0, 1), true)   # along the normal only
	d = Effects._marks[5]
	_check(absf(d.size.x - Effects.STAB_SIZE.x) < 1e-5 and absf(d.size.z - Effects.STAB_SIZE.y) < 1e-5, "stab size")
	_check(Effects._mark_tex[0][Effects.MARK_STAB].has(d.texture_albedo), "stab texture")
	_check(d.global_position.distance_to(Vector3(0, 80, 1.0) + n * Effects.MARK_LIFT) < 1e-4, "stab at the hit point")

	# --- car body: the mark rides along with the body, a freed body takes its decals with it
	var car := RigidBody3D.new()
	car.collision_layer = Game.LAYER_VEHICLE
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	car.add_child(cs)
	Effects.root.add_child(car)
	car.global_position = Vector3(30, 80, 0)
	_reset_marks()
	var pc := car.global_position + Vector3(0, 0, 0.5)
	Effects.bullet_mark(pc, n, car)
	d = Effects._marks[0]
	_check(d.get_parent() == car, "a car mark is a child of the moving body")
	_check(d.cull_mask & Models.MOVING != 0, "a car mark gets the MOVING layer")
	var local_before := d.position
	car.global_position += Vector3(1, 0, 0)
	_check(d.position.distance_to(local_before) < 1e-5 and d.global_position.distance_to(car.global_transform * local_before) < 1e-4,
			"the mark moves with the car")
	car.free()
	_check(not is_instance_valid(d), "a freed car takes its mark with it")
	for i in Effects.MAX_MARKS + 10:
		Effects.bullet_mark(p0, n, wall)
	var all_valid := true
	for x in Effects._marks:
		all_valid = all_valid and is_instance_valid(x)
	_check(all_valid and Effects._marks.size() == Effects.MAX_MARKS, "pool survives a removed parent")

	# --- blood and puddles are not touched
	Effects.blood_burst(p0 + Vector3(0, -1.0, 0), n, 10, true)
	var dec_ids: Array = Effects._decals.map(func(x): return x.get_instance_id())
	_reset_marks()
	for i in 30:
		Effects.bullet_mark(p0 + Vector3(0.05 * i - 0.7, 0, 0), n, wall, i % 2 == 0)
		Effects.knife_mark(p0 + Vector3(0.05 * i - 0.7, 0, 0.2), n, wall, Vector3(0, 1, 0), i % 4 == 0)
	var dec_ids2: Array = Effects._decals.map(func(x): return x.get_instance_id())
	_check(dec_ids == dec_ids2, "blood and puddle decals are untouched by marks")

	# --- no marks on the boundary, breakables, people, hitboxes
	var akadem := Game.map as AkademMap
	var boundary: StaticBody3D = akadem.world.boundary_body if akadem and akadem.world else null
	_check(boundary != null, "map boundary exists")
	_reset_marks()
	if boundary:
		Effects.bullet_mark(boundary.global_position + Vector3(0, 0, 0), Vector3.BACK, boundary)
		Effects.knife_mark(boundary.global_position, Vector3.BACK, boundary, Vector3.RIGHT)
	_check(Effects._marks.is_empty(), "no marks on the map boundary")
	var skip_layers := [Game.LAYER_BREAKABLE, Game.LAYER_ENEMY, Game.LAYER_PLAYER, Game.LAYER_DEBRIS]
	for layer in skip_layers:
		var b := _body(layer, Vector3(0, 80, 3), Effects.root)
		Effects.bullet_mark(Vector3(0, 80, 2.5), n, b)
		Effects.knife_mark(Vector3(0, 80, 2.5), n, b, Vector3.RIGHT)
		b.queue_free()
	_check(Effects._marks.is_empty(), "people and debris take no marks, breakables none without their shape")
	# a fence keeps the mark on its own shape: knocked down, it takes the mark away
	var fence := _body(Game.LAYER_WORLD | Game.LAYER_BREAKABLE, Vector3(0, 80, 3), Effects.root)
	for i in 2:
		await get_tree().physics_frame
	Effects.bullet_mark(Vector3(0, 80, 2.5), n, fence, false, 0)
	var on_fence: Decal = Effects._marks[-1] if not Effects._marks.is_empty() else null
	_check(on_fence != null and on_fence.get_parent() is CollisionShape3D, "a fence is marked on its own shape")
	if on_fence:
		on_fence.get_parent().queue_free()
		for i in 2:
			await get_tree().physics_frame
		_check(not is_instance_valid(on_fence), "the mark goes away with the fence")
	fence.queue_free()
	_reset_marks()
	var hit := Area3D.new()
	hit.collision_layer = Game.LAYER_HITBOX
	Effects.root.add_child(hit)
	Effects.bullet_mark(Vector3(0, 80, 2.5), n, hit)
	_check(Effects._marks.is_empty(), "hitboxes take no marks")
	hit.queue_free()

	# --- speed of a placement
	_reset_marks()
	var t1 := Time.get_ticks_usec()
	for i in Effects.MAX_MARKS:
		Effects.bullet_mark(p0 + Vector3(0.01 * (i % 20) - 0.1, 0.01 * (i / 20) - 0.05, 0), n, wall, i % 2 == 0)
	print("MARKS %d placements in %.2f ms" % [Effects.MAX_MARKS, (Time.get_ticks_usec() - t1) / 1000.0])
	_reset_marks()
	_finish(1 if not _failed.is_empty() else 0)
