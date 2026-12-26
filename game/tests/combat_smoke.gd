extends Node
## Smoke-тест боя на реальном main.tscn (графика и --headless), ввод только через parse_input_event.
##   godot --path game res://tests/combat_smoke.tscn [-- --skipintro] [--captures=C:/tmp/cs_]
## Выход: 0 PASS, 1 провал/смерть игрока, 2 лимит кадров/времени. Снимки (не в headless):
## <префикс>first|enemy|snowshot|impact|enemy_ak|slide.png. Нужна открытая площадка по +X от спавна.
## Враги — настоящие Granny в AMBUSH, игрок неуязвим, случайных бабок нет. Замеры печатаются, порогов нет.

const TestExit := preload("res://tests/test_exit.gd")
const MAX_TICKS := 2700      # лимит физических кадров (45 с игрового времени)
const MAX_WALL_MS := 90000   # лимит реального времени после загрузки main.tscn

var _d: Director
var _p: Player
var _w: Weapons
var _cap := ""
var _held := {}
var _mouse_down := false
var _checks := 0
var _failed := PackedStringArray()
var _done := false
var _t0 := 0
var _ticks := 0
var _last_us := 0
var _skip_dt := 0            # кадры со снимком PNG не считаются
var _measure := false
var _gap_pre := 0.0          # макс. длительность кадра до первого выстрела, мс
var _gap_post := 0.0         # и после него
var _click_us := 0
var _resp: Array[float] = [] # время от клика до изменения ammo, мс
var _last_mag := {}
var _shots := 0
var _fx := {}                # эффекты в момент последнего выстрела
var _snap_next := ""         # метка снимка для ближайшего выстрела

func _ready() -> void:
	process_priority = -1000   # замеры и страховка идут раньше остальных узлов
	Input.use_accumulated_input = false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--captures="):
			_cap = a.substr(11)
	if _cap != "" and DisplayServer.get_name() == "headless":
		print("CAPTURES off: headless has no rendered viewport")
		_cap = ""
	elif _cap.get_base_dir() != "":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_cap.get_base_dir()))
	var t := Time.get_ticks_msec()
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	_t0 = Time.get_ticks_msec()
	print("SMOKE %s, display=%s, main.tscn built in %d ms, captures=%s" % [Engine.get_version_info()["string"], DisplayServer.get_name(), _t0 - t, _cap if _cap != "" else "off"])
	_run.call_deferred()

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_us > 0 and _measure:
		var dt := 0.0 if _skip_dt > 0 else (now - _last_us) / 1000.0
		if _shots == 0:
			_gap_pre = maxf(_gap_pre, dt)
		else:
			_gap_post = maxf(_gap_post, dt)
	_skip_dt = maxi(_skip_dt - 1, 0)
	_last_us = now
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

func _wait(sec: float) -> void:
	await _step(maxi(1, ceili(sec * Engine.physics_ticks_per_second)))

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
	ev.ctrl_pressed = code == KEY_CTRL and down
	Input.parse_input_event(ev)

func _tap(code: Key) -> void:
	_key(code, true)
	await _step(2)
	_key(code, false)

