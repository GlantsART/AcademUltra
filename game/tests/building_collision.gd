extends Node3D
## Headless-регрессия коллизий зданий: крыши держат игрока, проход под приподнятой секцией, in_building, Granny._wall_between.
##
## Запуск (из корня репозитория):
##   godot --headless --fixed-fps 60 --path game res://tests/building_collision.tscn
## Код выхода: 0 — всё прошло, 1 — есть проваленные проверки.
##
## Карта не грузится: AkademWorld строит три маленьких дома 10x10 м (плоский, скатный, приподнятый),
## проверки идут настоящими лучами по Game.LAYER_WORLD / LAYER_NAV и реальным Player с выключенным управлением.
## Плоский дом с play=false: он попадает в коллизию только потому, что узкая boundary (x 18..22, z 4..6)
## пересекает его грань между углами, а центр и все вершины лежат за границей.

const TestExit := preload("res://tests/test_exit.gd")
const FLAT_X := 20.0    # дом [x, x+10] x [0, 10]: плоский, пол крыши y=8
const SLOPE_X := 40.0   # скатный: свес y=7.8 (на 0.45 м за стены), конёк y=11 при z=5
const OVERHANG := 0.45
const RAISED_X := 60.0  # приподнятая секция: низ y=5, верх y=9, под ней проход

var world: AkademWorld
var _checks := 0
var _failed: PackedStringArray = []


func _ready() -> void:
	world = AkademWorld.new()
	world.game_mode = true
	world.data = {"buildings": [_house(FLAT_X, 0.0, 8.0, false, false), _house(SLOPE_X, 0.0, 8.0, true), _house(RAISED_X, 5.0, 9.0)]}
	world.boundary = PackedVector2Array([Vector2(18, 4), Vector2(22, 4), Vector2(22, 6), Vector2(18, 6)])
	add_child(world)
	world._build_buildings()
	world.details_root = Node3D.new()
	world.add_child(world.details_root)
	world.data["entrances"] = [[25, 10, 0, 0, 0], [45, 10, 0, 0, 1], [65, 10, 0, 0, 2],
		[80, 10, 0, 0, 3], [100, 10, 0, 0, 4]]
	world.data["balconies"] = [26, 4, 0, 180, 0, 22, 4, 0, 180, 1]
	world.data["roofprops"] = [[28, 8, 5, 0, 2]]
	world._build_details()
	world.data["stadium"] = {"p": [200, -100], "yaw": 0, "straight": 33, "inner": 28,
		"outer": 34, "field": [40, 25], "lit": true, "stand": [6, 23], "depth": 6.4}
	world._build_stadium()
	world._add_collider(world, world._col_faces, Game.LAYER_WORLD | Game.LAYER_NAV, "Sports")
	_run.call_deferred()


func _house(x: float, base: float, top: float, slope := false, play := true) -> Dictionary:
	var b := {"v": [[x, 0], [x + 10, 0], [x + 10, 10], [x, 10]], "rings": [[0, 1, 2, 3]], "tris": [0, 1, 2, 0, 2, 3],
		"base": base, "top": top, "play": play}
	if slope:  # свес на 0.2 м ниже top и на OVERHANG за стены со всех сторон, конёк вдоль X
		var x0 := x - OVERHANG
		var x1 := x + 10 + OVERHANG
		b["roof"] = "hip"
		b["rv"] = [[x0, top - 0.2, -OVERHANG], [x1, top - 0.2, -OVERHANG], [x1, 11, 5], [x0, 11, 5],
			[x1, top - 0.2, 10 + OVERHANG], [x0, top - 0.2, 10 + OVERHANG]]
		b["rt"] = [0, 1, 2, 0, 2, 3, 3, 2, 4, 3, 4, 5]
	return b


func _ray(a: Vector3, b: Vector3, mask: int) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, mask))


func _check(ok: bool, label: String, detail := "") -> void:
	_checks += 1
	if not ok:
		_failed.append(label)
	print("  [", "PASS" if ok else "FAIL", "] ", label, ("  (" + detail + ")") if detail != "" else "")


## Игрок падает с 4 м над точкой; возвращает высоту ног после 150 тиков.
func _drop(p: Vector3, top: float) -> float:
	var pl := Player.new()
	pl.controls_enabled = false
	add_child(pl)
	pl.global_position = Vector3(p.x, top + 4.0, p.z)
	for i in 150:
		await get_tree().physics_frame
	var y := pl.global_position.y
	pl.queue_free()
	return y


