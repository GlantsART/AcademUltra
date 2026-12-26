extends Node3D
## Headless-регрессия движения Player (отскок от стены, slide, суперрывок, dash, жёсткое падение).
##
## Запуск (из корня репозитория):
##   godot --headless --path game res://tests/movement_regression.tscn
## Код выхода: 0 — всё прошло, 1 — есть проваленные проверки, 2 — таймаут.
##
## Реальный Player крутится в реальных шагах физики на площадке (пол + стена).
## Ввод имитируется настоящими InputEventKey (Space / Shift / Ctrl / W / D) через
## Input.parse_input_event. Проверяется наблюдаемое состояние: velocity, is_on_floor/is_on_wall,
## dash_charges, а также звук (slam_snow, петля слайда), камера (провал головы при ударе) и частицы
## (эмиттеры слайда и SlamChunks/SlamPowder). Значения новых констант почти не используются —
## в основном сравнения «заметно больше/меньше» с контрольным прогоном.

const TestExit := preload("res://tests/test_exit.gd")
const WALL_FACE_X := 1.6      # плоскость стены, нормаль смотрит в -X
const PLAYER_RADIUS := 0.4
const TIMEOUT_S := 300.0      # общий лимит по реальному времени (раздел супербуста длинный)
const GAP := 3                # «небольшой интервал» между Space и Shift, в кадрах физики (~50 мс)
const SLIDE_FX := ["SlideLoop", "SlideChunksL", "SlideChunksR", "SlidePowder", "SlidePowderR"]  # дети игрока: петля + эмиттеры

var player: Player
var _held := {}
var _checks := 0
var _failed: PackedStringArray = []
var _t0 := 0
var _done := false


func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	Input.use_accumulated_input = false
	get_tree().create_timer(TIMEOUT_S, true, false, true).timeout.connect(_on_timeout)
	_build_world()
	player = Player.new()
	player.position = Vector3(0.0, 0.02, 0.0)
	add_child(player)
	player.controls_enabled = true
	player.set_look(0.0)  # yaw 0: вперёд = -Z, вправо = +X
	_run.call_deferred()


# ------------------------------------------------------------------ world

func _build_world() -> void:
	_add_box(Vector3(400.0, 2.0, 400.0), Vector3(0.0, -1.0, 0.0))                     # пол, верх y=0
	_add_box(Vector3(1.0, 40.0, 60.0), Vector3(WALL_FACE_X + 0.5, 20.0, 0.0))          # стена


