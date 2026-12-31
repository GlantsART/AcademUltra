extends Node3D
## godot --headless --fixed-fps 60 --path game res://tests/kind_moon.tscn
## For windowed inspection: -- --moon-shots=<absolute folder>

const TestExit := preload("res://tests/test_exit.gd")
const Moon := preload("res://scripts/kinds/moon.gd")
const Bottle := preload("res://scripts/kinds/moon_bottle.gd")
const DT := 1.0 / 60.0

var player: Player
var director: Director
var level: Node3D
var _failed := 0


class TestDirector extends Director:
	func _ready() -> void:
		set_process(false)
		set_physics_process(false)


func _ready() -> void:
	if TestExit.players_folder(get_tree()):
		return
	_run.call_deferred()


func _run() -> void:
	seed(105)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--moon-shots="):
			await _photos(arg.trim_prefix("--moon-shots="))
			TestExit.quit(get_tree(), int(_failed > 0), player)
			return
	await _fuse()
	await _bullet()
	await _extinguish("stream")
	await _extinguish("blind")
	await _extinguish("arm")
	await _death_and_knockback()
	await _chain(false)
	await _chain(true)
	await _dorm()
	await _raid()
	await _height()
	await _fresh()
	var grab := _spawn(Vector3(0, 0.01, -0.8))
	await _step(2)
	grab.set_physics_process(true)
	await _step(2)
	_check(player.is_dead and not _bottle(grab).burning(), "contact grab without lighting the fuse")
	print("KIND_MOON failures=", _failed)
	TestExit.quit(get_tree(), int(_failed > 0), player)


func _fresh() -> void:
	if is_instance_valid(level):
		level.queue_free()
		await get_tree().process_frame
	Game.kills = 0
	Game.map = null
	Game.hud = null
	Game.dev = null
	Game.set_state(Game.State.PLAY)
	level = Node3D.new()
	add_child(level)
	Game.main = level
	Effects.reset(level)
	_box(Vector3(0, -0.5, 0), Vector3(120, 1, 120))
	player = Player.new()
	level.add_child(player)
	Game.player = player
	player.controls_enabled = true
	player.set_physics_process(false)
	player.weapons.hide()
	player._snow.hide()
	director = TestDirector.new()
	director.player = player
	level.add_child(director)
	Game.director = director
	await _step(2)


func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	level.add_child(body)
	return body


func _spawn(at: Vector3, variant := GrannyKind.MOON) -> Granny:
	var granny := director.spawn_granny(at, variant)
	granny.rotation.y = PI
	granny.set_physics_process(false)
	if granny.kind:
		granny.kind.animate(0.0)
	return granny


func _bottle(granny: Granny) -> Bottle:
	return (granny.kind as Moon)._bottle


func _light(granny: Granny) -> void:
	granny.set_physics_process(true)
	granny.speed = 0.0
	await _step(2)
	_check(is_instance_valid(_bottle(granny)) and _bottle(granny).burning(), "starts fuse in clear line of sight")


func _fuse() -> void:
	for position: String in ["2 m", "4 m", "12 m", "wall", "dash", "floor", "ceiling", "god"]:
		await _fresh()
		var granny := _spawn(Vector3(0, 0.01, -7.3))
		await _step(2)
		await _light(granny)
		var bottle := _bottle(granny)
		var timer := bottle._timer
		if position == "2 m":
			var time_left := timer.time_left
			get_tree().paused = true
			await get_tree().create_timer(1.3).timeout
			get_tree().paused = false
			_check(time_left >= 1.18 and timer.time_left == time_left and granny.is_alive(), "full fuse and pause preserve its duration")
		var distance := 4.0 if position == "4 m" else 2.0
		player.position.z = granny.position.z + (12.0 if position == "12 m" else distance)
		if position == "wall":
			_box(granny.position + Vector3(0, 1.0, 1.0), Vector3(5, 3, 0.2))
		elif position in ["floor", "ceiling"]:
			player.position.y = -1.9 if position == "floor" else 2.0
			if position == "ceiling":
				_box(Vector3(0, 1.9, player.position.z - 1.0), Vector3(5, 0.12, 5))
		while timer.time_left > DT * 1.5 and granny.is_alive():
			await _step()
		_check(granny.is_alive() and not player.is_dead, "%s: no early blast" % position)
		if position == "dash":
			player._begin_dash(Vector3.RIGHT, Basis.IDENTITY, Time.get_ticks_msec() / 1000.0, true)
		elif position == "god":
			Game.dev = Game.DevMode.new()
			Game.dev.god = true
		await _step(4)
		_check(not granny.is_alive() and player.is_dead == (position == "2 m") and Game.kills == 1,
			"%s: blast respects range, cover and dash" % position)


