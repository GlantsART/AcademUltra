extends Node3D
## Headless integration test, including the real district, tiled navigation and Player.
## godot --headless --fixed-fps 60 --path game res://tests/sunc_walk.tscn

const TestExit := preload("res://tests/test_exit.gd")
const Sunc := preload("res://scripts/akadem/sunc.gd")
const Kit := preload("res://scripts/akadem/sunc_kit.gd")
const Classes := preload("res://scripts/akadem/sunc_classes.gd")
const Z := Kit.DOOR_Z
const F := Kit.GROUND
const H := Kit.RISE
var map: AkademMap
var school: Sunc
var player: Player
var watch: StuckWatch
var cheese: CheeseWatch
var checks := 0
var failures := PackedStringArray()


func _ready() -> void:
	map = AkademMap.new()
	Game.map = map
	add_child(map)
	map.build()
	school = map.world.sunc
	_check(school != null and school in map.buildings, "корпус входит в карту и разрушается вместе с ней")
	if not school:
		TestExit.quit(get_tree(), 1, null)
		return
	player = Player.new()
	Game.player = player
	add_child(player)
	player.controls_enabled = true
	var start: Array = school.keypoint().p
	player.global_position = Vector3(start[0], 0.25, start[1])
	watch = StuckWatch.new()
	add_child(watch)
	cheese = CheeseWatch.new()
	add_child(cheese)
	Game.set_state(Game.State.PLAY)
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
	print("  [", "PASS" if ok else "FAIL", "] ", message)


func _ray(a: Vector3, b: Vector3, mask := Game.LAYER_WORLD) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(school.to_global(a), school.to_global(b), mask)
	return get_world_3d().direct_space_state.intersect_ray(query)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Only set the look direction and the forward action. No warp, jump or manual velocity.
func _walk(p: Vector3) -> bool:
	var target := school.to_global(p)
	for i in 240:
		var d := target - player.global_position
		var distance := Vector2(d.x, d.z).length()
		if distance < 0.12:
			break
		player.set_look(atan2(-d.x, -d.z))
		Input.action_press("move_forward", clampf(0.35 + distance * 0.7, 0.45, 1.0))
		await get_tree().physics_frame
	Input.action_release("move_forward")
	await _frames(10)
	if player.is_on_floor() and target.distance_to(player.global_position) < 0.32:
		return true
	print("  stopped at ", school.to_local(player.global_position), " on the way to ", p)
	return false


func _route(points: Array) -> bool:
	for p: Vector3 in points:
		if not await _walk(p):
			return false
	return true


func _flight(level: int, upward: bool) -> bool:
	var y := F + level * H
	var steps := [Vector3(0, y, Z + 1.45), Vector3(-8.29, y + H / 2, Z + 1.45),
		Vector3(-8.29, y + H / 2, Z - 1.45), Vector3(0, y + H, Z - 1.45)]
	if not upward:
		steps.reverse()
	return await _route(steps)


func _geometry() -> void:
	var door := school.to_global(Vector3(Kit.HALF, 0, Z))
	_check(door.distance_to(Vector3(-299.657, 0, -395.837)) < 0.4, "главная дверь у входа OSM 12759357564")
	_check(not _ray(Vector3(13, 1.5, Z), Vector3(8, 1.5, Z)).is_empty(), "стеклянные створки закрыты")
	_check(_ray(Vector3(13, 1.5, Z), Vector3(6, 1.5, Z), Game.LAYER_NAV).is_empty(), "вход открыт для навигации")
	_check(not _ray(Vector3(13, 1.5, Z + 2.48), Vector3(8, 1.5, Z + 2.48)).is_empty(), "боковая витрина непроходима")
	_check(not _ray(Vector3(13, 5, Z), Vector3(8, 5, Z)).is_empty(), "над входом есть стена")
	_check(not _ray(Vector3(-14, 1.6, 28), Vector3(-9, 1.6, 28)).is_empty(), "западная стена")
	_check(not _ray(Vector3(-1, 1.6, -25), Vector3(-1, 1.6, -15)).is_empty(), "наружная стена второго крыла")
	_check(not _ray(Vector3(0, 1.4, 22), Vector3(-4, 1.4, 22)).is_empty(), "перегородка аудитории")
	_check(not _ray(Vector3(-8, 2.52, 20), Vector3(-8, 0.42, 20)).is_empty(), "парты имеют коллизию")
	for roof: Vector3 in [Vector3(5, F + 4 * H, 34), Vector3(6, F + 5 * H, 6), Vector3(17, F + 5 * H, -15)]:
		var a := roof + Vector3.UP * 2.4
		var b := roof + Vector3.DOWN * 0.55
		var hit := _ray(a, b)
		_check(not hit.is_empty() and absf(hit.position.y - roof.y) < 0.04 and _ray(a, b, Game.LAYER_NAV).is_empty()
			and not map.indoors(school.to_global(roof + Vector3.UP * 0.01)), "крыша %.1f м: держит, вне навигации и под снегом" % roof.y)


