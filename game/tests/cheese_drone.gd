extends Node
## Headless-тест наказания за «сыр»: убийства с высоты (> 2.5 м) копятся в CheeseWatch, на 5-м приходит FPV-дрон и убивает игрока.
##   godot --headless --fixed-fps 60 --path game res://tests/cheese_drone.tscn [-- --case=drone|ground|landing|cleanup|death]
## drone (по умолчанию): платформа на y=8 → elevated; 4 убийства — дрона нет; 5-е — дрон спереди (±50°) и Game.intervention == "drone";
##         сообщение дрона не затирается «Двор зачищен!»; игрок неуязвим, но дрон его убивает (cause "drone"), на экране
##         дословная надпись про «свысока», дрон удалён.
## ground: убийства на земле не считаются; сброс через 5 с на земле; прыжки по земле (ниже 2.5 м) не мешают сбросу, полёт выше
##         2.5 м без высокого пола — мешает (часы стоят); короткий спуск не сбрасывает.
## landing: убийство ровно в тик приземления: на крыше — считается, на земле после крыши — нет (убийство из узла с
##         приоритетом между Player и CheeseWatch, сразу после move_and_slide игрока).
## cleanup: дрон запущен, игрок по-настоящему садится в машину (фаза ESCAPE_FOOT, Director.on_interact) — дрон взрывается
##         безвредно, intervention вернулся в "", игрок жив, утечек узлов дрона и его 3D-звука нет.
## death:  дрон запущен, игрок погиб от другой причины — безвредный взрыв, одна смерть, обычная надпись, без утечек.
## Код выхода: 0 — всё прошло, 1 — есть проваленные проверки, 2 — лимит времени.
## Навмеш печётся в фоне, бабкам он не нужен: они стоят в AMBUSH и умирают от одного попадания в голову.

const TestExit := preload("res://tests/test_exit.gd")
const MAX_TICKS := 6000       # 100 с игрового времени
const MAX_WALL_MS := 150000
const PLATFORM_Y := 8.0
const CAPTION := "Не смотри на других свысока, иначе жизнь посмотрит на тебя сверху вниз."

var _d: Director
var _p: Player
var _cw: CheeseWatch
var _checks := 0
var _failed := PackedStringArray()
var _done := false
var _t0 := 0
var _ticks := 0
var _spawn := Vector3.ZERO
var _floor_y := 0.0   # terrain height at the spawn: the platform and the heights are counted from it
var _causes: Array[String] = []
var _platform: StaticBody3D
# узел-зонд: убивает бабку в тик приземления, после Player и до CheeseWatch
var _probe_target: Granny
var _probe_was_floor := true
var _probe_fired := false
var _probe_before := -1
var _probe_after := -1
var _probe_y := 0.0
# замеры прыжков и зависания
var _hop_max := 0.0
var _hover_touched := false


func _ready() -> void:
	process_priority = -1000
	process_physics_priority = 50   # Player — 0, CheeseWatch — 100
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	_t0 = Time.get_ticks_msec()
	_run.call_deferred()


func _process(_delta: float) -> void:
	if _t0 > 0 and not _done and Time.get_ticks_msec() - _t0 > MAX_WALL_MS:
		_fail_stop("wall-clock limit %d ms" % MAX_WALL_MS, 2)


## Зонд: в первый тик на полу после воздуха стреляет в голову поставленной бабке (как это сделал бы Weapons после игрока).
func _physics_process(_delta: float) -> void:
	if _p == null or not is_instance_valid(_p):
		return
	var on := _p.is_on_floor()
	if _probe_target != null and on and not _probe_was_floor:
		var g := _probe_target
		_probe_target = null
		_probe_before = _cw.cheese_kills
		g.take_hit("Head", 999.0, Vector3.FORWARD, g.global_position + Vector3.UP * 1.4)
		_probe_after = _cw.cheese_kills
		_probe_y = _p.global_position.y - AkademTerrain.at(_p.global_position)   # height above the ground here
		_probe_fired = true
	_probe_was_floor = on


func _fail_stop(msg: String, code: int) -> void:
	if not _done:
		_failed.append(msg)
		_finish(code)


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
	_done = true
	print("RESULT: %s (%d checks, %d failed)%s" % ["TIMEOUT" if code == 2 else "FAIL" if not _failed.is_empty() else "PASS", _checks, _failed.size(), ": " + ", ".join(_failed) if not _failed.is_empty() else ""])
	TestExit.quit(get_tree(), code, _p)


