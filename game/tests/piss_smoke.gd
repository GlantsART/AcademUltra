extends Node
## godot --headless --fixed-fps 60 --path game res://tests/piss_smoke.tscn
## Снимки: без --headless, добавить -- --captures=C:/tmp/piss_v3_
## Реальная карта, ввод и хитбоксы. Ось стрельбы +X. Место замеров — ровная земля с высотой 0 на реальной карте
## (круг 12 м без перепада, без зданий и предметов на линии струи): старт на склоне.

const TestExit := preload("res://tests/test_exit.gd")
const YAW := -PI * 0.5
const STANDING_NOZZLE := 0.972
const G := 9.8
const NOZZLE := 0.6  # nozzle height as a share of the eye height
const FLAT_SPOT := Vector3(-288.0, 0.0, -216.0)  # flat ground at height 0 on the real map

var _p: Player
var _d: Director
var _checks := 0
var _failed := PackedStringArray()
var _captures := ""
var _reload_starts := 0
var _max_rays := 0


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


## An observer sees the same live arc; the player camera still supplies the launch direction.
func _snap_side() -> void:
	if _captures.is_empty():
		return
	var observer := Camera3D.new()
	add_child(observer)
	observer.global_position = _p.global_position + Vector3(2.0, 1.65, 3.3)
	observer.look_at(_p.global_position + Vector3(2.8, 0.94, 0))
	observer.make_current()
	await _step(3)
	await _snap("side")
	_p.camera.make_current()
	observer.queue_free()
	await _step(2)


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


## Level range fixes g/(2v²) = h/9. Solve y = h + x tan(pitch) - a (1 + tan²(pitch))
## at the front of the box, choosing the lower of the two launch angles.
func _aim_arc(g: Granny, part := "Head", height := 1.38) -> void:
	var shape := g.hitboxes[part].get_child(0) as CollisionShape3D
	var front := shape.global_position.x - (shape.shape as BoxShape3D).size.z * 0.5
	var x := front - _p.global_position.x - 0.30
	var a := STANDING_NOZZLE * x * x / 9.0
	var slope := (x - sqrt(x * x - 4.0 * a * (a + height - STANDING_NOZZLE))) / (2.0 * a)
	_p.set_look(YAW, atan(slope))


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


func _check_smooth(degrees: float) -> void:
	var stream := _p.piss
	_p.set_look(YAW, deg_to_rad(degrees))
	await _step(3)
	var a := stream._tip
	var first := stream._splash.emitting
	_p.set_look(YAW, deg_to_rad(degrees + 0.1))
	await _step(3)
	var shift := a.distance_to(stream._tip)
	_check(first and stream._splash.emitting and shift < 0.05,
		"continuous floor contact at %.1f / %.1f deg" % [degrees, degrees + 0.1], "%.4f m" % shift)


## A narrow obstacle samples the real stream 30 cm along the initial launch direction.
func _check_launch() -> void:
	var stream := _p.piss
	for degrees: float in [0.0, 30.0, 45.0]:
		var pitch := deg_to_rad(degrees)
		_p.set_look(YAW, pitch)
		var dx := 0.30 * cos(pitch)
		var plate := _box(_p.global_position + Vector3(0.30 + dx + 0.025, 1, 0), Vector3(0.05, 2, 1))
		await _step(3)
		var span := stream._tip - stream._start
		var deviation := span.cross(Vector3(0, sin(pitch), -cos(pitch))).length()
		_check(stream._splash.emitting and absf(-span.z - dx) < 0.002 and deviation <= 0.02,
			"first 30 cm follow camera at %.0f deg" % degrees, "deviation %.4f m" % deviation)
		plate.queue_free()
		await _step(2)