func _walkthrough() -> void:
	_check(await _walk(Vector3(10.4, F, Z)), "вход с площади без прыжка")
	await _frames(90)
	_check(_ray(Vector3(13, 1.5, Z), Vector3(6, 1.5, Z)).is_empty(), "створки не закрываются на игроке")
	_check(await _walk(Vector3(0, F, Z)), "через тамбур в холл")
	await _frames(100)
	_check(not _ray(Vector3(13, 1.5, Z), Vector3(8, 1.5, Z)).is_empty(), "двери снова закрыты")
	_check(not map.in_building(player.global_position, 0.4) and not player._snow.visible
		and watch.stuck_reason.is_empty(), "в холле нет снегопада и ложного спасения")
	_check(await _route([Vector3(0, F, 18.08), Vector3(-4.82, F, 18.08), Vector3(0, F, 18.08)]), "в лекционную 1.2 и назад")
	for level in 4:
		var ok := await _flight(level, true)
		_check(ok and not player._snow.visible, "подъём на этаж %d" % (level + 2))
		if not ok:
			return
		if level == 2:
			var y := F + 3 * H
			_check(await _route([Vector3(0, y, 18.08), Vector3(4.52, y, 18.08), Vector3(0, y, 18.08)]), "химическая лаборатория 4.19")
	var n := Kit.NORTH.translated_local(Vector3.UP * (F + 4 * H))
	var end := n * Vector3(11.65, 0, 10.36)
	var turn := n * Vector3(25.15, 0, 10.36)
	var lab := n * Vector3(25.15, 0, 14.59)
	_check(await _route([end, turn, lab]) and not player._snow.visible, "через стык крыльев в лабораторию оптики 5.15")
	Game.add_kill()
	_check(not cheese.elevated and cheese.cheese_kills == 0, "пятый этаж не считается крышей для FPV-дрона")
	_check(await _route([turn, end]), "из лаборатории к лестнице")
	for level in range(3, -1, -1):
		var ok := await _flight(level, false)
		_check(ok, "спуск на этаж %d" % (level + 1))
		if not ok:
			return
	_check(await _route([Vector3(0, F, Z), Vector3(18, 0, Z)]) and player._snow.visible, "выход со стороны холла на улицу")
	_check(watch.stuck_reason.is_empty(), "StuckWatch не срабатывал за весь маршрут")


func _connected(start: Vector3, goal: Vector3) -> bool:
	var path := NavigationServer3D.map_get_path(get_world_3d().navigation_map, start, goal, true)
	return not path.is_empty() and path[0].distance_to(start) < 0.85 and path[-1].distance_to(goal) < 0.85


## Points inside each doorway, far enough from the corridor that a partial path cannot pass.
func _room_goals(level: int) -> PackedVector3Array:
	var y := F + H * level + 0.2
	var goals := PackedVector3Array()
	for i in 5:
		var x := 2.225 + i * Classes.N_BAY
		goals.append(Kit.NORTH * Vector3(x, y, 6.69))
		if i != 1:  # the connecting corridor
			goals.append(Kit.NORTH * Vector3(x, y, 14.0))
	if level < 4:
		for i in 4:
			var z := Kit.STEP + 1.84 + i * Classes.S_BAY
			for x: float in [-4.04, 4.04]:
				goals.append(Vector3(x, y, z))
	return goals


func _navigation() -> void:
	var deadline := Time.get_ticks_msec() + 30000
	while not map.is_nav_ready and Time.get_ticks_msec() < deadline:
		OS.delay_msec(3) # allow the background bake to finish under --fixed-fps
		await get_tree().physics_frame
	_check(map.is_nav_ready, "навигация запеклась")
	if not map.is_nav_ready:
		return
	var start := school.to_global(Vector3(18, 0.2, Z))
	var reached := 0
	for level in 5:
		var goal := school.to_global(Kit.NORTH * Vector3(11.65, F + H * level + 0.2, 10.36))
		_check(_connected(start, goal), "путь с улицы в северное крыло, этаж %d" % (level + 1))
		_check(_connected(goal, start), "обратный путь на площадь, этаж %d" % (level + 1))
		for room in _room_goals(level):
			var entry := school.to_global(room)
			if map.indoors(entry) and _connected(start, entry) and _connected(entry, start):
				reached += 1
			else:
				print("  unreachable classroom at ", room)
	_check(reached == 77, "путь с площади и обратно: %d/77 помещений" % reached)


func _enemy_entry() -> void:
	# The player has left the square's door sensor. Let the leaves close completely.
	await _frames(95)
	_check(not _ray(Vector3(13, 1.5, Z), Vector3(8, 1.5, Z)).is_empty(), "после выхода двери закрылись")
	var g := Granny.new()
	g.setup(1, player)
	g.position = school.to_global(Vector3(16.5, 0.2, Z))
	g.goal_override = school.to_global(Vector3(0, F, Z))
	add_child(g)
	for i in 600:
		await get_tree().physics_frame
		if g.global_position.distance_to(g.goal_override) < 1.4:
			break
	_check(g.global_position.distance_to(g.goal_override) < 1.4 and not player.is_dead,
		"бабка сама открыла двери и прошла в холл")
	g.queue_free()


func _run() -> void:
	await _frames(25)
	_geometry()
	await _walkthrough()
	await _navigation()
	if map.is_nav_ready and failures.is_empty():
		await _enemy_entry()
	print("RESULT: ", "PASS" if failures.is_empty() else "FAIL " + str(failures), " (", checks, " checks)")
	TestExit.quit(get_tree(), 0 if failures.is_empty() else 1, player)