# --- помощники --------------------------------------------------------------

func _on_floor() -> bool:
	return _p.is_on_floor()


## Игрок на платформе (y=8) и стоит на ней.
func _go_up() -> void:
	_p.global_position = Vector3(_spawn.x, _floor_y + PLATFORM_Y + 0.3, _spawn.z)
	_p.velocity = Vector3.ZERO
	await _wait_until(_on_floor, 120)
	await _step(3)


## Игрок на земле рядом (платформа по x ±4, земля за её краем).
func _go_down() -> void:
	_p.global_position = AkademTerrain.ground(Vector3(_spawn.x + 7.0, 0, _spawn.z), 0.3)
	_p.velocity = Vector3.ZERO
	await _wait_until(_on_floor, 120)
	await _step(3)


## Убивает n бабок выстрелом в голову. Бабки в AMBUSH далеко по земле: игрока они не трогают.
func _kill_grannies(n: int) -> void:
	for i in n:
		var g := _ambusher(i)
		await _step(2)
		g.take_hit("Head", 999.0, Vector3.FORWARD, g.global_position + Vector3.UP * 1.4)
		await _step(2)


func _ambusher(i := 0) -> Granny:
	return _d.spawn_granny(AkademTerrain.ground(Vector3(_spawn.x + 30.0 + i * 2.0, 0, _spawn.z + 20.0), 0.05), (i % 3) + 1, Granny.S.AMBUSH)


## sec секунд прыжков по земле (до ~1.2 м); _hop_max — наибольшая высота ног.
func _hop(sec: float) -> void:
	_hop_max = 0.0
	for i in ceili(sec * Engine.physics_ticks_per_second):
		if _p.is_on_floor():
			_p.velocity.y = Player.JUMP_V
		_hop_max = maxf(_hop_max, _p.global_position.y - AkademTerrain.at(_p.global_position))   # above the ground
		await _step(1)


## sec секунд игрок висит на 12 м над землёй (без пола под ногами: позиция возвращается каждый тик).
func _hover(sec: float) -> void:
	_hover_touched = false
	for i in ceili(sec * Engine.physics_ticks_per_second):
		_p.global_position = AkademTerrain.ground(Vector3(_spawn.x + 7.0, 0, _spawn.z), 12.0)
		_p.velocity = Vector3.ZERO
		await _step(1)
		_hover_touched = _hover_touched or _p.is_on_floor()


func _drones() -> Array[FpvDrone]:
	var out: Array[FpvDrone] = []
	for c in Game.main.get_children():
		if c is FpvDrone and not c.is_queued_for_deletion():
			out.append(c)
	return out


func _find_drone() -> FpvDrone:
	var all := _drones()
	return all[0] if not all.is_empty() else null


## Жужжащие 3D-плееры дрона ("Buzz") в сцене (пул Audio лежит в автозагрузке и не считается).
func _scene_players() -> int:
	return Game.main.find_children("Buzz", "AudioStreamPlayer3D", true, false).size()


func _on_died(cause: String) -> void:
	_causes.append(cause)


# --- прогон -----------------------------------------------------------------

