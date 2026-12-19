class_name AkademMap
extends MapBuilder
## The real Akademgorodok (AkademWorld, built from OpenStreetMap by tools/akadem/build_akadem.py) behind the
## MapBuilder interface that the director, the grannies and the ending use. Adds the "Ярче!" model with the
## shop and the red button inside, the story route, the getaway car spot, the escape road out of the zone and
## the spots where grannies appear (house doors and benches). Data: res://data/akadem/akadem_proto.json, "game".

const NAV_TILE := 200.0
const NAV_BORDER := 1.0

var world: AkademWorld

var _tiles_left := 0
var _nav_t0 := 0
var _nav_polys := 0
var _baked: Array = []   # [region, mesh] until every tile is done


func build() -> void:
	nav_region = NavigationRegion3D.new()
	nav_region.name = "Nav"
	add_child(nav_region)
	_static_root = nav_region
	world = AkademWorld.new()
	world.name = "Akadem"
	world.game_mode = true
	nav_region.add_child(world)
	world.build()

	var g: Dictionary = world.data.get("game", {})
	town_poly = world.boundary
	forest_poly = town_poly
	bounds = _rect_of(town_poly).grow(900)
	highway = _poly(g.get("escape", []))
	waypoints = (g.get("route", []) as Array).duplicate(true)
	spawn_xf = world.spawn_xf
	var s: Array = g.get("spots", [])
	for i in range(0, s.size() - 3, 4):
		spots.append([Vector3(float(s[i]), 0.0, float(s[i + 1])), deg_to_rad(float(s[i + 2])), int(s[i + 3])])
	_place_store(g.get("yarche", {}))
	if not waypoints.is_empty():
		waypoints[waypoints.size() - 1]["pos"] = [yarche_door.x, yarche_door.z]
	var car: Dictionary = g.get("car", {})
	getaway_xf = Transform3D(Basis(Vector3.UP, deg_to_rad(float(car.get("yaw_deg", 0.0)))), v3(car.get("p", [0, 0])))
	buildings = world.destructibles()
	buildings.append(yarche)
	_bake_nav()


func open_exit() -> void:
	world.open_boundary()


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


# ------------------------------------------------------------ navigation: baked in the background
# (until it is ready, grannies run straight at the player and spawn without snapping)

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
	# With background map updates (the default), Godot 4.7 answers every query on this many regions with a
	# far-away tile corner; the map is static, so it updates in place.
	NavigationServer3D.map_set_use_async_iterations(map_rid, false)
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
			nm.filter_baking_aabb = AABB(Vector3(area.position.x + i * NAV_TILE - NAV_BORDER, -2, area.position.y + j * NAV_TILE - NAV_BORDER),
				Vector3(NAV_TILE + 2 * NAV_BORDER, 14, NAV_TILE + 2 * NAV_BORDER))
			var region := NavigationRegion3D.new()
			region.name = "NavTile_%d_%d" % [i, j]
			add_child(region)
			NavigationServer3D.bake_from_source_geometry_data_async(nm, src, _tile_baked.bind(region, nm))


## A tile that is perfectly flat (open snow, roads) has bounds of zero height, and the navigation map then
## answers every closest-point and path query with a corner of such a tile (Godot 4.7). A tiny separate
## triangle 0.3 m up in the tile's corner gives the bounds some height; nothing can reach it.
func _unflatten(nm: NavigationMesh) -> void:
	var vs := nm.get_vertices()
	if vs.is_empty():
		return
	var lo := vs[0].y
	var hi := vs[0].y
	var corner := vs[0]
	for v in vs:
		lo = minf(lo, v.y)
		hi = maxf(hi, v.y)
		if v.x + v.z < corner.x + corner.z:
			corner = v
	if hi - lo > 0.05:
		return
	var n := vs.size()
	vs.append_array([corner + Vector3(0.05, 0.3, 0.05), corner + Vector3(0.05, 0.3, 0.15), corner + Vector3(0.15, 0.3, 0.05)])
	nm.set_vertices(vs)
	nm.add_polygon(PackedInt32Array([n, n + 1, n + 2]))


func _nav_settings() -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.5
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 40.0
	nm.region_min_size = 4.0
	return nm


## Tiles finish one by one on worker threads. The map is rebuilt on the main thread (see _bake_nav) every
## time a region changes, and one rebuild of the whole district takes a while: handing tiles over as they come
## rebuilt it dozens of times in a row and froze the game at start. So all tiles go in together, in one frame.
func _tile_baked(region: NavigationRegion3D, nm: NavigationMesh) -> void:
	_unflatten(nm)
	_baked.append([region, nm])
	_tiles_left -= 1
	_nav_polys += nm.get_polygon_count()
	if _tiles_left > 0:
		return
	for pair in _baked:
		(pair[0] as NavigationRegion3D).navigation_mesh = pair[1]
	_baked.clear()
	var t0 := Time.get_ticks_msec()
	# the regions take their meshes when the navigation map syncs on a physics frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	is_nav_ready = true
	nav_ready.emit()
	print("NAV_BAKED tiles ms=", t0 - _nav_t0, " map_sync ms=", Time.get_ticks_msec() - t0, " polygons=", _nav_polys)