func _bullet() -> void:
	await _fresh()
	var granny := _spawn(Vector3(0, 0.01, -10))
	var near := _spawn(Vector3(-3.35, 0.01, -10), 1)
	var covered := _spawn(Vector3(2.6, 0.01, -10), 1)
	_box(Vector3(1.2, 1.1, -10.0), Vector3(0.20, 2.4, 2.1))
	await _step(2)
	var hit := _aim_at_bottle(granny)
	_check(hit.get("collider") == granny.hitboxes["Weapon"], "distant shot ray finds the bottle before the arm")
	if hit.get("collider") == granny.hitboxes["Weapon"]:
		granny.take_hit(hit.collider.get_meta("part"), 34, Vector3.FORWARD, hit.position)
	await _step()
	_check(not granny.is_alive() and not near.is_alive() and covered.is_alive() and not player.is_dead,
		"bullet blast kills owner and exposed neighbour at 3 m")
	_check(Game.kills == 2 and player._trauma > 0.0, "exactly two kills and distance-based shake")


func _aim_at_bottle(granny: Granny) -> Dictionary:
	var at := _bottle(granny).mesh.to_global(Bottle.BELLY)
	var from := player.camera.global_position
	var q := PhysicsRayQueryParameters3D.create(from, at, Bottle.SOLID | Game.LAYER_HITBOX)
	q.collide_with_areas = true
	return get_world_3d().direct_space_state.intersect_ray(q)


func _extinguish(method: String) -> void:
	await _fresh()
	var granny := _spawn(Vector3(0, 0.01, -2.0))
	await _step(2)
	await _light(granny)
	var bottle := _bottle(granny)
	if method == "stream":
		player.piss.advance(0.36, Player.EYE_HEIGHT, player.camera)
		_check(not granny.blinded, "low stream impact does not blind")
		player.piss.stop()
	elif method == "blind":
		granny.blind()
	else:
		granny.take_hit("Arm_R", Granny.LIMB_HP, Vector3.FORWARD, bottle.global_position)
		_check(not granny.hitboxes.has("Weapon") and bottle._debris and granny.is_alive()
			and granny.state != Granny.S.ACT, "severed arm drops the burning bottle immediately")
		granny.position.x = 8.0
	if method != "arm":
		_check(not bottle.burning() and not bottle._hiss.playing, "%s stops the fuse and hiss" % method)
	await _step(76)
	_check(granny.is_alive() and Game.kills == 0, "%s prevents the held blast" % method)
	if method == "arm":
		_check(_blasts() == 1, "severed arm's fuse expires in the dropped bottle")
		_check(granny.leap_range == Granny.LEAP_RANGE, "without the bottle she jumps like the others")
	else:
		_check(not player.is_dead and not bottle.burning() and _blasts() == 0, "%s prevents relighting" % method)
		player.position = Vector3(0, 0, 9)
		granny.take_hit("Weapon", 34, Vector3.FORWARD, bottle.global_position)
		_check(Game.kills == 1, "%s: a bullet still detonates the bottle" % method)


func _death_and_knockback() -> void:
	await _fresh()
	var inert := _spawn(Vector3(5, 0.01, -4))
	var granny := _spawn(Vector3(0, 0.01, -5))
	await _step(2)
	inert.take_hit("Head", 40, Vector3.FORWARD, inert.global_position + Vector3.UP)
	inert.set_physics_process(true)
	_check(not inert.hitboxes.has("Weapon") and _blasts() == 0, "no blast at the moment of her death")
	await _step(24)
	_check(_blasts() == 0, "none while she falls: time to step back")
	await _step(36)
	_check(_blasts() == 1 and inert.parts.is_empty() and Game.kills == 1, "dead, she blows up on the ground, one kill")
	await _light(granny)
	var bottle := _bottle(granny)
	granny.take_hit("Head", 40, Vector3.FORWARD, granny.global_position + Vector3.UP)
	_check(bottle.burning() and bottle._debris == null and Game.kills == 2, "a lit bottle stays in her hand as she falls")
	await _step(76)
	_check(Game.kills == 2 and not player.is_dead and not is_instance_valid(bottle), "a lit one too, and only once")
	for how: String in ["2 m", "4 m", "torn apart"]:
		await _fresh()
		var dead := _spawn(Vector3(0, 0.01, -4.0 if how == "4 m" else -2.0))
		var near := _spawn(dead.position + Vector3(-3, 0, 0), 1)
		await _step(2)
		if how == "torn apart":
			dead.take_hit("Torso", Granny.GIB_DAMAGE, Vector3.UP, dead.global_position + Vector3.UP)
		else:
			dead.take_hit("Head", 40, Vector3.UP, dead.global_position + Vector3.UP)
		dead.set_physics_process(true)
		await _step(26)
		_check(not player.is_dead and near.is_alive(), "%s: nothing for the first 0.4 s" % how)
		await _step(70)
		_check(player.is_dead == (how != "4 m") and not near.is_alive() and Game.kills == 2, "%s: the blast on the ground kills him within 3.2 m and her neighbour" % how)
	await _fresh()
	granny = _spawn(Vector3(0, 0.01, -4))
	await _step(2)
	await _light(granny)
	granny.knockback(Vector3.FORWARD, 12.0)
	await _step(14)
	_check(granny.state == Granny.S.STAGGER and _bottle(granny).burning(), "knockback leaves the fuse running outside ACT")
	await _step(62)
	_check(Game.kills == 1 and not player.is_dead and level.get_node("MoonBlast").position.z < -7.0,
		"knocked-back granny explodes at her new position")


