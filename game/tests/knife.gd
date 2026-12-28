extends Node
## Нож (слот 3), осмотр (T) и пустой слот 4 на настоящем main.tscn, ввод только через parse_input_event.
##   godot --headless --fixed-fps 60 --path game res://tests/knife.tscn -- --skipintro
## Выход: 0 PASS, 1 провал проверки или смерть игрока, 2 лимит тиков или времени.
## Не проверяется тестом: что нож не вызывает Director.on_player_fired (у директора нет счётчика; см. weapons.gd).

const TestExit := preload("res://tests/test_exit.gd")
const KNIFE := 2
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
var _spawned: Array[Granny] = []
var _last_hit_t := -1.0   # the swing time at which the last swing's blow landed
var _last_started := false   # the last _swing() really started a swing


func _ready() -> void:
	process_priority = -1000
	Input.use_accumulated_input = false
	_t0 = Time.get_ticks_msec()
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	print("KNIFE test on main.tscn, display=%s" % DisplayServer.get_name())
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


func _can_swing() -> bool:
	return _w._swing_t < 0.0 and _w._cooldown <= 0.0 and _w._switch_t <= 0.0


## One swing: hold the button until the swing has started, release it, wait for the swing to end. Returns the
## swing's time of the blow (-1 if it landed nothing); _last_started tells whether a swing began at all.
func _swing() -> float:
	await _wait_until(_can_swing, 200)
	var n := _w.swing_count
	_mouse(true)
	await _step(1)
	_mouse(false)
	_last_hit_t = -1.0
	for i in 60:
		if _done or (_w._swing_t < 0.0 and _w.swing_count > n):
			break
		await _step(1)
		if _w._swing_hit and _last_hit_t < 0.0 and _w._swing_t >= 0.0:
			_last_hit_t = _w._swing_t
	_last_started = _w.swing_count > n
	return _last_hit_t


func _aim_at(point: Vector3) -> void:
	var to := point - _p.camera.global_position
	_p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))


## A still granny dist metres in front of the player, sight on her torso.
func _enemy(dist: float) -> Granny:
	var g := _spawn_at(dist, 0.0)
	await _step(3)
	var h: Area3D = g.hitboxes.get("Torso")
	var pt := g.global_position + Vector3.UP
	if h and h.get_child_count() > 0:
		pt = (h.get_child(0) as Node3D).global_position
	_aim_at(pt)
	await _step(2)
	return g


## A still granny dist metres ahead and side metres to the right (left if negative).
func _spawn_at(dist: float, side: float) -> Granny:
	var yaw := _p.rotation.y
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var g := _d.spawn_granny(_p.global_position + fwd * dist + right * side + Vector3.UP * 0.05, 1, Granny.S.AMBUSH)
	_spawned.append(g)
	return g


func _clear_grannies() -> void:
	for g in _spawned:
		if is_instance_valid(g):
			g.queue_free()
	_spawned.clear()
	await _step(3)


## All the damage a granny took, in the units of the blow: torso lost plus limbs lost (a limb's hp goes below zero).
func _damage(g: Granny) -> float:
	var d := Granny.TORSO_HP - g.torso_hp
	for part in g.limb_hp:
		d += Granny.LIMB_HP - float(g.limb_hp[part])
	return d