func _run() -> void:
	for i in 3:
		await get_tree().physics_frame
	var down := Vector3(0, -40, 0)
	var fl := Vector3(FLAT_X + 5, 30, 5)
	var sl := Vector3(SLOPE_X + 5, 30, 2.5)
	var rs := Vector3(RAISED_X + 5, 30, 5)
	var hf := _ray(fl, fl + down, Game.LAYER_WORLD)
	_check(not hf.is_empty() and absf(hf.position.y - 8.0) < 0.15, "плоская крыша: пол на высоте top", str(hf.get("position")))
	var hs := _ray(sl, sl + down, Game.LAYER_WORLD)
	_check(not hs.is_empty() and absf(hs.position.y - 9.5) < 0.2, "скатная крыша: ловит на скате выше top", str(hs.get("position")))
	var ov := Vector3(SLOPE_X + 5, 30, -OVERHANG / 2.0)  # над самим свесом, за стеной
	var ho := _ray(ov, ov + down, Game.LAYER_WORLD)
	_check(not ho.is_empty() and absf(ho.position.y - 7.92) < 0.1, "скатная крыша: свес ловит луч (y≈7.92)", str(ho.get("position")))
	var hr := _ray(rs, rs + down, Game.LAYER_WORLD)
	_check(not hr.is_empty() and absf(hr.position.y - 9.0) < 0.15, "приподнятая секция: пол на её top", str(hr.get("position")))
	for p in [fl, sl, rs]:
		_check(_ray(p, p + down, Game.LAYER_NAV).is_empty(), "крыша не в LAYER_NAV (x=%.0f)" % p.x)
	_check(not _ray(Vector3(FLAT_X - 5, 1, 5), Vector3(FLAT_X + 5, 1, 5), Game.LAYER_NAV).is_empty(), "контроль: стена в LAYER_NAV")
	_check(_ray(Vector3(RAISED_X - 5, 1, 5), Vector3(RAISED_X + 15, 1, 5), Game.LAYER_WORLD).is_empty(), "под приподнятой секцией есть проход")
	var ceil_hit := _ray(Vector3(RAISED_X + 5, 1, 5), Vector3(RAISED_X + 5, 8, 5), Game.LAYER_WORLD)
	_check(not ceil_hit.is_empty() and absf(ceil_hit.position.y - 5.0) < 0.15, "под приподнятой секцией луч вверх встречает перекрытие y≈5", str(ceil_hit.get("position")))
	_check(world.in_building(Vector3(FLAT_X + 5, 0.1, 5), 0.4), "in_building: внутри дома на высоте ног 0.1 -> true")
	_check(world.in_building(Vector3(FLAT_X - 0.15, 0.1, 5), 0.32), "in_building: снаружи, но ближе радиуса к стене -> true")
	_check(not world.in_building(Vector3(FLAT_X - 6, 0.1, 5), 0.4), "in_building: снаружи -> false")
	_check(not world.in_building(Vector3(RAISED_X + 5, 0.1, 5), 0.4), "in_building: под приподнятой секцией -> false")
	var y_flat := await _drop(fl, 8.0)
	_check(absf(y_flat - 8.0) < 0.2, "Player падает на плоскую крышу и стоит на ней", "y=%.2f" % y_flat)
	var y_slope := await _drop(sl, 9.5)
	_check(absf(y_slope - 9.5) < 0.3, "Player падает на скат и стоит на нём (y≈9.5)", "y=%.2f" % y_slope)
	for sample: Vector3 in [Vector3(25, 2.84, 10.8), Vector3(45, 3.27, 11.3), Vector3(65, 2.815, 10.5),
			Vector3(80, 7, 12.5), Vector3(100, 3.94, 11.6), Vector3(26, 4.04, -0.5),
			Vector3(22, 6.145, -0.5), Vector3(28, 10.68, 5)]:
		var hit := _ray(sample + Vector3.UP, sample - Vector3.UP, Game.LAYER_WORLD)
		_check(not hit.is_empty() and absf(hit.position.y - sample.y) < 0.01, "верх детали %s" % sample, str(hit.get("position")))
		_check(_ray(sample + Vector3.UP, sample - Vector3.UP, Game.LAYER_NAV).is_empty(), "деталь над головой вне NAV x=%.0f" % sample.x)
	var porch := _ray(Vector3(25, 1, 11.3), Vector3(25, -1, 11.3), Game.LAYER_NAV)
	_check(not porch.is_empty() and absf(porch.position.y - 0.2) < 0.01, "точка выхода бабки на поверхности крыльца")
	_check(_ray(Vector3(45, 1.4, 13), Vector3(45, 1.4, 10.2), Game.LAYER_WORLD).is_empty(), "проход между столбами свободен")
	var y_canopy := await _drop(Vector3(25, 0, 10.8), 2.84)
	_check(absf(y_canopy - 2.84) < 0.05, "Player стоит на снегу на козырьке подъезда", "y=%.3f" % y_canopy)
	_check(world.in_solid_prop(Vector3(80, 1, 12.5)), "внутри стеклянного тамбура срабатывает проверка застревания")
	_check(not _ray(Vector3(238, 1, -96.5), Vector3(242, 1, -96.5), Game.LAYER_WORLD).is_empty(), "штанга ворот твёрдая")
	_check(_ray(Vector3(238, 1, -100), Vector3(242, 1, -100), Game.LAYER_WORLD).is_empty(), "створ ворот открыт")
	_check(not _ray(Vector3(236, 2, -63.7), Vector3(240, 2, -63.7), Game.LAYER_WORLD).is_empty(), "мачта твёрдая")
	_check(not _ray(Vector3(206, 5, -61), Vector3(206, 0, -61), Game.LAYER_WORLD).is_empty(), "на трибуне можно стоять")
	_check(_granny_wall_check(), "Granny._wall_between: сквозь стену true, с одной стороны false")
	await _side_walk_checks()
	_grandstand_nav_check()
	print("RESULT: ", "PASS" if _failed.is_empty() else "FAIL " + str(_failed), " (", _checks, " checks)")
	TestExit.quit(get_tree(), 1 if not _failed.is_empty() else 0, null)


