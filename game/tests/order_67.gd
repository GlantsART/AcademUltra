extends Node
## «Приказ 67» в СУНЦ на настоящем main.tscn:
##   godot --headless --fixed-fps 60 --path game res://tests/order_67.tscn
## Выход: 0 — всё прошло, 1 — есть проваленные проверки, 2 — лимит кадров.
##
## 1. Антон входит с площади своими ногами: двери захлопываются, наружу не выйти, звонит агент.
## 2. Вынесли наружу до того, как он взял меч, — двери открыты, оружие при нём, всё начнётся заново.
## 3. После приказа ружья убраны, в каждом классе со второго этажа по одной обычной бабке, на первом никого.
## 4. Меч: ЛКМ рубит только перед собой и не сквозь стену, Q — бросок туда и обратно, E — удушение на область.
## 5. Карлики: по 15 на каждую обычную, убегают от игрока, гибнут от меча, на улице их не остаётся.
## 6. Бабка просыпается, когда видит его; убиты все — двери открыты, на улице оружие и задача маршрута возвращаются.

const TestExit := preload("res://tests/test_exit.gd")
const Kit := preload("res://scripts/akadem/sunc_kit.gd")
const MAX_TICKS := 20000
const St := Order67.St

var _d: Director
var _p: Player
var _o: Order67
var _s: Node3D
var _checks := 0
var _failed := PackedStringArray()
var _ticks := 0
var _god := true


func _ready() -> void:
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	_run.call_deferred()


func _physics_process(_delta: float) -> void:
	_ticks += 1
	if _ticks == MAX_TICKS:
		print("RESULT: TIMEOUT state=", _o.state if _o else -1)
		TestExit.quit(get_tree(), 2, _p)
	if _p and _god:
		_p.invulnerable_until = Time.get_ticks_msec() / 1000.0 + 5.0