func _check_range() -> void:
	var stream := _p.piss
	var speed := 3.0 / sqrt(2.0 * STANDING_NOZZLE / G)
	for degrees: float in [25.0, 30.0, 40.0, 45.0, 60.0, 85.0]:
		var pitch := deg_to_rad(degrees)
		var vy := speed * sin(pitch)
		var flight := (vy + sqrt(vy * vy + 2.0 * G * STANDING_NOZZLE)) / G
		var expected := speed * cos(pitch) * flight
		_p.set_look(YAW, pitch)
		await _step(4)
		_check(stream._splash.emitting and absf(stream._tip.y) < 0.01 and absf(_reach() - expected) < 0.025
			and (degrees != 30.0 or _reach() > 3.0), "flat ground at +%.0f deg" % degrees,
			"%.4f m, expected %.4f m" % [_reach(), expected])
		if degrees == 25.0 and not _captures.is_empty():
			await _step(20)
			await _snap("up")
			await _snap_side()
	var last := 3.0
	for degrees: float in [-5.0, -15.0, -30.0, -45.0, -70.0, -90.0]:
		_p.set_look(YAW, deg_to_rad(degrees))
		await _step(4)
		_check(stream._splash.emitting and absf(stream._tip.y) < 0.01 and _reach() < last,
			"shorter range at %.0f deg" % degrees, "%.4f m" % _reach())
		last = _reach()
	_p.set_look(YAW)
	_key(KEY_CTRL, true)
	await _step(30)
	# The nozzle sits at 60% of the crouched eye height (0.45 m), fixed here rather than read back.
	var crouch_nozzle := Player.EYE_CROUCH * 0.6
	var crouch_range := speed * sqrt(2.0 * crouch_nozzle / G)
	_check(_p._crouched and absf(_p.head.position.y - Player.EYE_CROUCH) < 0.01 and absf(stream._start.y - crouch_nozzle) < 0.01
		and stream._splash.emitting and absf(_reach() - crouch_range) < 0.02,
		"crouching lowers the nozzle at unchanged speed", "%.4f m, expected %.4f m" % [_reach(), crouch_range])
	_key(KEY_CTRL, false)
	await _step(30)
	await _check_slide(speed)
	await _check_smooth(-39.1)
	await _check_smooth(-0.05)
	await _check_smooth(45.0)
	await _check_launch()
	var far := _enemy(6.5)
	var max_reach := 0.0
	var fresh := true
	for degrees in range(-90, 87):
		var before := stream._held
		_p.set_look(YAW, deg_to_rad(degrees))
		await _step(1)
		fresh = fresh and stream._held > before and stream._splash.emitting and absf(stream._tip.y) < 0.01
		max_reach = maxf(_reach(), max_reach)
		_max_rays = maxi(_max_rays, stream._rays)
	_check(fresh and not far.blinded and max_reach > 5.4 and max_reach < 5.6,
		"6.5 m: no blindness from -90 to +86 deg", "max %.4f m" % max_reach)
	far.queue_free()
	await _step(2)


## Standing on a small deck high above the snow, the jet must come down on the ground. The landing
## point is solved from the launch speed, the player's real height and the nozzle's offset ahead of
## the body (0.30 m back, minus up to 0.17 m when looking down).
func _check_drop(base: Vector3, height: float) -> void:
	var stream := _p.piss
	var speed := 3.0 / sqrt(2.0 * STANDING_NOZZLE / G)
	var pitch := deg_to_rad(-45.0)
	var deck := _box(base + Vector3.UP * (height - 0.1), Vector3(1.0, 0.2, 1.0))
	_p.global_position = base + Vector3.UP * (height + 0.01)
	_p.velocity = Vector3.ZERO
	_p.set_look(YAW, pitch)
	await _step(10)
	var nozzle := _p.global_position.y - base.y + STANDING_NOZZLE
	var vx := speed * cos(pitch)
	var vy := speed * sin(pitch)
	var flight := (vy + sqrt(vy * vy + 2.0 * G * nozzle)) / G
	var forward := 0.30 - 0.17
	var expected_x := _p.global_position.x + forward + vx * flight
	var at := stream._splash.global_position
	_max_rays = maxi(_max_rays, stream._rays)
	_check(stream._splash.emitting and absf(at.x - expected_x) < 0.03 and absf(at.y - base.y) < 0.02 and nozzle > 4.0,
		"jet from %.0f m reaches the ground" % height,
		"hit %s, expected x %.3f after %.2f s" % [at, expected_x, flight])
	deck.queue_free()
	await _step(2)


