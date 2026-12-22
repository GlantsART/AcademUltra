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


func _box(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_WORLD
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = size
	body.add_child(cs)
	body.position = at
	add_child(body)


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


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
	print("RESULT: ", "PASS" if failed == 0 else "FAIL %d" % failed)
	TestExit.quit(get_tree(), int(failed != 0), null)
