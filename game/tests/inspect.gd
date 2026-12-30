extends Node
## Inspection of the shotgun and the AK (T) on the real main.tscn, input only through parse_input_event.
##   godot --headless --fixed-fps 60 --path game res://tests/inspect.tscn -- --skipintro
## Exit: 0 PASS, 1 a check failed or the player died, 2 tick or time limit.

const TestExit := preload("res://tests/test_exit.gd")
const MAX_TICKS := 9000
const MAX_WALL_MS := 150000

var _d: Director
var _p: Player
var _w: Weapons
var _checks := 0
var _failed := PackedStringArray()
var _done := false
var _t0 := 0
var _ticks := 0
var _held := {}
var _mouse_down := false


func _ready() -> void:
	process_priority = -1000
	Input.use_accumulated_input = false
	_t0 = Time.get_ticks_msec()
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	print("INSPECT test on main.tscn, display=%s" % DisplayServer.get_name())
	_run.call_deferred()


func _process(_delta: float) -> void:
	if _p:
		_p.invulnerable_until = Time.get_ticks_msec() / 1000.0 + 5.0
		if _p.is_dead:
			_fail_stop("player died", 1)
	if _t0 > 0 and Time.get_ticks_msec() - _t0 > MAX_WALL_MS:
		_fail_stop("wall-clock limit %d ms" % MAX_WALL_MS, 2)


func _fail_stop(msg: String, code: int) -> void:
	if not _done:
		_failed.append(msg)
		_finish(code)


# --- driver helpers ---------------------------------------------------------

func _step(n: int = 1) -> void:
	for i in n:
		if _done:
			return
		await get_tree().physics_frame
		_ticks += 1
		if _ticks > MAX_TICKS:
			_fail_stop("tick limit %d" % MAX_TICKS, 2)


func _wait_until(cond: Callable, max_ticks: int) -> bool:
	for i in max_ticks:
		if cond.call() or _done:
			break
		await _step(1)
	return cond.call()


func _key(code: Key, down: bool) -> void:
	if down == _held.has(code):
		return
	if down:
		_held[code] = true
	else:
		_held.erase(code)
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)


func _tap(code: Key) -> void:
	_key(code, true)
	await _step(2)
	_key(code, false)
	await _step(1)


