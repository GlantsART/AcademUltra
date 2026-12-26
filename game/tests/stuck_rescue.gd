extends Node
## Headless regression on the real district, player, grannies and colliders.
## godot --headless --fixed-fps 60 --path game res://tests/stuck_rescue.tscn

const TestExit := preload("res://tests/test_exit.gd")
const MASK := Game.LAYER_WORLD | Game.LAYER_VEHICLE  # rescue clearance and rays
const PLAYER_MASK := MASK | Game.LAYER_PROP
const RELOAD_KEY := &"stuck_rescue_reload"

var _p: Player
var _map: AkademMap
var _d: Director
var _watch: StuckWatch
var _checks := 0
var _failed := PackedStringArray()
var _tracked: Rescue
var _parts: Array[Node]
var _meshes: Array[Node]
var _samples := Vector3i.ZERO
var _visible := Vector3i.ZERO
var _min_height := INF
var _max_height := 0.0
var _max_scale := 0.0
var _edge_margin := Vector3.INF
var _landing_height := 0.0
var _wave_radius := 0.0
var _wall: StaticBody3D
var _wall_clear := true
var _wall_samples := 0
var _grip_in_view := true
var _clearance := INF
var _center_clear := true


## Sample all phases, including late reroutes, fallback hover and departure.
func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_watch):
		return
	var flight := _watch.get_node_or_null("Rescue") as Rescue
	if not flight:
		return
	var hero := flight._hero
	if _tracked != flight:
		_tracked = flight
		_parts = hero.find_children("*", "Node3D", true, false)
		_meshes = hero.find_children("*", "MeshInstance3D", true, false)
		_samples = Vector3i.ZERO
		_visible = Vector3i.ZERO
		_min_height = INF
		_max_height = 0.0
		_max_scale = 0.0
		_edge_margin = Vector3.INF
		_landing_height = 0.0
		_wave_radius = 0.0
		_grip_in_view = true
		_clearance = INF
		_center_clear = true
	var camera := _p.camera
	var eye := camera.global_position
	# Include shoulder and hip pivots as well as each sleeve, cuff and glove.
	for part: Node3D in _parts:
		var size := part.scale.abs()
		_max_scale = maxf(_max_scale, maxf(size.x, maxf(size.y, size.z)))
	for mesh: MeshInstance3D in _meshes:
		var box := mesh.global_transform * mesh.get_aabb()
		_clearance = minf(_clearance, eye.distance_to(eye.clamp(box.position, box.end)))
	if flight._elapsed < 0.3:
		return
	var phase := 2 if flight._released else (0 if flight._elapsed < Rescue.ARRIVAL else 1)
	_samples[phase] += 1
	if camera.is_position_in_frustum(hero.get_node("Body").global_position):
		_visible[phase] += 1
	# The close approach starts when the arms reach out. Stop measuring the
	# farewell once takeoff begins: the hero deliberately flies out of shot.
	if phase == 0 and flight._elapsed < Rescue.ARRIVAL * 0.68:
		return
	if phase == 2 and flight._elapsed - flight._departure_at >= Rescue.WAVE:
		return
	# Project every mesh corner so the cape, hair and boots must all fit.
	var viewport := camera.get_viewport().get_visible_rect().size
	var travel := (flight._elapsed - Rescue.ARRIVAL) / (flight._duration - Rescue.ARRIVAL)
	if phase == 1 and travel >= 0.3 and travel <= 0.7:
		var glove := camera.unproject_position(hero.get_node("Arm_R/Glove").global_position) / viewport
		_grip_in_view = _grip_in_view and glove.x > 0.35 and glove.x < 0.65 and glove.y > 0.1 and glove.y < 0.4
	var top := INF
	var bottom := -INF
	var margin := INF
	if is_instance_valid(_wall):
		if phase == 2:
			_wall_samples += 1
		var wall_size: Vector3 = _wall.get_child(0).shape.size
		var wall_box := AABB(-wall_size * 0.5, wall_size)
		var world_to_wall := _wall.global_transform.affine_inverse()
		for mesh: MeshInstance3D in _meshes:
			var in_wall := world_to_wall * mesh.global_transform
			if wall_box.intersects(in_wall * mesh.get_aabb()):
				_wall_clear = false
	for mesh: MeshInstance3D in _meshes:
		var bounds := mesh.get_aabb()
		for corner in 8:
			var point := mesh.to_global(bounds.get_endpoint(corner))
			if phase == 2:
				var offset := point - flight._to
				_wave_radius = maxf(_wave_radius, Vector2(offset.x, offset.z).length())
			var pixel := camera.unproject_position(point)
			margin = minf(margin, minf(pixel.x, viewport.x - pixel.x))
			top = minf(top, pixel.y)
			bottom = maxf(bottom, pixel.y)
		var local := mesh.global_transform.affine_inverse()
		if bounds.intersects_segment(local * eye, local * (eye - camera.global_basis.z * 5)) != null:
			_center_clear = false
	_edge_margin[phase] = minf(_edge_margin[phase], minf(margin, minf(top, viewport.y - bottom)))
	var height := (bottom - top) / viewport.y
	if phase == 1:
		_min_height = minf(_min_height, height)
	# The final descent closes the distance to fit the landing circle.
	if phase == 1 and flight._landing == 0.0:
		_max_height = maxf(_max_height, height)
	elif phase != 0:
		_landing_height = maxf(_landing_height, height)


