class_name Models
extends RefCounted
## Loads .glb models made in Blender; builds simple stand-ins when a model is missing,
## so the game always runs. Stand-ins keep the same node names as the real assets.

const DIR := "res://assets/models/"

## Visual layer of everything that moves. Blood and puddle decals only paint layer 1: ground, walls, furniture.
const MOVING := 2
const MOVING_MODELS := ["granny_", "car_", "anton", "ildar", "arkady", "minigun", "fpv_drone", "shotgun", "ak74"]

static var _scene_cache := {}
static var _parts_cache := {}
static var _mat_cache := {}


static func exists(model: String) -> bool:
	return ResourceLoader.exists(DIR + model + ".glb")


## Do the GLB readback once while loading the level, never during a wave.
static func prepare_grannies() -> void:
	for i in range(1, GrannyKind.BASIN + 1):
		var model := "granny_%d" % i
		if _scene_cache.get(model) == null and exists(model):
			var scene := load(DIR + model + ".glb") as PackedScene
			if scene:
				_scene_cache[model] = preload("res://scripts/granny_batch.gd").prepare(scene)


## Recalculating the merged AABB can differ by one float unit. Keep the imported
## bounds for gameplay as well as for culling.
static func bounds(mesh: Mesh) -> AABB:
	if mesh is ArrayMesh and mesh.custom_aabb != AABB():
		return mesh.custom_aabb
	return mesh.get_aabb()


static func instance(model: String) -> Node3D:
	var path := DIR + model + ".glb"
	if not _scene_cache.has(model):
		_scene_cache[model] = load(path) if ResourceLoader.exists(path) else null
	var ps: PackedScene = _scene_cache[model]
	if ps:
		var n := ps.instantiate() as Node3D
		n.name = model
		for prefix: String in MOVING_MODELS:
			if model.begins_with(prefix):
				mark_moving(n)
				break
		return n
	return _fallback(model)


static func mark_moving(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).layers = MOVING
	for c in n.get_children():
		mark_moving(c)


## Every mesh in a model with its transform relative to the model root (for MultiMesh).
static func mesh_parts(model: String) -> Array:
	if _parts_cache.has(model):
		return _parts_cache[model]
	var root := instance(model)
	var out: Array = []
	_collect_meshes(root, Transform3D.IDENTITY, out, true)
	root.free()
	_parts_cache[model] = out
	return out


static func _collect_meshes(n: Node, xf: Transform3D, out: Array, is_root: bool) -> void:
	var t := xf
	if n is Node3D and not is_root:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		var mi := n as MeshInstance3D
		var mesh: Mesh = mi.mesh
		# Bake surface override materials into a mesh copy so MultiMesh keeps them.
		var has_override := false
		for i in mesh.get_surface_count():
			if mi.get_surface_override_material(i):
				has_override = true
		if has_override:
			mesh = mesh.duplicate()
			for i in mesh.get_surface_count():
				var m := mi.get_surface_override_material(i)
				if m:
					mesh.surface_set_material(i, m)
		out.append([mesh, t])
	for c in n.get_children():
		if c is CollisionObject3D:
			continue
		_collect_meshes(c, t, out, false)


static func find(root: Node, part: String) -> Node3D:
	if root.name == part:
		return root as Node3D
	for c in root.get_children():
		var r := find(c, part)
		if r:
			return r
	return null


## Finds a node whose name starts with prefix (glTF import may append suffixes).
static func find_prefix(root: Node, prefix: String) -> Node3D:
	if String(root.name).begins_with(prefix) and root is Node3D:
		return root as Node3D
	for c in root.get_children():
		var r := find_prefix(c, prefix)
		if r:
			return r
	return null


static func has_collision(root: Node) -> bool:
	if root is CollisionObject3D:
		return true
	for c in root.get_children():
		if has_collision(c):
			return true
	return false