func _run() -> void:
	_d = Game.director as Director
	_p = Game.player as Player
	if _d == null or _p == null:
		_fail_stop("main.tscn did not set Game.director / Game.player", 1)
		return
	_cw = Game.main.get_node_or_null("CheeseWatch") as CheeseWatch
	if _cw == null:
		_fail_stop("main.tscn has no CheeseWatch node", 1)
		return
	_p.died.connect(_on_died)
	_d._spawn_t = 1.0e9      # без случайных бабок по ходу теста
	_d._ambush_done = true   # и без лесной засады
	await _step(3)
	_d.skip_intro()
	await _wait_until(func() -> bool: return _d.phase != Director.Phase.INTRO, 60)
	await _wait_until(_on_floor, 240)
	_check(Game.state == Game.State.PLAY and _p.is_on_floor() and _p.controls_enabled, "intro skipped, player on the floor in PLAY",
		"state=%d floor=%s controls=%s" % [Game.state, _p.is_on_floor(), _p.controls_enabled])
	_spawn = _p.global_position
	_floor_y = AkademTerrain.at(_spawn)
	_check(not _cw.elevated and _cw.cheese_kills == 0, "on the ground at the start: not elevated, counter 0")

	# платформа y=8 (верх) 8x8 м над спавном, как крыша
	_platform = StaticBody3D.new()
	_platform.collision_layer = Game.LAYER_WORLD
	_platform.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 1.0, 8.0)
	cs.shape = box
	_platform.add_child(cs)
	Game.main.add_child(_platform)
	_platform.global_position = Vector3(_spawn.x, _floor_y + PLATFORM_Y - 0.5, _spawn.z)
	await _step(3)

	var case_name := "drone"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--case="):
			case_name = a.substr(7)
	match case_name:
		"drone":
			await _case_drone()
		"ground":
			await _case_ground()
		"landing":
			await _case_landing()
		"cleanup":
			await _case_cleanup()
		"death":
			await _case_death()
		_:
			_failed.append("unknown --case=" + case_name)
	_finish(1 if not _failed.is_empty() else 0)


func _case_drone() -> void:
	await _go_up()
	var above := _p.global_position.y - AkademTerrain.at(_p.global_position)
	_check(_cw.elevated and above > CheeseWatch.HEIGHT, "on the platform: elevated", "above ground %.2f elevated=%s" % [above, _cw.elevated])
	_p.invulnerable_until = Time.get_ticks_msec() / 1000.0 + 60.0   # дрон — наказание: неуязвимость не защищает
	var k0 := Game.kills
	await _kill_grannies(4)
	_check(Game.kills - k0 == 4 and _cw.cheese_kills == 4, "4 kills from the roof counted", "kills +%d, counter %d" % [Game.kills - k0, _cw.cheese_kills])
	_check(_find_drone() == null and Game.intervention == "", "no drone before the 5th kill")
	await _kill_grannies(1)
	var drone := _find_drone()
	_check(drone != null and Game.intervention == "drone", "5th kill from the roof launches the drone", "drone=%s intervention='%s'" % [drone, Game.intervention])
	if drone:
		var off := drone.global_position - _p.global_position
		var dh := Vector2(off.x, off.z).length()
		var fwd := _p.forward()
		var ang := rad_to_deg(absf(Vector2(fwd.x, fwd.z).angle_to(Vector2(off.x, off.z))))
		_check(dh > 40.0 and drone.global_position.y - _p.eye_position().y > 15.0, "the drone starts far and high above", "horizontal %.1f m, above %.1f m" % [dh, drone.global_position.y - _p.eye_position().y])
		_check(ang <= 50.5, "the drone starts in front of the player (within ±50° of the look direction)", "%.1f°" % ang)
		_check(Game.intervention == "drone" and not _p.is_dead, "the player is still alive right after the launch")
		Game.hud.flash_message("Двор зачищен!")   # обычное сообщение того же кадра не затирает предупреждение дрона
		_check(Game.hud._msg.text == "Сверху что-то жужжит…", "the drone warning is not overwritten by an ordinary message", "'%s'" % Game.hud._msg.text)
		var buzz := drone.get_node_or_null("Buzz") as AudioStreamPlayer3D
		_check(buzz != null and buzz.playing, "the drone buzz loop is playing")
	var died := await _wait_until(func() -> bool: return _p.is_dead, 600)
	_check(died and _causes == ["drone"], "the drone killed the player (cause drone)", "dead=%s causes=%s t=%d ticks" % [died, _causes, _ticks])
	await _wait(4.5)   # надпись показывается через 2.8 + 1.2 с
	var caption := String(Game.hud._big.text)
	_check(caption == CAPTION and Game.TEXT_DRONE == CAPTION, "death caption is the literal drone text", "'%s'" % caption)
	_check(_find_drone() == null and Game.state == Game.State.DEAD and _scene_players() == 0, "the drone and its buzz are gone, state DEAD", "state=%d players=%d" % [Game.state, _scene_players()])