func _check_view(interrupted := false) -> void:
	_check(_samples.x > 0 and _visible.x >= 0.7 * _samples.x, "approach visibility", "%d/%d" % [_visible.x, _samples.x])
	_check(_samples.y > 0 and _visible.y >= 0.9 * _samples.y, "carry visibility", "%d/%d" % [_visible.y, _samples.y])
	if not interrupted:
		_check(_samples.z > 0 and _visible.z >= 0.7 * _samples.z, "departure visibility", "%d/%d" % [_visible.z, _samples.z])
	_check(_min_height >= 0.15 and _max_height >= _min_height and _max_height <= 0.45,
		"projected height during carry", "%.3f to %.3f" % [_min_height, _max_height])
	for phase in (2 if interrupted else 3):
		var label: String = ["close pickup", "carry and descent", "wave"][phase]
		_check(is_finite(_edge_margin[phase]) and _edge_margin[phase] >= 0.0,
			"entire hero inside viewport during " + label, "%.1f px margin" % _edge_margin[phase])
	if not interrupted:
		_check(_wave_radius > 0.0 and _wave_radius < 3.0, "touchdown and wave inside clearance", "%.3f m" % _wave_radius)
		_check(_landing_height <= 0.65, "closer landing and wave height", "%.3f" % _landing_height)
	_check(_max_scale > 0.0 and _max_scale <= 1.1, "natural limb scale throughout rescue", "%.3f" % _max_scale)
	if not interrupted:
		_check(_grip_in_view, "reaching glove in upper middle during flight")
	_check(_clearance > 0.25 and is_finite(_clearance), "minimum mesh AABB clearance", "%.3f m" % _clearance)
	_check(_center_clear, "crosshair clear during pickup, carry and wave")


func _ready() -> void:
	if Engine.has_meta(RELOAD_KEY):
		_wait_for_level.call_deferred()   # carried over Game.restart(): the old test scene is gone
		return
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	_run.call_deferred()


## Game.restart() replaces this scene with main.tscn. This node lives under the root instead and waits for the
## new level (its own main, director and player, loading screen closed) before the checks go on.
func _wait_for_level() -> void:
	var previous: Dictionary = Engine.get_meta(RELOAD_KEY)
	_checks = previous.checks
	_failed = previous.failed
	var deadline := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame   # the tree is paused while loading; this node runs in PROCESS_MODE_ALWAYS
		if is_instance_valid(Game.main) and Game.main.get_instance_id() != previous.main and Game.loading == null \
				and is_instance_valid(Game.director) and is_instance_valid(Game.map) \
				and is_instance_valid(Game.player) and Game.player.get_instance_id() != previous.player:
			await _run()
			return
	_check(false, "new level ready within 60 s after " + String(previous.stage))
	_finish()


func _check(ok: bool, label: String, detail := "") -> void:
	_checks += 1
	if not ok:
		_failed.append(label)
	print("  [", "PASS" if ok else "FAIL", "] ", label, " ", detail)


func _step(ticks: int) -> void:
	for i in ticks:
		await get_tree().physics_frame


func _place(pos: Vector3) -> void:
	_p.velocity = Vector3.ZERO
	_p.global_position = pos


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	return _map.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, MASK))


