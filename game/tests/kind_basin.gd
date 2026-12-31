extends Node3D
## godot --headless --fixed-fps 60 --path game res://tests/kind_basin.tscn

const TestExit := preload("res://tests/test_exit.gd")
const DT := 1.0 / 60.0
const EYE := Vector3(0, Player.EYE_HEIGHT, -5)

var player: Player
var g: Granny
var basin: Node3D
var _failed := 0


func _ready() -> void:
	Effects.reset(self)
	Models.prepare_grannies()
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(60, 1, 60)
	cs.position.y = -0.5
	floor_body.add_child(cs)
	add_child(floor_body)
	player = Player.new()
	player.position.z = -5
	add_child(player)
	player.set_physics_process(false)
	_run.call_deferred()


func _spawn() -> void:
	if g:
		g.free()
	g = Granny.new()
	g.setup(GrannyKind.BASIN, player)
	add_child(g)
	g.set_physics_process(false)
	basin = Models.find(g.model, "Weapon")
	if g.kind:
		_pose(Granny.S.CHASE)


func _pose(state: Granny.S, ticks := 24) -> void:
	g.state = state
	for i in ticks:
		g._state_t += DT
		g._animate(DT, 4.0 if state == Granny.S.CHASE else 0.0)
		g.kind.animate(DT)
	for area: Area3D in g.hitboxes.values():
		area.force_update_transform()


func _ray(from: Vector3, at: Vector3, damage := 0.0) -> String:
	var dir := from.direction_to(at)
	var q := PhysicsRayQueryParameters3D.create(from, at + dir, Game.LAYER_HITBOX)
	q.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit or hit.collider.get_meta("granny") != g:
		return ""
	var part := String(hit.collider.get_meta("part"))
	if damage > 0.0:
		g.take_hit(part, damage, dir, hit.position)
	return part


func _jet(side: Vector3) -> Vector3:
	var jet := player.piss
	var from := _face() + side * 1.5
	from.y = Player.EYE_HEIGHT * jet.NOZZLE_RATIO
	jet._start = jet.to_local(from)
	var velocity := (_face() - from) / 0.25 + Vector3.UP * (jet.GRAVITY * 0.125)
	jet._trace(get_world_3d().direct_space_state, jet._start + Vector3.UP, velocity, 0.4)
	return jet.to_global(jet._tip)


func _face() -> Vector3:
	return g.parts.Head.to_global(Vector3(0, 0.15, -0.08))


func _chest() -> Vector3:
	return g.parts.Torso.to_global(Vector3(0, 0.19, -0.12))


func _dropped() -> bool:
	return not g.hitboxes.has("Weapon") and basin.get_parent() is RigidBody3D and not basin.has_node("Hit_Weapon")


func _run() -> void:
	seed(7307)
	await get_tree().physics_frame
	_spawn()
	if not g.kind or not g.hitboxes.has("Weapon"):
		_check(false, "missing Basin")
	else:
		await _shots()
		_damage()
		await _losses()
		await get_tree().physics_frame
		_grip()
	print("KIND_BASIN failures=", _failed)
	TestExit.quit(get_tree(), int(_failed > 0), player)


func _shots() -> void:
	_check(_ray(EYE, _face()) == "Head", "the head shows over the basin")
	var chest := g.parts.Torso.to_global(Vector3(0, 0.19, -0.12))
	_check(_ray(EYE, chest, 34) == "Weapon" and g.torso_hp == Granny.TORSO_HP, "chest protected")
	var leg := g.parts.Leg_L.to_global(Vector3(0, -0.59, 0))
	_check(_ray(EYE, leg, 34) == "Leg_L" and g.legs_left() == 1, "leg exposed")
	_pose(Granny.S.CHASE)
	_check(_ray(EYE, _chest()) == "Weapon", "still guards on one leg")
	g.take_hit("Leg_R", 34, Vector3.BACK, g.position)
	_pose(Granny.S.CHASE, 60)
	g.blind()
	_check(_dropped() and is_equal_approx(g.speed, 1.6), "crawl speed survives drop")
	for side: Vector3 in [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.UP]:
		await get_tree().physics_frame
		_spawn()
		var at := _face()
		_check(_ray(at + side * 5.0, at, 34) == "Head" and not g.is_alive() and _dropped(), "headshot from %s" % side)
	await get_tree().physics_frame
	_spawn()
	_pose(Granny.S.WINDUP, 12)
	_check(_ray(EYE, _face()) == "Head", "windup exposes face")
	_pose(Granny.S.LEAP)
	_check(_ray(EYE, _face()) == "Head", "leap exposes face")
	_pose(Granny.S.RECOVER)
	_check(_ray(EYE, _chest()) == "Weapon", "guard after landing")
	_jet(Vector3.FORWARD)
	_check(g.blinded and _dropped(), "a jet in the face blinds her")