## Chord boundaries against an independent look at the parabola: few enough, close enough to the arc,
## containing the apex and the end of the flight.
func _check_plan() -> void:
	var stream := _p.piss
	var speed := 3.0 / sqrt(2.0 * STANDING_NOZZLE / G)
	var most := 0
	var worst := 0.0
	var apex_ok := true
	var end_ok := true
	for degrees in range(-90, 91, 3):
		var pitch := deg_to_rad(degrees)
		var v := Vector3(0, sin(pitch), -cos(pitch)) * speed
		var duration := (v.y + sqrt(v.y * v.y + 2.0 * G * 50.0)) / G
		stream._plan(v, duration)
		var times: PackedFloat64Array = stream._times
		most = maxi(most, times.size() - 1)
		end_ok = end_ok and absf(times[times.size() - 1] - duration) < 1.0e-3
		if v.y > 0.0:
			var found := false
			for t in times:
				found = found or absf(t - v.y / G) < 1.0e-6
			apex_ok = apex_ok and found
		for i in range(1, times.size()):
			var a := v * times[i - 1] + Vector3.DOWN * (0.5 * G * times[i - 1] * times[i - 1])
			var b := v * times[i] + Vector3.DOWN * (0.5 * G * times[i] * times[i])
			for k in range(1, 8):
				var t := lerpf(times[i - 1], times[i], k / 8.0)
				var p := v * t + Vector3.DOWN * (0.5 * G * t * t)
				worst = maxf(worst, Geometry3D.get_closest_point_to_segment(p, a, b).distance_to(p))
	_check(most <= 27 and worst <= 0.02 and apex_ok and end_ok,
		"chord plan: <= 27 chords, <= 2 cm off the arc, apex and end included",
		"%d chords, %.4f m" % [most, worst])


## Looking almost straight up the arc tops out at 3.269 m. Chords of equal length cut that peak,
## and a thin plate far along a rising arc must not be slipped through either.
func _check_curve() -> void:
	var stream := _p.piss
	var speed := 3.0 / sqrt(2.0 * STANDING_NOZZLE / G)
	var floor_y := _p.global_position.y
	var pitch := deg_to_rad(85.0)
	var apex := STANDING_NOZZLE + pow(speed * sin(pitch), 2.0) / (2.0 * G)
	_p.set_look(YAW, pitch)
	var ceiling := _box(_p.global_position + Vector3(0.7, apex + 0.5 - 0.009, 0), Vector3(6, 1, 6))
	await _step(4)
	_check(stream._splash.emitting and absf(stream._tip.y - (apex - 0.009)) < 0.003,
		"ceiling just below the apex (%.3f m) is hit" % apex, "tip.y %.4f" % stream._tip.y)
	ceiling.global_position.y = floor_y + apex + 0.5 + 0.01
	await _step(4)
	_check(stream._splash.emitting and absf(stream._tip.y) < 0.01,
		"ceiling just above the apex is cleared", "tip.y %.4f" % stream._tip.y)
	ceiling.queue_free()
	await _step(2)
	for spec: Array in [[25.0, 4.5], [60.0, 4.0]]:
		var angle := deg_to_rad(spec[0])
		var vx := speed * cos(angle)
		var run: float = spec[1] - 0.30
		var expected := STANDING_NOZZLE + tan(angle) * run - G * run * run / (2.0 * vx * vx)
		_p.set_look(YAW, angle)
		var plate := _box(_p.global_position + Vector3(0.0 + spec[1] + 0.025, 3.0, 0), Vector3(0.05, 8, 2))
		await _step(4)
		var depth := -stream._tip.z
		_check(stream._splash.emitting and absf(depth - spec[1]) < 0.003 and absf(stream._tip.y - expected) < 0.01,
			"5 cm plate at %.1f m on a +%.0f deg arc is hit" % [spec[1], spec[0]],
			"depth %.4f, y %.4f expected %.4f" % [depth, stream._tip.y, expected])
		plate.queue_free()
		await _step(2)
	_p.set_look(YAW)
	await _step(2)


func _puddle_size(p) -> float:
	return p.decal.size.x


## Standing on flat snow with the jet level, as in _check_range. Sizes are the decal's width.
## Returns the decal sizes sampled over `steps` ticks.
func _sample(p, steps: int) -> PackedFloat32Array:
	var sizes := PackedFloat32Array()
	for i in steps:
		await _step(1)
		sizes.append(_puddle_size(p))
	return sizes


func _monotonic(sizes: PackedFloat32Array) -> bool:
	for i in range(1, sizes.size()):
		if sizes[i] < sizes[i - 1] - 1.0e-6:
			return false
	return true


func _max_jump(sizes: PackedFloat32Array) -> float:
	var jump := 0.0
	for i in range(1, sizes.size()):
		jump = maxf(jump, absf(sizes[i] - sizes[i - 1]))
	return jump


