class_name AkademMap
extends MapBuilder
## The real Akademgorodok (AkademWorld, built from OpenStreetMap by tools/akadem/build_akadem.py) behind the
## MapBuilder interface that the director, the grannies and the ending use. Adds the "Ярче!" model with the
## shop and the red button inside, the story route, the getaway car spot, the escape road out of the zone and
## the spots where grannies appear (house doors and benches). Data: res://data/akadem/akadem_proto.json, "game".

const NAV_TILE := 200.0
const NAV_BORDER := 1.0
const NAV_RETRY := 3000   # ms; the map is ready in about 1.7 s
## The turns of the way out that get a mark: the corner and the side he turns to there (-1 left, 1 right),
## "back": the mark stands this far before the corner.
const DRIVE_MARKS := [
	{"corner": Vector2(576.3, -147.3), "side": -1.0},               # по Терешковой налево у детской площадки
	{"corner": Vector2(683.2, -36.2), "side": -1.0},                # с Терешковой налево на Морском проспекте
	{"corner": Vector2(686.4, -437.0), "side": 1.0, "back": 12.0},  # направо на улицу Ржанова, там финиш
]
const Panorama := preload("res://scripts/ending_panorama.gd")
const Surfaces := preload("res://scripts/akadem/surfaces.gd")

var world: AkademWorld
var surfaces: Surfaces

var _tiles_left := 0
var _nav_t0 := 0
var _nav_polys := 0
var _baked: Array = []   # [tile name, mesh] until every tile is done
var _panorama: Panorama
var _panorama_task := -1


func build() -> void:
	set_process(false)
	Panorama.warm_shaders()
	nav_region = NavigationRegion3D.new()
	nav_region.name = "Nav"
	add_child(nav_region)
	_static_root = nav_region
	world = AkademWorld.new()
	world.name = "Akadem"
	world.game_mode = true
	nav_region.add_child(world)
	await world.build()
	surfaces = Surfaces.new(world)
	await Game.load_progress(75)

	var g: Dictionary = world.data.get("game", {})
	town_poly = world.boundary
	forest_poly = town_poly
	bounds = _rect_of(town_poly).grow(900)
	highway = _poly(g.get("escape", []))
	drive_marks = DRIVE_MARKS
	waypoints = (g.get("route", []) as Array).duplicate(true)
	spawn_xf = world.spawn_xf
	var s: Array = g.get("spots", [])
	for i in range(0, s.size() - 3, 4):
		if world.cleared(float(s[i]), float(s[i + 1])):
			continue   # the bench or generated entrance was replaced by a custom set
		spots.append([Vector3(float(s[i]), 0.0, float(s[i + 1])), deg_to_rad(float(s[i + 2])), int(s[i + 3])])
	_place_store(g.get("yarche", {}))
	if not waypoints.is_empty():
		waypoints[waypoints.size() - 1]["pos"] = [yarche_door.x, yarche_door.z]
	var car: Dictionary = g.get("car", {})
	getaway_xf = Transform3D(Basis(Vector3.UP, deg_to_rad(float(car.get("yaw_deg", 0.0)))), v3(car.get("p", [0, 0])))
	buildings = world.destructibles()
	buildings.append(yarche)
	_place_missions()   # before the bake: the barricades are walls for the grannies' paths
	await Game.load_progress(82)
	_bake_nav()


func open_exit() -> void:
	world.open_boundary()
	if _panorama == null:
		_panorama = Panorama.new()
		var prepare := _panorama.build.bind(world.ground_rect(), world.data.get("roads", []))
		_panorama_task = WorkerThreadPool.add_task(prepare, false, "Aerial landscape")
		set_process(true)


func _process(_delta: float) -> void:
	if _panorama_task != -1:
		if not WorkerThreadPool.is_task_completed(_panorama_task):
			return
		_wait_for_panorama()
	if _panorama == null or _panorama.upload_forest():
		set_process(false)