## Настоящие Granny и Player без физики; стена x=FLAT_X. Через стену: ±0.45 м от неё (дистанция 0.9 м, в радиусе атаки);
## с одной стороны: игрок на -1.35 м от стены, та же дистанция 0.9 м.
func _granny_wall_check() -> bool:
	var pl := Player.new()
	var g := Granny.new()
	g.setup(1, pl)
	add_child(pl)
	add_child(g)
	pl.set_physics_process(false)
	g.set_physics_process(false)
	g.global_position = Vector3(FLAT_X - 0.45, 0, 5)
	pl.global_position = Vector3(FLAT_X + 0.45, 0, 5)
	var through := g._wall_between()
	pl.global_position = Vector3(FLAT_X - 1.35, 0, 5)
	var same_side := not g._wall_between()
	pl.queue_free()
	g.queue_free()
	return through and same_side


## Пол (WORLD) под подъездами и отдельные лестницы НГУ (_steps из ngu_fronts, стены условные).
func _floor(rect: Rect2, layers: int) -> void:
	var f := AkademKit.Builder.new()
	var a := rect.position
	var e := rect.end
	f.quad(Vector3(a.x, 0, a.y), Vector3(e.x, 0, a.y), Vector3(e.x, 0, e.y), Vector3(a.x, 0, e.y), Vector3.UP, Color.WHITE)
	world._add_collider(world, f.commit().get_faces(), layers, "TestFloor")


func _ngu_steps(at: Vector3, w: float, depth: float, back: float) -> void:
	var ngu: RefCounted = preload("res://scripts/akadem/ngu_fronts.gd").new()
	ngu.world = world
	ngu.b = AkademKit.Builder.new()
	ngu.wall = Transform3D(Basis.IDENTITY, at)
	if back < 0.0:  # площадка нового входа, как в _new_entry
		ngu._box(0, 0.28, back * 0.5, w, 0.56, -back, Color.GRAY)
		ngu._steps(w, depth, back)
	else:
		ngu._steps(w, depth)
	world._add_collider(world, ngu.b.commit().get_faces(), Game.LAYER_WORLD, "TestSteps")


## Настоящая Granny (капсула, floor_snap, маска), ведём её по прямой без ИИ.
func _walk(from: Vector3, to: Vector3, label: String, rise: float) -> void:
	var pl := Player.new()
	var g := Granny.new()
	g.setup(1, pl)
	add_child(g)
	g.set_physics_process(false)
	g.global_position = from
	var dir := (to - from).normalized()
	var top := 0.0
	var left := from.distance_to(to)
	for i in int(left / 3.0 * 60) + 30:
		await get_tree().physics_frame
		var vy := 0.0 if g.is_on_floor() else g.velocity.y - 20.0 / 60.0
		g.velocity = Vector3(dir.x * 5.0, vy, dir.z * 5.0)
		g.move_and_slide()
		top = maxf(top, g.global_position.y)
		left = (to - g.global_position).dot(dir)
		if left <= 0.0:
			break
	_check(left <= 0.0 and top > rise - 0.05, "Granny проходит: " + label,
		"осталось %.2f м, pos=%s, верх %.2f" % [maxf(left, 0.0), g.global_position, top])
	g.queue_free()
	pl.free()