func _damage() -> void:
	_spawn()
	var loaded := g.speed
	_check(loaded >= 5.0 * 0.72 and loaded <= 6.3 * 0.72 and g.leap_range == 3.5 and g.windup_time == 0.55, "loaded stats")
	for i in 9:
		_ray(EYE, basin.global_position, 34)
		_pose(Granny.S.CHASE, 6)
	_check(g.hitboxes.has("Weapon"), "306 absorbed")
	_ray(EYE, basin.global_position, 34)
	_check(_dropped() and g.torso_hp == Granny.TORSO_HP, "340 total knocks basin off")
	g.blind()
	_check(is_equal_approx(g.speed, loaded / 0.72) and g.leap_range == 6.5 and g.windup_time == 0.32, "restored once")
	_spawn()
	loaded = g.speed
	g.join_raid(false)
	_check(g.speed == loaded and g.leap_range == 3.5 and g.windup_time == 0.55, "raid slowdown once")
	_ray(EYE, basin.global_position, 129)
	g.knockback(Vector3.BACK, 5)
	for i in 65:
		g._physics_process(DT)
	for area: Area3D in g.hitboxes.values():
		area.force_update_transform()
	_check(g.state == Granny.S.CHASE and _ray(EYE, _chest()) == "Weapon", "guard after stagger")
	_ray(EYE, basin.global_position, 130)
	_check(_dropped() and is_equal_approx(g.speed, loaded / 0.72) and g.leap_range == 4.5
		and g.windup_time == 0.52, "130 in one shot, raid stats restored")
	_spawn()
	player.position.z = -2
	player.camera.look_at(basin.global_position)
	player.weapons._fire()
	_check(_dropped() and g.torso_hp == Granny.TORSO_HP and g.state == Granny.S.STAGGER
		and g.velocity.length() >= 17.0, "point blank shotgun and knockback")


func _losses() -> void:
	for arm: String in ["Arm_R", "Arm_L"]:
		await get_tree().physics_frame
		_spawn()
		g.take_hit(arm, 34, Vector3.RIGHT, g.position)
		_pose(Granny.S.CHASE)
		_check(_ray(EYE, basin.global_position) == "Weapon" and _ray(EYE, _face()) == "Head", "tilts without " + arm)
		g.take_hit("Arm_L" if arm == "Arm_R" else "Arm_R", 34, Vector3.RIGHT, g.position)
		_check(_dropped() and g.is_alive(), "both arms gone")
	for car: bool in [false, true]:
		_spawn()
		var area: Area3D = g.hitboxes.Weapon
		var torso := g.parts.Torso
		if car:
			g.run_over(Vector3.BACK * 10.0)
		else:
			g.shatter(Vector3.RIGHT, g.position)
		var cs := torso.get_parent().get_child(0) as CollisionShape3D
		var box := Models.bounds((torso as MeshInstance3D).mesh)
		_check(_dropped() and not g.is_alive() and basin.get_parent() != torso.get_parent()
			and cs.shape.size.is_equal_approx(box.size) and cs.position.is_equal_approx(box.get_center()),
			"separate debris: " + ("car" if car else "shatter"))
		_check(is_instance_valid(area) and area.get_meta("granny") == g, "the laser may still read the basin's hitbox")


func _grip() -> void:
	_spawn()
	_pose(Granny.S.AMBUSH)
	_check(_ray(EYE, _face()) == "Head", "idle face exposed")
	var gap := 0.0
	for i in 18:
		_pose(Granny.S.CHASE, 1)
		var handle := basin.to_global(Vector3(-0.062, 0.264, -0.352))
		var palm := g.parts.Arm_R.to_global(Vector3(0.138, -0.437, -0.21))
		gap = maxf(gap, palm.distance_to(handle))
	_check(gap < 0.02 and _ray(EYE, _chest()) == "Weapon", "raises by the handle in 0.3 s")
	var protected := true
	for i in 60:
		_pose(Granny.S.CHASE, 1)
		for from: Vector3 in [EYE, EYE * Vector3(1, 1, 3)]:
			protected = protected and _ray(from, _chest()) == "Weapon" and _ray(from, _face()) == "Head"
	_check(protected, "through the stride the chest is guarded, the face is not")


func _check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		_failed += 1
