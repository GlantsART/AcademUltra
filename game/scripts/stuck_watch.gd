class_name StuckWatch
extends Node
## Detect persistent penetration or loss of support after Player has moved.

const CLEARANCE := 3.0
const ENEMY_DISTANCE := 50.0
const OBSTACLES := Game.LAYER_WORLD | Game.LAYER_VEHICLE

## Only a completed town-wide search can authorize a shorter enemy distance.
class Landing:
	var point := Vector3.INF
	var relaxed := false


var stuck_reason: String = ""
var verified_spawn := Vector3.INF
var _checked_spawn := false
var _inside := 0.0
var _enclosed := 0.0
var _overlap := 0.0
var _wedged := 0.0
var _sunk := 0.0
var _beyond := 0.0  # past the outer wall
var _away := 0.0    # immortal outside the town: the forest never kills him
var _anchor := Vector3.ZERO
var _probe := PhysicsShapeQueryParameters3D.new()
var _capsule := CapsuleShape3D.new()
var _clearance := PhysicsShapeQueryParameters3D.new()


func _ready() -> void:
	_capsule.radius = 0.25
	_probe.shape = _capsule
	_probe.collision_mask = Game.LAYER_WORLD
	var cylinder := CylinderShape3D.new()
	cylinder.radius = CLEARANCE
	cylinder.height = 2.05
	_clearance.shape = cylinder
	_clearance.collision_mask = OBSTACLES


func _can_check(p: Player) -> bool:
	return is_instance_valid(p) and not p.is_dead and p.controls_enabled and p.mount == null and not p.duel \
		and p.process_mode != Node.PROCESS_MODE_DISABLED and Game.intervention == "" and not Game.flying() \
		and Game.state in [Game.State.INTRO, Game.State.PLAY] and Game.map is AkademMap


func _reset() -> void:
	_inside = 0.0
	_enclosed = 0.0
	_overlap = 0.0
	_wedged = 0.0
	_sunk = 0.0
	_beyond = 0.0
	_away = 0.0


func _physics_process(delta: float) -> void:
	if not _checked_spawn and Game.map is AkademMap:
		_checked_spawn = true
		var spawn: Vector3 = Game.map.spawn_xf.origin
		spawn = AkademTerrain.ground(spawn)
		if is_safe_spot(spawn, true):
			verified_spawn = spawn
	var p := Game.player as Player
	if not _can_check(p):
		_reset()
		return
	var pos := p.global_position
	var ground_y := AkademTerrain.at(pos)
	var cellar := (Game.map as AkademMap).in_cellar(pos)
	if pos.y < ground_y - 2.0 and not cellar:
		rescue_now("under")
		return
	var map := Game.map as AkademMap
	# Past the wall nothing else can bring him back. Immortal in the forest, the ambush never comes: Arkady does.
	_beyond = _beyond + delta if not Geometry2D.is_point_in_polygon(Vector2(pos.x, pos.z), map.world.wall_ring()) else 0.0
	_away = _away + delta if Game.cheat(&"god") and not map.in_town(pos) else 0.0
	_sunk = _sunk + delta if pos.y < ground_y - 0.5 and not cellar else 0.0
	_inside = _inside + delta if _in_house(Game.map, pos) else 0.0
	var enclosed: bool = Game.map.world.in_solid_prop(p._cs.global_position) and not Game.map.in_yarche(pos)
	_enclosed = _enclosed + delta if enclosed else 0.0
	_overlap = _overlap + delta if _penetrating(p, Game.map) else 0.0
	var trying := Input.is_action_pressed("jump") or Input.get_vector("move_left", "move_right", "move_forward", "move_back") != Vector2.ZERO
	if p.is_on_floor() or not trying:
		_wedged = 0.0
	else:
		# Actual displacement, including Y: velocity can keep growing against a steep edge.
		if _wedged == 0.0 or pos.distance_to(_anchor) > 0.15:
			_anchor = pos
			_wedged = 0.0
		_wedged += delta
	if _beyond >= 1.0 or _away > Director.FOREST_DEATH:
		rescue_now("outside")
	elif _sunk >= 1.0:
		rescue_now("sunk")
	elif _inside >= 1.0:
		rescue_now("building")
	elif _enclosed >= 1.0:
		rescue_now("prop")
	elif _overlap >= 1.5:
		rescue_now("overlap")
	elif _wedged >= 3.0:
		rescue_now("wedge")


## A hollow trimesh misses a player wholly inside it. Check the footprint at street
## level and above the feet, with a cross inside the walls even on a corner.
func _in_house(map: AkademMap, pos: Vector3) -> bool:
	if pos.y > AkademTerrain.at(pos) + 1.5 or not map.in_building(pos + Vector3.UP * 0.4, 0.0) or map.in_yarche(pos):
		return false
	for dir: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if not map.in_building(pos + dir * 0.32, 0.0):
			return false
	return true