## A puddle widens while the jet keeps hitting inside it, up to 3x, and only that one.
func _check_puddle() -> void:
	var stream := _p.piss
	var start := Effects.PISS_SIZE
	var limit := Effects.PISS_SIZE * Effects.PISS_MAX_GROWTH
	var home := _p.global_position
	_p.set_look(YAW)
	stream._puddles.clear()
	stream._splat_cd = 0.0
	await _step(3)
	_check(stream._puddles.size() == 1 and absf(_puddle_size(stream._puddles[0]) - start) < 0.1,
		"a fresh puddle starts at its base size", "%d puddles" % stream._puddles.size())
	var a = stream._puddles[0]
	var first := _puddle_size(a)
	var sizes := await _sample(a, 120)
	_check(_monotonic(sizes) and _max_jump(sizes) < 0.01 and sizes[-1] > first + 0.3 and sizes[-1] < limit
			and stream._puddles.size() == 1,
		"puddle widens smoothly while the jet hits it", "%.3f -> %.3f m, step %.4f" % [first, sizes[-1], _max_jump(sizes)])
	_check(absf(sizes[-1] - Effects.piss_size(a.age)) < 1.0e-5 and absf(Effects.piss_size(Effects.PISS_GROW_TIME) - limit) < 1.0e-5
			and Effects.piss_size(Effects.PISS_GROW_TIME * 3.0) == limit,
		"area grows linearly in time, the width capped at 3x")

	# 1.5 m to the side: outside the puddle, so a new one starts and the old one stops.
	var frozen := _puddle_size(a)
	_p.global_position = home + Vector3(0, 0, 1.5)
	_p.velocity = Vector3.ZERO
	await _step(25)
	var b = stream._puddles.back() if stream._puddles.size() > 1 else null
	_check(b != null and b != a and stream._puddles.size() == 2 and absf(_puddle_size(a) - frozen) < 1.0e-6
			and _puddle_size(b) >= start and _puddle_size(b) < start + 0.2 and absf(b.base.z - a.base.z - 1.5) < 0.2,
		"hit 1.5 m away: new puddle at base size, the old one stops",
		"old %.3f (was %.3f), new %.3f" % [_puddle_size(a), frozen, _puddle_size(b) if b else -1.0])

	# Back on the first puddle: it resumes and the second one stays as it was.
	var second := _puddle_size(b)
	_p.global_position = home
	_p.velocity = Vector3.ZERO
	sizes = await _sample(a, 60)
	_check(stream._puddles.size() == 2 and _puddle_size(a) > frozen + 0.05 and _monotonic(sizes)
			and absf(_puddle_size(b) - second) < 1.0e-6,
		"back on the old puddle: it grows again, the other stays",
		"%.3f -> %.3f m, other %.3f" % [frozen, _puddle_size(a), _puddle_size(b)])

	var biggest := 0.0
	var deepest := 0.0
	for i in 480:
		await _step(1)
		biggest = maxf(biggest, _puddle_size(a))
		deepest = maxf(deepest, a.decal.size.y)
	_check(absf(_puddle_size(a) - limit) < 1.0e-4 and biggest < limit + 1.0e-4 and deepest <= Effects.PISS_MAX_DEPTH + 1.0e-4
			and stream._puddles.size() == 2,
		"puddle stops at 3x the base size", "%.4f m of %.4f, depth %.3f" % [biggest, limit, deepest])

	# The jet stops: the puddle keeps its size. Look down at it for the picture.
	_key(KEY_F, false)
	await _step(4)
	var kept := _puddle_size(a)
	_p.set_look(YAW, deg_to_rad(-22.0))
	await _step(30)
	_check(is_equal_approx(_puddle_size(a), kept) and is_equal_approx(kept, limit),
		"stopped jet leaves the puddle at its size", "%.3f m" % kept)
	if not _captures.is_empty():
		# Only this puddle in the picture, not the trail of the earlier checks.
		for d in Effects._decals:
			d.visible = d == a.decal
		await _snap("puddle")
		for d in Effects._decals:
			d.visible = true
	_key(KEY_F, true)
	_p.set_look(YAW)
	await _step(30)