func _add_box(size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1  # world
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	body.position = pos
	add_child(body)


# ------------------------------------------------------------------ driver helpers

func _step(n: int = 1) -> void:
	for i in n:
		if _done:
			return
		await get_tree().physics_frame
		if Time.get_ticks_msec() - _t0 > int(TIMEOUT_S * 1000.0):
			_on_timeout()


func _wait_until(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		if _done:
			return false
		await _step(1)
	return cond.call()


func _send_key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	ev.shift_pressed = code == KEY_SHIFT and pressed
	ev.ctrl_pressed = code == KEY_CTRL and pressed
	Input.parse_input_event(ev)


func _send_click(pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	Input.parse_input_event(ev)


func press(code: Key) -> void:
	if _held.has(code):
		return
	_held[code] = true
	_send_key(code, true)


func release(code: Key) -> void:
	if not _held.has(code):
		return
	_held.erase(code)
	_send_key(code, false)


func _release_all() -> void:
	for c in _held.keys():
		_send_key(c, false)
	_held.clear()


func _hspeed() -> float:
	return Vector2(player.velocity.x, player.velocity.z).length()


## Телепорт на землю + ожидание, пока игрок встанет и успокоится.
func _place(pos: Vector3) -> void:
	_release_all()
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.dash_charges = float(Player.DASH_CHARGES)
	await _step(2)
	await _wait_until(_cond_settled, 90)


## Телепорт в воздух (без ожидания приземления).
func _place_air(pos: Vector3) -> void:
	_release_all()
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.dash_charges = float(Player.DASH_CHARGES)
	await _step(2)


func _cond_settled() -> bool:
	return player.is_on_floor() and _hspeed() < 0.1


func _cond_floor() -> bool:
	return player.is_on_floor()


func _cond_stopped() -> bool:
	return _hspeed() < 0.5


func _cond_wall_air() -> bool:
	return player.is_on_wall() and not player.is_on_floor() and player.velocity.y < 0.5 and player.global_position.y > 0.6


func _cond_wall_hug() -> bool:
	return player.is_on_wall() and not player.is_on_floor()


# ------------------------------------------------------------------ reporting

func _section(title: String) -> void:
	print("== ", title, " ==")


func _check(ok: bool, name: String, detail: String = "") -> void:
	if _done:
		return
	_checks += 1
	if not ok:
		_failed.append(name)
	print("  [", "PASS" if ok else "FAIL", "] ", name, ("  (" + detail + ")") if detail != "" else "")


func _on_timeout() -> void:
	if _done:
		return
	print("TIMEOUT: test did not finish within ", TIMEOUT_S, " s")
	_failed.append("global timeout")
	_finish(2)


func _finish(code: int) -> void:
	if _done:
		return
	_release_all()
	_done = true
	print("------------------------------------------------------------")
	if code == 2:
		print("RESULT: TIMEOUT  (", _checks, " checks done)")
	elif _failed.is_empty():
		print("RESULT: PASS  (", _checks, "/", _checks, " checks)")
	else:
		print("RESULT: FAIL  (", _failed.size(), " of ", _checks, " checks failed)")
		for f in _failed:
			print("  - ", f)
	TestExit.quit(get_tree(), code, player)


# ------------------------------------------------------------------ test run

func _run() -> void:
	await _step(5)
	await _test_bindings()
	await _test_world_sanity()
	await _test_wall_bounce()
	await _test_slide()
	await _test_slide_combos()
	await _test_hard_landing()
	await _test_crouch_and_slide_inertia()
	await _test_dash()
	await _test_super_boost()
	_finish(1 if not _failed.is_empty() else 0)


func _action_has_key(action: String, code: Key) -> bool:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey and (e.physical_keycode == code or e.keycode == code):
			return true
	return false


func _test_bindings() -> void:
	_section("input bindings")
	var specs := [["jump", KEY_SPACE, "Space"], ["dash", KEY_SHIFT, "Shift"], ["slide", KEY_CTRL, "Ctrl"]]
	for s in specs:
		var action: String = s[0]
		var code: Key = s[1]
		var bound := InputMap.has_action(action) and _action_has_key(action, code)
		_check(bound, "binding %s = %s (InputMap)" % [action, s[2]])
		if not bound:
			continue
		# сквозная проверка: симулированная клавиша реально включает/выключает действие
		press(code)
		await _step(1)
		var down := Input.is_action_pressed(action)
		release(code)
		await _step(1)
		var up := not Input.is_action_pressed(action)
		_check(down and up, "key event drives action '" + action + "'", "pressed=%s, released=%s" % [down, up])


func _test_world_sanity() -> void:
	_section("test arena")
	await _place(Vector3(0.0, 0.02, 0.0))
	_check(player.is_on_floor(), "player stands on the floor", "pos y=%.2f" % player.global_position.y)
	var before := player.global_position
	press(KEY_W)
	await _step(20)
	release(KEY_W)
	var moved := before.distance_to(player.global_position)
	_check(moved > 0.5, "W moves the player (input simulation works)", "moved %.2f m" % moved)


# ------------------------------------------------------------------ wall bounce

## Прыжок с пола у стены (D зажат), ждём контакта со стеной в воздухе.
func _approach_wall() -> bool:
	await _place(Vector3(0.0, 0.02, 0.0))
	press(KEY_D)
	press(KEY_SPACE)
	await _step(1)
	release(KEY_SPACE)
	return await _wait_until(_cond_wall_air, 90)


## Тап по jump, 4 кадра наблюдения. «Отскок» = ушли от стены (vx<-1) и получили импульс вверх.
func _press_jump_sample() -> Dictionary:
	var vy0 := player.velocity.y
	var vy_max := -INF
	var vx_min := INF
	press(KEY_SPACE)
	for i in 4:
		await _step(1)
		if i == 0:
			release(KEY_SPACE)
		vy_max = maxf(vy_max, player.velocity.y)
		vx_min = minf(vx_min, player.velocity.x)
	release(KEY_SPACE)
	return {
		"vy0": vy0, "vy_max": vy_max, "vx_min": vx_min,
		"bounced": vx_min < -1.0 and vy_max > vy0 + 1.0,
	}


func _fmt_bounce(r: Dictionary) -> String:
	return "vy %.2f -> max %.2f, min vx %.2f" % [r["vy0"], r["vy_max"], r["vx_min"]]


## Возвращает игрока вплотную к стене в воздухе (для проверки «второго» отскока).
func _hug_wall_in_air() -> bool:
	var p := player.global_position
	player.global_position = Vector3(WALL_FACE_X - PLAYER_RADIUS - 0.01, maxf(p.y, 3.0), p.z)
	player.velocity.x = 0.0
	await _step(2)
	return await _wait_until(_cond_wall_hug, 20)


func _test_wall_bounce() -> void:
	_section("wall bounce")
	if not await _approach_wall():
		_check(false, "reach the wall in the air", "no airborne wall contact before landing")
		return
	var r1 := await _press_jump_sample()
	_check(bool(r1["bounced"]), "jump at wall in air -> bounce away + up", _fmt_bounce(r1))

	if not await _hug_wall_in_air():
		_check(false, "re-touch wall in the air (second bounce check)", "no wall contact")
	else:
		var r2 := await _press_jump_sample()
		_check(not bool(r2["bounced"]), "second jump at wall before landing -> no second bounce", _fmt_bounce(r2))

	release(KEY_D)
	var landed := await _wait_until(_cond_floor, 300)
	_check(landed, "player lands after bounce")
	if not landed:
		return

	if not await _approach_wall():
		_check(false, "reach the wall again after landing", "no airborne wall contact")
		return
	var r3 := await _press_jump_sample()
	_check(bool(r3["bounced"]), "after landing the bounce is available again", _fmt_bounce(r3))
	release(KEY_D)


# ------------------------------------------------------------------ slide (Ctrl)

func _fall_trial(slide: bool) -> Dictionary:
	await _place_air(Vector3(60.0, 150.0, 60.0))
	if slide:
		press(KEY_CTRL)
	await _step(15)
	var vy15 := player.velocity.y
	var airborne := not player.is_on_floor()
	release(KEY_CTRL)
	return {"vy15": vy15, "airborne": airborne}


## Падение с W; Ctrl зажат с начала. keep_ctrl=false (контроль): Ctrl отпускается в воздухе до приземления.
## На приземлении W отпускаем и через несколько кадров смотрим скорость на полу.
func _fall_landing_trial(keep_ctrl: bool) -> Dictionary:
	await _place_air(Vector3(60.0, 40.0, 100.0))
	press(KEY_W)
	press(KEY_CTRL)
	await _step(10)
	var airborne := not player.is_on_floor()
	if not keep_ctrl:
		release(KEY_CTRL)
	var landed := false
	for i in 300:
		await _step(1)
		if player.is_on_floor():
			landed = true
			break
	release(KEY_W)
	await _step(6)
	var sp_land := _hspeed()
	var on_floor := player.is_on_floor()
	release(KEY_CTRL)
	return {"airborne": airborne, "landed": landed, "sp_land": sp_land, "on_floor": on_floor}


func _ground_trial(slide: bool) -> Dictionary:
	await _place(Vector3(60.0, 0.02, 100.0))
	press(KEY_W)
	await _step(30)
	var run_speed := _hspeed()
	if slide:
		press(KEY_CTRL)
	await _step(2)
	release(KEY_W)
	await _step(12)
	var sp_a := _hspeed()
	var on_floor_a := player.is_on_floor()
	var fx_a := _slide_fx()
	await _step(10)
	var sp_b := _hspeed()
	release(KEY_CTRL)
	await _step(ceili(Player.SLIDE_FADE * Engine.physics_ticks_per_second) + 3)  # затухание петли прошло
	var fx_off := _slide_fx()
	var stopped := await _wait_until(_cond_stopped, 120)
	await _step(5)
	press(KEY_W)
	await _step(30)
	var run_after := _hspeed()
	release(KEY_W)
	return {
		"run": run_speed, "sp_a": sp_a, "sp_b": sp_b, "on_floor_a": on_floor_a,
		"stopped": stopped, "run_after": run_after, "fx_a": fx_a, "fx_off": fx_off,
	}


## Сколько из SLIDE_FX сейчас активно (петля играет / эмиттер излучает); -1, если какого-то узла нет вообще.
func _slide_fx() -> int:
	var n := 0
	for nm in SLIDE_FX:
		var node = player.get_node_or_null(nm)
		if node == null:
			return -1
		var on: bool = node.playing if node is AudioStreamPlayer else node.emitting
		n += 1 if on else 0
	return n


## Slide на ходу, затем controls_enabled=false: эффекты гаснут сразу и через 2 тика. Возвращает [до, сразу, позже].
func _slide_fx_cut_trial() -> Array:
	await _place(Vector3(60.0, 0.02, 100.0))
	press(KEY_W)
	await _step(25)
	press(KEY_CTRL)
	await _step(6)
	var before := _slide_fx()
	player.controls_enabled = false
	var now := _slide_fx()
	await _step(2)
	var later := _slide_fx()
	player.controls_enabled = true
	_release_all()
	await _wait_until(_cond_stopped, 120)
	return [before, now, later]


func _test_slide() -> void:
	_section("slide (Ctrl)")
	# звуки: slam_snow одиночный, петля скольжения зациклена на всю длину (в сэмплах, не в байтах данных)
	var slam := Audio.get_stream("slam_snow") as AudioStreamWAV
	_check(slam != null and slam.loop_mode == AudioStreamWAV.LOOP_DISABLED, "slam_snow is loaded and not looped")
	var sl := player.get_node_or_null("SlideLoop") as AudioStreamPlayer
	var lw: AudioStreamWAV = sl.stream as AudioStreamWAV if sl else null
	var want: float = lw.get_length() * lw.mix_rate if lw else 0.0
	_check(lw != null and lw.loop_mode == AudioStreamWAV.LOOP_FORWARD and want > 0.0
			and absf(lw.loop_end - want) <= maxf(16.0, want * 0.02),
		"SlideLoop loops over its whole length (loop_end ~ length * mix_rate)", "loop_end %d, expected ~%.0f" % [lw.loop_end if lw else -1, want])

	var fc := await _fall_trial(false)
	var fs := await _fall_trial(true)
	_check(bool(fs["airborne"]) and bool(fc["airborne"]), "fall test stays in the air", "arena height ok")
	_check(float(fs["vy15"]) < float(fc["vy15"]) - 1.0, "Ctrl in the air -> faster fall",
		"vy after 15 frames: slide %.2f vs normal %.2f" % [fs["vy15"], fc["vy15"]])

	var lc := await _fall_landing_trial(false)
	var ls := await _fall_landing_trial(true)
	_check(bool(ls["airborne"]) and bool(ls["landed"]) and bool(lc["landed"]), "fast fall from height ends on the floor",
		"landed: held %s, released %s" % [ls["landed"], lc["landed"]])
	_check(bool(ls["on_floor"]) and float(ls["sp_land"]) > float(lc["sp_land"]) + 2.0 and float(ls["sp_land"]) > 1.0,
		"fast fall with Ctrl held -> lands into a slide",
		"speed 6 frames after landing: Ctrl held %.2f vs released in air %.2f" % [ls["sp_land"], lc["sp_land"]])
	_check(float(lc["sp_land"]) < 1.0, "Ctrl released before landing -> no slide",
		"speed 6 frames after landing: %.2f" % lc["sp_land"])

	var gc := await _ground_trial(false)
	var gs := await _ground_trial(true)
	_check(float(gs["sp_a"]) > float(gc["sp_a"]) + 2.0 and bool(gs["on_floor_a"]), "Ctrl on the floor -> slides (keeps momentum)",
		"speed 0.2 s after releasing W: slide %.2f vs no slide %.2f" % [gs["sp_a"], gc["sp_a"]])
	_check(float(gs["sp_b"]) > 1.0, "slide keeps going while Ctrl is held",
		"speed 0.4 s after releasing W: %.2f (no slide: %.2f)" % [gs["sp_b"], gc["sp_b"]])
	_check(bool(gs["stopped"]), "release Ctrl -> slide ends (player stops)")
	var all_fx := SLIDE_FX.size()  # петля + все эмиттеры; в detail — число активных (-1: узел не найден)
	_check(gs["fx_a"] == all_fx, "sliding -> SlideLoop playing and all slide emitters on", "active %d of %d" % [gs["fx_a"], all_fx])
	_check(gc["fx_a"] == 0, "no slide -> slide effects stay off", "active %d" % gc["fx_a"])
	_check(gs["fx_off"] == 0, "release Ctrl + fade-out -> slide loop and emitters are off", "active %d" % gs["fx_off"])
	var cut := await _slide_fx_cut_trial()
	_check(cut == [all_fx, 0, 0], "controls_enabled=false mid-slide -> effects off at once and stay off",
		"active before / at once / +2 ticks: %s" % [cut])
	var base := float(gc["run"])
	_check(float(gs["run_after"]) > base * 0.8 and float(gs["run_after"]) < base * 1.2, "after slide normal walking speed returns",
		"walk %.2f, after slide %.2f" % [base, gs["run_after"]])


# ------------------------------------------------------------------ slide combos

## Слайд -> прыжок (Space) -> приземление. keep_ctrl=true: Ctrl удерживается всё время;
## false (контроль): Ctrl отпускается сразу после прыжка. W держим до приземления, на приземлении
## отпускаем и через несколько кадров смотрим скорость на полу.
func _slide_jump_trial(keep_ctrl: bool) -> Dictionary:
	await _place(Vector3(60.0, 0.02, 100.0))
	press(KEY_W)
	await _step(30)
	press(KEY_CTRL)
	await _step(12)
	press(KEY_SPACE)
	await _step(1)
	release(KEY_SPACE)
	if not keep_ctrl:
		release(KEY_CTRL)
	var vy_max := player.velocity.y
	var seen_air := false
	var landed := false
	for i in 150:
		await _step(1)
		vy_max = maxf(vy_max, player.velocity.y)
		if not player.is_on_floor():
			seen_air = true
		elif seen_air:
			landed = true
			break
	release(KEY_W)
	await _step(6)
	var sp_land := _hspeed()
	var on_floor := player.is_on_floor()
	release(KEY_CTRL)
	return {"vy_max": vy_max, "seen_air": seen_air, "landed": landed, "sp_land": sp_land, "on_floor": on_floor}


## Shift (рывок) на земле, во время рывка зажимаем Ctrl (hold_ctrl) и отпускаем W.
## Контроль (hold_ctrl=false): без Ctrl.
func _dash_slide_trial(hold_ctrl: bool) -> Dictionary:
	await _place(Vector3(-50.0, 0.02, 0.0))
	press(KEY_W)
	await _step(25)
	var walk := _hspeed()
	var peak := 0.0
	var sp_end := 0.0
	var on_floor_end := false
	for f in 40:
		if f == 0: press(KEY_SHIFT)
		if f == 1: release(KEY_SHIFT)
		if f == 3:
			release(KEY_W)
			if hold_ctrl:
				press(KEY_CTRL)
		await _step(1)
		if f < 9:
			peak = maxf(peak, _hspeed())
		if f == 36:
			sp_end = _hspeed()
			on_floor_end = player.is_on_floor()
	release(KEY_CTRL)
	var stopped := await _wait_until(_cond_stopped, 120)
	return {"walk": walk, "peak": peak, "sp_end": sp_end, "on_floor": on_floor_end, "stopped": stopped}


func _test_slide_combos() -> void:
	_section("slide combos")
	var jc := await _slide_jump_trial(false)
	var js := await _slide_jump_trial(true)
	_check(bool(js["seen_air"]) and float(js["vy_max"]) > 2.0 and bool(js["landed"]), "jump out of a slide works and lands",
		"max vy %.2f, in air: %s, landed: %s" % [js["vy_max"], js["seen_air"], js["landed"]])
	_check(bool(js["on_floor"]) and float(js["sp_land"]) > float(jc["sp_land"]) + 2.0 and float(js["sp_land"]) > 1.0,
		"hold Ctrl through the jump -> slide continues after landing",
		"speed 6 frames after landing: held %.2f vs Ctrl released in air %.2f" % [js["sp_land"], jc["sp_land"]])

	var dc := await _dash_slide_trial(false)
	var ds := await _dash_slide_trial(true)
	_check(float(ds["peak"]) > float(ds["walk"]) * 1.5, "Ctrl during a dash does not cancel the dash",
		"dash peak %.1f (walk %.1f)" % [ds["peak"], ds["walk"]])
	_check(bool(ds["on_floor"]) and float(ds["sp_end"]) > float(dc["sp_end"]) + 2.0 and float(ds["sp_end"]) > 1.0,
		"Shift + Ctrl held on the ground -> slide after the dash ends",
		"speed 0.6 s after dash start: with Ctrl %.2f vs without %.2f" % [ds["sp_end"], dc["sp_end"]])
	_check(bool(ds["stopped"]), "release Ctrl -> post-dash slide ends")


# ------------------------------------------------------------------ hard landing without WASD

## Жёсткое падение со 60 м (Ctrl нажат строго в воздухе, через ctrl_delay тиков) на чистой точке арены.
## mode: "w" — W зажат (контроль: слайд сохраняется), "still" — без WASD, "w_released" — W отпущен за ~3 тика до касания.
## После касания 17 тиков следим за XZ-скоростью и смещением от точки касания. ok = падение дошло до пола и осталось на нём.
func _hard_land_trial(mode: String, ctrl_delay: int) -> Dictionary:
	await _place(Vector3(-80.0, 0.02, 80.0))
	await _step(ceili(Player.SLIDE_COOLDOWN * Engine.physics_ticks_per_second) + 12)  # кулдаун слайда истёк
	Audio.stop_all()  # чужой звук удара не засчитается (микшер идёт не в такт physics)
	await _place_air(Vector3(-80.0, 60.0, 80.0))
	if mode != "still":
		press(KEY_W)
	await _step(ctrl_delay)
	press(KEY_CTRL)
	var dt := 1.0 / Engine.physics_ticks_per_second
	var snd_pre := _slam_sound_playing()
	var ok := not player.is_on_floor()
	var head_y := player.head.position.y  # камера на предыдущем тике
	var rel := 0  # тиков от отпускания W (в воздухе) до касания; 0 — не отпускали
	var air_speed := 0.0
	for i in 400:
		if mode == "w_released" and rel == 0 and player.velocity.y < -1.0 \
				and player.global_position.y + player.velocity.y * dt * 3.0 <= 0.0 and not player.is_on_floor():
			release(KEY_W)
			rel = 1
		await _step(1)
		rel += 1 if rel > 0 else 0
		if player.is_on_floor():
			break
		air_speed = _hspeed()
		head_y = player.head.position.y
	var snd := _slam_sound_playing()  # один скан, на первом тике касания
	var fx := _slam_fx()
	var dip := head_y - player.head.position.y
	var touch := player.global_position
	var sp0 := _hspeed()
	var max_sp := sp0
	var disp := 0.0
	for i in 17:
		await _step(1)
		max_sp = maxf(max_sp, _hspeed())
		disp = maxf(disp, Vector2(player.global_position.x - touch.x, player.global_position.z - touch.z).length())
	ok = ok and player.is_on_floor()
	_release_all()
	await _step(3)
	return {"ok": ok, "rel": rel, "air": air_speed, "sp0": sp0, "max_sp": max_sp, "disp": disp,
		"snd": snd, "snd_pre": snd_pre, "dip": dip, "fx": fx}


## Играет ли сейчас именно slam_snow среди AudioStreamPlayer-детей автолоада Audio.
func _slam_sound_playing() -> bool:
	var snd := Audio.get_stream("slam_snow")
	for ch in Audio.get_children():
		var ap := ch as AudioStreamPlayer
		if ap != null and ap.playing and ap.stream == snd:
			return true
	return false


## Сколько из SlamChunks / SlamPowder (one_shot) излучает сейчас; -1, если какого-то узла нет.
func _slam_fx() -> int:
	var n := 0
	for nm in ["SlamChunks", "SlamPowder"]:
		var e := player.get_node_or_null(nm) as CPUParticles3D
		if e == null:
			return -1
		n += 1 if e.emitting and e.one_shot else 0
	return n


func _fmt_land(r: Dictionary) -> String:
	return "air speed %.2f, speed at touch %.2f, max speed %.2f, max XZ shift %.2f m" % [r.air, r.sp0, r.max_sp, r.disp]


func _stays_put(r: Dictionary) -> bool:
	return r.ok and r.max_sp < 0.1 and r.disp < 0.1


func _test_hard_landing() -> void:
	_section("hard landing with Ctrl, no WASD")
	# контроль: с W слайд сохраняется (заодно доказывает, что проверка движение видит)
	var ctl := await _hard_land_trial("w", 0)
	_check(ctl.ok and ctl.sp0 > 2.0 and ctl.disp > 2.0, "control: W + Ctrl hard landing still slides", _fmt_land(ctl))

	var a := await _hard_land_trial("still", 0)
	_check(a.ok, "no WASD: hard fall reaches the floor with Ctrl pressed in the air")
	_check(_stays_put(a), "no WASD + Ctrl held after touch -> stays in place (no slide)", _fmt_land(a))
	_check(a.snd and not a.snd_pre, "hard landing plays slam_snow (not playing before the fall)", "at touch %s, before %s" % [a.snd, a.snd_pre])
	_check(a.dip > 0.1, "hard landing dips the camera on the first touch tick", "head y drop %.3f m" % a.dip)
	_check(a.fx == 2, "hard landing: SlamChunks and SlamPowder (one_shot) both emit on the first touch tick", "emitting %d of 2 (-1: node missing)" % a.fx)
	var b := await _hard_land_trial("still", 10)  # повтор: Ctrl снят, снова нажат только в падении
	_check(b.ok, "repeat: Ctrl pressed again only in the air, reaches the floor")
	_check(_stays_put(b), "repeat after release/re-press of Ctrl in the air -> stays in place", _fmt_land(b))

	var c := await _hard_land_trial("w_released", 0)  # W отпущен прямо перед касанием, скорость осталась
	_check(c.rel >= 2 and c.air > 3.0, "setup: W released in the air just before touch, residual speed remains", _fmt_land(c))
	_check(_stays_put(c), "no WASD at touch with residual speed + Ctrl -> no slide, stays at the touch point", _fmt_land(c))

	# сразу после той посадки (кулдаун слайда не тратился и ещё не мог истечь): W+Ctrl с места -> полный слайд
	press(KEY_W)
	press(KEY_CTRL)
	await _step(4)
	var fresh := _hspeed()
	var fresh_fx := _slide_fx()
	_release_all()
	await _step(3)
	_check(c.ok and fresh > Player.SLIDE_START * 0.9 and fresh_fx == SLIDE_FX.size(),
		"W+Ctrl from standstill right after the no-WASD hard landing -> full slide (cooldown not spent)",
		"speed %.2f (start boost %.1f, walk %.1f), slide effects on %d of %d" % [fresh, Player.SLIDE_START, Player.WALK, fresh_fx, SLIDE_FX.size()])


# ------------------------------------------------------------------ crouch in place / slide inertia

## Ctrl на месте без WASD после истечения кулдауна: присед без слайда; затем отпускание и сразу W+Ctrl.
func _crouch_still_trial() -> Dictionary:
	await _place(Vector3(100.0, 0.02, -100.0))
	await _step(ceili(Player.SLIDE_COOLDOWN * Engine.physics_ticks_per_second) + 12)  # кулдаун слайда истёк
	var stand_y := player.head.position.y
	var start := player.global_position
	var max_sp := 0.0
	var disp := 0.0
	var fx_bad := false
	var head_max := -INF  # голова в последних ~0.3 с (камера уже дошла до приседа)
	press(KEY_CTRL)
	for i in 40:
		await _step(1)
		max_sp = maxf(max_sp, _hspeed())
		disp = maxf(disp, Vector2(player.global_position.x - start.x, player.global_position.z - start.z).length())
		fx_bad = fx_bad or _slide_fx() != 0
		if i >= 20:
			head_max = maxf(head_max, player.head.position.y)
	var on_floor := player.is_on_floor()
	release(KEY_CTRL)
	await _step(25)
	var head_up := player.head.position.y
	press(KEY_W)  # кулдаун не тратился -> обычный слайд с буст-стартом
	press(KEY_CTRL)
	await _step(4)
	var fresh := _hspeed()
	var fresh_fx := _slide_fx()
	_release_all()
	await _step(3)
	return {"stand_y": stand_y, "head_max": head_max, "head_up": head_up, "max_sp": max_sp, "disp": disp,
		"fx_bad": fx_bad, "on_floor": on_floor, "fresh": fresh, "fresh_fx": fresh_fx}


## Ctrl уже зажат (присед на месте), затем W: только ходьба в приседе, без слайда.
func _crouch_walk_trial() -> Dictionary:
	await _place(Vector3(100.0, 0.02, -100.0))
	await _step(ceili(Player.SLIDE_COOLDOWN * Engine.physics_ticks_per_second) + 12)
	press(KEY_CTRL)
	await _step(20)
	press(KEY_W)
	var max_sp := 0.0
	var fx_bad := false
	for i in 40:
		await _step(1)
		max_sp = maxf(max_sp, _hspeed())
		fx_bad = fx_bad or _slide_fx() != 0
	var r := {"max_sp": max_sp, "sp": _hspeed(), "fx_bad": fx_bad, "head": player.head.position.y, "on_floor": player.is_on_floor()}
	_release_all()
	await _step(3)
	return r


## Слайд по реальному вводу при зажатом W. kind: "walk" — Ctrl на ходу; "dash" — Shift, Ctrl зажат во время рывка;
## "super" — Space+Shift в одном тике, Ctrl в середине суперрывка; "late" / "late_super" — то же, но Ctrl через 5 тиков
## после конца рывка / суперрывка (DASH_TIME / SUPER_TIME).
## Старт слайда = первый тик на полу, когда включились все эффекты слайда. speeds[0] — скорость на этом тике, дальше по
## одному значению на тик (пик самого рывка в выборку не попадает). Для "walk" ещё снимается выход из слайда через ~2 с.
func _slide_profile(kind: String) -> Dictionary:
	var tps := Engine.physics_ticks_per_second
	var n03 := roundi(0.3 * tps)
	var n06 := roundi(0.6 * tps)
	var is_super := kind.ends_with("super")
	var dashed := kind != "walk"
	var ctrl_tick := 0  # тик (от первого действия) нажатия Ctrl
	if kind.begins_with("late"):
		ctrl_tick = ceili((Player.SUPER_TIME if is_super else Player.DASH_TIME) * tps) + 5  # через 5 тиков после конца рывка
	elif dashed:
		ctrl_tick = 5 if is_super else 3  # в середине рывка
	await _place(Vector3(100.0, 0.02, 150.0))  # полный запас зарядов; дальше свободная полоса вдоль -Z
	await _step(ceili(Player.SLIDE_COOLDOWN * tps) + 12)
	press(KEY_W)
	await _step(25)
	var speeds: Array[float] = []
	var started := false
	for f in 150:
		if dashed and f == 0:
			press(KEY_SHIFT)
			if is_super:
				press(KEY_SPACE)
		if f == 1:
			release(KEY_SHIFT)
			release(KEY_SPACE)
		if f == ctrl_tick:
			press(KEY_CTRL)
		await _step(1)
		if not started and _slide_fx() == SLIDE_FX.size() and player.is_on_floor():
			started = true
		if started:
			speeds.append(_hspeed())
			if speeds.size() > n06:
				break
	var full := started and speeds.size() > n06
	var up := 0.0    # максимальный рост скорости за тик
	var drop := 0.0  # максимальное падение скорости за тик
	for i in range(1, speeds.size()):
		up = maxf(up, speeds[i] - speeds[i - 1])
		drop = maxf(drop, speeds[i - 1] - speeds[i])
	var r := {"started": started, "full": full, "v0": speeds[0] if started else 0.0,
		"v3": speeds[n03] if full else 0.0, "v6": speeds[n06] if full else 0.0, "up": up, "drop": drop}
	if kind == "walk" and full:
		await _step(ceili(2.0 * tps))  # W и Ctrl всё ещё зажаты: слайд должен перейти в ходьбу пригнувшись
		r["exit_sp"] = _hspeed()
		r["exit_fx"] = _slide_fx()
		r["exit_head"] = player.head.position.y
		r["exit_floor"] = player.is_on_floor()
	_release_all()
	await _step(3)
	return r


## Обычный рывок по D в стену, Ctrl в середине рывка (D и Ctrl держатся). После конца рывка вплотную к стене
## смотрим скорость и эффекты, затем отпускаем D+Ctrl и берём W+Ctrl вдоль стены. Кулдаун слайда ждём заранее.
func _wall_dash_trial() -> Dictionary:
	var tps := Engine.physics_ticks_per_second
	var dash_ticks := ceili(Player.DASH_TIME * tps)
	await _place(Vector3(-2.0, 0.02, 0.0))  # до контакта со стеной ~3.2 м < длины рывка 20 м/с * 0.18 с = 3.6 м
	await _step(ceili(Player.SLIDE_COOLDOWN * tps) + 12)
	press(KEY_D)
	var max_sp := 0.0
	var fx_bad := false
	var hug := true
	for f in dash_ticks + 25:
		if f == 0: press(KEY_SHIFT)
		if f == 1: release(KEY_SHIFT)
		if f == 5: press(KEY_CTRL)
		await _step(1)
		fx_bad = fx_bad or _slide_fx() != 0
		if f >= dash_ticks + 2:
			max_sp = maxf(max_sp, _hspeed())
			hug = hug and player.global_position.x > WALL_FACE_X - PLAYER_RADIUS - 0.1
	release(KEY_D)
	release(KEY_CTRL)
	await _step(3)
	press(KEY_W)
	press(KEY_CTRL)
	await _step(4)
	var fresh := _hspeed()
	var fresh_fx := _slide_fx()
	_release_all()
	await _step(3)
	return {"hug": hug, "max_sp": max_sp, "fx_bad": fx_bad, "fresh": fresh, "fresh_fx": fresh_fx}


func _fmt_prof(p: Dictionary) -> String:
	return "v0 %.2f, +0.3 s %.2f, +0.6 s %.2f, max rise/tick %.2f, max drop/tick %.2f" % [p["v0"], p["v3"], p["v6"], p["up"], p["drop"]]


func _test_crouch_and_slide_inertia() -> void:
	_section("crouch in place / slide inertia")
	var a := await _crouch_still_trial()
	_check(a.on_floor and a.max_sp < 0.1 and a.disp < 0.1 and not a.fx_bad,
		"Ctrl in place (no WASD, cooldown over) -> no movement and no slide effects for the whole period",
		"max speed %.2f, max shift %.2f m, effects ever on: %s" % [a.max_sp, a.disp, a.fx_bad])
	_check(a.stand_y - a.head_max > 0.4, "Ctrl in place -> crouch (head lower than standing)",
		"head y: standing %.2f, crouched %.2f" % [a.stand_y, a.head_max])
	_check(a.head_up > a.stand_y - 0.1, "release Ctrl -> head back to standing height", "head y %.2f (standing %.2f)" % [a.head_up, a.stand_y])
	_check(a.fresh > Player.SLIDE_START * 0.9 and a.fresh_fx == SLIDE_FX.size(),
		"W+Ctrl right after the crouch -> standard slide (cooldown not spent)", "speed %.2f (start boost %.1f), effects on %d of %d" % [a.fresh, Player.SLIDE_START, a.fresh_fx, SLIDE_FX.size()])
	var b := await _crouch_walk_trial()
	var crouch_top := Player.CROUCH_SPEED  # абсолютные м/с (5.0)
	_check(b.on_floor and not b.fx_bad and b.max_sp < crouch_top + 0.6 and b.sp > 3.0 and b.head < Player.EYE_HEIGHT - 0.4,
		"W while Ctrl already held -> only crouched walking, no slide",
		"max speed %.2f, now %.2f (crouch walk %.2f), head y %.2f" % [b.max_sp, b.sp, crouch_top, b.head])

	var kinds := {"walk": "slide on the move", "dash": "Shift + Ctrl held in the dash", "super": "Space+Shift, Ctrl mid super dash", "late": "Ctrl 5 ticks after dash end",
		"late_super": "Ctrl 5 ticks after super dash end"}
	var res := {}
	for k in kinds:
		var p := await _slide_profile(k)
		res[k] = p
		_check(p.started and p.full, "%s: slide really starts (all effects on, on the floor)" % kinds[k], _fmt_prof(p))
		_check(p.full and p.v3 < p.v0 - 0.3 and p.v6 < p.v3 - 0.3 and p.up < 0.25 and p.drop < 2.0,
			"%s: slide speed falls smoothly with W held" % kinds[k], _fmt_prof(p))
	var w: Dictionary = res["walk"]
	var d: Dictionary = res["dash"]
	var s: Dictionary = res["super"]
	var l: Dictionary = res["late"]
	_check(absf(w["v0"] - 12.0) <= 0.3, "standard slide on the move starts at ~12 (incl. first braking tick)", "standard %.2f" % w["v0"])
	_check(absf(d["v0"] - 16.0) <= 0.3, "Ctrl held through a plain dash -> slide starts at ~16", "in-dash %.2f" % d["v0"])
	_check(l["started"] and l["v0"] > w["v0"] and l["v0"] <= 16.05,
		"Ctrl 5 ticks after a plain dash -> inertia partly lost: above the standard slide, not above 16",
		"standard %.2f < late %.2f <= 16" % [w["v0"], l["v0"]])
	_check(absf(s["v0"] - 28.0) <= 0.5 and s["v0"] > d["v0"] + 1.5, "Ctrl in a super dash, W until landing -> slide starts at ~28, above the dash slide",
		"super %.2f vs dash %.2f" % [s["v0"], d["v0"]])
	var ls: Dictionary = res["late_super"]
	_check(ls["started"] and ls["v0"] > w["v0"] + 1.5 and ls["v0"] < s["v0"],
		"Ctrl just after the super dash ended (W until landing) -> slide start between standard and in-super slide",
		"standard %.2f < late super %.2f < super %.2f (standard + 1.5 margin)" % [w["v0"], ls["v0"], s["v0"]])
	var wd := await _wall_dash_trial()
	_check(wd.hug and wd.max_sp < 1.0 and not wd.fx_bad,
		"dash into the wall (D), Ctrl mid-dash -> at dash end speed is not restored, no slide emitters/sound",
		"at the wall: %s, max speed after dash end %.2f, effects ever on: %s" % [wd.hug, wd.max_sp, wd.fx_bad])
	_check(wd.fresh > Player.SLIDE_START * 0.9 and wd.fresh_fx == SLIDE_FX.size(),
		"after the wall dash: release D+Ctrl, W+Ctrl along the wall -> standard slide (cooldown not spent)",
		"speed %.2f (start boost %.1f), effects on %d of %d" % [wd.fresh, Player.SLIDE_START, wd.fresh_fx, SLIDE_FX.size()])
	_check(w.get("exit_floor", false) and w.get("exit_fx", -1) == 0 and w.get("exit_sp", 0.0) > 3.0 and w.get("exit_sp", 99.0) < crouch_top + 0.6
			and w.get("exit_head", 9.0) < Player.EYE_HEIGHT - 0.4,
		"standard slide with W+Ctrl held ends in crouched walking (effects off)",
		"speed %.2f (crouch walk %.2f), effects %d, head y %.2f" % [w.get("exit_sp", -1.0), crouch_top, w.get("exit_fx", -1), w.get("exit_head", -1.0)])


# ------------------------------------------------------------------ dash / super dash

## order: "dash" | "jump_dash" | "dash_jump" | "both" | "dash_late_jump". Тап Space/Shift, второй — через GAP кадров;
## "both" — оба в одном тике физики.
func _dash_trial(order: String, charges: float) -> Dictionary:
	await _place(Vector3(-50.0, 0.02, 0.0))
	press(KEY_W)
	await _step(25)
	var walk := _hspeed()
	player.dash_charges = charges
	var c0 := player.dash_charges
	var after := c0
	var min_c := c0
	var peak := 0.0
	var vy_max := 0.0
	var late_f := ceili(Player.DASH_TIME * Engine.physics_ticks_per_second) + GAP
	for f in 45:
		match order:
			"dash":
				if f == 0: press(KEY_SHIFT)
				if f == 1: release(KEY_SHIFT)
			"both":
				if f == 0:
					press(KEY_SPACE)
					press(KEY_SHIFT)
				if f == 1:
					release(KEY_SPACE)
					release(KEY_SHIFT)
			"jump_dash":
				if f == 0: press(KEY_SPACE)
				if f == 1: release(KEY_SPACE)
				if f == GAP: press(KEY_SHIFT)
				if f == GAP + 1: release(KEY_SHIFT)
			"dash_jump":
				if f == 0: press(KEY_SHIFT)
				if f == 1: release(KEY_SHIFT)
				if f == GAP: press(KEY_SPACE)
				if f == GAP + 1: release(KEY_SPACE)
			"dash_late_jump":  # Space через GAP тиков после конца обычного рывка
				if f == 0: press(KEY_SHIFT)
				if f == 1: release(KEY_SHIFT)
				if f == late_f: press(KEY_SPACE)
				if f == late_f + 1: release(KEY_SPACE)
		await _step(1)
		peak = maxf(peak, _hspeed())
		vy_max = maxf(vy_max, player.velocity.y)
		min_c = minf(min_c, player.dash_charges)
		if f == GAP + 3:
			after = player.dash_charges
	var sp_end := _hspeed()  # конец 45 кадров, W всё ещё зажат, Ctrl не нажимался
	_release_all()
	return {"walk": walk, "c0": c0, "spent": c0 - after, "min_c": min_c, "peak": peak, "vy_max": vy_max, "sp_end": sp_end}


func _fmt_dash(r: Dictionary) -> String:
	return "peak speed %.1f (walk %.1f), charges spent %.2f, min charges %.2f, max vy %.2f" % [r["peak"], r["walk"], r["spent"], r["min_c"], r["vy_max"]]


func _test_dash() -> void:
	_section("dash / super dash")
	var mx := float(Player.DASH_CHARGES)
	var n := await _dash_trial("dash", mx)
	var peak_n := float(n["peak"])
	_check(peak_n > float(n["walk"]) * 1.5 and absf(peak_n - 20.0) <= 0.5, "plain Shift -> dash is much faster than walking (~20 m/s)", _fmt_dash(n))
	_check(float(n["spent"]) > 0.7 and float(n["spent"]) < 1.2, "plain dash costs one charge", _fmt_dash(n))

	for order in ["jump_dash", "dash_jump"]:
		var label := "Space then Shift" if order == "jump_dash" else "Shift then Space"
		var s := await _dash_trial(order, mx)
		_check(float(s["spent"]) > 1.7 and float(s["spent"]) < 2.2, "super dash (" + label + ") costs two charges", _fmt_dash(s))
		_check(float(s["peak"]) > peak_n * 1.05, "super dash (" + label + ") is faster than plain dash",
			"super peak %.1f vs plain %.1f" % [s["peak"], peak_n])

	var b := await _dash_trial("both", mx)
	_check(float(b["spent"]) > 1.7 and float(b["spent"]) < 2.2, "super dash (Space+Shift in the same tick) costs two charges", _fmt_dash(b))
	_check(float(b["peak"]) > peak_n * 1.05 and absf(float(b["peak"]) - 28.0) <= 0.5, "super dash (Space+Shift in the same tick) is faster than plain dash (~28 m/s)",
		"super peak %.1f vs plain %.1f" % [b["peak"], peak_n])
	_check(float(b["sp_end"]) <= Player.WALK + 0.5 and float(b["sp_end"]) >= Player.WALK - 0.5,
		"super dash without Ctrl: after 45 frames with W held the player moves at about walking speed",
		"speed %.2f (walk %.2f, allowed %.2f..%.2f)" % [b["sp_end"], Player.WALK, Player.WALK - 0.5, Player.WALK + 0.5])
	_check(float(b["vy_max"]) > 2.0, "super dash (Space+Shift in the same tick) lifts the player",
		"max vy %.2f (plain dash: %.2f)" % [b["vy_max"], n["vy_max"]])

	var lj := await _dash_trial("dash_late_jump", mx)  # прыжок после обычного рывка не должен превращаться в суперрывок
	_check(float(lj["spent"]) > 0.7 and float(lj["spent"]) < 1.2 and float(lj["min_c"]) > mx - 1.2 and float(lj["vy_max"]) > 2.0,
		"plain dash, Space %d ticks after it ends -> normal jump, one charge" % GAP, _fmt_dash(lj))
	_check(float(lj["sp_end"]) <= Player.WALK + 0.5 and float(lj["sp_end"]) >= Player.WALK - 0.5,
		"plain dash + late jump: after 45 frames with W held the player moves at about walking speed (no super-dash carry)",
		"speed %.2f (walk %.2f, allowed %.2f..%.2f)" % [lj["sp_end"], Player.WALK, Player.WALK - 0.5, Player.WALK + 0.5])

	for charges in [1.0, 1.5]:
		for order in ["jump_dash", "dash_jump"]:
			var label := "Space then Shift" if order == "jump_dash" else "Shift then Space"
			var r := await _dash_trial(order, charges)
			_check(float(r["spent"]) <= 1.2 and float(r["min_c"]) >= -0.05 and float(r["peak"]) <= peak_n * 1.05,
				"not enough charges (%.1f), %s -> no super dash, charges not negative" % [charges, label], _fmt_dash(r))

	for order in ["jump_dash", "dash_jump"]:
		var label := "Space then Shift" if order == "jump_dash" else "Shift then Space"
		var z := await _dash_trial(order, 0.5)
		_check(float(z["spent"]) <= 0.05 and float(z["peak"]) <= float(z["walk"]) * 1.3 + 0.5,
			"no full charge (0.5), %s -> no dash at all" % label, _fmt_dash(z))


# ------------------------------------------------------------------ супербуст с выстрелом дробовика под ноги

const NO_SHOT := -999
const BOOST_DEG := 60.0       # дробовик смотрит вниз под этим углом от горизонта
const BOOST_TICK := 12        # тик первого Shift; Space, выстрелы и второй Shift считаются от него
const BOOST_TICKS := 150      # достаточно, чтобы приземлиться после буста

## Опыт (W зажата). Space на тике BOOST_TICK + sp, Shift на BOOST_TICK (и на BOOST_TICK + dash2, если задан),
## выстрелы на BOOST_TICK + sh и BOOST_TICK + sh2; NO_SHOT — ничего не делать. at и yaw — старт и направление взгляда.
## Возвращает пик подъёма, дальность до приземления от старта, конечный x, заряды, потраченные к 18 тику, число выстрелов.
func _boost_trial(sp: int, sh: int, sh2 := NO_SHOT, dash2 := NO_SHOT, at := Vector3(-50.0, 0.02, 0.0), yaw := 0.0) -> Dictionary:
	await _place(at)
	player.set_look(yaw, -deg_to_rad(BOOST_DEG))
	player.weapons.mags[0] = 6
	player.weapons._cooldown = 0.0
	player.weapons._reload_t = -1.0
	var mag0: int = player.weapons.mags[0]
	var start := player.global_position
	var rise := 0.0
	var land := -1.0
	var air := false
	var spent := 0.0
	var v2 := Vector3.ZERO
	press(KEY_W)
	for f in BOOST_TICKS:
		if f == BOOST_TICK:
			# measured from the first Shift: a shot before it has already lifted him, the boost is what follows
			start = player.global_position
		if f == BOOST_TICK or f == BOOST_TICK + dash2:
			_send_key(KEY_SHIFT, true)
		if f == BOOST_TICK + 1 or f == BOOST_TICK + dash2 + 1:
			_send_key(KEY_SHIFT, false)
		if f == BOOST_TICK + sp:
			_send_key(KEY_SPACE, true)
		if f == BOOST_TICK + sp + 1:
			_send_key(KEY_SPACE, false)
		if f == BOOST_TICK + sh:
			_send_click(true)
		if f == BOOST_TICK + sh + 1:
			_send_click(false)
		if f == BOOST_TICK + sh2:
			_send_click(true)
		if f == BOOST_TICK + sh2 + 1:
			_send_click(false)
		await _step(1)
		if f >= BOOST_TICK:
			var p := player.global_position
			rise = maxf(rise, p.y - start.y)
			if not player.is_on_floor():
				air = true
			elif air and land < 0.0:
				land = Vector2(p.x - start.x, p.z - start.z).length()
		if f == BOOST_TICK + 2:
			v2 = player.velocity   # the boost itself: a push adds to this speed once
		if f == BOOST_TICK + 18:
			spent = 3.0 - player.dash_charges
	release(KEY_W)
	return {"rise": rise, "land": land, "spent": spent, "end_x": player.global_position.x, "v2": v2,
		"fired": mag0 - player.weapons.mags[0]}


func _fmt_boost(r: Dictionary) -> String:
	var v: Vector3 = r["v2"]
	return "rise %.2f, landing %.2f, end x %.2f, charges spent %.2f, shots %d, speed 2 ticks in %s" % [r["rise"], r["land"], r["end_x"], r["spent"], r["fired"], v]


## Тот же буст: скорость через два тика после начала рывка совпадает до 0.05 м/с (удвоенный толчок дал бы +6 м/с),
## подъём в пределах 0.2 м. Дальность не сравниваем: полёт до рывка поднимает и сдвигает стартовую точку.
func _same_boost(a: Dictionary, b: Dictionary) -> bool:
	var dv: Vector3 = (a["v2"] as Vector3) - (b["v2"] as Vector3)
	return dv.length() <= 0.05 and absf(float(a["rise"]) - float(b["rise"])) <= 0.2


## Выстрел под ноги, пришедший не позже INPUT_WINDOW (6 тиков) до рывка, даёт тот же буст, что выстрел в первом тике рывка,
## и добавляется один раз (без удвоения). Дальше окна — как раньше, без буста. Space за 7 тиков — обычный рывок.
func _test_super_boost() -> void:
	_section("super boost: shotgun blast at the feet with Space + Shift")
	var base := await _boost_trial(0, NO_SHOT)
	_check(float(base["spent"]) >= 1.6 and float(base["spent"]) <= 2.1, "Space + Shift without a shot costs two charges",
		_fmt_boost(base))
	for sp in [-6, -3, 0, 3, 6]:
		var ref := await _boost_trial(sp, 0)  # эталон: выстрел в тот же тик, что Shift
		_check(float(ref["rise"]) > float(base["rise"]) + 2.0 and float(ref["spent"]) >= 1.6,
			"shot in the dash's first tick -> full boost (Space at tick %d)" % sp, _fmt_boost(ref))
		for sh in [-6, -4, -2, -1]:
			var r := await _boost_trial(sp, sh)
			_check(_same_boost(r, ref) and float(r["spent"]) >= 1.6 and float(r["spent"]) <= 2.1 and int(r["fired"]) == 1,
				"shot %d ticks before Shift (Space at tick %d): same full boost as the first tick, once" % [-sh, sp],
				"%s; reference %s" % [_fmt_boost(r), _fmt_boost(ref)])
	var early := await _boost_trial(0, -8)
	_check(absf(float(early["land"]) - float(base["land"])) <= 0.05 * float(base["land"]) and float(early["spent"]) >= 1.6,
		"shot 8 ticks before Shift (outside the window): no boost", "%s; without shot %s" % [_fmt_boost(early), _fmt_boost(base)])
	var late_space := await _boost_trial(-7, 0)
	_check(float(late_space["spent"]) >= 0.6 and float(late_space["spent"]) <= 1.1 and float(late_space["land"]) < float(base["land"]),
		"Space 7 ticks before Shift (outside the window): plain dash, one charge", _fmt_boost(late_space))

	# обычный рывок (без Space): выстрел за 3 тика берётся так же, как в первом тике, и стоит один заряд
	var plain_ref := await _boost_trial(NO_SHOT, 0)
	var plain_pre := await _boost_trial(NO_SHOT, -3)
	_check(float(plain_pre["spent"]) >= 0.6 and float(plain_pre["spent"]) <= 1.1 and _same_boost(plain_pre, plain_ref),
		"plain dash, shot 3 ticks before: one charge, same boost as the shot in the dash's first tick",
		"%s; reference %s" % [_fmt_boost(plain_pre), _fmt_boost(plain_ref)])

	# два выстрела подряд: второй попадает под откат (0.82 с), импульс один
	var one := await _boost_trial(0, -4)
	var two := await _boost_trial(0, -4, -2)
	_check(int(two["fired"]) == 1 and _same_boost(two, one), "two shots 2 ticks apart: the second is blocked, one push",
		"%s; one shot %s" % [_fmt_boost(two), _fmt_boost(one)])

	# рывок в стену: W к стене (yaw -90°), взгляд в ту же сторону, так что выстрел толкает от стены; до рывка и в его первом тике одинаково
	var wall_at := Vector3(-2.0, 0.02, 0.0)
	var wall_ref := await _boost_trial(NO_SHOT, 0, NO_SHOT, NO_SHOT, wall_at, -PI * 0.5)
	var wall_pre := await _boost_trial(NO_SHOT, -3, NO_SHOT, NO_SHOT, wall_at, -PI * 0.5)
	_check(_same_boost(wall_pre, wall_ref) and absf(float(wall_pre["end_x"]) - float(wall_ref["end_x"])) <= 0.05,
		"dash into a wall, shot 3 ticks before: same result as in the first tick (stops at the wall, no extra push)",
		"%s; reference %s" % [_fmt_boost(wall_pre), _fmt_boost(wall_ref)])

	# рывок во время рывка: выстрел в первом рывке за 2 тика до второго Shift переходит во второй рывок, как выстрел в его первом тике
	var redash_ref := await _boost_trial(NO_SHOT, 5, NO_SHOT, 5)
	var redash := await _boost_trial(NO_SHOT, 3, NO_SHOT, 5)
	_check(_same_boost(redash, redash_ref), "shot in a running dash 2 ticks before a second dash: the second dash takes it, once",
		"%s; reference %s" % [_fmt_boost(redash), _fmt_boost(redash_ref)])