func _check(ok: bool, what: String) -> void:
	_checks += 1
	print("  [%s] %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_failed.append(what)


func _step(n := 1) -> void:
	for i in n:
		await get_tree().physics_frame


func _tap(action: String) -> void:
	for on: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = on
		Input.parse_input_event(e)
		await _step(2)


func _until(cond: Callable, limit: int) -> bool:
	for i in limit:
		if cond.call():
			return true
		await _step()
	return cond.call()


func _place(at: Vector3, look: Vector3) -> void:
	_p.velocity = Vector3.ZERO
	_p.global_position = _s.to_global(at)
	var to := _s.to_global(look) - _p.global_position
	_p.set_look(atan2(-to.x, -to.z))


func _walk_in() -> bool:
	_place(Vector3(20, 0.2, Kit.DOOR_Z), Vector3(0, 0, Kit.DOOR_Z))
	Input.action_press("move_forward", 0.9)
	var ok := await _until(func(): return _o.state != St.WAIT, 400)
	Input.action_release("move_forward")
	return ok


func _door_shut() -> bool:
	var q := PhysicsRayQueryParameters3D.create(_s.to_global(Vector3(13, 1.5, Kit.DOOR_Z)), _s.to_global(Vector3(8, 1.5, Kit.DOOR_Z)), Game.LAYER_WORLD)
	return not _p.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## A granny of the order put at a place of the hall (the school's frame), awake or frozen.
func _bring(g: Granny, at: Vector3) -> Granny:
	g.global_position = _s.to_global(at)
	g.state = Granny.S.AMBUSH   # stands where she is put
	g.velocity = Vector3.ZERO
	g.set_physics_process(true)
	return g


func _in_room(g: Node3D) -> bool:
	for r: Dictionary in _s.rooms:
		var at: Vector3 = (r.xf as Transform3D).affine_inverse() * _s.to_local(g.global_position)
		if absf(at.y) < 2.0 and absf(at.x) < 3.8 and at.z > 0.0 and at.z < 7.6:
			return true
	return false


func _through_door(r: Dictionary) -> bool:
	var xf: Transform3D = _s.global_transform * (r.xf as Transform3D)
	var q := PhysicsRayQueryParameters3D.create(xf * Vector3(r.side * 4.6, 1.2, 1.6), xf * Vector3(r.side * 3.0, 1.2, 1.6), Game.LAYER_WORLD)
	return _p.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _next() -> Granny:
	for g in _o.squad:
		if is_instance_valid(g) and g.is_alive() and g.state == Granny.S.WANDER:
			return g
	return null


func _run() -> void:
	_d = Game.director
	_p = Game.player
	_o = _d.order
	_s = (Game.map as AkademMap).world.sunc
	await _step(5)
	_check(_o != null and _o._prop.visible, "меч лежит на ресепшене с начала игры")
	_d.skip_intro()
	await _step(5)
	var objective: String = Game.hud._obj_text.text

	# 1-2: the doors, the phone, out again before the sword
	_check(await _walk_in(), "вход с площади запускает событие")
	_check(_p.weapons.visible and not _p.sword_only, "до приказа ружья при нём")
	await _step(25)
	_check(_door_shut() and _o._entry.locked, "двери захлопнулись за спиной")
	_check(_s.contains(_p.global_position) and _p.global_position.distance_to(_s.to_global(Vector3(10.4, 0, Kit.DOOR_Z))) > 2.5, "игрока не зажало створками")
	_check(await _until(func(): return _o.state == St.RING, 120) and Game.hud._phone.visible, "звонит телефон")
	_check(_d.alive_count() == 0, "до приказа бабок нет")
	_p.global_position = _s.to_global(Vector3(24, 0.2, Kit.DOOR_Z))
	await _step(70)
	_check(_o.state == St.WAIT and not _o._entry.locked and not Game.hud._phone.visible and not _p.sword_only,
		"вынесли наружу до меча: событие сброшено, двери работают")
	_check(Game.hud._obj_text.text == objective, "задача маршрута на месте")

	# 3: the order
	_check(await _walk_in(), "второй вход снова запускает событие")
	await _until(func(): return _o.state == St.RING, 200)
	await _tap("interact")
	_check(_o.state == St.CALL and Game.hud._phone_text.text == "Выполнить приказ 67.", "агент: «Выполнить приказ 67.»")
	_check(Audio.get_stream(Order67.VOICE) != null, "реплика озвучена")
	_check(await _until(func(): return _o.state == St.TAKE, 400), "приказ отдан")
	await _step(60)
	_check(_p.sword_only and not _p.weapons.visible, "ружья убраны")
	var per_room := {}
	var bad := PackedStringArray()
	for g in _o.squad:
		per_room[g.get_meta("room")] = per_room.get(g.get_meta("room"), 0) + 1
		var local := _s.to_local(g.global_position)
		if g.variant > 3 or not _s.contains(g.global_position) or local.y < Kit.GROUND + Kit.RISE - 0.1:
			bad.append("%s at %s" % [g.get_meta("room"), local])
	var rooms := 0
	for r: Dictionary in _s.rooms:
		if r.id in Order67.EMPTY:
			if per_room.has(r.id):
				bad.append("не пуст " + r.id)
		elif r.numbered and r.level >= 1:
			rooms += 1
			if per_room.get(r.id, 0) != 1:
				bad.append("room " + r.id)
	_check(bad.is_empty() and _o.squad.size() == rooms and rooms > 40, "по одной обычной бабке в каждом из %d классов 2–5 этажей, 2.2 и 2.3 пустые %s" % [rooms, bad])

	# nobody stands in a desk or a wall, and each can walk out of her room
	await _until(func(): return _d.map.is_nav_ready, 3000)
	var stuck := PackedStringArray()
	var hall := _s.to_global(Vector3(0, Kit.GROUND, Kit.DOOR_Z))
	for g in _o.squad:
		if g.test_move(g.global_transform.translated(Vector3.UP * 0.04), Vector3.ZERO):
			stuck.append("%s в мебели" % g.get_meta("room"))
		var path := NavigationServer3D.map_get_path(_p.get_world_3d().navigation_map, g.global_position, hall, true)
		if path.is_empty() or path[-1].distance_to(hall) > 1.0 or Vector2(path[0].x - g.global_position.x, path[0].z - g.global_position.z).length() > 0.8:
			stuck.append("%s без пути: начало %.2f, конец %.2f" % [g.get_meta("room"), path[0].distance_to(g.global_position) if path else -1.0, path[-1].distance_to(hall) if path else -1.0])
	_check(stuck.is_empty(), "бабки стоят свободно и могут выйти из классов %s" % stuck)

	# the third and the fourth floor: shut classrooms, everybody in the corridors
	var doors := PackedStringArray()
	for r: Dictionary in _s.rooms:
		if r.level == 0 or not r.numbered:
			continue
		var shut := not _through_door(r)
		if shut != (r.level in [2, 3]):
			doors.append(r.id)
	_check(doors.is_empty() and _s.doors_shut.visible, "классы закрыты на 3 и 4 этажах, открыты на 2 и 5 %s" % doors)
	var walkers: Array = _o.squad.filter(func(g): return not g.beat.is_empty())
	_check(walkers.size() == 34 and walkers.all(func(g): return not _in_room(g)), "34 обычные бабки этих этажей в коридорах")
	_place(Vector3(0, Kit.GROUND + 2 * Kit.RISE, 9.5), Vector3(0, 0, 40))
	_o._prop.position.y += 50.0   # (out of reach while he looks round upstairs)
	var on3: Array = walkers.filter(func(g): return String(g.get_meta("room")).begins_with("3."))
	var start := {}
	var went := {}
	for g in on3:
		start[g] = g.global_position
		went[g] = 0.0
	var lost := PackedStringArray()
	for i in 20:
		await _step(60)
		for g in on3:
			went[g] = maxf(went[g], g.global_position.distance_to(start[g]))
			if _in_room(g) or absf(_s.to_local(g.global_position).y - Kit.GROUND - 2 * Kit.RISE) > 0.3:
				lost.append("%s %s" % [g.get_meta("room"), _s.to_local(g.global_position)])
	_check(lost.is_empty() and went.values().all(func(m): return m > 2.0), "гуляют по этажу, в классы и на лестницу не заходят (от %.1f до %.1f м) %s" % [went.values().min(), went.values().max(), lost])
	_check(on3.all(func(g): return g.state == Granny.S.WANDER), "без меча его не трогают")
	_o._prop.position.y -= 50.0

	var idle := Granny.new()
	idle._repath_t = 0.3
	idle.state = Granny.S.WANDER
	add_child(idle)
	idle.start_chase(false)
	_check(is_equal_approx(idle._repath_t, 0.3), "бабки без маршрута ищут путь вразнобой, как раньше")
	idle.queue_free()

	# no way out
	_place(Vector3(6.5, Kit.GROUND, Kit.DOOR_Z), Vector3(20, 0, Kit.DOOR_Z))
	Input.action_press("move_forward")
	await _step(90)
	await _tap("dash")
	await _step(40)
	Input.action_release("move_forward")
	_check(_s.contains(_p.global_position), "наружу не выйти, даже рывком")

	# 4: the sword
	_place(Vector3(6.0, Kit.GROUND, 7.0), Vector3(6.0, 0, 5))
	await _step(10)
	_check(Game.hud._prompt.text.contains("меч"), "подсказка у ресепшена")
	var mag: int = _p.weapons.mags[0]
	await _tap("interact")
	_check(_o.state == St.HUNT and is_instance_valid(_o.saber) and not _o._prop.visible, "меч в руке")
	await _step(10)
	_check(_o.saber._choke_t < 0.0, "нажатие E у стола не тратит удушение")
	await _tap("weapon_2")
	await _tap("fire")
	await _step(30)
	_check(_p.weapons.mags[0] == mag and _p.weapons.mags[1] == 30 and not _p.weapons.visible, "ружья недоступны, ЛКМ рубит")
	var y := Kit.GROUND
	_place(Vector3(0, y, 10.5), Vector3(0, 0, 0))
	var front := _bring(_next(), Vector3(0, y, 8.6))
	var back := _bring(_next(), Vector3(0, y, 12.3))
	await _step(30)
	await _tap("fire")
	await _step(30)
	_check(not front.is_alive() and back.is_alive(), "ЛКМ: бабка впереди разрублена, за спиной цела")
	# the partition of room 1.2 between them
	_place(Vector3(-1.9, y, 21.0), Vector3(-6, 0, 21.0))
	var behind := _bring(_next(), Vector3(-3.3, y, 21.0))
	await _step(5)
	await _tap("fire")
	await _step(30)
	_check(behind.is_alive(), "ЛКМ не достаёт сквозь стену")

	_place(Vector3(0, y, 40.0), Vector3(0, 0, 0))
	_bring(back, Vector3(0, y, 47.5))
	var far1 := _bring(_next(), Vector3(0.3, y, 34.0))
	var far2 := _bring(_next(), Vector3(-0.5, y, 28.0))
	var beyond := _bring(_next(), Vector3(0, y, 21.0))
	await _step(20)
	await _tap("saber_throw")
	_check(not _o.saber.in_hand() and is_instance_valid(_o.saber._disc), "Q: меч улетел")
	_check(await _until(func(): return _o.saber.in_hand(), 180), "меч вернулся в руку")
	_check(not far1.is_alive() and not far2.is_alive() and beyond.is_alive() and back.is_alive(),
		"бросок разрубил двоих на пути, дальше 15 м и за спиной никого не тронул")
	_bring(beyond, Vector3(0, y, 45.5))

	_place(Vector3(0, y, 40.0), Vector3(0, 0, 0))
	var squad: Array[Granny] = []
	for at: Vector3 in [Vector3(-1.2, y, 35), Vector3(0.9, y, 34), Vector3(0, y, 32.5)]:
		squad.append(_bring(_next(), at))
	await _step(20)
	await _tap("interact")
	await _step(40)
	_check(squad.all(func(g): return g.state == Granny.S.CHOKED and g.global_position.y > y + 0.5), "E: все трое подняты за горло")
	_check(beyond.state != Granny.S.CHOKED, "удушение только перед собой")
	await _step(80)
	_check(squad.all(func(g): return not is_instance_valid(g) or not g.is_alive()), "удушение убивает")
	_check(_o.saber.choke_ready() < 0.5, "удушение перезаряжается")

	# along the crosshair, upwards too
	_p.set_look(_p.rotation.y, 0.06)
	await _until(func(): return _o.saber.throw_ready() >= 1.0, 120)
	await _step(5)
	var eye := _p.camera.global_position
	var aim := -_p.camera.global_basis.z
	Input.action_press("saber_throw")
	await _until(func(): return not _o.saber.in_hand(), 10)
	var off := 0.0
	var flew := 0.0
	for i in 60:
		if not is_instance_valid(_o.saber._disc) or _o.saber._fly != LightSaber.Fly.OUT:
			break
		var to: Vector3 = _o.saber._disc.global_position - eye
		flew = to.dot(aim)
		off = maxf(off, (to - aim * flew).length())
		await _step()
	Input.action_release("saber_throw")
	_check(flew > 10.0 and off < 0.03, "меч летит ровно по прицелу: за %.1f м отклонился на %.3f м" % [flew, off])
	await _until(func(): return _o.saber.in_hand(), 180)
	# the developer's endless ammunition
	Game.dev = preload("res://scripts/dev_mode.gd").new()
	Game.dev.endless_ammo = true
	await _step(2)
	_check(_o.saber.choke_ready() >= 1.0 and _o.saber.throw_ready() >= 1.0, "бесконечные патроны: приёмы меча готовы сразу")
	await _tap("interact")
	_check(_o.saber._choke_t >= 0.0 and _o.saber.choke_ready() >= 1.0, "и удушение не перезаряжается")
	await _tap("saber_throw")
	await _until(func(): return _o.saber.in_hand(), 180)
	_check(_o.saber.throw_ready() >= 1.0, "и бросок")
	Game.dev = null

	# 5: the dwarfs of the second floor
	_check(_o.dwarfs_total == (rooms - 34) * 15 + 2 * 179, "карликов %d: по 15 на обычную бабку, на 3 и 4 этажах на 30%% меньше" % _o.dwarfs_total)
	var r39: Dictionary
	for r: Dictionary in _s.rooms:
		if r.id == "2.9":
			r39 = r
	var cx: Transform3D = r39.xf
	_place(Vector3(0, Kit.GROUND + Kit.RISE, 2.0), Vector3(0, 0, 40))
	_check(await _until(func(): return _o._nests[1].is_empty(), 400), "карлики этажа на местах")
	var counts := {}
	var wrong := PackedStringArray()
	var all: Array = _o.dwarfs[2] + _o.dwarfs[1] + _o.dwarfs[3]
	for d: DwarfGranny in all:
		counts[d.get_meta("room")] = counts.get(d.get_meta("room"), 0) + 1
	for r: Dictionary in _s.rooms:
		if r.numbered and r.level == 1 and counts.get(r.id, 0) != (0 if r.id in Order67.EMPTY else 15):
			wrong.append("%s: %d" % [r.id, counts.get(r.id, 0)])
	_check(wrong.is_empty(), "в каждом классе этажа ровно 15, в пустых никого %s" % wrong)
	var running := func(): return all.filter(func(d): return is_instance_valid(d) and d.is_physics_processing()).size()
	await _step(20)
	_check(running.call() <= Order67.DWARFS_ACTIVE, "одновременно двигаются не больше %d (%d)" % [Order67.DWARFS_ACTIVE, running.call()])
	var ours: Array = all.filter(func(d): return d.get_meta("room") == "2.9")
	_place(cx * Vector3(r39.side * 3.0, 0.05, 1.6), cx * Vector3(0, 0, 4))
	for g in _o.squad:
		if g.get_meta("room") == "2.9":
			g.queue_free()
	var before := 0.0
	for d in ours:
		before += d.global_position.distance_to(_p.global_position) / ours.size()
	await _step(150)
	var after := 0.0
	var outside := PackedStringArray()
	for d in ours:
		after += d.global_position.distance_to(_p.global_position) / ours.size()
		if not _s.contains(d.global_position):
			outside.append(str(_s.to_local(d.global_position)))
	_check(ours.all(func(d): return d.state == Granny.S.FLEE), "увидели его — побежали все 15")
	_check(after > before + 0.8 and outside.is_empty(), "карлики убегают: в среднем было %.1f м, стало %.1f м %s" % [before, after, outside])
	# he goes deep into the room: they get out of the door behind his back or past him
	_place(cx * Vector3(0, 0.05, 4.9), cx * Vector3(0, 0, 9))
	var out := {}
	for i in 60:
		await _step(10)
		for d in ours:
			if absf((cx.affine_inverse() * _s.to_local(d.global_position)).x) > 3.9:
				out[d] = true
	_check(not out.is_empty(), "зашёл вглубь — выбегают из класса (%d из 15)" % out.size())
	_check(not _p.is_dead and ours.all(func(d): return d.is_alive()), "безобидны, сами не гибнут")
	var victim: DwarfGranny = ours[0]
	for i in 8:   # beside her, on this side of the walls
		var from := _s.to_local(victim.global_position) + Vector3(1.1, 0.03, 0).rotated(Vector3.UP, TAU * i / 8)
		_place(from, _s.to_local(victim.global_position))
		if _s.contains(_p.global_position) and _d._visible_from_player(victim.global_position - Vector3.UP * 0.7) \
				and not _p.test_move(_p.global_transform, Vector3.UP * 0.05):
			break
	var killed := _o.dwarfs_killed
	var kills := Game.kills
	var big := func(): return _o.squad.filter(func(g): return is_instance_valid(g) and g.is_alive()).size()
	var big_before: int = big.call()
	await _tap("fire")
	await _step(20)
	_check(_o.dwarfs_killed > killed, "меч рубит карликов, счёт идёт (%d)" % _o.dwarfs_killed)
	_check(Game.hud._obj_sub.text.contains("Карликов убито"), "HUD: " + Game.hud._obj_sub.text.replace("\n", " / "))
	_check(Game.kills - kills == big_before - big.call(), "в общий счёт убийств карлики не входят")

	# the crowd of the third floor
	var y2 := Kit.GROUND + 2 * Kit.RISE
	_place(Vector3(0, y2, 9.5), Vector3(0, 0, 40))
	_check(await _until(func(): return _o._nests[2].is_empty(), 600) and _o.dwarfs[2].size() == 179, "карликов на 3 этаже %d" % _o.dwarfs[2].size())
	await _step(200)
	_check(_o.dwarfs[2].all(func(d): return not _in_room(d)), "все они в коридорах")

	# down the stairs in front of his eyes
	_place(Vector3(-1.6, y2, Kit.DOOR_Z - 1.45), Vector3(-7, 0, Kit.DOOR_Z - 1.45))
	await _step(5)
	var runner: DwarfGranny = _o.dwarfs[2].filter(func(d): return is_instance_valid(d) and d.is_alive())[0]
	runner.pack = []
	runner.global_position = _s.to_global(Vector3(-3.0, y2, Kit.DOOR_Z - 1.45))
	runner.velocity = Vector3.ZERO
	runner.flee()
	var lowest := y2
	var hidden := 0
	for i in 240:
		await _step()
		var local := _s.to_local(runner.global_position)
		if Order67._in_stairwell(local):
			lowest = minf(lowest, local.y)
			hidden += int(not runner.visible)
	_check(lowest < y2 - 1.2 and hidden == 0, "убегает по лестнице вниз и не исчезает (спустился на %.1f м)" % (y2 - lowest))
	_place(Vector3(-5.0, y2 - 1.0, Kit.DOOR_Z - 1.45), Vector3(0, 0, Kit.DOOR_Z - 1.45))
	await _step(3)
	_check(_o._shown == [1, 2] and _o.dwarfs[1].all(func(d): return not is_instance_valid(d) or d.visible)
		and _o.dwarfs[2].all(func(d): return not is_instance_valid(d) or d.visible), "с лестницы видны оба этажа")

	# he follows her down and steps out into the hall: she is still there on the flight
	var flight := Vector3(-4.6, y2 - Kit.RISE + 0.95, Kit.DOOR_Z + 1.45)
	runner.global_position = _s.to_global(flight)
	runner.state = Granny.S.WANDER
	_place(Vector3(-3.0, y2 - Kit.RISE, Kit.DOOR_Z + 1.45), Vector3(-9, 0, Kit.DOOR_Z + 1.45))
	await _step(8)
	var seen := PackedStringArray()
	for x: float in [-2.0, -1.0, 0.5]:
		runner.global_position = _s.to_global(flight)
		_place(Vector3(x, y2 - Kit.RISE, Kit.DOOR_Z + 1.45), Vector3(-9, 0, Kit.DOOR_Z + 1.45))
		await _step(8)
		if not runner.visible or _o._shown != [1]:
			seen.append("x=%.1f" % x)
	_check(seen.is_empty(), "из холла нижнего этажа карлик на лестнице виден %s" % seen)
	runner.global_position = _s.to_global(flight)
	_place(Vector3(0, y2 + Kit.RISE, 20), Vector3(0, 0, 40))
	await _step(8)
	_check(not runner.visible and not runner.is_physics_processing() and _o._shown == [3], "а за два этажа — скрыт и стоит")

	# choked, dead and freed while he is on another floor: the floor must live on when he comes back
	_place(Vector3(0, y2, 20), Vector3(0, 0, 40))
	await _step(10)
	var last: DwarfGranny = _o.dwarfs[2].filter(func(d): return is_instance_valid(d) and d.is_alive())[0]
	last.choke(0.5)
	_place(Vector3(0, y2 - Kit.RISE, 9), Vector3(0, 0, 40))
	var last_id := last.get_instance_id()
	_check(await _until(func(): return not is_instance_id_valid(last_id), 1500), "труп на покинутом этаже исчез")
	var r311: Dictionary = _s.rooms.filter(func(r): return r.id == "3.11")[0]
	var g311: Granny = _o.squad.filter(func(g): return g.get_meta("room") == "3.11")[0]
	g311.global_position = _s.to_global((r311.xf as Transform3D) * Order67._before_door(r311))
	_place((r311.xf as Transform3D) * Vector3(r311.side * 6.0, 0.05, 5.2), (r311.xf as Transform3D) * Vector3(r311.side * 5.2, 0, 1.6))
	await _step(12)
	_check(_o._here == 2 and _o.dwarfs[2].size() > 100 and _o.dwarfs[2].all(func(d): return is_instance_valid(d) and d.visible),
		"вернулся на этаж — карлики на месте")
	_check(await _until(func(): return g311.state != Granny.S.WANDER, 60), "и обычная бабка просыпается")
	_check(_o.awake > 0 and _o.awake < 120, "шум толпы — только от проснувшихся (%d из %d)" % [_o.awake, _d.alive_count()])
	_o._nests[4].push_front({"room": r311, "pack": [] as Array[DwarfGranny], "tries": Order67.TRIES, "want": 15})
	_check(await _until(func(): return _o._nests.all(func(n): return n.is_empty()), 600), "класс, где не хватило места, не держит очередь")

	# 6: she wakes when she sees him; the rest sleep
	var g32: Granny = null
	var room: Dictionary
	for r: Dictionary in _s.rooms:
		if r.id == "2.5":
			room = r
	for g in _o.squad:
		if g.is_alive() and g.get_meta("room") == "2.5" and g.state == Granny.S.WANDER:
			g32 = g
	_check(g32 != null, "в классе 2.5 бабка ждёт")
	var waiting: Array = _o.squad.filter(func(g): return is_instance_valid(g) and g != g32 and g.state == Granny.S.WANDER and String(g.get_meta("room")).begins_with("2."))
	var xf: Transform3D = room.xf
	_place(xf * Vector3(room.side * 5.2, 0.05, 6.0), xf * Vector3(room.side * 5.2, 0, 0))
	await _step(60)
	_check(g32.state == Granny.S.WANDER, "из коридора за стеной она его не видит")
	_place(xf * Vector3(room.side * 3.0, 0.05, 1.6), xf * Vector3(-room.side * 2.6, 0, 1.7))
	_check(await _until(func(): return g32.state != Granny.S.WANDER, 60), "вошёл в класс — бросилась на него")
	_check(not g32.hunted and _d._living.all(func(g): return not g.hunted), "бабки СУНЦ не входят в «Геноцид»")
	_check(Game.hud._obj_sub.text.contains("на этаже"), "HUD: " + Game.hud._obj_sub.text)
	var asleep: Array = waiting.filter(func(g): return is_instance_valid(g) and g.state == Granny.S.WANDER)
	_check(asleep.size() >= waiting.size() - 2 and not waiting.is_empty(), "остальные на этаже ждут в своих классах (%d из %d)" % [asleep.size(), waiting.size()])

	for g in _o.squad.duplicate():
		if is_instance_valid(g) and g.is_alive():
			g.cut(Vector3.FORWARD, false)
	for g in [back, behind, beyond]:
		if is_instance_valid(g):
			g.cut(Vector3.FORWARD, true)
	_check(await _until(func(): return _o.state == St.CLEARED, 60) and not _o._entry.locked, "все убиты — двери открыты")
	_check(_p.sword_only and is_instance_valid(_o.saber), "в здании меч ещё в руке")
	_place(Vector3(5, Kit.GROUND, Kit.DOOR_Z), Vector3(20, 0, Kit.DOOR_Z))
	Input.action_press("move_forward")
	await _until(func(): return _o.state == St.DONE, 300)
	Input.action_release("move_forward")
	await _step(5)
	_check(_o.is_done() and not _p.sword_only and _p.weapons.visible and not is_instance_valid(_o.saber), "на улице ружья вернулись, меча нет")
	_check(_d.alive_count() == 0, "живых бабок в здании не осталось")
	_check(_s.rooms.all(func(r): return _through_door(r)) and not _s.doors_shut.visible, "классы снова открыты")
	_check(Game.hud._obj_text.text == objective and _d._marker.visible, "маршрут продолжается с той же задачи")
	await _step(40)
	_check(_o._entry.locked and _door_shut(), "двери СУНЦ закрылись за ним")
	_place(Vector3(16, 0.2, Kit.DOOR_Z), Vector3(0, 0, Kit.DOOR_Z))
	Input.action_press("move_forward")
	await _step(60)
	await _tap("dash")
	await _step(60)
	Input.action_release("move_forward")
	_check(_o.state == St.DONE and not _s.contains(_p.global_position) and _door_shut(), "обратно не войти, даже рывком")
	# slipped in before the leaves met: not buried alive
	_place(Vector3(6, Kit.GROUND, Kit.DOOR_Z), Vector3(20, 0, Kit.DOOR_Z))
	Input.action_press("move_forward")
	var out_again := await _until(func(): return _s.to_local(_p.global_position).x > 13.0, 300)
	Input.action_release("move_forward")
	await _step(40)
	_check(out_again and _door_shut() and not _p.is_dead, "оказавшегося внутри выпускают, и двери снова закрыты")
	_check(_o.state == St.DONE and not _p.sword_only, "повторно приказ не отдают")
	print("RESULT: ", "PASS" if _failed.is_empty() else "FAIL " + str(_failed), " (", _checks, " checks)")
	TestExit.quit(get_tree(), 0 if _failed.is_empty() else 1, _p)