## A decal the pool handed to another stain is no longer a puddle and must not be widened.
func _check_puddle_pool() -> void:
	var stream := _p.piss
	stream._puddles.clear()
	stream._splat_cd = 0.0
	_p.set_look(YAW)
	await _step(3)
	_check(stream._puddles.size() == 1, "a puddle to take away", "%d" % stream._puddles.size())
	var old = stream._puddles[0]
	var decal: Decal = old.decal
	for i in Effects.MAX_DECALS:
		# A stain needs floor under it: fill the flat patch by the test spot (a row of 20 every 0.5 m).
		Effects.ground_splat(FLAT_SPOT + Vector3(-5.0 + 0.5 * (i % 20), 0.0, -5.0 + 0.5 * floorf(i / 20.0)))
	_check(not old.alive() and decal.get_meta(Effects.PISS_META, 0) == 0
			and not Effects.grow_piss(decal, old.serial, 5.0) and is_equal_approx(decal.size.x, 1.2),
		"a decal reused by the pool is no longer the puddle", "size %.2f" % decal.size.x)
	var taken: Vector3 = decal.size
	await _step(30)
	_check(decal.size == taken and stream._puddles.size() == 1 and stream._puddles[0] != old
			and _puddle_size(stream._puddles[0]) < Effects.PISS_SIZE + 0.2,
		"the jet starts a new puddle instead of widening the stolen decal")

	# Freed with the scene: nothing left to grow, and no errors.
	var fresh = stream._puddles[0]
	fresh.decal.free()
	_check(not fresh.alive(), "a freed decal is not a puddle")
	await _step(3)
	_check(not stream._puddles.has(fresh) and stream._puddles.size() == 1,
		"a freed decal is dropped from the list and replaced")


## Sliding changes the body, not the jet: same speed, nozzle height follows the crouched eye.
func _check_slide(speed: float) -> void:
	var stream := _p.piss
	var home := _p.global_position
	_p.set_look(YAW)
	_key(KEY_W, true)
	await _step(25)
	_key(KEY_CTRL, true)
	await _step(6)
	var held := stream._held
	await _step(2)
	var nozzle := _p._eye_y * NOZZLE
	var expected := speed * sqrt(2.0 * nozzle / G)
	_check(_p._sliding and _p.velocity.length() > 8.0 and stream.visible and stream._held > held and stream._splash.emitting
		and absf(stream._tip.y) < 0.01 and absf(_reach() - expected) < 0.05,
		"jet keeps its speed while sliding", "%.4f m, expected %.4f m, body %.1f m/s" % [_reach(), expected, _p.velocity.length()])
	_key(KEY_CTRL, false)
	_key(KEY_W, false)
	await _step(50)
	_p.global_position = home
	_p.velocity = Vector3.ZERO
	await _step(10)
	_check(stream.visible and stream._splash.emitting and not _p._sliding, "jet continues after the slide")


