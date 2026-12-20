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
	_check(_granny_wall_check(), "Granny._wall_between: сквозь стену true, с одной стороны false")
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
