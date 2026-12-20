extends Node
## godot --headless --fixed-fps 60 --path game res://tests/piss_smoke.tscn
## Снимки: без --headless, добавить -- --captures=C:/tmp/piss_fix_
## Реальная карта, ввод и хитбоксы. Ось стрельбы +X, ровный снег у спавна.

const TestExit := preload("res://tests/test_exit.gd")
const YAW := -PI * 0.5

var _p: Player
var _d: Director
var _checks := 0
var _failed := PackedStringArray()
var _captures := ""
var _reload_starts := 0


func _ready() -> void:
	Input.use_accumulated_input = false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--captures=") and DisplayServer.get_name() != "headless":
			_captures = arg.trim_prefix("--captures=")
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	_p = Game.player
	_d = Game.director
	_d._spawn_t = 1.0e9
	_d._ambush_done = true
	_run.call_deferred()


func _step(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _snap(label: String) -> void:
	if _captures.is_empty():
		return
	await RenderingServer.frame_post_draw
	var path := _captures + label + ".png"
	var err := get_viewport().get_texture().get_image().save_png(path)
	print("CAPTURE ", path, ": ", error_string(err))


func _key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)


func _fire(down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	Input.parse_input_event(ev)


func _weapon_chord(f_first: bool) -> void:
	if f_first:
		_key(KEY_F, true)
	for key: Key in [KEY_R, KEY_1, KEY_2]:
		_key(key, true)
		_key(key, false)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	Input.parse_input_event(wheel)
	if not f_first:
		_key(KEY_F, true)
	await _step(2)
	var w := _p.weapons
	_check(not w.visible and w.current == 1 and _reload_starts == 0 and w._reload_t < 0.0,
		"F %s R, weapon keys and wheel in one tick" % ("before" if f_first else "after"))


func _check(ok: bool, label: String, detail := "") -> void:
	_checks += 1
	if not ok:
		_failed.append(label)
	print("[", "PASS" if ok else "FAIL", "] ", label, " ", detail)


## Keep the pose still until the first impact so we can compare the splash to the actual box.
func _enemy(distance: float) -> Granny:
	var g := _d.spawn_granny(_p.global_position + Vector3.RIGHT * distance, 1, Granny.S.AMBUSH)
	g.rotation.y = YAW + PI
	g.model.scale = Vector3.ONE
	g.set_physics_process(false)
	return g


func _aim(point: Vector3) -> void:
	var to := point - _p.camera.global_position
	_p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))


func _aim_eyes(g: Granny) -> void:
	_aim(g.parts["Head"].to_global(Vector3(0, 0.165, -0.122)))


func _box(at: Vector3, size: Vector3, layer := Game.LAYER_WORLD) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	add_child(body)
	body.global_position = at
	return body


func _reach() -> float:
	var span := _p.piss._tip - _p.piss._start
	return Vector2(span.x, span.z).length()


func _check_threshold(degrees: float) -> void:
	var stream := _p.piss
	_p.set_look(YAW, -deg_to_rad(degrees))
	await _step(3)
	var a := stream._tip
	var first := stream._splash.emitting and _reach() <= 2.0
	_p.set_look(YAW, -deg_to_rad(degrees + 0.1))
	await _step(3)
	var shift := a.distance_to(stream._tip)
	_check(first and stream._splash.emitting and _reach() <= 2.0 and shift < 0.05,
		"continuous floor contact at %.1f / %.1f deg" % [degrees, degrees + 0.1], "%.4f m" % shift)


