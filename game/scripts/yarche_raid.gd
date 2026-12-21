extends RefCounted
## Coordinates are in the shop's frame. -Z faces out onto the square.
const Rack := preload("res://scripts/yarche_rack.gd")
const GUARDS := [
	Vector2(-4.7, -11.3), Vector2(4.7, -11.3),
	Vector2(-6, -14.7), Vector2(-3, -15.5), Vector2(0, -16.4), Vector2(3, -15.5),
	Vector2(6, -14.7), Vector2(-1.65, -12.8), Vector2(1.65, -12.8),
]
# Each row is a wave. Entries give the heavy count in each successive pack.
const PACKS := [[0, 0, 0], [0, 0, 1, 0], [1, 1, 1, 1, 1], [2, 2, 2, 2, 2]]
const SIZES := [4, 4, 5, 6]
const TOTAL := 9 + 12 + 16 + 25 + 30
const REST := 4.0
const MIN_DISTANCE := 34.0
const LANES := [
	Vector2(-25, -37), Vector2(34, -43),
	Vector2(-32, -40), Vector2(41, -46),
	Vector2(-40, -38), Vector2(50, -44)
]

var d: Director
var shop: Node3D
var rack: Rack
var wave := 0
var group := 0
var delay := 3.0
var side := 0
var escapes := 0
var _safe := 0.0
var _guide_t := 0.0
var _windows: Array[RID] = []


func _init(director: Director) -> void:
	d = director
	shop = d.map.yarche
	rack = Rack.new(shop, d.player)
	# The window colliders stop bullets, but are transparent to the player.
	for body: StaticBody3D in shop.find_children("Window*", "StaticBody3D", true, false):
		_windows.append(body.get_rid())
	# Place the sentries as soon as the route opens. They can be shot from afar.
	for i in GUARDS.size():
		var pt: Vector2 = GUARDS[i]
		var g := d.spawn_granny(shop.to_global(Vector3(pt.x, 0.1, pt.y)), 0, Granny.S.WANDER)
		g.join_raid(i < 2)
		g.standing = true
		g.aggro_radius = 0.0
		g.rotation.y = shop.global_rotation.y


func begin() -> void:
	d.arena_budget = TOTAL - GUARDS.size()
	d.arena_kills = GUARDS.size() - d._arena_alive_count()
	for g in d._living:
		if g.raider:
			# The rear line holds the doorway briefly before joining the rush.
			if g.standing and shop.to_local(g.home).z > -14:
				g.wake_delay = 2.4
			else:
				g.start_chase()
	d.player.dash_charges = Player.DASH_CHARGES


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
	Game.hud.set_prompt(prompt())
	_guide_t -= dt
	if _guide_t <= 0.0:
		_guide_t = 0.16
		var target := shop.to_local(d.player.global_position)
		for g in d._living:
			if g.raider:
				_guide(g, target)
	if d.arena_budget == 0:
		return
	var alive := d._arena_alive_count()
	if group == PACKS[wave].size():
		if alive == 0:
			wave += 1
			group = 0
			delay = REST
		return
	delay -= dt
	var size: int = SIZES[wave]
	# Never split a pack at the cap, or count a failed placement as a kill.
	if delay > 0 or alive > 3:
		return
	var spots := _pack_sites(size)
	if spots.is_empty():
		delay = 0.35
		return
	for i in size:
		var g := d.spawn_arena_granny(spots[i])
		g.join_raid(i < PACKS[wave][group])
		_guide(g, shop.to_local(d.player.global_position))
		g.look_at(Vector3(d.player.global_position.x, spots[i].y, d.player.global_position.z))
	group += 1
	delay = 4.2 + 0.45 * wave


# Try the two streets behind the buildings first. When the player runs out
# into those streets, look for a whole formation outside the camera instead.
func _pack_sites(count: int) -> Array[Vector3]:
	for i in LANES.size():
		var lane: Vector2 = LANES[i ^ side]
		var spots := _formation(shop.to_global(Vector3(lane.x, 0, lane.y)), shop.global_basis.z, count)
		if not spots.is_empty():
			side = 1 if lane.x < 0 else 0
			return spots
	var origin := d.player.global_position.slide(Vector3.UP)
	for i in 20:
		var dir := -d.player.forward().rotated(Vector3.UP, (i + group) * 2.4)
		var center := origin + dir * (39.0 + 5.0 * (i % 3))
		if not d.map.is_nav_ready and not d._avenue_path_clear(center, origin):
			continue
		var spots := _formation(center, dir, count)
		if not spots.is_empty():
			return spots
	return []


func _formation(center: Vector3, along: Vector3, count: int) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	var across := along.cross(Vector3.UP)
	for i in count:
		var pos := center + across * ((i % 3 - 1) * 2.1) + along * (1.95 if i < 3 else -0.35)
		var s := d._snap_nav(pos)
		if s == Vector3.INF or s.distance_squared_to(pos) > 1.0 or not d.map.in_town(s) or d.map.in_yarche(s, 3.0):
			return []
		if s.distance_to(d.player.global_position) < MIN_DISTANCE or not d.nearby_grannies(s, 1.6).is_empty():
			return []
		if not hidden(s):
			return []
		spots.append(s)
	return spots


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
	# The porch has a 10 cm vertical lip. Step up onto it before the
	# capsule's rounded base catches on its vertical face.
	if absf(p.x) < 2.55 and p.z > -10.5 and p.z < -9.5 and p.y < 0.1 and target.z > -9.5:
		g.velocity.y = 2.45
	var next := Vector3.INF
	if target.z > -34 and absf(target.x) < 13:
		if p.z < -33 and p.x < -6:
			next = Vector3(-4, 0, -37)
		elif p.z < -37 and p.x > 18:
			next = Vector3(15, 0, -46)
		elif p.z < -29:
			next = Vector3(-1, 0, -27)
		elif p.z < -19 and target.z > -18:
			next = Vector3(-1, 0, -16)
	if next == Vector3.INF and absf(target.x) < 11 and target.z > -7.8:
		if p.z < -10.5 and p.z > -19 and absf(p.x) < 10:
			next = Vector3(0, 0, -9.8)
		elif p.z >= -10.5 and p.z < -6.8 and absf(p.x) < 3:
			next = Vector3(0, 0.12, -5.8)
	g.goal_override = shop.to_global(next) if next != Vector3.INF else Vector3.INF