func _chain(reload: bool) -> void:
	await _fresh()
	var first := _spawn(Vector3(-4.0, 0.01, -10))
	var second := _spawn(Vector3(-0.4, 0.01, -10))
	var third := _spawn(Vector3(3.2, 0.01, -10))
	await _step(2)
	first.take_hit("Weapon", 34, Vector3.FORWARD, _bottle(first).global_position)
	_check(not first.is_alive() and not second.is_alive() and third.is_alive() and _blasts() == 1 and Game.kills == 2,
		"first blast kills its neighbour without a recursive blast")
	if reload:
		await _fresh()
		await _step(22)
		_check(_blasts() == 0 and Game.kills == 0, "level reload cancels the old chain")
		return
	get_tree().paused = true
	await get_tree().create_timer(0.4).timeout
	get_tree().paused = false
	_check(_blasts() == 1 and third.is_alive(), "pause freezes the chain timer")
	await _step(8)
	_check(third.is_alive(), "third granny survives before the 0.15 s chain delay")
	await _step(3)
	_check(_blasts() == 2 and not third.is_alive() and Game.kills == 3, "second blast reaches the third granny")
	await _step(10)
	_check(_blasts() == 3 and Game.kills == 3, "three blasts and three unique kills")


func _dorm() -> void:
	await _fresh()
	var kit := MissionDorm.build_set(level, {"door": [0, 0, 0], "face": [0, -1]})
	var gun: Minigun = kit.minigun
	var ildar: Node3D = kit.ildar
	gun.mount(player)
	player.set_physics_process(true)
	await _step(2)
	var start := player.position
	var granny := _spawn(start + Vector3(0, 0.01, -7.42))
	granny.speed = 6.3
	granny.pace = 1.25
	granny.can_jump = false
	granny.set_physics_process(true)
	var gun_time := Minigun.SPIN_UP + ceilf(Granny.TORSO_HP / Minigun.DAMAGE) / Minigun.RPS
	_check(gun_time < Moon.FUSE_TIME, "dorm: spin-up and three torso shots take %.2f s of the %.2f s fuse"
		% [gun_time, Moon.FUSE_TIME])
	var held := _bottle(granny)
	Input.action_press("fire")
	var ticks := 0
	while granny.is_alive() and ticks < 72:
		var torso := granny.parts["Torso"] as Node3D
		gun.aim_at(torso.to_global(granny.boxes["Torso"].get_center()))
		await _step()
		ticks += 1
	Input.action_release("fire")
	_check(not granny.is_alive() and gun.shots >= 1 and ticks < 72 and player.velocity == Vector3.ZERO
		and player.position.distance_to(start) < 0.25,
		"dorm: real mounted fire kills the charging granny while player stays at the gun (%d ticks)" % ticks)
	if is_instance_valid(held) and held.burning():
		var range_at_shot := held._center().distance_to(Bottle.player_center(player))
		_check(range_at_shot > Bottle.PLAYER_RADIUS, "dorm: charged bottle still %.2f m away at the kill" % range_at_shot)
	await _step(75)
	_check(Game.kills == 1 and not player.is_dead, "dorm: approaching fuse cannot kill after the aimed shots")
	gun.position = Vector3(8.75, 0, -9.95)
	gun.aim_at(gun.global_position + Vector3.FORWARD * 10.0)
	granny = _spawn(Vector3(11.18, 0.01, -9.0))
	await _step(3)
	var bottle := _bottle(granny)
	var origin := bottle._center()
	var point := Bottle.player_center(player)
	_check(origin.distance_to(point) < Bottle.PLAYER_RADIUS
		and not Bottle.clear_ray(get_world_3d().direct_space_state, origin, point), "dorm: actual wardrobe between gun and in-range blast")
	granny.take_hit("Weapon", 34, Vector3.FORWARD, origin)
	_check(not player.is_dead, "dorm: actual barricade stops the blast")
	var rest := ildar.global_transform
	granny = _spawn(ildar.global_position + Vector3(0, 0.01, -1.5))
	await _step(2)
	granny.take_hit("Weapon", 34, Vector3.FORWARD, _bottle(granny).global_position)
	_check(is_instance_valid(ildar) and ildar.visible and ildar.global_transform == rest, "dorm: blast leaves Ildar alone")


