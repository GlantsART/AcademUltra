extends Node
## Real district terrain, collision, route and navigation.
## godot --headless --max-fps 120 --path game res://tests/terrain.tscn -- --terrain-test
## Use a separate APPDATA directory to protect the player's save.

const TestExit := preload("res://tests/test_exit.gd")
const Terrain := preload("res://scripts/akadem/akadem_terrain.gd")
var failures := 0
var checks := 0
var map: AkademMap


func check(ok: bool, label: String, detail := "") -> void:
	checks += 1
	failures += int(not ok)
	print("PASS " if ok else "FAIL ", label, " ", detail)


func _ready() -> void:
	run.call_deferred()


func terrain_hit(p: Vector3) -> Dictionary:
	var h := Terrain.at(p)
	var query := PhysicsRayQueryParameters3D.create(Vector3(p.x, h + 0.15, p.z), Vector3(p.x, h - 0.15, p.z), Game.LAYER_WORLD)
	return map.get_world_3d().direct_space_state.intersect_ray(query)


func is_terrain(hit: Dictionary) -> bool:
	if hit.is_empty() or hit.collider != map.world._body:
		return false
	var body: CollisionObject3D = hit.collider
	var owner := body.shape_find_owner(hit.shape)
	var shape := body.shape_owner_get_owner(owner)
	return shape is CollisionShape3D and shape.get_meta("terrain", false)