## Make an accidental procedural fallback fail even if its framing still passes.
func _check_rig() -> void:
	var hero := JudgmentModels.hero()
	var box := Models.local_aabb(hero)
	_check(box.size.y >= 1.85 and box.size.y <= 1.95 and absf(box.position.y) < 0.001,
		"adult Blender rig with feet at origin", str(box))
	_check(not Models.has_collision(hero) and hero.find_children("*", "Camera3D", true, false).is_empty()
		and hero.find_children("*", "Light3D", true, false).is_empty(), "visual-only rescue rig")
	hero.free()
	var raw := Models.instance("arkady")
	for path in ["Body", "Head", "Arm_R/Glove_R", "Cape/CapeTail"]:
		_check(raw.has_node(path), "raw rig fixture has " + path)
		if not raw.has_node(path):
			raw.free()
			return
	raw.add_child(Camera3D.new())
	raw.get_node("Body").add_child(OmniLight3D.new())
	raw.add_child(StaticBody3D.new())
	_check(JudgmentModels._prepare_hero(raw) and not Models.has_collision(raw)
		and raw.find_children("*", "Camera3D", true, false).is_empty()
		and raw.find_children("*", "Light3D", true, false).is_empty(), "strip nonvisual descendants from valid rig")
	raw.free()
	var suffix := Models.instance("arkady")
	suffix.get_node("Arm_R/Glove_R").name = "Glove_R2"
	suffix.get_node("Arm_R").name = "Arm_R2"
	var nested := Node3D.new()
	nested.name = "Arm_R"
	suffix.get_node("Body").add_child(nested)
	_check(JudgmentModels._prepare_hero(suffix) and suffix.has_node("Arm_R/Glove"),
		"direct suffix wins over nested exact name")
	suffix.free()
	var cape := Models.instance("arkady")
	cape.get_node("Cape/CapeTail").name = "CapeTailTip"
	_check(not JudgmentModels._prepare_hero(cape), "reject misleading cape prefix")
	cape.free()
	for exact in [true, false]:
		var rig := Models.instance("arkady")
		for name_suffix in ["2", "3"]:
			var extra := rig.get_node("Head").duplicate()
			extra.name = "Head" + name_suffix
			rig.add_child(extra)
		if not exact:
			rig.get_node("Head").free()
		_check(JudgmentModels._prepare_hero(rig) == exact, "prefer exact head" if exact else "reject ambiguous suffixes")
		rig.free()
	for root in [Camera3D.new(), OmniLight3D.new(), StaticBody3D.new()]:
		var rig := Models.instance("arkady")
		for part in rig.get_children():
			root.add_child(part.duplicate())
		rig.free()
		_check(not JudgmentModels._prepare_hero(root), "reject nonvisual rig root " + root.get_class())
		root.free()
	var fallback := JudgmentModels._hero_procedural()
	_check(fallback.has_node("Arm_R/Glove") and fallback.has_node("Cape/CapeTail"), "procedural rig still available")
	fallback.free()


func _run() -> void:
	_p = Game.player
	_map = Game.map
	_d = Game.director
	_watch = Game.main.get_node("StuckWatch")
	_d._spawn_t = 1.0e9
	_d._despawn_t = 1.0e9
	if Engine.has_meta(RELOAD_KEY):
		await _after_restart()
		return
	_check_rig()
	await _step(210)
	_check(Game.state == Game.State.INTRO and _watch.stuck_reason == "", "phone call: no rescue")
	_d.skip_intro()
	var deadline := Time.get_ticks_msec() + 12000
	while not _map.is_nav_ready and Time.get_ticks_msec() < deadline:
		OS.delay_msec(3)  # allow the async bake to finish even at --fixed-fps
		await get_tree().physics_frame
	print("RESCUE_TEST nav: ", "ready" if _map.is_nav_ready else "timeout; continuing without navigation")
	var spawn := _map.spawn_xf.origin
	var house := _house(spawn)
	_check(house != Vector3.INF, "found closed building with a flat roof", str(house))
	if house == Vector3.INF:
		TestExit.quit(get_tree(), 1, _p)
		return
	for pos in [spawn, house]:
		_p.set_look(_p.rotation.y, -1.5 if pos == spawn else 1.5)
		for i in 3:
			_d.spawn_granny(pos + Vector3(5 + i * 2, 0.1, 4), i + 1, Granny.S.AMBUSH)
		_place(pos + Vector3.DOWN * 5 if pos == spawn else pos)
		if pos == spawn:
			await _rescue("under", 1, 12)
		else:
			await _rescue("building", 60, 90)
		if not _failed.is_empty():
			break
	if _failed.is_empty():
		await _at_wall(house)
	if _failed.is_empty():
		await _prop()
	for obstruction in ["car", "granny"]:
		if _failed.is_empty():
			_place(spawn + Vector3.DOWN * 5)
			await _rescue("under", 1, 12, obstruction)
	if _failed.is_empty():
		await _normal_play(house, spawn)
	if _failed.is_empty():
		await _fallback_release(spawn)
	if _failed.is_empty():
		# Force a strict ring beyond the old 300 m cutoff.
		var remote := spawn + Vector3.LEFT * 420
		var far := _watch.find_safe_spot(remote)
		_check(far.distance_to(remote) > 300 and far.distance_to(remote) < 400, "town-wide strict search", str(far))
		_check_spot(far)
	if _failed.is_empty():
		await _interrupt("restart")
		return
	_finish()