func _wait_for_panorama() -> void:
	if _panorama_task != -1:
		WorkerThreadPool.wait_for_task_completion(_panorama_task)
		_panorama_task = -1


func _exit_tree() -> void:
	_wait_for_panorama()
	EndingSequence.release_bake()


## The debug shortcut can go straight to the ending without entering the car: then the panorama is built here.
func take_panorama() -> Panorama:
	set_process(false)
	if _panorama == null:
		_panorama = Panorama.new()
		_panorama.build(world.ground_rect(), world.data.get("roads", []))
	_wait_for_panorama()
	var data := _panorama
	_panorama = null
	return data


func in_building(p: Vector3, radius: float) -> bool:
	return world != null and world.in_building(p, radius)


func indoors(p: Vector3) -> bool:
	return in_cellar(p) or in_school(p)


func in_school(p: Vector3) -> bool:
	return world != null and world.sunc != null and world.sunc.contains(p)


## The school has linoleum, the store tiles, the bar a concrete floor; outdoors see Surfaces.
func surface(p: Vector3) -> StringName:
	if in_cellar(p):
		return &"stone"
	if in_school(p):
		return &"lino"
	if in_yarche(p) and p.y < 3.0:
		return &"tile"
	return surfaces.at(p) if surfaces else &"snow"


## Below the street, in the Co.Mein bar's cellar.
func in_cellar(p: Vector3) -> bool:
	var kit: Dictionary = mission_props.get("bar", {})
	return not kit.is_empty() and BarSet.in_cellar(kit, p)


## The store model's front goes on the front wall of the OSM building, its door in the middle.
func _place_store(y: Dictionary) -> void:
	var door := v3(y.get("door", [0, 0]))
	var out := v3(y.get("out", [0, 1])).normalized()
	yarche = Models.instance("yarche")
	world.add_child(yarche)
	var box := Models.local_aabb(yarche)
	var basis := Basis(Vector3.UP, atan2(-out.x, -out.z))   # local -Z (the front) looks out
	yarche.transform = Transform3D(basis, door - basis * Vector3(box.get_center().x, 0.0, box.position.z))
	_finish_yarche()
	for c in yarche.find_children("*", "CollisionObject3D", true, false):
		(c as CollisionObject3D).collision_layer |= Game.LAYER_NAV


# ------------------------------------------------------------ story sets (route points with "mission")

func _place_missions() -> void:
	for wp: Dictionary in waypoints:
		match String(wp.get("mission", "")):
			"altar":
				mission_props["altar"] = MissionAltar.build_set(world, wp)
			"dorm":
				mission_props["dorm"] = MissionDorm.build_set(world, wp)
			"bar":
				mission_props["bar"] = BarSet.build_set(world, wp)
	for kit: Dictionary in mission_props.values():
		for c in (kit["root"] as Node).find_children("*", "CollisionObject3D", true, false):
			if c.has_meta("no_nav"):
				continue   # a door, a ceiling: the paths go through them or never reach them
			if (c as CollisionObject3D).collision_layer & Game.LAYER_WORLD:
				(c as CollisionObject3D).collision_layer |= Game.LAYER_NAV


# ------------------------------------------------------------ navigation: baked in the background
# Tiles bake on worker threads and the navigation map then rebuilds on a thread of its own (the default
# async iterations): nothing here may block the main thread, or the window freezes. Until it is ready,
# grannies run straight at the player and spawn without snapping. Tree trunks are left out of the mesh
# (Game.LAYER_NAV): their thousands of little holes made the rebuild take ~50 s.