func _case_ground() -> void:
	# убийства на земле не считаются
	var k0 := Game.kills
	await _kill_grannies(6)
	_check(Game.kills - k0 == 6 and _cw.cheese_kills == 0 and _find_drone() == null and Game.intervention == "",
		"6 kills on the ground: counter 0, no drone", "kills +%d, counter %d" % [Game.kills - k0, _cw.cheese_kills])

	# 4 с высоты, потом 6 с на земле → сброс
	await _go_up()
	_check(_cw.elevated, "on the platform: elevated")
	await _kill_grannies(4)
	_check(_cw.cheese_kills == 4, "4 kills from the roof counted", "counter %d" % _cw.cheese_kills)
	await _go_down()
	_check(not _cw.elevated, "back on the ground: not elevated")
	await _wait(3.0)
	_check(_cw.cheese_kills == 4, "3 s on the ground: the counter holds", "counter %d" % _cw.cheese_kills)
	await _wait(3.2)
	_check(_cw.cheese_kills == 0, "6 s on the ground: the counter is reset", "counter %d" % _cw.cheese_kills)

	# прыжки по земле (ниже 2.5 м) сброс не прерывают
	await _go_up()
	await _kill_grannies(4)
	_check(_cw.cheese_kills == 4, "4 kills from the roof counted again", "counter %d" % _cw.cheese_kills)
	await _go_down()
	await _hop(6.3)
	_check(_hop_max > 0.5 and _hop_max < CheeseWatch.HEIGHT, "the ground hops really left the floor (and stayed low)", "max above ground %.2f" % _hop_max)
	_check(_cw.cheese_kills == 0, "6 s of ground hops: the counter is still reset", "counter %d" % _cw.cheese_kills)

	# полёт выше 2.5 м без высокого пола часы останавливает: 6 с в воздухе, потом 3 с на земле — счёт ещё держится
	await _go_up()
	await _kill_grannies(4)
	_check(_cw.cheese_kills == 4, "4 kills from the roof counted a third time", "counter %d" % _cw.cheese_kills)
	await _hover(6.3)
	_check(not _hover_touched and _cw.cheese_kills == 4, "6 s above 3.5 m without a high floor: the clock waits", "counter %d floor=%s" % [_cw.cheese_kills, _hover_touched])
	await _go_down()
	await _wait(3.0)
	_check(_cw.cheese_kills == 4, "after the hover 3 s on the ground: the counter holds", "counter %d" % _cw.cheese_kills)
	await _wait(2.3)
	_check(_cw.cheese_kills == 0, "5.3 s on the ground after the hover: reset", "counter %d" % _cw.cheese_kills)

	# 1 с высоты, короткий спуск (3 с) не сбрасывает, ещё 4 → дрон
	await _go_up()
	await _kill_grannies(1)
	_check(_cw.cheese_kills == 1 and _find_drone() == null, "1 kill after the reset counts from 1", "counter %d" % _cw.cheese_kills)
	await _go_down()
	await _wait(3.0)
	_check(_cw.cheese_kills == 1, "a short stay below keeps the counter", "counter %d" % _cw.cheese_kills)
	await _go_up()
	await _kill_grannies(3)
	_check(_cw.cheese_kills == 4 and _find_drone() == null, "4 in total, still no drone", "counter %d" % _cw.cheese_kills)
	await _kill_grannies(1)
	_check(_find_drone() != null and Game.intervention == "drone", "the 5th kill (with a short descent between) launches the drone")

	# во время дрона вмешательство занято: второй дрон не запускается
	var n := _drones().size()
	_cw.launch_drone()
	var n2 := _drones().size()
	_check(n == 1 and n2 == 1, "a second launch is refused while the intervention is on", "drones %d -> %d" % [n, n2])


