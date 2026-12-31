extends Node3D
## godot --headless --fixed-fps 60 --path game res://tests/kind_jar.tscn
## Pictures (windowed, not --headless): godot --fixed-fps 60 --path game res://tests/kind_jar.tscn -- --shots=C:/abs/dir

const TestExit := preload("res://tests/test_exit.gd")
const JarShot := preload("res://scripts/kinds/jar_shot.gd")

var player: Player
var _failed := 0
var _grannies: Array[Granny] = []
var _props: Array[Node] = []


func _ready() -> void:
	# a snowy floor, a sun and a sky: the pictures show the puddles
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160.0, 1.0, 160.0)
	collider.shape = box
	collider.position.y = -0.5
	floor_body.add_child(collider)
	var snow := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	var snow_mat := StandardMaterial3D.new()
	snow_mat.albedo_color = Color(0.93, 0.95, 0.98)
	snow_mat.roughness = 0.9
	bm.material = snow_mat
	snow.mesh = bm
	snow.position.y = -0.5
	floor_body.add_child(snow)
	add_child(floor_body)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.72, 0.78, 0.86)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.92, 1.0)
	env.ambient_light_energy = 1.0
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	add_child(sun)
	Effects.reset(self)
	player = Player.new()
	add_child(player)
	player.controls_enabled = true
	# grannies may catch him (the test shows where they run), but never kill him
	player.invulnerable_until = 1.0e9
	_run.call_deferred()


func _run() -> void:
	var dir := _shots_dir()
	if dir != "":
		await _shots(dir)
	else:
		await _test_all()
	print("KIND_JAR failures=", _failed)
	TestExit.quit(get_tree(), int(_failed > 0), player)


func _test_all() -> void:
	await _test_keeps_distance()
	await _test_throw_and_landing()
	await _test_hit_in_hand()
	await _test_interrupted_windup()
	await _test_wall()
	await _test_out_of_jars()
	await _test_no_throw_without_hand()
	await _test_puddle()
	await _test_jar_does_not_kill()
	await _test_cover()


## Backs off from 6 m into 12-20 m, and throws there.
func _test_keeps_distance() -> void:
	var g := _spawn(Vector3(0.0, 0.0, -6.0))
	await _step(60)
	var d1 := _dist(g)
	_check(d1 > 7.5, "backs off from 6 m (%.1f m after 1 s)" % d1)
	await _step(120)
	var lo := INF
	var hi := 0.0
	for i in 240:
		await _step()
		lo = minf(lo, _dist(g))
		hi = maxf(hi, _dist(g))
	_check(lo >= 11.0 and hi <= 20.5, "keeps 12-20 m (%.1f..%.1f m)" % [lo, hi])
	var k = g.kind
	_check(k.throws >= 1, "throws from there (%d)" % k.throws)
	await _clear()


## A windup of at least 0.8 s, then a jar that comes down within 1 m of him.
func _test_throw_and_landing() -> void:
	var g := _spawn(Vector3(0.0, 0.0, -16.0))
	var k = g.kind
	var ok := await _until(func(): return k.throws >= 1, 420)
	_check(ok and k.last_windup >= 0.8 - 0.001, "the windup lasts 0.8 s before the throw (%.2f s)" % k.last_windup)
	ok = await _until(func(): return JarShot.puddle_count() > 0, 240)
	_check(ok, "the jar breaks by him and leaves brine")
	if ok:
		var pud: Node3D = JarShot.puddles().back()
		var off := Vector2(pud.global_position.x - player.global_position.x, pud.global_position.z - player.global_position.z).length()
		_check(off <= 1.0, "the jar comes down within 1 m of him (%.2f m)" % off)
	await _clear()


## A shot at the jar in her raised hand: the jar is spent, she is knocked back, no throw follows.
func _test_hit_in_hand() -> void:
	var g := _spawn(Vector3(0.0, 0.0, -16.0))
	var k = g.kind
	var ok := await _until(func(): return g.state == Granny.S.ACT, 300)
	_check(ok, "the windup starts")
	var before: int = k.jars
	g.take_hit("Weapon", 10.0, Vector3.FORWARD, g.global_position + Vector3.UP * 1.9)
	_check(k.jars == before - 1 and k.throws == 0, "a hit on the jar in her hand spends it")
	_check(g.state == Granny.S.STAGGER, "and knocks her back (state %d)" % g.state)
	_check(not k.weapon.visible, "the jar is gone from her hand")
	await _clear()


## A knockback in the windup spends no jar; she throws later.
func _test_interrupted_windup() -> void:
	var g := _spawn(Vector3(0.0, 0.0, -16.0))
	var k = g.kind
	var ok := await _until(func(): return g.state == Granny.S.ACT, 300)
	g.knockback(Vector3.FORWARD, 4.0)
	await _step(2)
	_check(ok and k.jars == 4 and k.throws == 0, "an interrupted windup spends no jar (jars %d)" % k.jars)
	ok = await _until(func(): return k.throws >= 1, 900)
	_check(ok, "and she throws after all")
	await _clear()