func _check_range() -> void:
	var stream := _p.piss
	var near := _enemy(2.47)
	_aim_eyes(near)
	await _step(5)
	_check(_hit(near, "Head") and near.blinded and absf(_reach() - 1.95) < 0.01,
		"head within 2 m of nozzle, beyond 2 m from player", "%.4f m" % _reach())
	near.queue_free()
	await _step(2)
	for d: float in [2.53, 2.6]:
		var far := _enemy(d)
		_aim_eyes(far)
		var before := stream._held
		await _step(5)
		var head := far.hitboxes["Head"].get_child(0) as CollisionShape3D
		var half := (head.shape as BoxShape3D).size * 0.5
		var start := stream.to_global(stream._start)
		var nearest := head.to_global(head.to_local(start).clamp(-half, half)) - start
		var gap := Vector2(nearest.x, nearest.z).length()
		# A miss has no splash: measure the tip traced this tick, never the last emitter position.
		_check(stream._held > before and not stream._splash.emitting and not far.blinded
			and gap > (2.05 if d == 2.6 else 2.0) and _reach() <= 2.0 and _reach() > 1.95,
			"eyes at %.2f m out of reach" % d, "nearest face %.4f m, jet %.4f m" % [gap, _reach()])
		far.queue_free()
		await _step(2)


func _steps_and_slopes() -> void:
	var base := _p.global_position
	var step := _box(base + Vector3(1.6, 0.25, 0), Vector3(1.2, 0.5, 2))
	var high := _enemy(1.6)
	high.global_position.y += 0.5
	_aim_eyes(high)
	await _step(5)
	_check(_hit(high, "Head") and high.blinded, "eyes on a 0.5 m step")
	high.queue_free()
	step.queue_free()
	await _step(3)

	var platform := _box(base + Vector3.UP * 0.35, Vector3(1.2, 0.7, 2))
	_p.global_position = base + Vector3.UP * 0.71
	_p.set_look(YAW)
	await _step(12)
	var below := _p.piss._splash.global_position - _p.global_position
	_check(_p.piss._splash.emitting and below.y < -0.65 and below.x >= 1.5 and below.x <= 2.0,
		"jet reaches lower floor beyond ledge", str(below))
	platform.queue_free()
	await _step(28)
	var slope := _box(base + Vector3(1.5, 0.22, 0), Vector3(2.0, 0.15, 2))
	slope.rotation.z = deg_to_rad(20.0)
	await _step(5)
	var uphill := _p.piss._splash.global_position - _p.global_position
	_check(_p.piss._splash.emitting and uphill.y > 0.3 and uphill.x >= 1.5 and uphill.x <= 2.0,
		"20 degree uphill reach", str(uphill))
	slope.queue_free()
	await _step(3)


func _hit(g: Granny, part: String) -> bool:
	var shape := g.hitboxes[part].get_child(0) as CollisionShape3D
	var half := (shape.shape as BoxShape3D).size * 0.5
	var local := shape.to_local(_p.piss._splash.global_position)
	return _p.piss._splash.emitting and AABB(-half, 2.0 * half).grow(0.005).has_point(local)


## Palm and eye positions on the imported model, in the arm and head frames respectively.
func _rubbing_eyes(g: Granny) -> bool:
	var head: Node3D = g.parts["Head"]
	for side in ["L", "R"]:
		var arm: Node3D = g.parts["Arm_" + side]
		var sign_x := -1.0 if side == "L" else 1.0
		var palm := arm.to_global(Vector3(0.14 * sign_x, -0.42, -0.16))
		var eye := head.to_global(Vector3(0.049 * sign_x, 0.165, -0.122))
		if palm.distance_to(eye) > 0.08:
			return false
	return true