func _finish() -> void:
	print("RESULT: ", "PASS" if _failed.is_empty() else "FAIL " + str(_failed), " (", _checks, " checks)")
	TestExit.quit(get_tree(), 0 if _failed.is_empty() else 1, _p)


## Pick an interior with real ground below and a solid flat roof above.
func _house(spawn: Vector3) -> Vector3:
	var best := Vector3.INF
	for chunk in _map.world._foot.values():
		for fp: Dictionary in chunk:
			var c := (fp.rect as Rect2).get_center()
			var pos := Vector3(c.x, 0.1, c.y)
			if spawn.distance_to(pos) >= spawn.distance_to(best) or not _map.in_town(pos) or not _map.in_building(pos, 0):
				continue
			var roof := _ray(pos + Vector3.UP * 80, pos)
			if not roof.is_empty() and roof.collider.name == "RoofCollision" and roof.normal.y > 0.999:
				best = pos
	return best


func _rescue(reason: String, earliest: int, latest: int, obstruction := "") -> void:
	var layer := _p.collision_layer
	var mask := _p.collision_mask
	var start := Engine.get_physics_frames()
	for i in latest:
		await get_tree().physics_frame
		if Game.intervention == "rescue":
			break
	var ticks := Engine.get_physics_frames() - start
	Input.action_release("move_forward")
	_check(Game.intervention == "rescue" and _watch.stuck_reason == reason and ticks >= earliest and ticks <= latest,
		reason + ": detected on time", "%s at tick %d" % [_watch.stuck_reason, ticks])
	if Game.intervention != "rescue":
		return
	var flight := _watch.get_node("Rescue") as Rescue
	var pickup := flight._from
	pickup.y = 0
	var goal := flight._to
	var car := Game.car as GetawayCar
	var parked := car.global_transform
	var changed := false
	var max_step := 0.0
	var limit := 300 if obstruction.is_empty() else 450
	var peak := -INF
	var carry := false
	var protected := true
	var duration := 0
	while Game.intervention == "rescue" and duration <= limit:
		protected = protected and _p.is_invulnerable() and not _p.controls_enabled
		if _p.collision_mask == 0 and _p.collision_layer == 0:
			carry = true
			peak = maxf(peak, _p.global_position.y)
		if reason == "building" and not is_instance_valid(_wall) and flight._elapsed >= flight._duration - 0.1:
			# Wall's near face is 3.05 m ahead: legal for the player, but
			# through the cape of the previous 3.04 m standing pose.
			_wall = StaticBody3D.new()
			_wall.collision_layer = Game.LAYER_WORLD
			var shape := CollisionShape3D.new()
			var slab := BoxShape3D.new()
			slab.size = Vector3(4, 2.2, 0.3)
			shape.shape = slab
			_wall.add_child(shape)
			add_child(_wall)
			_wall.global_transform = Transform3D(_p.global_basis, goal + _p.forward() * 3.2 + Vector3.UP * 1.1)
		if not obstruction.is_empty() and not changed and flight._elapsed >= flight._duration - 0.05:
			changed = true
			if obstruction == "car":
				car.freeze = true
				car.global_position = goal + Vector3.UP * 0.15
			else:
				_d.spawn_granny(goal, 1, Granny.S.AMBUSH)
		var before := _p.global_position
		await get_tree().physics_frame
		max_step = maxf(max_step, before.distance_to(_p.global_position))
		duration += 1
	_check(carry and peak > 28.0 and protected, "protected flight with collisions off", "peak=%.2f" % peak)
	_check(max_step < 1.1, "continuous carry, max displacement per tick", str(max_step))
	_check(duration >= 150 and duration <= limit and Game.intervention == "", "flight completed within budget", str(duration))
	if not obstruction.is_empty():
		_check(changed and goal.distance_to(_p.global_position) > 3.0, obstruction + ": rerouted before release")
	_check(not _p.is_dead and _p.controls_enabled and _p.is_physics_processing(), "alive, controls and physics restored")
	_check(_p.collision_mask == mask and _p.collision_layer == layer and _p.velocity == Vector3.ZERO, "collisions restored, at rest")
	var grace := _p.invulnerable_until - Time.get_ticks_msec() / 1000.0
	_check(grace > 1.9 and grace < 2.001, "two seconds of immunity", str(grace))
	_check_spot(_p.global_position)
	var distance := pickup.distance_to(_p.global_position)
	var reference := _reference(pickup, 65.0)
	_check(is_finite(reference) and distance <= reference + 0.75, "nearest to pickup within 0.75 m", "actual=%.3f dense=%.3f" % [distance, reference])
	if obstruction == "car":
		car.global_transform = parked
		car.freeze = false
	var final_look := _p.camera.global_basis
	await _step(1)
	_check(_p.camera.global_basis.z.distance_to(final_look.z) < 0.01, "camera handoff without a snap")
	if obstruction == "car":
		var start_walk := _p.global_position
		Input.action_press("move_forward")
		await _step(30)
		Input.action_release("move_forward")
		_check(start_walk.distance_to(_p.global_position) > 2.5, "walking through the original wave position")
		await _step(75)
	else:
		await _step(105)
	_check_view()
	if reason == "building":
		_check(_wall_samples >= 40 and _wall_clear and goal.distance_to(_p.global_position) < 0.05,
			"landing unchanged and whole hero clears wall at 3.05 m throughout wave", str(_wall_samples))
		if is_instance_valid(_wall):
			_wall.free()
	_check(_p.is_on_floor() and _watch.get_child_count() == 0, "landed and hero departed")