func _hurt(g: Granny) -> bool:
	return not g.is_alive() or not g.lost.is_empty() or g.torso_hp < Granny.TORSO_HP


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

	# 1. Slots and HUD. Slot 4 is empty until the special pickup; slot 3 is the knife, drawn in 0.3 s.
	await _tap(KEY_4)
	_check(_w.current == 0, "slot 4 is empty before the pickup", "current %d" % _w.current)
	await _tap(KEY_3)
	_check(_w.current == KNIFE, "slot 3 equips the knife", "current %d" % _w.current)
	_check(_w._switch_t > 0.0, "the knife is being drawn (switch timer running)", "switch %.2f" % _w._switch_t)
	_check(Game.hud._ammo.text == "∞" and Game.hud._weapon.text == "НОЖ M9", "HUD shows a plain ∞ and НОЖ M9 for the knife",
		"ammo '%s' name '%s'" % [Game.hud._ammo.text, Game.hud._weapon.text])
	_check(_w.mags[KNIFE] == 0, "the knife has no magazine")
	await _wait_until(func() -> bool: return _w._switch_t <= 0.0, 40)

	# 2. Reach: 4 m is out of range (2.5 m), a granny there takes nothing.
	var far := await _enemy(4.0)
	var hp_far := far.torso_hp
	await _swing()
	_check(_last_started and far.torso_hp == hp_far and not _hurt(far), "knife does not reach a granny at 4 m",
		"swing started %s, torso %.0f -> %.0f" % [_last_started, hp_far, far.torso_hp])

	# 3. A blow at 1.8 m: 55 to the torso, at the blow point 0.10 s into the swing, once per swing.
	await _clear_grannies()
	var near := await _enemy(1.8)
	var hp := near.torso_hp
	var t_hit := await _swing()
	_check(_damage(near) == Weapons.KNIFE_SLASH, "slash at 1.8 m takes %d" % int(Weapons.KNIFE_SLASH),
		"torso %.0f -> %.0f" % [hp, near.torso_hp])
	_check(t_hit >= 0.095 and t_hit <= 0.13, "the blow lands about 0.10 s into the swing", "at %.3f s" % t_hit)

	# 4. A wall between: the rays stop at it, the granny behind it is safe.
	await _clear_grannies()
	var yaw := _p.rotation.y
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var wall := StaticBody3D.new()
	wall.collision_layer = Game.LAYER_WORLD
	wall.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 2.4, 0.2)
	cs.shape = box
	wall.add_child(cs)
	add_child(wall)
	wall.global_position = _p.global_position + fwd * 1.0 + Vector3.UP * 1.35
	wall.rotation.y = yaw
	await _step(2)
	var behind := _spawn_at(1.8, 0.0)
	await _step(3)
	var hb: Area3D = behind.hitboxes.get("Torso")
	if hb and hb.get_child_count() > 0:
		_aim_at((hb.get_child(0) as Node3D).global_position)
	await _step(2)
	var hp_b := behind.torso_hp
	await _swing()
	_check(behind.torso_hp == hp_b and not _hurt(behind), "a wall stops the blade: the granny behind it is safe",
		"torso %.0f -> %.0f" % [hp_b, behind.torso_hp])
	wall.queue_free()
	await _clear_grannies()

	# 5. Three grannies in the fan: at most two are hit, one blow each.
	var mid := await _enemy(1.5)
	var left := _spawn_at(1.5, -0.6)
	var right := _spawn_at(1.5, 0.6)
	await _step(3)
	var mh: Area3D = mid.hitboxes.get("Torso")
	if mh and mh.get_child_count() > 0:
		_aim_at((mh.get_child(0) as Node3D).global_position)
	await _step(2)
	# The sight ray meets the middle granny's right arm before her torso (the arm stands in front from here), so the
	# blow may land on a limb: what counts is the damage each granny takes, a blow is 55 whatever part it reaches.
	await _swing()
	var hit_n := 0
	var one_blow := true
	for g in [mid, left, right]:
		var dmg := _damage(g)
		if dmg > 0.0:
			hit_n += 1
		if dmg != 0.0 and dmg != Weapons.KNIFE_SLASH:
			one_blow = false
	_check(hit_n >= 1 and hit_n <= 2 and one_blow and _damage(mid) == Weapons.KNIFE_SLASH,
		"one swing touches at most two grannies, one blow each (the middle one takes exactly one slash)",
		"hit %d of 3, damage %s" % [hit_n, [_damage(mid), _damage(left), _damage(right)]])
	await _clear_grannies()

	# 6. The arm goes off with one slash: 55 is over the arm's 30.
	var arm_g := await _enemy(1.4)
	var ah: Area3D = arm_g.hitboxes.get("Arm_R")
	if ah and ah.get_child_count() > 0:
		_aim_at((ah.get_child(0) as Node3D).global_position)
	await _step(2)
	await _swing()
	# the aim is at the right arm, but the nearer arm can take the ray: either arm, one arm, one blow
	var arms := arm_g.lost.keys().filter(func(k): return String(k).begins_with("Arm"))
	_check(arms.size() == 1 and _damage(arm_g) == Weapons.KNIFE_SLASH, "a slash takes one arm off in one blow",
		"lost %s, damage %.0f" % [arm_g.lost.keys(), _damage(arm_g)])
	await _clear_grannies()

	# 7. The chain: holding the button gives slash right to left, slash left to right, then a thrust, then again.
	_w._knife_idle = 1.0   # a long pause: the chain starts over
	await _wait_until(_can_swing, 200)
	var kinds: Array[int] = []
	var seen := _w.swing_count
	_mouse(true)
	for i in 90:
		await _step(1)
		if _w.swing_count != seen:
			seen = _w.swing_count
			kinds.append(_w._swing_kind)
	_mouse(false)
	await _wait_until(func() -> bool: return _w._swing_t < 0.0, 60)
	_check(kinds.size() >= 3 and kinds.slice(0, 3) == [0, 1, 2], "held button: slash, slash back, then the thrust", "kinds %s" % [kinds])
	_check(_w.mags[KNIFE] == 0, "swinging spends no ammo and starts no reload", "mag %d" % _w.mags[KNIFE])

	# 8. The thrust does 110: a granny with 100 torso dies to it.
	var th := await _enemy(1.5)
	_w._knife_n = 2   # the next swing is the thrust
	_w._knife_idle = 0.0
	await _swing()
	_check(not th.is_alive(), "the thrust kills a granny at 1.5 m", "torso %.0f" % th.torso_hp)
	await _clear_grannies()

	# 9. The reload key does nothing with the knife.
	await _tap(KEY_R)
	_check(_w._reload_t < 0.0 and not _w._reload_queued and _w.mags[KNIFE] == 0, "R does not start or queue a reload with the knife")

	# 10. Inspection (T): it ends by itself in about 5 s. T again during it, or within a second after, spins the knife.
	await _wait_until(_can_swing, 200)
	var t_start := _ticks
	await _tap(KEY_T)
	_check(_w._inspect_t >= 0.0, "T starts the knife inspection")
	_check(not _w._spinning, "the first T looks the knife over")
	await _wait_until(func() -> bool: return _w._inspect_t < 0.0, 400)
	var dur := float(_ticks - t_start) / Engine.physics_ticks_per_second
	_check(_w._inspect_t < 0.0 and dur > 4.8 and dur < 5.3, "the knife inspection ends on its own, about 5 s", "%.2f s" % dur)
	await _step(30)
	await _tap(KEY_T)
	_check(_w._spinning and _w._inspect_t >= 0.0, "T half a second after the inspection spins the knife")
	await _step(40)
	var t_mid := _w._inspect_t
	await _tap(KEY_T)
	_check(_w._spinning and _w._inspect_t >= t_mid, "T during the spin does not restart it")
	await _wait_until(func() -> bool: return _w._inspect_t < 0.0, 200)
	await _step(75)
	await _tap(KEY_T)
	_check(_w._inspect_t >= 0.0 and not _w._spinning, "after more than a second T looks the knife over again")
	await _step(60)
	await _tap(KEY_T)
	_check(_w._spinning and _w._inspect_t < 0.2, "T during the inspection starts the spin")
	# the wrist never goes round: the forearm stays within its bend of the hand
	var worst := 0.0
	for show in [_w.Poses.knife_inspect, _w.Poses.knife_spin]:
		var before: Transform3D = show.call(0.0)[0]
		for i in 200:
			var now: Transform3D = show.call(5.0 * i / 199.0)[0]
			worst = maxf(worst, before.basis.get_rotation_quaternion().angle_to(now.basis.get_rotation_quaternion()))
			before = now
	_check(worst < 0.5, "the hand turns smoothly in both shows", "%.2f rad in 25 ms at most" % worst)
	await _wait_until(func() -> bool: return _w._inspect_t < 0.0, 200)

	# 11. A swing clears the spin window and interrupts an inspection; T during a swing does nothing.
	await _swing()
	await _wait_until(_can_swing, 200)
	await _tap(KEY_T)
	_check(_last_started and _w._inspect_t >= 0.0 and not _w._spinning, "a swing after the show makes the next T inspect")
	await _step(30)
	_mouse(true)
	await _step(1)
	_mouse(false)
	await _step(1)
	_check(_w._inspect_t < 0.0 and _w._swing_t >= 0.0, "a swing ends the inspection at once", "inspect %.2f swing %.3f" % [_w._inspect_t, _w._swing_t])
	await _wait_until(_can_swing, 200)
	_mouse(true)
	await _step(1)
	await _tap(KEY_T)
	_mouse(false)
	_check(_w._inspect_t < 0.0 and _w._swing_t >= 0.0, "T during a swing does not start an inspection")
	await _wait_until(func() -> bool: return _w._swing_t < 0.0, 60)

	# 12. The scooter and holstering: no inspection; the scooter takes the shotgun out of the knife.
	await _wait_until(_can_swing, 200)
	_w.set_one_handed(true)
	_check(_w.current == 0, "on the scooter the knife goes away and the shotgun is in hand", "current %d" % _w.current)
	await _wait_until(func() -> bool: return _w._switch_t <= 0.0, 60)
	await _tap(KEY_T)
	_check(_w._inspect_t < 0.0, "no inspection on the scooter")
	_w.set_one_handed(false)
	_w.set_holstered(true)
	await _tap(KEY_T)
	_check(_w._inspect_t < 0.0, "no inspection while holstered")
	_w.set_holstered(false)
	await _wait_until(func() -> bool: return _w._switch_t <= 0.0, 60)
	await _tap(KEY_3)
	await _wait_until(func() -> bool: return _w._switch_t <= 0.0, 60)

	# 13. Shotgun inspection: a shot cancels it at once, a reload with an empty part cancels it (the pose blends),
	# a reload of a full gun does not, a weapon switch ends it.
	await _tap(KEY_1)
	await _wait_until(func() -> bool: return _w._switch_t <= 0.0, 60)
	await _wait_until(_can_swing, 60)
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
	await _tap(KEY_3)
	_check(_w._inspect_t < 0.0 and _w.current == KNIFE, "a weapon switch ends the inspection")
	await _wait_until(func() -> bool: return _w._switch_t <= 0.0, 60)

	# 14. AK inspection: a reload of a gun that is not full interrupts it and blends the pose.
	await _tap(KEY_2)
	await _wait_until(func() -> bool: return _w._switch_t <= 0.0, 60)
	await _wait_until(_can_swing, 60)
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
	await _tap(KEY_3)
	await _wait_until(func() -> bool: return _w._switch_t <= 0.0, 60)

	# 15. The scooter, holstering and F end an inspection under way; every part is back in its place.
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
	await _tap(KEY_3)
	await _wait_until(func() -> bool: return _w._switch_t <= 0.0, 60)

	# 16. Back on the knife with nothing going on.
	_check(_w.current == KNIFE and _w._swing_t < 0.0 and _w._inspect_t < 0.0, "back on the knife with nothing going on")
	_finish(0 if _failed.is_empty() else 1)