func _penetrating(p: Player, map: AkademMap) -> bool:
	# Shrink by 15 cm on every side, including while crouched under a prop.
	var height := p._cap.height - 0.3
	if not is_equal_approx(height, _capsule.height):
		_capsule.height = height
	_probe.transform = p._cs.global_transform
	for hit in p.get_world_3d().direct_space_state.intersect_shape(_probe, 32):
		if not _ground(map, hit):
			return true
	return false


## SmallThings and terrain share one RID; identify the individual shape.
func _ground(map: AkademMap, hit: Dictionary) -> bool:
	var body := map.world._body
	if hit.is_empty() or hit.collider != body:
		return false
	var owner: Object = body.shape_owner_get_owner(body.shape_find_owner(hit.shape))
	return owner != null and owner.get_meta(&"terrain", false) == true


func rescue_now(reason := "debug") -> void:
	if not _can_check(Game.player):
		return
	_reset()
	stuck_reason = reason
	Game.intervention = "rescue"
	var flight := Rescue.new()
	flight.name = "Rescue"
	add_child(flight)
	flight.start(Game.player, self)


## Horizontal distance to the nearest live granny (INF when none).
func granny_distance(pos: Vector3) -> float:
	var nearest := INF
	for g in Game.director.grannies:
		if is_instance_valid(g) and g.is_alive():
			var d: Vector3 = pos - g.global_position
			nearest = minf(nearest, Vector2(d.x, d.z).length())
	return nearest


## Use live physics and live enemy positions at drop-off, even after the last replan.
func is_safe_spot(pos: Vector3, relax_enemies := false) -> bool:
	if not _open(Game.map, Game.map.get_world_3d().direct_space_state, pos):
		return false
	if relax_enemies:
		return true
	for g in Game.director.grannies:
		if is_instance_valid(g) and g.is_alive():
			var d: Vector3 = pos - g.global_position
			if Vector2(d.x, d.z).length_squared() < ENEMY_DISTANCE * ENEMY_DISTANCE:
				return false
	return true


## Sample concentric rings, then resolve the last interval at sub-metre spacing.
func find_safe_spot(origin: Vector3, report := true) -> Vector3:
	return find_landing(origin, report).point


func find_landing(origin: Vector3, report := true) -> Landing:
	var start := Time.get_ticks_usec()
	var enemies := PackedVector2Array()
	for g in Game.director.grannies:
		if is_instance_valid(g) and g.is_alive():
			enemies.append(Vector2(g.global_position.x, g.global_position.z))
	var landing := Landing.new()
	var town := MapBuilder._rect_of(Game.map.town_poly)
	landing.point = _search(Game.map, town, _nearest_in_town(origin), enemies)
	if landing.point == Vector3.INF:
		landing.point = _fallback(Game.map, enemies, town)
		if landing.point != Vector3.INF:
			var q := Vector2(landing.point.x, landing.point.z)
			landing.relaxed = _nearest_squared(q, enemies, 0.0) < ENEMY_DISTANCE * ENEMY_DISTANCE
	if report:
		print("RESCUE reason=%s search_ms=%.3f enemies=%d spot=%s relaxed=%s" % [stuck_reason,
			(Time.get_ticks_usec() - start) / 1000.0, enemies.size(), landing.point, landing.relaxed])
	return landing


## Far outside, the rings would sweep a whole kilometre of forest first (0.1 s): start at the edge of the town.
func _nearest_in_town(p: Vector3) -> Vector2:
	var q := Vector2(p.x, p.z)
	if Game.map.in_town(p):
		return q
	var poly: PackedVector2Array = Game.map.town_poly
	var best := poly[0]
	for i in poly.size():
		var c := Geometry2D.get_closest_point_to_segment(q, poly[i], poly[(i + 1) % poly.size()])
		if c.distance_squared_to(q) < best.distance_squared_to(q):
			best = c
	return best


func _search(map: AkademMap, town: Rect2, origin: Vector2, enemies: PackedVector2Array) -> Vector3:
	var lower := origin.distance_to(origin.clamp(town.position, town.end))
	for enemy in enemies:
		lower = maxf(lower, ENEMY_DISTANCE - origin.distance_to(enemy))
	var limit := 0.0
	for corner in map.town_poly:
		limit = maxf(limit, origin.distance_to(corner))
	var radius := lower
	var previous := lower
	var refine_from := lower
	while radius <= limit:
		var step := 2.0 if radius < 120.0 else (6.0 if radius < 300.0 else 18.0)
		var point := _ring(map, town, origin, enemies, radius, step * 0.75, radius == lower)
		if point != Vector3.INF:
			# Sweep all angles in the last two gaps, including any narrow pockets
			# that were missed by the preceding coarse ring.
			var r := refine_from
			while r < radius:
				var closer := _ring(map, town, origin, enemies, r, 0.75, true)
				if closer != Vector3.INF:
					return closer
				r += 0.5
			if map.is_nav_ready and radius != lower:
				return _ring(map, town, origin, enemies, radius, step * 0.75, true)
			return point
		refine_from = previous
		previous = radius
		radius += step
	return Vector3.INF