## Independent dense Cartesian grid: no use of StuckWatch search or validity helpers.
func _reference(pickup: Vector3, radius: float, farthest := false) -> float:
	var best := -1.0 if farthest else INF
	var spacing := 0.5 if farthest else 0.75
	var count := ceili(radius / spacing)
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 3.0
	cylinder.height = 2.05
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = cylinder
	query.collision_mask = MASK
	var space := _map.get_world_3d().direct_space_state
	var enemies := PackedVector2Array()
	for g in _d.grannies:
		if is_instance_valid(g) and g.is_alive():
			enemies.append(Vector2(g.global_position.x, g.global_position.z))
	for x in range(-count, count + 1):
		for z in range(-count, count + 1):
			var pos := pickup + Vector3(x, 0, z) * spacing
			var dist := pos.distance_to(pickup)
			if dist > radius or (not farthest and dist >= best):
				continue
			var nearest := INF
			for enemy in enemies:
				nearest = minf(nearest, Vector2(pos.x, pos.z).distance_to(enemy))
				if not farthest and nearest < 50.0:
					break
			if (farthest and nearest <= best) or (not farthest and nearest < 50.0):
				continue
			if not _map.in_town(pos) or _map.in_building(pos, 3) or _map.world.in_store(pos.x, pos.z, 3):
				continue
			query.transform.origin = pos + Vector3.UP * 1.175
			if not space.intersect_shape(query, 1).is_empty():
				continue
			var ray := _ray(pos + Vector3.UP * 80, pos + Vector3.DOWN)
			if not ray.is_empty() and absf(ray.position.y) < 0.05 and ray.collider == _map.world._body:
				best = nearest if farthest else dist
	return best


## Independent checks at the exact release tick, including current enemy positions.
func _check_spot(pos: Vector3, relaxed := false) -> void:
	var nearest := INF
	for g in _d.grannies:
		if is_instance_valid(g) and g.is_alive():
			var offset: Vector3 = pos - g.global_position
			nearest = minf(nearest, Vector2(offset.x, offset.z).length())
	if relaxed:
		var reference := _reference(_map.spawn_xf.origin, 25, true)
		_check(reference > 0 and reference < 50.0 and absf(nearest - reference) <= 0.75,
			"relaxed: farthest from live grannies within 0.75 m", "actual=%.3f dense=%.3f" % [nearest, reference])
	else:
		_check(nearest >= 50.0 and nearest < INF, "at least 50 m from all live grannies", str(nearest))
	_check(absf(pos.y) < 0.05 and _map.in_town(pos), "street level in town", str(pos))
	_check(not _map.in_building(pos, 3.0) and not _map.world.in_store(pos.x, pos.z, 3.0), "away from houses and store")
	var down := _ray(pos + Vector3.UP * 80, pos + Vector3.DOWN)
	_check(not down.is_empty() and absf(down.position.y) < 0.05 and down.collider == _map.world._body,
		"open sky down to the ground box")
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 3.0
	cylinder.height = 2.2 - 0.15
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cylinder
	q.collision_mask = MASK
	q.transform.origin = Vector3(pos.x, (2.2 + 0.15) / 2, pos.z)
	_check(_map.get_world_3d().direct_space_state.intersect_shape(q).is_empty(), "empty 3 m cylinder")
	if _map.is_nav_ready:
		var nav := NavigationServer3D.map_get_closest_point(_map.get_world_3d().navigation_map, pos)
		_check(nav.distance_to(pos) < 0.6, "on the baked navigation mesh", str(nav))