static func local_aabb(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for entry in mesh_parts_of_instance(root):
		var mesh: Mesh = entry[0]
		var xf: Transform3D = entry[1]
		var b: AABB = xf * bounds(mesh)
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	return box


static func mesh_parts_of_instance(root: Node3D) -> Array:
	var out: Array = []
	_collect_meshes(root, Transform3D.IDENTITY, out, true)
	return out


## Adds a box collider (StaticBody3D) matching the visual bounds if the model has none.
static func ensure_box_collision(root: Node3D, layer := 1, shrink := 0.0) -> void:
	if has_collision(root):
		return
	var box := local_aabb(root)
	if box.size == Vector3.ZERO:
		return
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = (box.size - Vector3.ONE * shrink).max(Vector3.ONE * 0.1)
	cs.shape = shape
	cs.position = box.get_center()
	body.add_child(cs)
	root.add_child(body)


static func mat(color: Color, rough := 0.85, emissive := 0.0) -> StandardMaterial3D:
	var key := "%s_%s_%s" % [color.to_html(), rough, emissive]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if emissive > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emissive
	_mat_cache[key] = m
	return m


# ---------------------------------------------------------------- stand-ins

static func _box(parent: Node3D, part_name: String, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat(color)
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _cyl(parent: Node3D, part_name: String, r_top: float, r_bot: float, h: float, pos: Vector3, color: Color, seg := 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	cm.material = mat(color)
	mi.mesh = cm
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _fallback(model: String) -> Node3D:
	var root := Node3D.new()
	root.name = model
	var snow := Color(0.95, 0.97, 1.0)
	if model.begins_with("khrushchevka"):
		var w := 64.0 if model.contains("long") else 32.0
		var col := Color(0.86, 0.8, 0.68)
		if model.ends_with("_b"):
			col = Color(0.82, 0.88, 0.94)
		elif model.ends_with("_c"):
			col = Color(0.93, 0.78, 0.72)
		_box(root, "Body", Vector3(w, 15.5, 12), Vector3(0, 7.75, 0), col)
		_box(root, "Roof", Vector3(w, 0.4, 12), Vector3(0, 15.7, 0), snow)
		for fl in 5:
			for i in int(w / 4.0):
				_box(root, "Win", Vector3(1.4, 1.4, 12.1), Vector3(-w / 2 + 2 + i * 4, 2 + fl * 2.9, 0), Color(0.25, 0.33, 0.5))
	elif model == "yarche":
		var yel := Color(1.0, 0.82, 0.1)
		var wall := Color(0.92, 0.92, 0.9)
		_box(root, "WallBack", Vector3(22, 5, 0.4), Vector3(0, 2.5, -8), wall)
		_box(root, "WallL", Vector3(0.4, 5, 16), Vector3(-11, 2.5, 0), wall)
		_box(root, "WallR", Vector3(0.4, 5, 16), Vector3(11, 2.5, 0), wall)
		_box(root, "FrontL", Vector3(9.5, 5, 0.4), Vector3(-6.25, 2.5, 8), wall)
		_box(root, "FrontR", Vector3(9.5, 5, 0.4), Vector3(6.25, 2.5, 8), wall)
		_box(root, "FrontTop", Vector3(3, 2.5, 0.4), Vector3(0, 3.75, 8), wall)
		_box(root, "Roof", Vector3(22.4, 0.4, 16.4), Vector3(0, 5.2, 0), snow)
		_box(root, "Sign", Vector3(16, 1.8, 0.3), Vector3(0, 6.2, 8.2), yel)
		_box(root, "Floor", Vector3(21.6, 0.05, 15.6), Vector3(0, 0.03, 0), Color(0.8, 0.8, 0.78))
		for i in 4:
			_box(root, "Shelf", Vector3(1.2, 2, 8), Vector3(-7.5 + i * 5, 1, -1), Color(0.5, 0.6, 0.8))
		_box(root, "ButtonPedestal", Vector3(1, 1.1, 1), Vector3(0, 0.55, -6.5), Color(0.25, 0.25, 0.28))
		var b := _cyl(root, "RedButton", 0.25, 0.28, 0.15, Vector3(0, 1.18, -6.5), Color(0.9, 0.05, 0.05))
		b.mesh.surface_get_material(0)
		for c in root.get_children():
			if c.name != "RedButton" and c.name != "Floor":
				var body := StaticBody3D.new()
				var cs := CollisionShape3D.new()
				var sh := BoxShape3D.new()
				sh.size = ((c as MeshInstance3D).mesh as BoxMesh).size
				cs.shape = sh
				body.add_child(cs)
				c.add_child(body)
	elif model.begins_with("car_"):
		var col := Color(0.8, 0.15, 0.12)
		if model.ends_with("_b"):
			col = Color(0.88, 0.82, 0.62)
		elif model.ends_with("_c"):
			col = Color(0.92, 0.92, 0.9)
		elif model.ends_with("_wreck"):
			col = Color(0.2, 0.15, 0.12)
		if model == "car_niva_a":
			col = Color(1.0, 0.45, 0.05)
		var long := 7.0 if model.begins_with("car_paz") else 4.1
		var wide := 2.4 if model.begins_with("car_paz") else 1.65
		var body := Node3D.new()
		body.name = "Body"
		root.add_child(body)
		_box(body, "Lower", Vector3(wide, 0.7, long), Vector3(0, 0.75, 0), col)
		_box(body, "Cabin", Vector3(wide * 0.9, 0.6, long * 0.5), Vector3(0, 1.4, -0.1), Color(0.3, 0.4, 0.55))
		for wn in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
			var x := wide / 2.0 * (-1.0 if wn.ends_with("L") else 1.0)
			var z := long * 0.33 * (-1.0 if wn.contains("F") else 1.0)
			var wheel := _cyl(root, wn, 0.33, 0.33, 0.22, Vector3(x, 0.33, z), Color(0.1, 0.1, 0.1), 10)
			wheel.rotation.z = PI / 2
	elif model.begins_with("pine") or model == "spruce":
		var h := 20.0 if model == "pine_tall" else (12.0 if model == "pine_mid" else 9.0)
		var trunk := Color(0.62, 0.36, 0.2)
		var green := Color(0.18, 0.36, 0.24)
		if model == "spruce":
			_cyl(root, "Trunk", 0.15, 0.25, 2, Vector3(0, 1, 0), trunk, 5)
			for i in 3:
				_cyl(root, "Tier", 0.1, 2.6 - i * 0.7, 3.2, Vector3(0, 2.5 + i * 2.2, 0), green, 6)
		else:
			_cyl(root, "Trunk", 0.18, 0.32, h * 0.75, Vector3(0, h * 0.375, 0), trunk, 5)
			_cyl(root, "Crown", 0.4, 2.6, h * 0.35, Vector3(0, h * 0.8, 0), green, 6)
			_cyl(root, "Snow", 0.2, 1.4, h * 0.1, Vector3(0, h * 0.97, 0), snow, 6)
	elif model == "birch":
		_cyl(root, "Trunk", 0.12, 0.22, 9, Vector3(0, 4.5, 0), Color(0.93, 0.93, 0.9), 5)
		_cyl(root, "Crown", 1.6, 0.4, 4, Vector3(0, 8, 0), Color(0.45, 0.38, 0.33), 6)
	elif model == "bush_snow":
		_cyl(root, "Bush", 0.5, 1.0, 1.2, Vector3(0, 0.6, 0), snow, 6)
	elif model.begins_with("snowdrift"):
		var mi := MeshInstance3D.new()
		mi.name = "Drift"
		var sm := SphereMesh.new()
		sm.radius = 2.0
		sm.height = 1.6
		sm.radial_segments = 10
		sm.rings = 4
		sm.material = mat(snow)
		mi.mesh = sm
		mi.scale = Vector3(1.4, 0.8, 1.0)
		root.add_child(mi)
	elif model.begins_with("granny") or model == "anton":
		_fallback_person(root, model)
	elif model == "shotgun" or model == "ak74":
		_fallback_gun(root, model)
	else:
		var size := Vector3(1.5, 1.5, 1.5)
		var col2 := Color(0.6, 0.6, 0.65)
		match model:
			"bench": size = Vector3(2, 0.8, 0.6); col2 = Color(0.55, 0.35, 0.2)
			"street_lamp": size = Vector3(0.25, 6, 0.25); col2 = Color(0.6, 0.6, 0.6)
			"power_pole": size = Vector3(0.3, 8, 0.3); col2 = Color(0.4, 0.3, 0.2)
			"trash_container": size = Vector3(2, 1.4, 1.5); col2 = Color(0.2, 0.5, 0.3)
			"garage": size = Vector3(3, 2.4, 5); col2 = Color(0.5, 0.55, 0.6)
			"fence_section": size = Vector3(2, 0.7, 0.08); col2 = Color(0.2, 0.6, 0.4)
			"bus_stop": size = Vector3(4, 2.6, 2); col2 = Color(0.7, 0.75, 0.8)
			"kiosk": size = Vector3(2.5, 2.6, 2.5); col2 = Color(0.35, 0.6, 0.85)
			"barricade": size = Vector3(6, 1.8, 1.5); col2 = Color(0.3, 0.25, 0.22)
			"snowman": size = Vector3(0.8, 1.6, 0.8); col2 = snow
			"swing", "slide", "climber", "carousel", "sandbox": size = Vector3(3, 2, 3); col2 = Color(0.9, 0.3, 0.2)
			"laundry_pole": size = Vector3(4, 2.2, 0.1); col2 = Color(0.5, 0.5, 0.5)
		_box(root, "Body", size, Vector3(0, size.y / 2, 0), col2)
	return root


static func _fallback_person(root: Node3D, model: String) -> void:
	var coat := Color(0.55, 0.12, 0.15)
	if model == "granny_2":
		coat = Color(0.4, 0.45, 0.38)
	elif model == "granny_3":
		coat = Color(0.85, 0.55, 0.7)
	elif model == "anton":
		coat = Color(0.2, 0.32, 0.22)
	var skin := Color(0.95, 0.8, 0.7)
	var h := 1.0 if model == "anton" else 0.88
	var torso := Node3D.new(); torso.name = "Torso"; torso.position = Vector3(0, 0.9 * h, 0); root.add_child(torso)
	_box(torso, "TorsoMesh", Vector3(0.45, 0.65, 0.3), Vector3(0, 0.3, 0), coat)
	var head := Node3D.new(); head.name = "Head"; head.position = Vector3(0, 1.55 * h, 0); root.add_child(head)
	_box(head, "HeadMesh", Vector3(0.26, 0.3, 0.26), Vector3(0, 0.15, 0), skin)
	_box(head, "EyeL", Vector3(0.08, 0.08, 0.02), Vector3(-0.06, 0.18, 0.13), Color(1, 1, 1))
	_box(head, "EyeR", Vector3(0.08, 0.08, 0.02), Vector3(0.06, 0.18, 0.13), Color(1, 1, 1))
	_box(head, "Mouth", Vector3(0.14, 0.06, 0.02), Vector3(0, 0.06, 0.13), Color(0.3, 0, 0))
	for side in [-1, 1]:
		var arm := Node3D.new(); arm.name = "Arm_L" if side < 0 else "Arm_R"
		arm.position = Vector3(0.29 * side, 1.5 * h, 0); root.add_child(arm)
		_box(arm, "ArmMesh", Vector3(0.12, 0.62, 0.12), Vector3(0, -0.31, 0), coat)
		var leg := Node3D.new(); leg.name = "Leg_L" if side < 0 else "Leg_R"
		leg.position = Vector3(0.12 * side, 0.9 * h, 0); root.add_child(leg)
		_box(leg, "LegMesh", Vector3(0.15, 0.9 * h, 0.15), Vector3(0, -0.45 * h, 0), Color(0.3, 0.25, 0.22))


static func _fallback_gun(root: Node3D, model: String) -> void:
	var metal := Color(0.18, 0.19, 0.22)
	var wood := Color(0.6, 0.32, 0.15)
	var body := Node3D.new(); body.name = "Body"; root.add_child(body)
	var muzzle := Node3D.new(); muzzle.name = "Muzzle"; root.add_child(muzzle)
	if model == "ak74":
		_box(body, "Receiver", Vector3(0.06, 0.09, 0.32), Vector3(0, 0.04, -0.1), metal)
		_box(body, "Barrel", Vector3(0.025, 0.025, 0.45), Vector3(0, 0.06, -0.48), metal)
		_box(body, "Stock", Vector3(0.05, 0.1, 0.3), Vector3(0, 0.0, 0.2), wood)
		_box(body, "Guard", Vector3(0.06, 0.06, 0.2), Vector3(0, 0.03, -0.33), wood)
		var mag := Node3D.new(); mag.name = "Magazine"; mag.position = Vector3(0, -0.01, -0.16); root.add_child(mag)
		_box(mag, "MagMesh", Vector3(0.04, 0.22, 0.08), Vector3(0, -0.1, -0.02), Color(0.7, 0.35, 0.12))
		muzzle.position = Vector3(0, 0.06, -0.72)
	else:
		_box(body, "Receiver", Vector3(0.06, 0.09, 0.3), Vector3(0, 0.04, -0.08), metal)
		_box(body, "Barrel", Vector3(0.035, 0.035, 0.55), Vector3(0, 0.07, -0.5), metal)
		_box(body, "Tube", Vector3(0.03, 0.03, 0.45), Vector3(0, 0.03, -0.45), metal)
		_box(body, "Stock", Vector3(0.05, 0.11, 0.32), Vector3(0, -0.01, 0.22), wood)
		var pump := Node3D.new(); pump.name = "Pump"; pump.position = Vector3(0, 0.03, -0.42); root.add_child(pump)
		_box(pump, "PumpMesh", Vector3(0.06, 0.06, 0.18), Vector3.ZERO, wood)
		muzzle.position = Vector3(0, 0.07, -0.78)
	var hr := Node3D.new(); hr.name = "Hand_R"; root.add_child(hr)
	_box(hr, "HandMesh", Vector3(0.08, 0.1, 0.12), Vector3(0.02, -0.04, 0.02), Color(0.15, 0.15, 0.15))
	var hl := Node3D.new(); hl.name = "Hand_L"; root.add_child(hl)
	_box(hl, "HandMesh", Vector3(0.08, 0.08, 0.12), Vector3(-0.01, -0.01, -0.36), Color(0.15, 0.15, 0.15))
