extends RefCounted
## Coordinates are in the shop's frame. -Z faces out onto the square.
const Rack := preload("res://scripts/yarche_rack.gd")
const GUARDS := [
	Vector2(-4.7, -11.3), Vector2(4.7, -11.3),
	Vector2(-6, -14.7), Vector2(-3, -15.5), Vector2(0, -16.4), Vector2(3, -15.5),
	Vector2(6, -14.7), Vector2(-1.65, -12.8), Vector2(1.65, -12.8),
]
# A bigger crowd (difficulty) stands in a second line behind them.
const MORE_GUARDS := [Vector2(-4.5, -18.4), Vector2(4.5, -18.4), Vector2(-1.5, -19.2), Vector2(1.5, -19.2), Vector2(-7.4, -17.2)]
# Each row is a wave. Entries give the heavy count in each successive pack.
const PACKS := [[0, 0, 0, 0], [0, 0, 1, 0, 1], [1, 1, 1, 1, 1], [2, 2, 2, 2, 2]]
const SIZES := [5, 5, 6, 7]
const MAX_ACTIVE := 15
const MIN_DISTANCE := 34.0
const GUARD_SIGHT := 11.0   # the sentries see him from this close, whichever way he comes
const LANES := [
	Vector2(-25, -37), Vector2(34, -46),
	Vector2(-32, -40), Vector2(41, -49),
	Vector2(-40, -38), Vector2(50, -47)
]
const LEFT_CORNER := Vector3(-4, 0, -37)
const RIGHT_CORNER := Vector3(15, 0, -46)

var d: Director
var shop: Node3D
var rack: Rack
var guards: Array = GUARDS + MORE_GUARDS.slice(0, Game.crowd(GUARDS.size()) - GUARDS.size())
var total := guards.size()
var packs: Array = []             # PACKS with as many packs as the difficulty asks for
var wave := 0
var group := 0
var delay := 2.4
var guards_alerted := false
var side := 0
var escapes := 0
var _safe := 0.0
var _guide_t := 0.0
var _windows: Array[RID] = []
var _entry_query := PhysicsShapeQueryParameters3D.new()


func _init(director: Director) -> void:
	d = director
	shop = d.map.yarche
	rack = Rack.new(shop, d.player)
	for i in PACKS.size():
		# Packs keep their size, or there would be no room to place them out of sight. Round up and down in turn.
		var row := []
		for j in floori(PACKS[i].size() * Game.crowd_scale() + 0.5 * (1 - i % 2)):
			row.append(PACKS[i][j % PACKS[i].size()])
		packs.append(row)
		total += row.size() * SIZES[i]
	var clearance := CapsuleShape3D.new()
	clearance.radius = Granny.BODY_RADIUS * 2.0 + 0.12
	clearance.height = 2.32
	_entry_query.shape = clearance
	_entry_query.collision_mask = Game.LAYER_WORLD | Game.LAYER_VEHICLE
	# The window colliders stop bullets, but are transparent to the player.
	for body: StaticBody3D in shop.find_children("Window*", "StaticBody3D", true, false):
		_windows.append(body.get_rid())
	# Place the sentries as soon as the route opens. They can be shot from afar.
	for i in guards.size():
		var pt: Vector2 = guards[i]
		var g := d.spawn_granny(shop.to_global(Vector3(pt.x, 0.1, pt.y)), 0, Granny.S.WANDER)
		g.join_raid(i < 2)
		g.standing = true
		g.aggro_radius = 0.0
		g.rotation.y = shop.global_rotation.y


func alert_guards() -> void:
	guards_alerted = true
	for g in d._living:
		if g.raider:
			g.start_chase()


func guard_near(p: Vector3) -> bool:
	return d.nearby_grannies(p, GUARD_SIGHT).any(func(g: Granny) -> bool: return g.raider)


func begin() -> void:
	d.arena_budget = total - guards.size()
	d.arena_kills = guards.size()
	d.player.dash_charges = Player.DASH_CHARGES


func alive_count() -> int:
	var count := 0
	for g in d._living:
		if g.raider:
			count += 1
	return count


func prompt() -> String:
	return rack.prompt()


func interact() -> bool:
	return rack.interact()


## One last chance at full stamina. Emptying the dash bar leaves Anton
## vulnerable for the next few seconds, even during a reload.
func break_free() -> bool:
	if _safe > 0.0:
		return true
	var p := d.player
	if p.dash_charges < Player.DASH_CHARGES:
		return false
	p.dash_charges = 0
	_safe = 0.85
	escapes += 1
	for g: Granny in d.nearby_grannies(p.global_position, 4.5):
		if not g._wall_between():
			g.knockback(g.global_position - p.global_position, 12.0)
	p.add_trauma(0.32)
	Audio.play("dash")
	Game.hud.flash_message("Вырвался! −3 рывка", 0.9)
	return true


func tick(dt: float) -> void:
	_safe = maxf(0, _safe - dt)
	_guide_t -= dt
	if _guide_t <= 0.0:
		_guide_t = 0.16
		var target := shop.to_local(d.player.global_position)
		for g in d._living:
			if g.raider:
				_guide(g, target)
	if not d._front_stage:
		return
	Game.hud.set_prompt(prompt())
	if d.arena_budget == 0:
		return
	delay -= dt
	if delay > 0.0:
		return
	if group == packs[wave].size():
		wave += 1
		group = 0
	var size: int = SIZES[wave]
	# Never split a pack at the cap, or count a failed placement as a kill.
	if alive_count() + size > Game.crowd(MAX_ACTIVE):
		return
	var spots := _pack_sites(size)
	if spots.is_empty():
		delay = 0.35
		return
	for i in size:
		var big: bool = i < packs[wave][group]   # the steroid ones stay ordinary
		var g := d.spawn_arena_granny(spots[i], 0 if big else d.pick_variant())
		g.join_raid(big)
		g.raid_lane_offset = randf_range(-2.2, 2.2)
		_guide(g, shop.to_local(d.player.global_position))
		g.look_at(Vector3(d.player.global_position.x, spots[i].y, d.player.global_position.z))
	group += 1
	delay = (3.4 if group == packs[wave].size() else randf_range(2.8, 3.4) + 0.2 * wave) / Game.crowd_scale()