func _bake_nav() -> void:
	_nav_t0 = Time.get_ticks_msec()
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(_nav_settings(), src, nav_region)
	var area := _rect_of(town_poly).grow(40)
	area.position = (area.position / 2.0).floor() * 2.0   # tile lines on whole cells
	var map_rid := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map_rid, 0.5)
	NavigationServer3D.map_set_cell_height(map_rid, 0.25)
	NavigationServer3D.map_set_edge_connection_margin(map_rid, 1.0)
	# One region over the whole district is too big for Recast (it comes out empty), so it is baked in tiles.
	# border_size crops the mesh by that much inside the baking box: grow the box by it, and neighbouring
	# tiles meet exactly on the tile lines and connect.
	var nx := ceili(area.size.x / NAV_TILE)
	var nz := ceili(area.size.y / NAV_TILE)
	_tiles_left = nx * nz
	print("NAV_PARSED ms=", Time.get_ticks_msec() - _nav_t0, " tiles=", _tiles_left)
	for i in nx:
		for j in nz:
			var nm := _nav_settings()
			nm.border_size = NAV_BORDER
			var tile := Rect2(area.position + Vector2(i, j) * NAV_TILE, Vector2.ONE * NAV_TILE).grow(NAV_BORDER)
			var height := 16.5  # from below the bar's cellar floor (BarSet.F) to above the roofs' reach
			if world.sunc and tile.intersects(world.sunc.bounds):
				# Separate stacked stair flights and allow clearance above floor five (15.30 m).
				nm.sample_partition_type = NavigationMesh.SAMPLE_PARTITION_LAYERS
				height = 23.0
			nm.filter_baking_aabb = AABB(Vector3(tile.position.x, -4.5, tile.position.y), Vector3(tile.size.x, height, tile.size.y))
			NavigationServer3D.bake_from_source_geometry_data_async(nm, src, _tile_baked.bind("NavTile_%d_%d" % [i, j], nm))


func _nav_settings() -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = Game.LAYER_NAV   # houses, store, props, boundary — not tree trunks
	nm.cell_size = 0.5
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 40.0
	nm.region_min_size = 4.0
	return nm


## Tiles finish one by one on worker threads; all of them go to the map together, in one frame, so the
## map rebuilds once. It is ready when a query near the spawn really lands on the mesh (until the rebuild
## is done, queries return points from an older, partial map).
func _tile_baked(tile: String, nm: NavigationMesh) -> void:
	_baked.append([tile, nm])
	_tiles_left -= 1
	_nav_polys += nm.get_polygon_count()
	if _tiles_left > 0:
		return
	# A region enters the map with its mesh. Added empty and filled a moment later, it could lose the mesh: the server
	# was still building the empty one, and the map stayed without a surface for the whole level.
	var regions: Array[NavigationRegion3D] = []
	for pair in _baked:
		var region := NavigationRegion3D.new()
		region.name = pair[0]
		# In one iteration of the map with its neighbours: otherwise a spawn can be valid while other tiles are still empty.
		NavigationServer3D.region_set_use_async_iterations(region.get_rid(), false)
		region.navigation_mesh = pair[1]
		add_child(region)
		regions.append(region)
	_baked.clear()
	var t0 := Time.get_ticks_msec()
	var map_rid := get_world_3d().navigation_map
	var probe := spawn_xf.origin
	var retry := t0 + NAV_RETRY
	while is_inside_tree():
		await get_tree().physics_frame
		if Time.get_ticks_msec() > retry:   # a lost mesh all the same: given again, it is built
			retry += NAV_RETRY
			for region in regions:
				if not NavigationServer3D.region_get_bounds(region.get_rid()).has_surface():
					region.navigation_mesh = region.navigation_mesh
		if NavigationServer3D.map_get_iteration_id(map_rid) == 0:
			continue
		var q := NavigationServer3D.map_get_closest_point(map_rid, probe)
		if NavigationServer3D.map_get_regions(map_rid).size() > 1 and Vector2(q.x - probe.x, q.z - probe.z).length() < 4.0:
			break
	is_nav_ready = true
	nav_ready.emit()
	print("NAV_BAKED tiles ms=", t0 - _nav_t0, " map_build ms=", Time.get_ticks_msec() - t0, " polygons=", _nav_polys)