## Constrain the town to a real street patch entirely within one granny's 50 m
## exclusion circle. Deny every landing (including spawn) just before touchdown.
func _fallback_release(spawn: Vector3) -> void:
	var boundary := _map.town_poly
	var center := Vector2(spawn.x, spawn.z)
	_map.town_poly = PackedVector2Array([center + Vector2(-16, -16), center + Vector2(16, -16),
		center + Vector2(16, 16), center + Vector2(-16, 16)])
	_place(spawn + Vector3.DOWN * 5)
	await _step(2)
	var flight := _watch.get_node_or_null("Rescue") as Rescue
	_check(flight != null and flight._relaxed and flight._to != Vector3.INF, "town-wide search allows only relaxed clearance")
	if flight == null or flight._to == Vector3.INF:
		_map.town_poly = boundary
		return
	var first := flight._to
	await _step(floori((flight._duration - flight._elapsed - 0.08) * 60.0))
	var roof := StaticBody3D.new()
	roof.collision_layer = Game.LAYER_WORLD
	var shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(40, 0.3, 40)
	shape.shape = slab
	roof.add_child(shape)
	roof.position = spawn + Vector3.UP * 6
	add_child(roof)
	await _step(210)
	_check(not _watch.is_safe_spot(spawn, true), "canopy disqualifies spawn even with relaxed enemy clearance")
	_check(is_instance_valid(flight) and flight._to == Vector3.INF and Game.intervention == "rescue" and not _p.controls_enabled
		and _p.collision_mask == 0 and _p.global_position.y > 5, "no clear ground: still hovering after the extension limit")
	var car := Game.car as GetawayCar
	var parked := car.global_transform
	car.freeze = true
	car.global_position = first + Vector3.UP * 0.15
	roof.queue_free()
	for i in 180:
		await get_tree().physics_frame
		if Game.intervention != "rescue":
			break
	_check(Game.intervention == "" and _p.controls_enabled and _p.collision_mask == PLAYER_MASK and not _p.is_dead,
		"recovered after the obstruction cleared")
	_check(_p.global_position.distance_to(first) > 3.0, "relaxed replacement also avoids the car")
	_check_spot(_p.global_position, true)
	car.global_transform = parked
	car.freeze = false
	_map.town_poly = boundary
	await _step(106)
	_check_view()
	_check(_watch.get_child_count() == 0 and _p.is_on_floor(), "fallback: player landed and hero departed")


func _quiet(ticks: int, label: String) -> void:
	var clear := true
	for i in ticks:
		await get_tree().physics_frame
		clear = clear and Game.intervention == "" and _p.controls_enabled and not _p.is_dead
	_check(clear, label + ": no rescue", str(_p.global_position))


