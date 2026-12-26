extends Node3D
## Проверка исправленных ошибок без загрузки карты: тела бабок падают до земли, кровь ложится только на пол,
## не проходит сквозь стены и не красит персонажей, громкость по умолчанию 75 %.
##   godot --headless --fixed-fps 60 --path game res://tests/bugfix_regression.tscn

const TestExit := preload("res://tests/test_exit.gd")
const Preferences := preload("res://scripts/preferences.gd")

class QuietDirector extends Director:
	func _ready() -> void:
		set_physics_process(false)

var d := QuietDirector.new()
var failed := 0


func _check(ok: bool, label: String, detail := "") -> void:
	if not ok:
		failed += 1
	print("PASS " if ok else "FAIL ", label, "  ", detail)


func _box(size: Vector3, at: Vector3, layer := Game.LAYER_WORLD) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = size
	body.add_child(cs)
	body.position = at
	add_child(body)


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## A granny on the far side of a fence (no navigation bit: the path runs straight through it) must not stand
## pressed against it for ever: she sidesteps round the fence and reaches him.
func _chase_round_fence() -> void:
	var stub := MapBuilder.new()
	stub.is_nav_ready = true
	var saved_map = Game.map
	Game.map = stub
	d.map = stub
	var pl := Player.new()
	pl.position = Vector3(100, 0.02, 10)
	add_child(pl)
	pl.invulnerable_until = INF
	d.player = pl
	_box(Vector3(40, 1, 40), Vector3(100, -0.5, 0), Game.LAYER_WORLD | Game.LAYER_NAV)   # the only navigable floor
	_box(Vector3(6, 1.5, 0.4), Vector3(100, 0.75, 0))                                       # fence: no navigation bit
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = Game.LAYER_NAV
	nm.cell_size = 0.5
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 40.0
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, self)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_use_async_iterations(map, false)
	NavigationServer3D.map_set_cell_size(map, 0.5)
	NavigationServer3D.map_set_cell_height(map, 0.25)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_use_async_iterations(region, false)
	NavigationServer3D.region_set_map(region, map)
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	await _ticks(3)
	var g := d.spawn_granny(Vector3(100, 0.05, -10), 1)
	g._weave_a = 0.0   # no zigzag and no flank: luck must not take her round the end of the fence
	g._flank = 0.0
	g._flank_t = INF
	var t := 0
	var reached := false
	while t < 15 * 60:
		await _ticks(1)
		t += 1
		if Vector2(g.global_position.x - 100.0, g.global_position.z - 10.0).length() < 2.0:
			reached = true
			break
	_check(reached, "a granny behind a fence walks round it to him",
		"%.1f s, at (%.1f, %.1f)" % [t / 60.0, g.global_position.x, g.global_position.z])
	g.queue_free()
	pl.queue_free()
	NavigationServer3D.free_rid(region)
	Game.map = saved_map
	d.map = null


## Tree trunks are not in the navmesh: a granny put into one would stand there for ever and a wave would never end.
func _spawn_beside_trunk() -> void:
	var stub := MapBuilder.new()
	add_child(stub)
	d.map = stub
	_box(Vector3(0.7, 6, 0.7), Vector3(200, 3, 0))
	await _ticks(2)
	var s := d._snap_nav(Vector3(200, 0, 0))
	_check(Vector2(s.x - 200.0, s.z).length() >= 0.67, "no granny is put into a trunk", str(s))
	d.map = null
	stub.free()


func _ready() -> void:
	seed(5)
	_box(Vector3(60, 1, 60), Vector3(0, -0.5, 0))
	_box(Vector3(0.3, 6, 60), Vector3(6, 3, 0))     # стена x = 6
	_box(Vector3(4, 0.2, 4), Vector3(-10, 3.0, 0))  # козырёк над полом
	Models.prepare_grannies()
	add_child(d)
	Game.director = d
	Effects.reset(self)
	await _ticks(2)

	for height: float in [0.0, 3.0, 12.0]:
		var g := d.spawn_granny(Vector3(0, height, 0), 1)
		g.velocity = Vector3(2, 5 if height > 0.0 else 0, 0)
		g._die(Vector3.FORWARD, false, true)
		var t := 0
		while g.state != Granny.S.DEAD and t < 600:
			await _ticks(1)
			t += 1
		_check(g.state == Granny.S.DEAD and g.global_position.y < 0.1, "a body killed at %d m lies on the ground" % height,
			"y=%.2f after %d ticks" % [g.global_position.y, t])
		g.queue_free()
	var lost := d.spawn_granny(Vector3(200, 5, 0), 1)
	lost._die(Vector3.FORWARD, false, true)
	await _ticks(int(Granny.FALL_LIMIT * 60) + 5)
	_check(lost.state == Granny.S.DEAD, "a body over the void stops falling after the limit")
	lost.queue_free()

	Effects._decals.map(func(x): x.free())
	Effects._decals.clear()
	for i in 60:
		Effects.blood_burst(Vector3(5.2, 1.0, 0), Vector3.RIGHT, 10, true)
	var beyond := Effects._decals.filter(func(x): return x.global_position.x > 6.0)
	_check(Effects._decals.size() > 100 and beyond.is_empty(), "blood does not pass through a wall", "%d stains" % Effects._decals.size())
	_check(Effects._decals.all(func(x): return x.size.y < Effects.BLOOD_DEPTH + 0.01 and x.global_position.y < 0.2 and x.normal_fade > 0.0),
		"stains are flat and lie on the floor")
	var n := Effects._decals.size()
	Effects.ground_splat(Vector3(-10, 1.2, 0))
	_check(Effects._decals.size() == n + 1 and Effects._decals.back().global_position.y < 0.5, "a stain under a canopy stays under it")
	n = Effects._decals.size()
	Effects.ground_splat(Vector3(300, 1.0, 0))
	_check(Effects._decals.size() == n, "no floor below, no stain in the air")

	var granny := d.spawn_granny(Vector3(0, 0, 5), 2)
	var meshes := granny.model.find_children("*", "MeshInstance3D", true, false)
	var decal: Decal = Effects._decals[0]
	_check(not meshes.is_empty() and meshes.all(func(m): return m.layers & decal.cull_mask == 0), "blood does not paint grannies",
		"%d meshes" % meshes.size())
	for model in ["shotgun", "ak74", "car_niva_a", "anton"]:
		var m := Models.instance(model)
		var parts := m.find_children("*", "MeshInstance3D", true, false)
		_check(parts.all(func(x): return x.layers & decal.cull_mask == 0), "blood does not paint " + model)
		m.free()

	var prefs := Preferences.new()
	_check(Preferences.BUSES.all(func(b): return prefs.values[b] == 75), "default volume is 75 %")
	prefs.counter.free()
	prefs.free()
	await _chase_round_fence()
	await _spawn_beside_trunk()
	print("RESULT: ", "PASS" if failed == 0 else "FAIL %d" % failed)
	TestExit.quit(get_tree(), int(failed != 0), null)