func _mouse(down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	_mouse_down = down
	Input.parse_input_event(ev)


func _ready_to_look() -> bool:
	return _w._cooldown <= 0.0 and _w._switch_t <= 0.0


func _check(ok: bool, name: String, detail: String = "") -> void:
	if _done:
		return
	_checks += 1
	if not ok:
		_failed.append(name)
	print("[%5d ms] [%s] %s%s" % [Time.get_ticks_msec() - _t0, "PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])


func _finish(code: int) -> void:
	if _done:
		return
	for c in _held.keys():
		_key(c, false)
	if _mouse_down:
		_mouse(false)
	_done = true
	print("RESULT: %s (%d checks, %d failed)%s" % ["TIMEOUT" if code == 2 else "FAIL" if not _failed.is_empty() else "PASS", _checks, _failed.size(), ": " + ", ".join(_failed) if not _failed.is_empty() else ""])
	TestExit.quit(get_tree(), code, _p)


# --- test run ---------------------------------------------------------------

func _run() -> void:
	seed(11)   # the grannies stand the same way every time
	_d = Game.director as Director
	_p = Game.player as Player
	if _d == null or _p == null:
		_fail_stop("main.tscn did not set Game.director / Game.player", 1)
		return
	_w = _p.weapons
	_d._spawn_t = 1.0e9      # no random grannies
	_d._ambush_done = true
	await _step(3)
	if _d.phase == Director.Phase.INTRO:
		Audio.stop_all()
		_d._end_intro()
	await _wait_until(func() -> bool: return _d.phase != Director.Phase.INTRO, 180)
	await _wait_until(func() -> bool: return _p.is_on_floor(), 240)
	await _step(15)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	await _tap(KEY_3)
	_check(_w.current == 0, "slot 3 is empty before the pickup", "current %d" % _w.current)

	# 1. It ends by itself, a second T does not restart it; not on the scooter, not with the gun put away.
	for gun in 2:
		await _tap([KEY_1, KEY_2][gun])
		await _wait_until(_ready_to_look, 120)
		var from := _ticks
		await _tap(KEY_T)
		_check(_w._inspect_t >= 0.0 and _w.current == gun, "T starts the inspection of gun %d" % gun)
		await _step(60)
		var mid := _w._inspect_t
		await _tap(KEY_T)
		_check(_w._inspect_t >= mid, "a second T does not restart it")
		await _wait_until(func() -> bool: return _w._inspect_t < 0.0, 400)
		var length := float(_ticks - from) / Engine.physics_ticks_per_second
		_check(absf(length - _w.Poses.duration(gun)) < 0.15, "it ends by itself", "%.2f s" % length)
	_w.set_one_handed(true)
	await _wait_until(_ready_to_look, 120)
	await _tap(KEY_T)
	_check(_w._inspect_t < 0.0, "no inspection on the scooter")
	_w.set_one_handed(false)
	_w.set_holstered(true)
	await _tap(KEY_T)
	_check(_w._inspect_t < 0.0, "no inspection while holstered")
	_w.set_holstered(false)
	await _wait_until(_ready_to_look, 120)

	# 2. Shotgun inspection: a shot cancels it at once, a reload with an empty part cancels it (the pose blends),
	# a reload of a full gun does not, a weapon switch ends it.
	await _tap(KEY_1)
	await _wait_until(func() -> bool: return _w._switch_t <= 0.0, 60)
	await _wait_until(_ready_to_look, 60)
	await _tap(KEY_T)
	_check(_w._inspect_t >= 0.0 and _w.current == 0, "T starts the shotgun inspection")
	await _tap(KEY_R)
	await _step(2)
	_check(_w._inspect_t >= 0.0 and _w._reload_t < 0.0, "R with a full magazine does not interrupt the inspection")
	await _step(30)
	var m0 := _w.mags[0]
	_mouse(true)   # a click shorter than a tick: the shotgun takes it as a press
	_mouse(false)
	await _wait_until(func() -> bool: return _w.mags[0] < m0 or _done, 60)
	_check(_w._inspect_t < 0.0 and _w._inspect_out == 0.0 and _w.mags[0] == m0 - 1, "a shot ends the shotgun inspection at once, no blend",
		"mag %d -> %d inspect %.2f" % [m0, _w.mags[0], _w._inspect_t])
	# the pump runs after the shot: wait for it, then inspect again and switch away while it is going on
	await _wait_until(func() -> bool: return _w._pump_t < 0.0 and _w._cooldown <= 0.0, 120)
	await _tap(KEY_T)
	_check(_w._inspect_t >= 0.0, "T starts the shotgun inspection again")
	await _step(20)
	await _tap(KEY_2)
	_check(_w._inspect_t < 0.0 and _w.current == 1, "a weapon switch ends the inspection")
	await _wait_until(func() -> bool: return _w._switch_t <= 0.0, 60)

	# 3. AK inspection: a reload of a gun that is not full interrupts it and blends the pose.
	await _tap(KEY_2)
	await _wait_until(func() -> bool: return _w._switch_t <= 0.0, 60)
	await _wait_until(_ready_to_look, 60)
	_mouse(true)
	await _step(1)
	_mouse(false)
	await _wait_until(func() -> bool: return _w.mags[1] < 30 and _w._cooldown <= 0.0, 60)
	await _tap(KEY_T)
	_check(_w._inspect_t >= 0.0 and _w.current == 1, "T starts the AK inspection")
	await _step(60)
	var ak_rig = _w._rigs[1]
	var elbow_rest: Vector3 = _w._parts[1]["elbow_l"]
	var elbow_before: float = ak_rig._elbow.distance_to(elbow_rest)
	await _tap(KEY_R)
	_check(_w._inspect_t < 0.0 and _w._reload_t >= 0.0 and _w._inspect_out > 0.0, "R with a not full AK interrupts the inspection and blends the pose",
		"inspect %.2f reload %.2f blend %.3f" % [_w._inspect_t, _w._reload_t, _w._inspect_out])
	var elbow_blend: float = ak_rig._elbow.distance_to(elbow_rest)
	_check(elbow_blend > 0.0 and elbow_blend < elbow_before, "the left elbow is still returning during the blend")
	await _step(15)
	_check(ak_rig._elbow.is_equal_approx(elbow_rest), "the left elbow is back to normal after the blend")
	await _wait_until(func() -> bool: return _w._reload_t < 0.0, 600)
	# 4. The scooter, holstering and F end an inspection under way; every part is back in its place.
	for gun in 2:
		var info: Dictionary = _w._parts[gun]
		var rig = _w._rigs[gun]
		for how in ["scooter", "holster", "F"]:
			await _tap([KEY_1, KEY_2][gun])
			await _wait_until(func() -> bool: return _w._switch_t <= 0.0, 60)
			await _tap(KEY_T)
			await _step(118)   # the shotgun: the thumb in the port; the AK: the magazine before the eyes
			var under_way: bool = _w._inspect_t > 1.5
			match how:
				"scooter": _w.set_one_handed(true)
				"holster": _w.set_holstered(true)
				"F": _key(KEY_F, true)
			await _step(2)
			var parts_home: bool = rig.hand.transform.is_equal_approx(rig._rest)
			if info.has("pump"):
				parts_home = parts_home and info["pump"].position.is_equal_approx(info["pump_rest"])
			if info.has("mag"):
				parts_home = parts_home and rig.item.transform.is_equal_approx(rig._item_rest) and rig.item.visible
			_check(under_way and _w._inspect_t < 0.0 and parts_home, "%s ends the inspection of gun %d, its parts are in place" % [how, gun],
				"under way %s, inspect %.2f, home %s" % [under_way, _w._inspect_t, parts_home])
			if how == "scooter":
				_w.set_one_handed(false)
			elif how == "holster":
				_w.set_holstered(false)
			else:
				_key(KEY_F, false)
				await _wait_until(func() -> bool: return not _w._holstered, 240)
			await _wait_until(func() -> bool: return _w._switch_t <= 0.0, 60)
	_finish(0 if _failed.is_empty() else 1)