func _at_wall(house: Vector3) -> void:
	# Shoot from inside through a real facade; approach from the opposite side.
	var origin := house + Vector3.UP
	var wall := _ray(origin, origin + Vector3.RIGHT * 40)
	_check(not wall.is_empty() and wall.collider.name == "WallCollision", "found real wall")
	if wall.is_empty():
		return
	var outward: Vector3 = wall.normal
	if outward.x < 0:
		outward = -outward
	var foot: Vector3 = wall.position - Vector3.UP
	_place(foot + outward * 1.6)
	_p.set_look(atan2(outward.x, outward.z))
	Input.action_press("move_forward")
	await _quiet(240, "running into a wall for 4 s")
	Input.action_release("move_forward")
	_check(_p.is_on_wall() and _p.is_on_floor(), "actually pressed against a wall")
	await _quiet(210, "standing flush against the wall")
	_check(absf((_p.global_position - foot).dot(outward) - 0.4) < 0.06, "capsule flush with facade")
	# Hold the player exactly in the wall so move_and_slide cannot depenetrate him.
	_p.set_physics_process(false)
	_place(foot)
	await _rescue("overlap", 90, 102)
	if not _failed.is_empty():
		return
	# Three nearly vertical lips jam the lower hemisphere. Two symmetric lips
	# alone give an upward combined normal and count as a floor.
	var slot := StaticBody3D.new()
	slot.collision_layer = Game.LAYER_WORLD
	slot.position = _p.global_position + Vector3.UP * 3
	for angle in [0.0, 165.0, 195.0]:
		var shape := CollisionShape3D.new()
		var block := BoxShape3D.new()
		block.size = Vector3(1, 1, 2)
		shape.shape = block
		shape.rotation.y = deg_to_rad(angle)
		shape.position = shape.basis.x * 0.896
		slot.add_child(shape)
	add_child(slot)
	_place(slot.position + Vector3.UP)
	_p.set_look(-PI * 0.5)
	await _step(40)
	await _quiet(190, "hanging without input")
	Input.action_press("move_forward")
	await _step(12)
	_check(_p.is_physics_processing() and not _p.is_on_floor() and _p.is_on_wall(), "wedge fixture unsupported",
		"pos=%s floor=%s wall=%s" % [_p.global_position, _p.is_on_floor(), _p.is_on_wall()])
	await _rescue("wedge", 168, 185)
	slot.queue_free()
	if not _failed.is_empty():
		return
	# The probe intersects the shared ground box at both depths.
	_p.set_physics_process(false)
	_place(_p.global_position + Vector3.DOWN * 0.25)
	await _quiet(100, "shallow ground contact")
	_place(_p.global_position + Vector3.DOWN * 0.55)
	await _rescue("sunk", 60, 72)


## The NGU fronts replaced the only ground-level hollow prop on the map (the
## kind-3 glass vestibule). Rebuild that kit on a clear patch with the world's
## own builder: same mesh, trimesh colliders and solid-prop registration.
func _prop() -> void:
	var spot := _vestibule_spot()
	_check(spot != Vector3.INF, "found clear ground for the hollow vestibule fixture", str(spot))
	if spot == Vector3.INF:
		return
	var world := _map.world
	var data := world.data
	var solids := world._solid_props.duplicate(true)
	var old := world.get_children() + world.details_root.get_children()
	world.data = {"buildings": [], "entrances": [[spot.x, spot.z, 0.0, 0.0, 3]]}
	world._build_details()
	world.data = data
	var added := (world.get_children() + world.details_root.get_children()).filter(
		func(node: Node) -> bool: return node not in old)
	_place(spot + Vector3(0, 0.1, 2.5))
	await _step(20)
	_check(_p.is_physics_processing() and _p.is_on_floor() and not _map.in_building(_p.global_position, 0),
		"standing freely inside a hollow entrance outside house footprints", str(_p.global_position))
	_check(not _watch._penetrating(_p, _map), "capsule touches no prop triangles")
	await _rescue("prop", 40, 55)
	for node: Node in added:
		node.free()
	world._solid_props = solids


## Yaw-zero kit footprint with a margin: nothing solid above the pavement,
## away from buildings, the store and every granny.
func _vestibule_spot() -> Vector3:
	var box := BoxShape3D.new()
	box.size = Vector3(14, 8, 11)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = PLAYER_MASK
	var space := _map.get_world_3d().direct_space_state
	var spawn := _map.spawn_xf.origin
	for radius in range(20, 400, 4):
		for i in 64:
			var pos := spawn + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 64) * radius
			pos.y = 0.0
			if not _map.in_town(pos) or _map.in_building(pos, 12) or _map.world.in_store(pos.x, pos.z, 12):
				continue
			if _d.grannies.any(func(g: Variant) -> bool:
					return is_instance_valid(g) and g.is_alive() and pos.distance_to(g.global_position) < 20):
				continue
			query.transform.origin = pos + Vector3(0, 4.3, 3.5)
			if not space.intersect_shape(query, 1).is_empty():
				continue
			var ground := _ray(pos + Vector3(0, 80, 2.5), pos + Vector3(0, -1, 2.5))
			if not ground.is_empty() and ground.collider == _map.world._body and absf(ground.position.y) < 0.05:
				return pos
	return Vector3.INF