## A wall between them: she does not throw, she walks up to it.
func _test_wall() -> void:
	_wall(Vector3(0.0, 1.5, -9.0), Vector3(30.0, 3.0, 0.6))
	var g := _spawn(Vector3(0.0, 0.0, -16.0))
	var k = g.kind
	var zmax := g.global_position.z
	for i in 240:
		await _step()
		zmax = maxf(zmax, g.global_position.z)
	_check(k.throws == 0, "a wall between: no throw")
	_check(zmax > -11.5, "a wall between: she walks up to it (z %.1f)" % zmax)
	await _clear()


## Four jars, then an ordinary granny who runs down and catches him.
func _test_out_of_jars() -> void:
	var g := _spawn(Vector3(0.0, 0.0, -16.0))
	var k = g.kind
	var ok := await _until(func(): return k.done, 1500)
	_check(ok and k.throws == 4 and k.jars == 0, "four jars, then none (throws %d)" % k.throws)
	_check(g.leap_range == Granny.LEAP_RANGE and not k.weapon.visible, "an ordinary granny after that")
	var near := INF
	for i in 900:
		await _step()
		near = minf(near, _dist(g))
		if near <= Granny.KILL_RADIUS:
			break
	_check(near <= Granny.KILL_RADIUS, "she runs down to him (closest %.2f m)" % near)
	await _clear()


## No arm, blind, dead: no jar. A granny with both arms does throw (the test is not empty).
func _test_no_throw_without_hand() -> void:
	var a := _spawn(Vector3(-4.0, 0.0, -16.0))
	a._detach("Arm_R", Vector3.ZERO)
	var b := _spawn(Vector3(0.0, 0.0, -16.0))
	b.blind()
	var c := _spawn(Vector3(4.0, 0.0, -16.0))
	c._die(Vector3.FORWARD, false, true, false)
	var control := _spawn(Vector3(8.0, 0.0, -16.0))
	var ka = a.kind
	var kb = b.kind
	var kc = c.kind
	var kx = control.kind
	await _until(func(): return kx.throws >= 1, 420)
	await _step(60)
	_check(ka.throws == 0 and ka.done and a.state != Granny.S.ACT, "no arm: no throw")
	_check(kb.throws == 0 and b.state != Granny.S.ACT, "blind: no throw")
	_check(kc.throws == 0 and not c.is_alive(), "dead: no throw")
	_check(kx.throws >= 1, "control with both arms throws (%d)" % kx.throws)
	await _clear()


## Brine: slows him out to its visible edge (3.4 m), lets go outside it at once, fades out after 6 s, six at most, not on walls, not without floor.
func _test_puddle() -> void:
	var t0 := Engine.get_physics_frames()
	JarShot.spill(Vector3.ZERO, Vector3.UP, player)
	var pud = JarShot.puddles().back()
	await _step(2)
	_check(player.is_mired(), "brine slows him where he stands in it")
	player.global_position = Vector3(3.2, 0.0, 0.0)
	await _step(20)
	_check(player.is_mired(), "and 3.2 m from its middle")
	player.global_position = Vector3(3.8, 0.0, 0.0)
	await _step(20)
	_check(not player.is_mired(), "not 3.8 m from it")
	_check((pud.decal.cull_mask & Models.MOVING) == 0, "the decal does not paint grannies and hands")
	player.global_position = Vector3(10.0, 0.0, 0.0)
	await _step(20)
	_check(not player.is_mired(), "out of the brine he is free within 0.3 s")
	player.global_position = Vector3.ZERO
	var frames := 0
	while is_instance_valid(pud) and not pud.is_queued_for_deletion() and frames < 600:
		await _step()
		frames += 1
	var life := float(Engine.get_physics_frames() - t0) / 60.0
	_check(life > 5.9 and life < 6.3, "the puddle is gone after 6 s (%.2f s)" % life)
	await _step(20)
	_check(not player.is_mired(), "and he is free after it")
	player.global_position = Vector3.ZERO

	_wall(Vector3(12.0, 2.0, 0.0), Vector3(0.6, 4.0, 8.0))
	JarShot.spill(Vector3(11.7, 1.5, 0.0), Vector3.LEFT, player)
	var wp = JarShot.puddles().back()
	_check(wp.global_position.y < 0.1 and absf(wp.global_position.x - 11.58) < 0.05,
		"on a wall: the puddle is on the floor under the point")
	var before := JarShot.puddle_count()
	JarShot.spill(Vector3(0.0, 10.0, 60.0), Vector3.UP, player)
	_check(JarShot.puddle_count() == before, "no floor within 3 m: no puddle")

	var oldest = JarShot.puddles()[0]
	for i in 7:
		JarShot.spill(Vector3(-30.0 + i * 4.0, 0.0, 40.0), Vector3.UP, player)
	_check(JarShot.puddle_count() == JarShot.MAX_PUDDLES, "six puddles at most (%d)" % JarShot.puddle_count())
	_check(not is_instance_valid(oldest) or oldest.is_queued_for_deletion(), "the oldest one goes")
	await _step(2)
	await _clear()