func _mouse(down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	_mouse_down = down
	if down:
		_click_us = Time.get_ticks_usec()
	Input.parse_input_event(ev)

## Клик короче одного тика: нажал и тут же отпустил, без ожидания между событиями. Каким путём Weapons
## его примет (just_pressed или иначе) тест не утверждает — проверяется только результат: ammo изменился.
## snap — метка снимка, он запускается из _on_ammo в кадре срабатывания ammo_changed.
func _click(snap := "") -> bool:
	await _wait_until(_can_fire, 150)
	var n := _shots
	var fired := func() -> bool: return _shots > n
	_snap_next = snap
	_mouse(true)
	_mouse(false)
	var ok := await _wait_until(fired, 30)
	_snap_next = ""
	return ok

func _can_fire() -> bool:
	return _w._cooldown <= 0.0 and _w._switch_t <= 0.0 and _w._reload_t < 0.0

func _on_floor() -> bool:
	return _p.is_on_floor()

func _hspeed() -> float:
	return Vector2(_p.velocity.x, _p.velocity.z).length()

func _snap(label: String, delay := 0.0) -> void:
	if _cap == "" or _done:
		return
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := ERR_UNAVAILABLE if img == null or img.is_empty() else img.save_png(_cap + label + ".png")
	print("CAPTURE %s%s.png: %s" % [_cap, label, "ok" if err == OK else error_string(err)])
	_skip_dt = 2

# --- world / effects helpers ------------------------------------------------

## Неподвижная бабка dist метров прямо перед игроком; прицел точно в центр хитбокса торса.
func _enemy(dist: float, variant: int) -> Granny:
	var fwd := Vector3(-sin(_p.rotation.y), 0, -cos(_p.rotation.y))
	var g := _d.spawn_granny(_p.global_position + fwd * dist + Vector3.UP * 0.05, variant, Granny.S.AMBUSH)
	await _step(3)   # хитбоксы и трансформы встали
	var h: Area3D = g.hitboxes.get("Torso")
	var pt := g.global_position + Vector3.UP
	if h and h.get_child_count() > 0:
		pt = (h.get_child(0) as Node3D).global_position
	var to := pt - _p.camera.global_position
	_p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	await _step(2)
	return g

func _hurt(g: Granny) -> bool:
	return not g.is_alive() or not g.lost.is_empty() or g.torso_hp < Granny.TORSO_HP

## Видимые трассеры, индекс и состав пула снежных частиц.
func _fx_now() -> Dictionary:
	var tracers := 0
	if is_instance_valid(Effects._tracers):
		for m in Effects._tracers.meshes:
			tracers += int(is_instance_valid(m) and m.visible)
	return {"tracers": tracers, "puff_i": Effects._puff_i, "pool": Effects._puff_pool.duplicate()}

# --- reporting --------------------------------------------------------------

func _check(ok: bool, name: String, detail: String = "") -> void:
	if _done:
		return
	_checks += 1
	if not ok:
		_failed.append(name)
	print("[%5d ms] [%s] %s%s" % [Time.get_ticks_msec() - _t0, "PASS" if ok else "FAIL", name, ("  (" + detail + ")") if detail != "" else ""])

func _on_ammo(wname: String, mag: int, _size: int, _reloading: bool) -> void:
	var last: int = _last_mag.get(wname, mag)
	_last_mag[wname] = mag
	if mag >= last:
		return
	_shots += 1
	if _click_us > 0:
		_resp.append((Time.get_ticks_usec() - _click_us) / 1000.0)
		_click_us = 0
	_fx = _fx_now()   # вызывается в конце _fire(): трассеры и частицы уже запущены
	if _snap_next != "":
		var label := _snap_next
		_snap_next = ""
		_snap(label)   # тот же кадр, что и выстрел: вспышка и попадание ещё видны

func _finish(code: int) -> void:
	if _done:
		return
	for c in _held.keys():
		_key(c, false)
	if _mouse_down:
		_mouse(false)
	_done = true
	var resp_max := 0.0
	for r in _resp:
		resp_max = maxf(resp_max, r)
	print("TIMING shot response (click -> ammo change): first %.1f ms, max %.1f ms (%d clicks) | max frame gap: before first shot %.1f ms, after %.1f ms | frames=%d ticks=%d wall=%d ms" % [
		_resp[0] if not _resp.is_empty() else -1.0, resp_max, _resp.size(), _gap_pre, _gap_post, Engine.get_process_frames(), _ticks, Time.get_ticks_msec() - _t0])
	print("RESULT: %s (%d checks, %d failed)%s" % ["TIMEOUT" if code == 2 else "FAIL" if not _failed.is_empty() else "PASS", _checks, _failed.size(), ": " + ", ".join(_failed) if not _failed.is_empty() else ""])
	TestExit.quit(get_tree(), code, _p)

# --- test run ---------------------------------------------------------------

func _run() -> void:
	_d = Game.director as Director
	_p = Game.player as Player
	if _d == null or _p == null:
		_fail_stop("main.tscn did not set Game.director / Game.player", 1)
		return
	_w = _p.weapons
	_w.ammo_changed.connect(_on_ammo)
	for i in Weapons.DEFS.size():
		_last_mag[Weapons.DEFS[i]["title"]] = _w.mags[i]
	_d._spawn_t = 1.0e9      # без случайных бабок по ходу теста
	_d._ambush_done = true   # и без лесной засады
	await _step(3)
	if not OS.get_cmdline_user_args().has("--skipintro") and _d.phase == Director.Phase.INTRO:
		Audio.stop_all()
		_d._end_intro()      # как debug_tools --skipintro
	var intro_over := func() -> bool: return _d.phase != Director.Phase.INTRO
	await _wait_until(intro_over, 180)
	await _wait_until(_on_floor, 240)
	_check(_d.phase == Director.Phase.ROUTE and _p.is_on_floor() and _p.controls_enabled, "intro skipped, player on the floor with controls",
		"phase=%d floor=%s controls=%s" % [_d.phase, _p.is_on_floor(), _p.controls_enabled])
	_measure = true          # разрыв кадров считается и в 15 тиках прогрева до первого выстрела
	await _step(15)

	# 1. Первый выстрел со спавна по миру: мышь не захвачена, клик короче тика.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var m0: int = _w.mags[0]
	var fired := await _click("first")
	_check(fired and _w.mags[0] == m0 - 1, "first shotgun shot at spawn from a sub-tick click", "mag %d -> %d" % [m0, _w.mags[0]])
	_check(fired and _fx.get("tracers", 0) > 0, "tracer is visible at the first shot", "visible tracers %d" % _fx.get("tracers", 0))
	if DisplayServer.get_name() != "headless":   # в headless режим мыши не поддерживается
		_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "the click recaptures the mouse")

	# 2. Дробовик по неподвижной бабке в 1.8 м.
	var ga := await _enemy(1.8, 1)
	m0 = _w.mags[0]
	var k0 := Game.kills
	fired = await _click("enemy")
	await _step(2)
	_check(fired and _w.mags[0] == m0 - 1 and _hurt(ga), "shotgun hits the real granny at 1.8 m", "mag %d -> %d, alive=%s torso_hp=%.0f lost=%d kills %d -> %d" % [m0, _w.mags[0], ga.is_alive(), ga.torso_hp, ga.lost.size(), k0, Game.kills])
	ga.queue_free()

	# 3. Выстрел в снег под ноги: импульс вверх, частицы из пула.
	await _wait_until(_on_floor, 60)
	_p.set_look(_p.rotation.y, -1.45)
	await _wait_until(_can_fire, 150)
	var puff0: int = Effects._puff_i
	var pool0: Array = Effects._puff_pool.duplicate()
	var vy0 := _p.velocity.y
	m0 = _w.mags[0]
	fired = await _click()
	await _step(2)
	_check(fired and _p.velocity.y > 6.0 and _p.velocity.y - vy0 > 5.0, "shot into the snow throws the player up", "mag %d -> %d, vy %.2f -> %.2f" % [m0, _w.mags[0], vy0, _p.velocity.y])
	var puff1: int = _fx.get("puff_i", -1)   # индекс в момент выстрела; без данных проверка не проходит
	_check(fired and puff1 >= 0 and puff1 != puff0 and not pool0.is_empty() and _fx.get("pool", []) == pool0,
		"snow shot reuses the same pooled puff emitters", "_puff_i %d -> %d, pool %d nodes" % [puff0, puff1, pool0.size()])
	await _step(3)
	await _snap("snowshot")   # ~5 тиков после выстрела, ещё смотрим вниз

	# 4. Прицел прямо, Ctrl в воздухе без WASD: быстрое падение, на ударе нет сноса и скольжения.
	_p.set_look(_p.rotation.y, 0.0)
	await _step(6)
	var airborne := not _p.is_on_floor()
	_key(KEY_CTRL, true)
	await _step(3)
	_check(airborne and _p.velocity.y < -8.0, "Ctrl in the air after the shotgun jump -> fast fall", "airborne=%s vy %.1f" % [airborne, _p.velocity.y])
	var landed := await _wait_until(_on_floor, 180)
	var land_xz := Vector2(_p.global_position.x, _p.global_position.z)
	_snap("impact", 0.18)   # ~0.18 с после касания земли
	await _wait(0.35)
	var drift := Vector2(_p.global_position.x, _p.global_position.z).distance_to(land_xz)
	_check(landed and drift < 0.5 and _hspeed() < 0.5, "hard landing without WASD: no drift, no slide", "drift %.2f m, speed %.2f" % [drift, _hspeed()])
	_key(KEY_CTRL, false)
	await _wait(0.35)

	# 5. Клавиша 2 -> АК, короткий одиночный клик по миру (одна пуля), затем очередь по бабке в 3 м.
	await _tap(KEY_2)
	await _wait(0.4)
	_check(_w.current == 1, "key 2 switches to the AK-74", "current=%d" % _w.current)
	m0 = _w.mags[1]
	fired = await _click()
	_check(fired and m0 - _w.mags[1] == 1, "short AK click fires exactly one bullet", "mag %d -> %d" % [m0, _w.mags[1]])
	await _wait(0.15)
	var gb := await _enemy(3.0, 2)
	m0 = _w.mags[1]
	_mouse(true)
	await _wait(0.4)
	await _snap("enemy_ak")
	await _wait(0.4)
	_mouse(false)
	await _step(2)
	_check(m0 - _w.mags[1] >= 4 and _hurt(gb), "held LMB fires an AK burst that hits the real granny", "mag %d -> %d, alive=%s torso_hp=%.0f lost=%d" % [m0, _w.mags[1], gb.is_alive(), gb.torso_hp, gb.lost.size()])
	gb.queue_free()

	# 6. Перезарядка (R); в конце анимации разбег W.
	_p.set_look(_p.rotation.y, 0.0)
	await _tap(KEY_R)
	await _wait(0.9)
	_key(KEY_W, true)
	var mag_full := func() -> bool: return _w.mags[1] == int(Weapons.DEFS[1]["mag"])
	_check(await _wait_until(mag_full, 150), "R reloads the AK to a full magazine", "mag %d" % _w.mags[1])

	# 7. W + Ctrl: скольжение, огонь из АК, снимок на середине (взгляд прямо).
	_key(KEY_CTRL, true)
	await _step(3)
	_check(_p._sliding and _hspeed() > Player.WALK, "W+Ctrl -> slide faster than walking", "sliding=%s speed %.1f (walk %.1f)" % [_p._sliding, _hspeed(), Player.WALK])
	m0 = _w.mags[1]
	_mouse(true)
	await _wait(0.25)
	await _snap("slide")
	await _wait(0.2)
	_mouse(false)
	_check(m0 - _w.mags[1] >= 3 and _p._sliding, "AK keeps firing during the slide, slide goes on", "mag %d -> %d, speed %.1f" % [m0, _w.mags[1], _hspeed()])

	# 8. Дробовик заряжается по одному патрону; выстрел прерывает зарядку; пустой в конце передёргивает цевьё.
	_key(KEY_W, false)
	_key(KEY_CTRL, false)
	await _tap(KEY_1)
	await _wait(0.4)
	_w.mags[0] = 2
	var rig = _w._rigs[0]
	var grip: Vector3 = rig.hand.position
	var away := [0.0]
	await _tap(KEY_R)
	var three := func() -> bool:
		away[0] = maxf(away[0], rig.hand.position.distance_to(grip))
		return _w.mags[0] == 3
	_check(await _wait_until(three, 90) and _w._reload_t >= 0.0 and away[0] > 0.15, "shotgun takes one shell at a time from the left hand", "mag %d, hand moved %.2f" % [_w.mags[0], away[0]])
	var n := _shots
	_mouse(true)
	_mouse(false)
	var shot := func() -> bool: return _shots > n
	_check(await _wait_until(shot, 40) and _w.mags[0] == 2 and _w._reload_t < 0.0, "a click interrupts the loading and fires", "mag %d" % _w.mags[0])
	await _tap(KEY_R)   # ход цевья ещё идёт: зарядка начнётся сразу после него
	var full := func() -> bool: return _w.mags[0] == int(Weapons.DEFS[0]["mag"]) and _can_fire()
	_check(await _wait_until(full, 240), "R during the pump stroke is not lost, the tube is filled", "mag %d" % _w.mags[0])
	await _wait(0.1)
	_check(rig.hand.position.distance_to(grip) < 0.001 and not rig.item.visible, "the left hand is back on the fore-end")
	_w.mags[0] = 0
	await _tap(KEY_R)
	var pumped := func() -> bool: return _w._pump_t >= 0.0
	_check(await _wait_until(pumped, 260) and _w.mags[0] == int(Weapons.DEFS[0]["mag"]), "an empty shotgun is loaded and pumped", "mag %d" % _w.mags[0])
	await _wait(0.6)
	_check(_can_fire() and _w._pump_t < 0.0, "and is ready to fire")

	# 9. Кадры продолжаются после стрельбы.
	_key(KEY_W, false)
	_key(KEY_CTRL, false)
	var f0 := Engine.get_process_frames()
	await _wait(0.4)
	_check(Engine.get_process_frames() - f0 >= 5 and not _p.is_dead, "frames keep coming after the shooting, player alive", "+%d frames" % (Engine.get_process_frames() - f0))
	_finish(1 if not _failed.is_empty() else 0)