func run() -> void:
	get_tree().current_scene = null
	reparent(get_tree().root)
	Game.new_dev_game()
	var until := Time.get_ticks_msec() + 120000
	while (Game.map == null or Game.player == null or Game.loading != null or not Game.map.is_nav_ready) and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	if Game.map == null or Game.player == null or not Game.map.is_nav_ready:
		check(false, "game and navigation ready within 120 seconds")
		TestExit.quit(get_tree(), 1, Game.player)
		return
	map = Game.map as AkademMap
	Game.dev.god = true
	Game.dev.random_spawns = false
	Game.director.skip_intro()
	await get_tree().physics_frame
	check(map != null, "real Akadem map")
	surface()
	platforms()
	route_and_navigation()
	cellar()
	print("TERRAIN RESULT: %s (%d checks, %d failures)" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	TestExit.quit(get_tree(), failures, Game.player)


func surface() -> void:
	var low := INF
	var high := -INF
	var tested := 0
	var wrong := 0
	# Off-grid samples exercise both triangles in each 8 m cell.
	for x in range(-600, 701, 32):
		for z in range(-600, 501, 32):
			for offset in [Vector2(1.3, 2.7), Vector2(6.4, 5.1)]:
				var p := Vector3(x + offset.x, 0, z + offset.y)
				if not map.in_town(p):
					continue
				var h := Terrain.at(p)
				low = minf(low, h)
				high = maxf(high, h)
				var hit := terrain_hit(p)
				# Other geometry can cover the sampled ground.
				if not hit.is_empty() and hit.collider != map.world._body:
					continue
				if not hit.is_empty() and hit.collider == map.world._body and not is_terrain(hit):
					continue
				tested += 1
				if not is_terrain(hit) or absf(hit.position.y - h) > 0.03:
					wrong += 1
	check(high - low > 3.0, "nontrivial district elevation", "%.2f to %.2f m" % [low, high])
	check(tested >= 300 and wrong == 0, "off-grid physics matches terrain", "%d samples, %d mismatches" % [tested, wrong])


func platforms() -> void:
	for item in [["NGU", Vector3(-421, 0, -239)], ["House of Scientists", Vector3(151, 0, 409)],
			["bar", Vector3(-170, 0, -192)]]:
		var center: Vector3 = item[1]
		var h := Terrain.at(center)
		var spread := 0.0
		for dx in [-2.0, 0.0, 2.0]:
			for dz in [-2.0, 0.0, 2.0]:
				spread = maxf(spread, absf(Terrain.height(center.x + dx, center.z + dz) - h))
		check(spread < 0.05, "%s level platform" % item[0], "spread %.3f" % spread)
		if item[0] == "bar":
			check(absf(h) < 0.01, "bar street level is zero", str(h))


func route_and_navigation() -> void:
	var nav := map.get_world_3d().navigation_map
	var points: Array[Vector3] = [map.spawn_xf.origin]
	var area := map._rect_of(map.town_poly).grow(40)
	area.position = (area.position / 2.0).floor() * 2.0
	var seams := 0
	for wp: Dictionary in map.waypoints:
		var a: Array = wp["pos"]
		points.append(Terrain.ground(Vector3(float(a[0]), 0, float(a[1]))))
	for id in StoryStart.SPOTS:
		var s: Array = StoryStart.SPOTS[id]
		var p := Terrain.ground(Vector3(s[0], 0, s[1]), StoryStart.SPOT_Y)
		var nearest := NavigationServer3D.map_get_closest_point(nav, p)
		check(nearest.distance_to(p) < 4.0, "checkpoint %s near navigation" % id, str(nearest - p))
	var director := Game.director
	var old_index: int = director.wp_index
	var old_reached: bool = director._mission_reached
	for i in map.waypoints.size():
		director.wp_index = i
		director._mission_reached = true
		var checkpoint: Dictionary = StoryStart.checkpoint(director)
		var p: Vector3 = checkpoint["pos"]
		check(absf(p.y - Terrain.at(p) - StoryStart.SPOT_Y) < 0.05, "checkpoint %d height" % i, str(p))
	director.wp_index = old_index
	director._mission_reached = old_reached
	for i in range(1, points.size()):
		var a := NavigationServer3D.map_get_closest_point(nav, points[i - 1])
		var b := NavigationServer3D.map_get_closest_point(nav, points[i])
		var path := NavigationServer3D.map_get_path(nav, a, b, true)
		check(a.distance_to(points[i - 1]) < 12.0 and b.distance_to(points[i]) < 12.0 and not path.is_empty() and path[-1].distance_to(b) < 2.0,
			"route navigation segment %d (including tile seams)" % i, "%d path points" % path.size())
		if not path.is_empty() and path[-1].distance_to(b) < 2.0:
			var tile_a := ((Vector2(a.x, a.z) - area.position) / AkademMap.NAV_TILE).floor()
			var tile_b := ((Vector2(b.x, b.z) - area.position) / AkademMap.NAV_TILE).floor()
			if tile_a != tile_b:
				seams += 1
	check(seams >= 2, "navigation connected across tile seams", "%d route segments" % seams)
	check(not map.spots.is_empty(), "ambient spawn spots exist")
	var bad := 0
	for spot: Array in map.spots:
		var p: Vector3 = spot[0]
		if absf(p.y - Terrain.at(p)) > 0.1:
			bad += 1
	check(bad == 0, "ambient spawn spots on terrain", "%d of %d incorrect" % [bad, map.spots.size()])
	check(absf(map.getaway_xf.origin.y - Terrain.at(map.getaway_xf.origin)) < 0.2, "getaway car on terrain")
	check(map.highway.size() >= 2, "escape road exists")
	for i in map.highway.size():
		var p := Vector3(map.highway[i].x, 0, map.highway[i].y)
		var hit := terrain_hit(p)
		check(is_terrain(hit) and absf(hit.position.y - Terrain.at(p)) < 0.03, "escape road point %d on terrain" % i)


func cellar() -> void:
	var kit: Dictionary = map.mission_props.get("bar", {})
	check(not kit.is_empty(), "bar cellar exists")
	if kit.is_empty():
		return
	var xf: Transform3D = kit["xf"]
	var street := xf * Vector3(BarSet.PORCH.end.x + 1.0, 0, 1.5)
	var inside: Vector3 = kit["center"]
	check(absf(Terrain.at(street)) < 0.01 and absf(street.y) < 0.01, "street outside cellar at zero")
	check(map.in_cellar(inside) and inside.y < -2.5, "cellar remains below street", str(inside))
	var nav := map.get_world_3d().navigation_map
	var a := NavigationServer3D.map_get_closest_point(nav, kit["door_out"])
	var b := NavigationServer3D.map_get_closest_point(nav, inside)
	var path := NavigationServer3D.map_get_path(nav, a, b, true)
	check(a.distance_to(kit["door_out"]) < 3.0 and b.distance_to(inside) < 3.0 and not path.is_empty() and path[-1].distance_to(b) < 2.0,
		"navigation reaches cellar from street", "%d path points" % path.size())