func _ring(map: AkademMap, town: Rect2, origin: Vector2, enemies: PackedVector2Array, radius: float, spacing: float, prefer_nav: bool) -> Vector3:
	var count := maxi(1, ceili(TAU * radius / spacing))
	var world := map.get_world_3d()
	var space := world.direct_space_state
	var off_mesh := Vector3.INF
	var nav_checks := 0
	for i in count:
		var q := origin + Vector2.from_angle(TAU * i / count) * radius
		if not town.has_point(q):
			continue
		if _nearest_squared(q, enemies, ENEMY_DISTANCE * ENEMY_DISTANCE) < ENEMY_DISTANCE * ENEMY_DISTANCE:
			continue
		var pos := AkademTerrain.ground(Vector3(q.x, 0, q.y))
		if not _open(map, space, pos):
			continue
		if not prefer_nav or not map.is_nav_ready:
			return pos
		var nav := NavigationServer3D.map_get_closest_point(world.navigation_map, pos)
		nav_checks += 1
		if absf(nav.y - pos.y) < 0.6 and Vector2(nav.x, nav.z).distance_to(q) < 0.05:
			return pos
		off_mesh = pos
		if nav_checks == 3:
			break
	return off_mesh


func _nearest_squared(q: Vector2, enemies: PackedVector2Array, threshold: float) -> float:
	var nearest := INF
	for enemy in enemies:
		nearest = minf(nearest, enemy.distance_squared_to(q))
		if nearest < threshold:
			break
	return nearest


## After the outermost strict ring, include spawn and an independent town-wide
## grid. Prefer any strict point, otherwise maximize distance to the closest enemy.
func _fallback(map: AkademMap, enemies: PackedVector2Array, town: Rect2) -> Vector3:
	var space := map.get_world_3d().direct_space_state
	var best := -1.0
	var fallback := Vector3.INF
	var spawn := map.spawn_xf.origin
	spawn = AkademTerrain.ground(spawn)
	if _open(map, space, spawn):
		fallback = spawn
		best = _nearest_squared(Vector2(spawn.x, spawn.z), enemies, 0.0)
		if best >= ENEMY_DISTANCE * ENEMY_DISTANCE:
			return spawn
	var step := clampi(ceili(maxf(town.size.x, town.size.y) / 90.0), 1, 18)
	for x in range(ceili(town.position.x), ceili(town.end.x), step):
		for z in range(ceili(town.position.y), ceili(town.end.y), step):
			var nearest := _nearest_squared(Vector2(x, z), enemies, best)
			var pos := AkademTerrain.ground(Vector3(x, 0, z))
			if nearest <= best or not _open(map, space, pos):
				continue
			if nearest >= ENEMY_DISTANCE * ENEMY_DISTANCE:
				return pos
			best = nearest
			fallback = pos
	# Refine the maximin point, retaining all mandatory checks at every scale.
	var stride := step * 0.5
	while fallback != Vector3.INF and stride >= 0.25:
		var center := fallback
		for i in range(-2, 3):
			for j in range(-2, 3):
				var pos := AkademTerrain.ground(center + Vector3(i, 0, j) * stride)
				var nearest := _nearest_squared(Vector2(pos.x, pos.z), enemies, best)
				if nearest > best and _open(map, space, pos):
					best = nearest
					fallback = pos
		stride *= 0.5
	return fallback


func _open(map: AkademMap, space: PhysicsDirectSpaceState3D, pos: Vector3) -> bool:
	if not pos.is_finite() or absf(pos.y - AkademTerrain.at(pos)) > 0.05:
		return false
	if not map.in_town(pos) or map.world.in_store(pos.x, pos.z, CLEARANCE) or map.in_building(pos, CLEARANCE):
		return false
	_clearance.transform = Transform3D(Basis.IDENTITY, pos + Vector3.UP * 1.175)
	for overlap in space.intersect_shape(_clearance, 64):
		if not _ground(map, overlap):
			return false
	var ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 80, pos + Vector3.DOWN, OBSTACLES)
	var hit := space.intersect_ray(ray)
	return _ground(map, hit) and absf(hit.position.y - pos.y) < 0.05