func _run() -> void:
	var w := _p.weapons
	var stream := _p.piss
	await _step(4)
	_key(KEY_F, true)
	await _step(28)
	_check(not stream.visible and w.visible, "F ignored during phone call")
	_key(KEY_F, false)
	_d.skip_intro()
	_p.set_look(YAW)
	_key(KEY_2, true)
	await _step(2)
	_key(KEY_2, false)
	await _step(24)
	w.mags[1] -= 1  # make reload possible
	var mag := w.mags[1]
	w.ammo_changed.connect(func(_name, _mag, _size, reloading):
		if reloading:
			_reload_starts += 1)
	await _weapon_chord(false)
	_key(KEY_F, false)
	await _step(15)
	await _weapon_chord(true)
	_fire(true)
	await _step(13)
	_check(not w.visible and not stream.visible and w.mags[1] == mag, "zip delay, gun hidden immediately")
	_key(KEY_1, true)
	await _step(10)
	_key(KEY_1, false)
	await _step(24)
	_fire(false)
	_check(stream.visible and stream.mesh.get_surface_count() == 1 and stream._loop.playing,
		"hold F: streaming, one ribbon and sound loop")
	_check(w.current == 1 and not w.visible and w.mags[1] == mag, "held fire and weapon switch blocked")
	var floor_hit := stream._splash.global_position - _p.global_position
	_check(absf(floor_hit.x - 1.8) < 0.05 and Effects._decals.size() == 1,
		"level aim: a single stain at 1.8 m", str(floor_hit))
	await _snap("level")
	get_tree().paused = true
	await get_tree().process_frame
	_check(stream._loop.stream_paused and not stream.visible and not stream._splash.is_visible_in_tree() and w.visible,
		"pause immediately hides ribbon and splash, pauses sound and shows gun")
	get_tree().paused = false
	_check(stream.visible and stream._splash.is_visible_in_tree() and not w.visible, "held F restores visuals before physics")
	await _step(3)
	_check(stream._loop.playing and not stream._loop.stream_paused, "sound resumes while F held")

	_p.set_look(YAW, -0.55)
	await _step(18)
	var near_hit := stream._splash.global_position - _p.global_position
	_check(stream._splash.emitting and _reach() >= 1.5 and _reach() <= 2.0, "downward reach", str(near_hit))
	await _snap("down")
	await _check_threshold(39.0)
	await _check_threshold(37.1)  # 2 m measured from nozzle
	await _check_range()
	var low := _enemy(1.6)
	_aim(low.parts["Leg_L"].to_global(Vector3(0, -0.68, -0.12)))
	await _step(5)
	_check(_hit(low, "Leg_L") and not low.blinded, "leg splash only", str(stream._splash.global_position - _p.global_position))
	_aim(low.parts["Torso"].global_position)
	await _step(5)
	_check(_hit(low, "Torso") and not low.blinded, "belly splash only", str(stream._splash.global_position - _p.global_position))
	low.queue_free()
	await _step(2)
	await _steps_and_slopes()
	for dist: float in [1.5, 1.8, 2.0]:
		var face := _enemy(dist)
		_aim_eyes(face)
		await _step(6)
		_check(_hit(face, "Head") and face.state == Granny.S.BLIND, "crosshair on eyes at %.1f m" % dist,
			str(stream._splash.global_position - _p.global_position))
		if dist == 1.8:
			await _snap("face")
		face.queue_free()
		await _step(2)

	var stains := Effects._decals.size()
	var car := _box(_p.global_position + Vector3(0.9, 1.0, 0), Vector3(0.4, 1.8, 2.0), Game.LAYER_VEHICLE)
	await _step(3)
	var g := _enemy(1.6)
	_aim_eyes(g)
	await _step(20)
	var impact := stream._splash.global_position - _p.global_position
	_check(not g.blinded and stream._splash.emitting and absf(impact.x - 0.7) < 0.01 and impact.y > 1.45,
		"vehicle shields face and intercepts sight ray", str(impact))
	_check(Effects._decals.size() > stains and Effects._decals.back().global_position.x < _p.global_position.x + 0.7,
		"vehicle drips on near side")
	car.global_position.y -= 0.6
	await _step(4)
	_check(not g.blinded and stream._splash.emitting and absf(stream._tip.z + 0.7) < 0.01,
		"vehicle blocks arc below line of sight")
	car.queue_free()
	var wall := _box(_p.global_position + Vector3(0.9, 1.5, 0), Vector3(0.1, 3.0, 2.0))
	await _step(5)
	_check(not g.blinded and stream._splash.emitting and absf(stream._tip.z + 0.85) < 0.01,
		"wall intercepts the arc")
	wall.global_position = _p.global_position + Vector3(0.6, -0.20, 0)
	await _step(4)
	_check(not g.blinded and stream._splash.emitting and absf(stream._tip.z + 0.55) < 0.01,
		"low barrier intercepts the jet below clear line of sight")
	wall.queue_free()
	await _step(5)
	_check(_hit(g, "Head") and g.state == Granny.S.BLIND and g.torso_hp == Granny.TORSO_HP and g.lost.is_empty(),
		"head at 1.6 m: BLIND without damage", str(stream._splash.global_position - _p.global_position))
	get_tree().paused = true
	_key(KEY_F, false)
	await get_tree().process_frame
	_check(not stream.visible and not stream._splash.is_visible_in_tree() and w.visible, "release F while still paused")
	get_tree().paused = false
	_check(not stream.visible and not stream._loop.playing and w.visible, "release applied before first resumed tick")
	g.set_physics_process(true)
	await _step(15)
	_check(not stream.visible and not stream._loop.playing and w.visible, "release F during pause: stop and draw gun")
	_check(_rubbing_eyes(g) and g.global_position.distance_to(g.home) > 0.08 and absf(g.velocity.z) > 0.04,
		"walks in an arc, both palms at eyes")

	# One actual AK round below the arms. The blinded granny is walking, so aim just before firing.
	var torso: Node3D = g.parts["Torso"]
	_aim(torso.to_global(Vector3(0, -0.06, 0)))
	_fire(true)
	await _step(2)
	_fire(false)
	_check(w.mags[1] == mag - 1 and g.torso_hp < Granny.TORSO_HP and g.state == Granny.S.BLIND,
		"AK damages blind granny without chase", str(g.torso_hp))
	g.global_position = _p.global_position + Vector3.RIGHT * 0.35
	g.start_chase(true)
	await _step(8)
	_check(not _p.is_dead and not _p.is_invulnerable() and g._touches_player(Granny.KILL_RADIUS) and g.state == Granny.S.BLIND,
		"blind contact harmless even after alarm")
	g.knockback(Vector3.RIGHT, 3.0)
	g.blind()
	_check(g.state == Granny.S.STAGGER, "repeat blinding cannot interrupt knockback")
	await _step(80)
	_check(g.state == Granny.S.BLIND, "STAGGER -> RECOVER -> BLIND")
	_d._start_arena(_p.global_position, 1, false)
	await _step(3)
	_check(g.state == Granny.S.BLIND and _d.arena_active and _d.alive_count() == 1, "arena counts living blind granny")
	g.run_over(Vector3.RIGHT * 10.0)
	await _step(4)
	_check(not _d.arena_active and _d.arena_kills == 1 and _d.alive_count() == 0, "kill ends arena")

	# The imported torso box reaches 1.54 m. Aim at 1.18 m, just below the head box.
	var upper := _enemy(1.6)
	upper.state = Granny.S.WANDER
	_aim(upper.parts["Torso"].to_global(Vector3(0, 0.33, -0.26)))
	_key(KEY_F, true)
	await _step(30)
	_check(_hit(upper, "Torso") and not _hit(upper, "Head") and upper.state == Granny.S.BLIND,
		"upper torso blinds a wanderer", str(stream._splash.global_position - _p.global_position))
	upper.queue_free()
	_key(KEY_F, false)
	var sitter := _enemy(1.05)
	sitter.state = Granny.S.WANDER
	sitter.seated = true
	sitter.aggro_radius = 0.0
	sitter.set_physics_process(true)
	await _step(40)
	_check(sitter.seated and sitter.model.position.y < -0.3, "settled on bench")
	_aim_eyes(sitter)
	_key(KEY_F, true)
	await _step(30)
	_check(sitter.state == Granny.S.BLIND and not sitter.seated, "seated granny gets up blind")
	_p.controls_enabled = false
	_check(not stream.visible and not stream._loop.playing, "controls off: immediate stop")
	await _step(28)
	_check(not stream.visible and w.visible, "F ignored without controls")
	_key(KEY_F, false)
	print("RESULT: ", "PASS" if _failed.is_empty() else "FAIL", " (", _checks, " checks, ", _failed.size(), " failed)")
	TestExit.quit(get_tree(), 0 if _failed.is_empty() else 1, _p)