func _case_landing() -> void:
	# с земли прыгаем на крышу: убийство в тик приземления на платформу считается (раньше берялся пол до касания)
	_check(not _cw.elevated and _cw.cheese_kills == 0, "start: on the ground, counter 0")
	_p.global_position = Vector3(_spawn.x, _floor_y + PLATFORM_Y + 3.0, _spawn.z)
	_p.velocity = Vector3.ZERO
	await _wait_until(func() -> bool: return not _p.is_on_floor(), 30)
	_probe_fired = false
	_probe_was_floor = false
	_probe_target = _ambusher(0)
	await _step(2)
	_probe_was_floor = false
	var fired := await _wait_until(func() -> bool: return _probe_fired, 120)
	_check(fired and _probe_y > CheeseWatch.HEIGHT and _probe_after - _probe_before == 1,
		"a kill on the roof-landing tick counts", "fired=%s y=%.2f counter %d -> %d" % [fired, _probe_y, _probe_before, _probe_after])
	await _step(3)
	_check(_cw.elevated and _cw.cheese_kills == 1, "and the counter stays 1 afterwards", "counter %d elevated=%s" % [_cw.cheese_kills, _cw.elevated])

	# спрыгиваем с крыши: убийство в тик приземления на землю не считается (раньше пол был ещё «высоким»)
	_p.global_position = AkademTerrain.ground(Vector3(_spawn.x + 7.0, 0, _spawn.z), 3.0)
	_p.velocity = Vector3.ZERO
	await _wait_until(func() -> bool: return not _p.is_on_floor(), 30)
	_probe_fired = false
	_probe_was_floor = false
	_probe_target = _ambusher(1)
	await _step(2)
	_probe_was_floor = false
	fired = await _wait_until(func() -> bool: return _probe_fired, 120)
	_check(fired and _probe_y < 1.0 and _probe_after - _probe_before == 0,
		"a kill on the street-landing tick (after the roof) does not count", "fired=%s y=%.2f counter %d -> %d" % [fired, _probe_y, _probe_before, _probe_after])
	await _step(3)
	_check(not _cw.elevated and _cw.cheese_kills == 1 and _find_drone() == null, "the counter is still 1, no drone", "counter %d elevated=%s" % [_cw.cheese_kills, _cw.elevated])


## Дрон в воздухе, игрок по-настоящему садится в машину (Director.on_interact -> _enter_car): безвредный взрыв.
func _case_cleanup() -> void:
	_check(_scene_players() == 0 and _drones().is_empty(), "start: no drone, no drone buzz players")
	_cw.launch_drone()
	await _step(5)
	var drone := _find_drone()
	var buzz := drone.get_node_or_null("Buzz") as AudioStreamPlayer3D if drone else null
	_check(drone != null and Game.intervention == "drone" and buzz != null and buzz.playing and _scene_players() == 1,
		"the drone is flying and buzzing", "drone=%s players=%d" % [drone, _scene_players()])
	# как debug_tools --cartest: фаза побега пешком, игрок рядом с машиной, E
	_d._crowd_spawned = true   # без толпы и подкреплений: никто не должен убить игрока по дороге
	_d._spawn_t = 1.0e9
	_d.timer_left = 999.0
	_d.phase = Director.Phase.ESCAPE_FOOT
	_p.global_position = Game.car.global_position + Vector3(2, 0, 0)
	_p.velocity = Vector3.ZERO
	_d.on_interact()
	_check(_d.phase == Director.Phase.DRIVE and Game.state == Game.State.DRIVE and _p.process_mode == Node.PROCESS_MODE_DISABLED,
		"the player really got into the car", "phase=%d state=%d" % [_d.phase, Game.state])
	await _step(4)
	_check(_drones().is_empty() and Game.intervention == "" and not _p.is_dead and _causes.is_empty() and _scene_players() == 0,
		"the drone exploded harmlessly, intervention is free, player alive, nothing leaked",
		"drones=%d intervention='%s' dead=%s causes=%s players=%d" % [_drones().size(), Game.intervention, _p.is_dead, _causes, _scene_players()])
	await _wait(1.0)
	_check(not _p.is_dead and Game.state == Game.State.DRIVE and _drones().is_empty() and _cw.cheese_kills == 0 and Game.intervention == "",
		"a second later: still driving, no new drone", "state=%d" % Game.state)


## Дрон в воздухе, игрок гибнет от другого: безвредный взрыв, смерть одна, надпись обычная.
func _case_death() -> void:
	_cw.launch_drone()
	await _step(5)
	_check(_find_drone() != null and Game.intervention == "drone", "a drone is flying")
	_p.kill("granny", null)
	await _step(4)
	_check(_drones().is_empty() and _scene_players() == 0 and _causes == ["granny"],
		"the player died of something else: the drone exploded harmlessly, no leaks, one death", "drones=%d players=%d causes=%s" % [_drones().size(), _scene_players(), _causes])
	await _wait(4.5)
	var caption := String(Game.hud._big.text)
	_check(caption == Game.TEXT_DEATH, "the caption is the ordinary death one", "'%s'" % caption)