func _normal_play(house: Vector3, spawn: Vector3) -> void:
	var roof := _ray(house + Vector3.UP * 80, house)
	_place(roof.position + Vector3.UP * 0.12)
	await _quiet(240, "roof")
	_check(_p.is_on_floor() and absf(_p.global_position.y - roof.position.y) < 0.05, "standing on the roof")
	_place(_map.yarche_door + _map.yarche.global_basis.z * 6.0 + Vector3.UP * 0.2)
	await _quiet(240, "inside Ярче!")
	_check(_p.is_on_floor() and _map.in_yarche(_p.global_position), "standing inside the store")
	var passage := _passage()
	_check(passage != Vector3.INF, "found an open passage under a raised building")
	if passage != Vector3.INF:
		_place(passage)
		await _quiet(200, "standing underneath a canopy")
		_check(_p.is_on_floor() and _p.global_position.distance_to(passage) < 0.2, "still inside the passage")
	var benches: Array = _map.world.data.props.bench
	var bench := Vector3(benches[0], 0, benches[1])
	var seat := _ray(bench + Vector3.UP * 3, bench)
	_check(not seat.is_empty() and seat.collider == _map.world._body and seat.position.y > 0.3, "found bench collider")
	if not seat.is_empty():
		_place(seat.position + Vector3.UP * 0.1)
		await _quiet(210, "standing on a bench")
		_check(_p.is_on_floor() and absf(_p.global_position.y - seat.position.y) < 0.05, "still on bench")
	_place(spawn + Vector3.UP * 0.15)
	await _quiet(300, "standing still for 5 s")
	_check(_p.is_on_floor() and _p.global_position.distance_to(spawn) < 0.1, "still on spawn")


func _passage() -> Vector3:
	for chunk in _map.world._foot.values():
		for fp: Dictionary in chunk:
			if fp.base < 3 or fp.base > 6:
				continue
			var center := (fp.rect as Rect2).get_center()
			var pos := Vector3(center.x, 0.1, center.y)
			if _map.in_building(pos, 0.5) or not _map.in_town(pos):
				continue
			var up := _ray(pos, pos + Vector3.UP * 7)
			if not up.is_empty() and up.collider.name == "RoofCollision" and absf(up.position.y - fp.base) < 0.05:
				return pos
	return Vector3.INF


## The test scene itself reloads. Carry only counters and instance IDs across the boundary.
func _interrupt(mode: String) -> void:
	_place(_map.spawn_xf.origin + Vector3.DOWN * 5)
	await _step(100)
	var flight := _watch.get_node_or_null("Rescue") as Rescue
	_check(flight != null and Game.intervention == "rescue" and not _p.controls_enabled and _p.collision_layer == 0 and _p.collision_mask == 0,
		mode + ": interrupting actual carry")
	if flight == null:
		_finish()
		return
	_check_view(true)
	var ids := [flight.get_instance_id(), flight._hero.get_instance_id()]
	if mode == "death":
		_p.kill("granny")
		await _step(3)
		_check(_p.is_dead and not _p.controls_enabled and _p.collision_layer == 0 and _p.collision_mask == PLAYER_MASK,
			"death keeps fall mask and disabled controls")
		_check(Game.intervention == "" and not is_instance_id_valid(ids[0]) and not is_instance_id_valid(ids[1]),
			"death clears intervention and frees both nodes")
	Engine.set_meta(RELOAD_KEY, {"stage": mode, "checks": _checks, "failed": _failed, "ids": ids,
		"main": Game.main.get_instance_id(), "player": _p.get_instance_id()})
	# a node under the root outlives the scene change; this one is done with its stage
	var carrier: Node = get_script().new()
	carrier.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(carrier)
	queue_free()
	Game.restart()


func _after_restart() -> void:
	var previous: Dictionary = Engine.get_meta(RELOAD_KEY)
	Engine.remove_meta(RELOAD_KEY)
	_checks = previous.checks
	_failed = previous.failed
	await _step(20)
	_check(Game.intervention == "" and not is_instance_id_valid(previous.ids[0]) and not is_instance_id_valid(previous.ids[1])
		and _watch.get_child_count() == 0, "reload after %s: no leaked rescue or hero" % previous.stage)
	_check(not _p.is_dead and _p.controls_enabled and _p.is_physics_processing() and _p.collision_layer == Game.LAYER_PLAYER
		and _p.collision_mask == PLAYER_MASK, "reload restored normal player state")
	_d.skip_intro()
	if previous.stage == "restart":
		await _interrupt("death")
		return
	_d.phase = Director.Phase.ESCAPE_FOOT
	_d._enter_car()
	_p.global_position.y = -5.0
	_watch.rescue_now()
	await _step(120)
	_check(Game.state == Game.State.DRIVE and Game.intervention == "" and not _p.controls_enabled and _watch.stuck_reason == ""
		and _watch.get_child_count() == 0 and _p.collision_layer == 0, "DRIVE: car ignores automatic and direct rescue")
	_finish()