func _blasts() -> int:
	return level.find_children("*MoonBlast*", "Node3D", false, false).size()


func _raid() -> void:
	await _fresh()
	var map := MapBuilder.new()
	level.add_child(map)
	map.yarche = Node3D.new()
	map.add_child(map.yarche)
	map.yarche.position.x = 28.0
	director.map = map
	Game.map = map
	Game.hud = Hud.new()
	level.add_child(Game.hud)
	director.raid = Director.Raid.new(director)
	director._front_stage = true
	var granny := _spawn(Vector3(0, 0.01, -2))
	granny.join_raid(false)
	await _step(2)
	await _light(granny)
	granny.take_hit("Head", 40, Vector3.FORWARD, granny.global_position + Vector3.UP)
	await _step(76)
	_check(not player.is_dead and director.raid.escapes == 1 and player.dash_charges == 0,
		"raid: break_free works against a dropped bottle")
	director.raid._safe = 0.0
	granny = _spawn(Vector3(0, 0.01, -2))
	granny.join_raid(false)
	granny.take_hit("Weapon", 34, Vector3.FORWARD, _bottle(granny).global_position)
	_check(player.is_dead and director.raid.escapes == 1, "raid: one more blast is lethal after the bar is spent")


## From a roof: her own fuse is not his "cheese" (cheese_watch.gd), a bullet in the bottle is.
func _height() -> void:
	for shot: bool in [false, true]:
		await _fresh()
		var watch := CheeseWatch.new()
		level.add_child(watch)
		watch.elevated = true
		player.position = Vector3(0, 5, 0)
		var granny := _spawn(Vector3(0, 0.01, -12))
		if shot:
			granny.take_hit("Weapon", 34, Vector3.FORWARD, granny.position)
		else:
			_bottle(granny).explode()
		_check(not granny.is_alive() and Game.kills == 1 and watch.cheese_kills == int(shot), "height: %s" % ("a shot counts" if shot else "her own fuse does not"))


func _photos(folder: String) -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("71818e")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("c2ddff")
	world.environment.ambient_light_energy = 0.65
	world.environment.glow_enabled = true
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var camera := Camera3D.new()
	camera.fov = 45.0
	add_child(camera)
	for side: bool in [false, true]:
		await _fresh()
		var ground := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(60, 60)
		var snow := StandardMaterial3D.new()
		snow.albedo_color = Color("d3dce8")
		plane.material = snow
		ground.mesh = plane
		level.add_child(ground)
		var granny := _spawn(Vector3(0, 0.01, -11))
		granny.set_physics_process(true)
		await _step(24)
		await _photo(camera, granny.position, side, folder, "run")
		while granny.state != Granny.S.ACT:
			await _step()
		await _step(25)
		await _photo(camera, granny.position, side, folder, "fuse")
		player.position.z = 13.0
		granny.speed = 0.0
		while granny.is_alive():
			await _step()
		await _step(10)
		await _photo(camera, level.get_node("MoonBlast").position - Vector3.UP * 0.7, side, folder, "blast")


func _photo(camera: Camera3D, at: Vector3, side: bool, dir: String, stage: String) -> void:
	get_tree().paused = true
	camera.make_current()
	var offset := Vector3(-3.6, Player.EYE_HEIGHT, 0.9) if side else Vector3(-0.03, Player.EYE_HEIGHT, 3.7)
	if stage == "blast":
		offset *= Vector3(1.6, 1.0, 1.6)
	camera.position = at + offset
	camera.look_at(at + Vector3.UP * (0.85 if stage == "run" else 1.05))
	await RenderingServer.frame_post_draw
	var file := dir.path_join("moon_%s_%s.png" % [stage, "side" if side else "eyes"])
	_check(get_viewport().get_texture().get_image().save_png(file) == OK, file)
	get_tree().paused = false


func _step(count := 1) -> void:
	for i in count:
		await get_tree().physics_frame


func _check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		_failed += 1