## A jar that breaks on his chest does not kill him.
func _test_jar_does_not_kill() -> void:
	var src := MeshInstance3D.new()
	src.mesh = BoxMesh.new()
	add_child(src)
	var s := JarShot.new()
	Effects.root.add_child(s)
	player.invulnerable_until = 0.0   # no protection: a kill would show
	s.launch(Vector3(0.0, 1.9, -3.0), Vector3(0.0, 0.0, 10.0), 0.3, player, src)
	await _step(40)
	_check(not player.is_dead, "a jar that breaks on him does not kill him")
	_check(not is_instance_valid(s) or s.is_queued_for_deletion(), "the jar broke on him")
	var near: Vector3 = JarShot.puddles().back().global_position
	_check(Vector2(near.x - player.global_position.x, near.z - player.global_position.z).length() < 1.0,
		"and its brine is at his feet")
	player.invulnerable_until = 1.0e9
	src.queue_free()
	await _clear()


## Brine behind a wall does not hold him; a low ledge behind her does not stop her throws; the arm that flew off
## with the jar is freed long before she dies.
func _test_cover() -> void:
	for old in JarShot.puddles():
		old.queue_free()
	_wall(Vector3(1.0, 1.0, 0.0), Vector3(0.2, 2.0, 6.0))
	await _step(30)
	JarShot.spill(Vector3(1.6, 0.0, 0.0), Vector3.UP, player)
	await _step(3)
	_check(not player.is_mired(), "brine behind a wall does not hold him")
	await _clear()
	for x: float in [-9.0, 9.0]:   # a corner: no way back, no way aside
		_wall(Vector3(x * 0.1, 0.35, -8.0), Vector3(0.3, 0.7, 4.0))
	_wall(Vector3(0.0, 0.35, -8.7), Vector3(4.0, 0.7, 0.3))
	var g := _spawn(Vector3(0.0, 0.0, -8.0))
	var k = g.kind
	var ok := await _until(func(): return k.throws >= 1, 400)
	_check(ok, "boxed in by a low ledge she throws from there")
	g._detach("Arm_R", Vector3.ZERO)
	var arm: Node = k.weapon.get_parent()
	await _step(2)
	arm.free()
	g.take_hit("Head", 40.0, Vector3.FORWARD, g.global_position)
	_check(not g.is_alive() and g.hitboxes.is_empty(), "dies cleanly long after losing the arm")
	await _clear()


## Pictures: the windup from his eyes and from the side, the flight, the puddle.
func _shots(dir: String) -> void:
	# close: beside her, for the arm and the jar; wide: beside the line of the throws, her to the puddle
	var close := _camera(Vector3(3.0, 1.7, -11.0), Vector3(0.0, 1.4, -13.0), 55.0)
	var wide := _camera(Vector3(12.0, 2.6, -7.0), Vector3(0.0, 1.0, -7.0), 70.0)
	var g := _spawn(Vector3(0.0, 0.0, -14.0))
	var k = g.kind
	await _until(func(): return g.state == Granny.S.ACT and k._t >= 0.4, 600)
	await _save(dir + "/jar_windup_eye.png")
	close.make_current()
	await _save(dir + "/jar_windup_close.png")
	player.camera.make_current()
	await _until(func(): return k.throws >= 1, 900)
	await _step(12)
	close.make_current()
	await _save(dir + "/jar_flight_close.png")
	await _step(15)
	wide.make_current()
	await _save(dir + "/jar_flight_side.png")
	player.camera.make_current()
	await _save(dir + "/jar_flight_eye.png")
	await _until(func(): return JarShot.puddle_count() > 0, 300)
	await _step(30)
	wide.make_current()
	await _save(dir + "/jar_puddle_side.png")
	player.set_look(0.0, -1.2)
	player.camera.make_current()
	await _save(dir + "/jar_puddle_eye.png")


func _camera(at: Vector3, target: Vector3, fov: float) -> Camera3D:
	var cam := Camera3D.new()
	cam.fov = fov
	add_child(cam)
	cam.global_position = at
	cam.look_at(target)
	return cam


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", path)


func _shots_dir() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			return a.trim_prefix("--shots=")
	return ""


func _spawn(at: Vector3) -> Granny:
	var g := Granny.new()
	g.setup(GrannyKind.JAR, player)
	g.position = at + Vector3.UP * 0.1
	add_child(g)
	_grannies.append(g)
	return g


func _wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	body.position = at
	add_child(body)
	_props.append(body)
	return body


func _dist(g: Granny) -> float:
	var d := g.global_position - player.global_position
	return Vector2(d.x, d.z).length()


func _clear() -> void:
	for g in _grannies:
		if is_instance_valid(g):
			g.queue_free()
	_grannies.clear()
	for n in _props:
		if is_instance_valid(n):
			n.queue_free()
	_props.clear()
	await _step(3)


func _step(count := 1) -> void:
	for i in count:
		await get_tree().physics_frame


func _until(cond: Callable, frames: int) -> bool:
	for i in frames:
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		_failed += 1