func _steps_and_slopes() -> void:
	var base := _p.global_position
	var step := _box(base + Vector3(1.6, 0.25, 0), Vector3(1.2, 0.5, 2))
	var high := _enemy(1.6)
	high.global_position.y += 0.5
	_aim_arc(high, "Head", 1.91)
	await _step(5)
	_check(_hit(high, "Head") and high.blinded, "arc to face on a 0.5 m step")
	high.queue_free()
	step.queue_free()
	await _step(3)

	var platform := _box(base + Vector3.UP * 0.35, Vector3(1.2, 0.7, 2))
	_p.global_position = base + Vector3.UP * 0.71
	_p.set_look(YAW)
	await _step(12)
	var lower_range := 3.0 * sqrt((STANDING_NOZZLE + 0.7) / STANDING_NOZZLE)
	_check(_p.piss._splash.emitting and absf(_reach() - lower_range) < 0.02 and absf(_p.piss._tip.y + 0.7) < 0.01,
		"level jet travels farther over a ledge", "%.4f m" % _reach())
	_p.set_look(YAW, deg_to_rad(-20))
	await _step(4)
	var below := _p.piss._splash.global_position - _p.global_position
	_check(_p.piss._splash.emitting and below.y < -0.65 and _reach() < lower_range,
		"downward jet reaches lower floor beyond ledge", str(below))
	platform.queue_free()
	await _check_drop(base, 5.0)
	await _check_drop(base, 12.0)
	_p.global_position = base + Vector3.UP * 0.7
	await _step(28)
	_p.set_look(YAW)
	var slope := _box(base + Vector3(1.5, 0.22, 0), Vector3(2.0, 0.15, 2))
	slope.rotation.z = deg_to_rad(20.0)
	await _step(5)
	var uphill := _p.piss._splash.global_position - _p.global_position
	var predicted := STANDING_NOZZLE * (1.0 - _reach() * _reach() / 9.0)
	_check(_p.piss._splash.emitting and uphill.y > 0.3 and absf(uphill.y - predicted) < 0.01,
		"20 degree slope intersects the unchanged level arc", str(uphill))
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
	# The visibility checks below assume the default vertical FOV, independent of the local save.
	_p._fov_base = 80.0
	var w := _p.weapons
	var stream := _p.piss
	_check(stream._loop.bus == "Effects" and AudioServer.get_bus_index("Effects") >= 0, "stream loop sits on the Effects bus", stream._loop.bus)
	await _step(4)
	_key(KEY_F, true)
	await _step(28)
	_check(not stream.visible and w.visible, "F ignored during phone call")
	_key(KEY_F, false)
	_d.skip_intro()
	# Measurements below expect ground at y=0 under the player: move to the flat spot and let it settle.
	_p.global_position = AkademTerrain.ground(FLAT_SPOT, 0.3)
	_p.velocity = Vector3.ZERO
	for i in 240:
		if _p.is_on_floor():
			break
		await _step(1)
	await _step(3)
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
	_check(stream._splash.emitting and _reach() >= 2.85 and _reach() <= 3.05 and Effects._decals.size() == 1,
		"level aim: a single stain at 3 m from nozzle", "%.4f m" % _reach())
	await _snap("level")
	get_tree().paused = true
	await get_tree().process_frame
	_check(stream._loop.stream_paused and not stream.visible and not stream._splash.is_visible_in_tree() and w.visible,
		"pause immediately hides ribbon and splash, pauses sound and shows gun")
	get_tree().paused = false
	_check(stream.visible and stream._splash.is_visible_in_tree() and not w.visible, "held F restores visuals before physics")
	await _step(3)
	_check(stream._loop.playing and not stream._loop.stream_paused, "sound resumes while F held")

	await _check_range()
	var low := _enemy(1.6)
	_p.set_look(YAW, deg_to_rad(-22.0))
	await _step(5)
	_check(_hit(low, "Leg_L") and not low.blinded, "leg splash only", str(stream._splash.global_position - _p.global_position))
	_p.set_look(YAW)
	await _step(5)
	_check(_hit(low, "Torso") and not low.blinded and absf(stream._tip.y - 0.85) < 0.02,
		"level shot hits belly without homing", str(stream._splash.global_position - _p.global_position))
	_aim(low.parts["Head"].to_global(Vector3(0, 0.165, -0.122)))
	await _step(4)
	_check(_hit(low, "Torso") and not low.blinded, "looking directly at eyes does not steer the jet up")
	low.queue_free()
	await _step(2)
	await _steps_and_slopes()
	_check_plan()
	await _check_curve()
	_check(_max_rays <= 32, "at most 32 rays per tick", "%d" % _max_rays)
	await _check_puddle()
	for dist: float in [1.5, 2.5, 3.5]:
		var face := _enemy(dist)
		# At close range aim for the lower face to keep the splash above the bottom of the screen.
		var height := 1.32 if dist == 1.5 else 1.38
		_aim_arc(face, "Head", height)
		await _step(6)
		_check(_hit(face, "Head") and absf(stream._tip.y - height) < 0.03 and face.state == Granny.S.BLIND,
			"arc hits face at %.1f m" % dist, "pitch %.1f deg, hit %s" % [rad_to_deg(_p.head.rotation.x), stream._tip])
		if dist <= 2.5:
			var eyes: Vector3 = face.parts["Head"].to_global(Vector3(0, 0.165, -0.122))
			_check(_p.camera.is_position_in_frustum(eyes) and _p.camera.is_position_in_frustum(stream._splash.global_position),
				"eyes and impact visible in first person at %.1f m" % dist)
		if dist == 2.5:
			await _snap("face_fps")
		face.queue_free()
		await _step(2)

	var stains := Effects._decals.size()
	var car := _box(_p.global_position + Vector3(0.9, 1.0, 0), Vector3(0.4, 1.8, 2.0), Game.LAYER_VEHICLE)
	await _step(3)
	var g := _enemy(1.6)
	_aim_arc(g)
	await _step(20)
	var impact := stream._splash.global_position - _p.global_position
	_check(not g.blinded and stream._splash.emitting and absf(impact.x - 0.7) < 0.01 and impact.y > 1.1,
		"vehicle shields face from the arc", str(impact))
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
	_check(not _d.arena_active and _d.arena_kills == 1
				# the next route point may already hold its grannies meeting
				and _d.alive_count() == _d._meeting.size(), "kill ends arena")
	_key(KEY_F, true)
	await _step(30)
	await _check_puddle_pool()
	_key(KEY_F, false)
	await _step(2)

	# The imported torso box reaches 1.54 m. Aim at 1.18 m, just below the head box.
	var upper := _enemy(1.6)
	upper.state = Granny.S.WANDER
	_aim_arc(upper, "Torso", 1.183)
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
	_p.set_look(YAW, deg_to_rad(20))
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