func _side_walk_checks() -> void:
	_floor(Rect2(0, 10, 170, 30), Game.LAYER_WORLD)
	_ngu_steps(Vector3(130, 0, 12), 7.4, 3.7, 0.0)
	_ngu_steps(Vector3(150, 0, 20), 6.7, 2.92, -4.5)
	await get_tree().physics_frame
	# [центр подъезда x, отступ от фасада z, полуширина обхода, высота, на которую надо подняться]
	for w: Array in [[25, 0.4, 3.0, 0.3], [25, 0.8, 3.0, 0.3], [25, 1.35, 3.0, 0.2], [45, 0.4, 4.0, 0.3], [45, 1.5, 4.0, 0.3],
			[80, 6.0, 8.0, 0.3], [100, 0.4, 8.0, 0.36], [100, 2.0, 8.0, 0.36]]:
		var x := float(w[0])
		var z := 10.0 + float(w[1])
		var half := float(w[2])
		for side: float in [-1.0, 1.0]:
			await _walk(Vector3(x - half * side, 0, z), Vector3(x + half * side, 0, z),
				"вдоль фасада x=%.0f z=+%.2f dir=%.0f" % [x, float(w[1]), side], float(w[3]))
	for side: float in [-1.0, 1.0]:
		for z: float in [0.5, 1.8, 3.0]:
			await _walk(Vector3(130 - 6 * side, 0, 12 + z), Vector3(130 + 6 * side, 0, 12 + z),
				"поперёк лестницы НГУ z=+%.1f dir=%.0f" % [z, side], 0.45 if z < 2.5 else 0.15)
		for z: float in [-2.5, 0.7]:
			await _walk(Vector3(150 - 6 * side, 0, 20 + z), Vector3(150 + 6 * side, 0, 20 + z),
				"поперёк нового входа НГУ z=%.1f dir=%.0f" % [z, side], 0.54)
	# платформа Дома учёных: дверь в (100, 0, 36), лестница спускается к -Z
	var from_faces := world._col_faces.size()
	preload("res://scripts/akadem/house_front.gd").build(world, Vector3(100, 0, 36), Vector3(100, 0, 20))
	world._add_collider(world, world._col_faces.slice(from_faces), Game.LAYER_WORLD, "TestHouseFront")
	await get_tree().physics_frame
	for side: float in [-1.0, 1.0]:
		for z: float in [-2.0, -4.6, -5.8]:
			await _walk(Vector3(100 - 9 * side, 0, 36 + z), Vector3(100 + 9 * side, 0, 36 + z),
				"поперёк платформы Дома учёных z=%.1f dir=%.0f" % [z, side], 0.48 if z > -5.0 else 0.2)
	await _walk(Vector3(130, 0, 18), Vector3(130, 0.56, 13), "вверх по лестнице НГУ спереди", 0.56)
	await _walk(Vector3(150, 0, 13), Vector3(150, 0.56, 18.5), "на площадку нового входа сзади", 0.56)


## Трибуна: тело бабки не берёт ряды 0,42 м, поэтому путь обязан её обходить.
func _grandstand_nav_check() -> void:
	_floor(Rect2(165, -85, 85, 40), Game.LAYER_NAV)
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = Game.LAYER_NAV
	nm.cell_size = 0.5  # как в AkademMap._nav_settings
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 40.0
	nm.region_min_size = 4.0
	nm.filter_baking_aabb = AABB(Vector3(165, -4.5, -85), Vector3(85, 16.5, 40))
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, world)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	var stand := Rect2(206 - 23, -65.4, 46, 6.4)
	var on_stand := 0
	for v in nm.get_vertices():
		if v.y > 0.55 or stand.grow(-0.1).has_point(Vector2(v.x, v.z)):
			on_stand += 1
	_check(nm.get_polygon_count() > 0 and on_stand == 0, "в навмеше нет рядов трибуны", "вершин на трибуне %d" % on_stand)
	var map := NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map, 0.5)
	NavigationServer3D.map_set_cell_height(map, 0.25)
	NavigationServer3D.map_set_use_async_iterations(map, false)
	NavigationServer3D.map_set_active(map, true)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_use_async_iterations(region, false)
	NavigationServer3D.region_set_map(region, map)
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	NavigationServer3D.map_force_update(map)
	var path := NavigationServer3D.map_get_path(map, Vector3(206, 0, -70), Vector3(206, 0, -56), true)
	var inside := 0
	for i in range(1, path.size()):
		for k in 41:
			var p := path[i - 1].lerp(path[i], k / 40.0)
			if stand.grow(-0.1).has_point(Vector2(p.x, p.z)):
				inside += 1
	_check(path.size() > 2 and path[path.size() - 1].distance_to(Vector3(206, 0, -56)) < 1.0 and inside == 0,
		"путь за трибуну идёт в обход", "точек %d, внутри трибуны %d" % [path.size(), inside])
	NavigationServer3D.free_rid(region)
	NavigationServer3D.free_rid(map)