# Try the two streets behind the buildings first. When the player runs out
# into those streets, look for room for the pack outside the camera instead.
func _pack_sites(count: int) -> Array[Vector3]:
	for i in LANES.size():
		var lane: Vector2 = LANES[i ^ side]
		var corner := LEFT_CORNER if lane.x < 0 else RIGHT_CORNER
		var spots := _scatter(shop.to_global(Vector3(lane.x, 0, lane.y)), shop.global_basis.z, count, shop.to_global(corner))
		if not spots.is_empty():
			side = 1 if lane.x < 0 else 0
			return spots
	var origin := d.player.global_position.slide(Vector3.UP)
	for i in 20:
		var dir := -d.player.forward().rotated(Vector3.UP, (i + group) * 2.4)
		var center := origin + dir * (39.0 + 5.0 * (i % 3))
		var entry := Vector3.INF if d.map.is_nav_ready else origin
		var spots := _scatter(center, dir, count, entry)
		if not spots.is_empty():
			return spots
	return []


func _scatter(center: Vector3, along: Vector3, count: int, entry: Vector3) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	var across := along.cross(Vector3.UP)
	var slots := range(15)
	slots.shuffle()
	for i: int in slots:
		var x := (i % 5 - 2) * 2.35 + randf_range(-0.45, 0.45)
		var z := (floori(i / 5.0) - 1) * 2.35 + randf_range(-0.45, 0.45)
		var pos := center + across * x + along * z
		var s := d._snap_nav(pos)
		if s == Vector3.INF or s.distance_squared_to(pos) > 1.0 or not d.map.in_town(s) or d.map.in_yarche(s, 3.0):
			continue
		if s.distance_squared_to(d.player.global_position) < MIN_DISTANCE * MIN_DISTANCE or not d.nearby_grannies(s, 1.6).is_empty():
			continue
		if spots.any(func(other: Vector3) -> bool: return other.distance_squared_to(s) < 1.6 * 1.6):
			continue
		# The first turn uses direct steering, including for the wider steroid grannies.
		if entry != Vector3.INF and not _entry_clear(s, entry):
			continue
		if not hidden(s):
			continue
		spots.append(s)
		if spots.size() == count:
			return spots
	return []


func _entry_clear(spot: Vector3, entry: Vector3) -> bool:
	var space := shop.get_world_3d().direct_space_state
	var center := Vector3(spot.x, shop.global_position.y + 1.22, spot.z)
	_entry_query.transform = Transform3D(Basis.IDENTITY, center)
	_entry_query.motion = Vector3.ZERO
	if not space.intersect_shape(_entry_query, 1).is_empty():
		return false
	_entry_query.motion = (entry - spot).slide(Vector3.UP)
	return space.cast_motion(_entry_query)[0] == 1.0


# Check the full height and both shoulders, including the larger silhouette.
func hidden(spot: Vector3) -> bool:
	var cam := d.player.camera
	var space := cam.get_world_3d().direct_space_state
	for height: float in [0.1, 1.65, 3.9]:
		for dx: float in [-1.1, 0, 1.1]:
			var at := spot + Vector3.UP * height + cam.global_basis.x * dx
			if not cam.is_position_in_frustum(at):
				continue
			var ray := PhysicsRayQueryParameters3D.create(cam.global_position, at, Game.LAYER_NAV, _windows)
			if space.intersect_ray(ray).is_empty():
				return false
	return true


# The first encounter can start before navigation has baked. Round the two
# corners, pass to the left of the Niva and funnel through the real doorway.
func _guide(g: Granny, target: Vector3) -> void:
	var p := shop.to_local(g.global_position)
	# A raider below the map would otherwise keep the arena alive indefinitely.
	if p.y < -8.0:
		g.global_position = g.home
		g.reset_physics_interpolation()
		g.velocity = Vector3.ZERO
		p = shop.to_local(g.home)
	# The porch has a 10 cm vertical lip. Step up onto it before the
	# capsule's rounded base catches on its vertical face.
	if absf(p.x) < 2.55 and p.z > -10.5 and p.z < -9.5 and p.y < 0.1 and target.z > -9.5:
		g.velocity.y = 2.45
	var next := Vector3.INF
	if target.z > -34 and absf(target.x) < 13:
		if p.z < -33 and p.x < -6:
			next = LEFT_CORNER
		elif p.z < -37 and p.x > 18:
			next = RIGHT_CORNER
		elif p.z < -29:
			next = Vector3(-1 + g.raid_lane_offset, 0, -27)
		elif p.z < -19 and target.z > -18:
			next = Vector3(-1 + g.raid_lane_offset, 0, -16)
	if next == Vector3.INF and absf(target.x) < 11 and target.z > -7.8:
		if p.z < -10.5 and p.z > -19 and absf(p.x) < 10:
			next = Vector3(0, 0, -9.8)
		elif p.z >= -10.5 and p.z < -6.8 and absf(p.x) < 3:
			next = Vector3(0, 0.12, -5.8)
	g.goal_override = shop.to_global(next) if next != Vector3.INF else Vector3.INF
