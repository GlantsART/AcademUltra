class_name JudgmentModels
extends RefCounted
## Blender models for the judgment events, with procedural fallbacks.

static var _mats := {}


# ---------------------------------------------------------------- helpers

## Cached StandardMaterial3D. alpha < 1 makes it translucent, glow > 0 adds emission.
static func _m(color: Color, rough := 0.7, glow := 0.0, alpha := 1.0, unshaded := false, additive := false) -> StandardMaterial3D:
	var key := "%s_%s_%s_%s_%s_%s" % [color.to_html(true), rough, glow, alpha, unshaded, additive]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats[key] = m
	return m


static func _mesh(parent: Node3D, part_name: String, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func _box(parent: Node3D, part_name: String, size: Vector3, pos: Vector3, mat: Material, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mesh(parent, part_name, bm, mat, pos, rot_deg)


static func _cyl(parent: Node3D, part_name: String, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, seg := 8, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	return _mesh(parent, part_name, cm, mat, pos, rot_deg)


static func _sphere(parent: Node3D, part_name: String, r: float, pos: Vector3, mat: Material, seg := 10, rings := 5, squash := 1.0, hemi := false) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0 * squash if not hemi else r * squash
	sm.radial_segments = seg
	sm.rings = rings
	sm.is_hemisphere = hemi
	return _mesh(parent, part_name, sm, mat, pos)


static func _node(parent: Node3D, node_name: String, pos := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.position = pos
	parent.add_child(n)
	return n


# ---------------------------------------------------------------- FPV drone

## Kamikaze FPV quadcopter, nose to -Z, ~0.5 m across with propellers.
## Nodes: Body, Camera, Antenna, Payload, Arm_0..3, Motor_0..3, Prop_0..3 (spin around local Y),
## Led (red emissive node, toggle `visible` to blink). Prop order: 0 front-left, 1 front-right,
## 2 rear-left, 3 rear-right.
static func drone() -> Node3D:
	if Models.exists("fpv_drone"):
		var model := _drone_from_glb()
		if model:
			return model
		push_warning("fpv_drone.glb is unusable (failed to load or Prop_0..3 / Led missing): procedural drone")
	return _drone_procedural()


## The Blender model (blender/scripts/prop_drone.py): Prop_0..3 with a Blur_i child each, Led (+ LedGlow).
## No cameras/lights/collisions are expected; strip them anyway. Translucent discs and the LED do not
## cast shadows. Returns null if the model failed to load (Models.instance then hands out its stand-in
## cube) or lacks a required part, so the caller can fall back to the procedural drone.
static func _drone_from_glb() -> Node3D:
	var root := Models.instance("fpv_drone")
	if root == null:
		return null
	root.name = "FpvDrone"
	var ok := _strip_non_visual(root) and _has_visual_mesh(root) and drone_part(root, "Led") != null
	for i in 4:
		ok = ok and drone_part(root, "Prop_%d" % i) != null
	if not ok:
		root.free()
		return null
	for n in _descendants(root):
		var nm := String(n.name)
		if n is GeometryInstance3D and (nm.begins_with("Blur") or nm.begins_with("Led")):
			(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


## A drone part by exact name (Prop_0..3, Led, ...). Besides the exact name only the Godot glTF importer's
## own de-duplication (a second node "Led" becomes "Led2", "Led3"...) is accepted, and only for names that do
## not end in a digit: "Prop_1" + "2" would be indistinguishable from "Prop_12", and "LedGlow" is not "Led".
static func drone_part(root: Node, part_name: String) -> Node3D:
	var exact := Models.find(root, part_name)
	if exact:
		return exact
	return _suffixed_part(_descendants(root), part_name)


static func _suffixed_part(nodes: Array, part_name: String) -> Node3D:
	if part_name.is_empty() or part_name.right(1).is_valid_int():
		return null
	var match_node: Node3D
	for n in nodes:
		var nm := String(n.name)
		if n is Node3D and nm.begins_with(part_name):
			var rest := nm.substr(part_name.length())
			if rest.is_valid_int() and rest.to_int() >= 2 and rest == str(rest.to_int()):
				if match_node:
					return null
				match_node = n
	return match_node


static func _has_visual_mesh(root: Node) -> bool:
	for n in _descendants(root):
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			return true
	return false


static func _descendants(n: Node) -> Array:
	var out: Array = []
	for c in n.get_children():
		out.append(c)
		out.append_array(_descendants(c))
	return out


## The caller owns the root and must discard it if it cannot be kept.
static func _strip_non_visual(root: Node) -> bool:
	if root is Camera3D or root is Light3D or root is CollisionObject3D \
			or root is CollisionShape3D or root is CollisionPolygon3D:
		return false
	for n in root.get_children():
		if not _strip_non_visual(n):
			n.free()
	return true


## Fallback when fpv_drone.glb is missing.
static func _drone_procedural() -> Node3D:
	var root := Node3D.new()
	root.name = "FpvDrone"
	var carbon := _m(Color(0.06, 0.06, 0.07), 0.45)
	var carbon_hi := _m(Color(0.17, 0.17, 0.19), 0.4)
	var orange := _m(Color(1.0, 0.42, 0.05), 0.5, 1.2)
	var olive := _m(Color(0.27, 0.32, 0.14), 0.8)
	var strap := _m(Color(0.62, 0.55, 0.36), 0.9)
	var lens := _m(Color(0.25, 0.55, 1.0), 0.2, 1.5)
	var blade := _m(Color(0.1, 0.1, 0.11), 0.5)
	var blur := _m(Color(0.75, 0.8, 0.85), 0.5, 0.0, 0.16)
	# central stack
	_box(root, "Body", Vector3(0.11, 0.028, 0.2), Vector3.ZERO, carbon)
	_box(root, "TopPlate", Vector3(0.09, 0.008, 0.16), Vector3(0, 0.02, 0.0), carbon_hi)
	_box(root, "Battery", Vector3(0.055, 0.035, 0.12), Vector3(0, 0.045, 0.025), _m(Color(0.1, 0.1, 0.13), 0.6))
	_box(root, "BatteryStrap_0", Vector3(0.06, 0.038, 0.012), Vector3(0, 0.045, -0.015), orange)
	_box(root, "BatteryStrap_1", Vector3(0.06, 0.038, 0.012), Vector3(0, 0.045, 0.065), orange)
	# nose camera
	var cam := _node(root, "Camera", Vector3(0, 0.022, -0.115))
	cam.rotation_degrees.x = 22.0
	_box(cam, "CamBody", Vector3(0.052, 0.046, 0.04), Vector3.ZERO, carbon_hi)
	_cyl(cam, "Lens", 0.016, 0.016, 0.02, Vector3(0, 0, -0.027), lens, 8, Vector3(90, 0, 0))
	_box(cam, "CamCheekL", Vector3(0.008, 0.05, 0.03), Vector3(-0.03, 0, 0.0), orange)
	_box(cam, "CamCheekR", Vector3(0.008, 0.05, 0.03), Vector3(0.03, 0, 0.0), orange)
	# antenna
	var ant := _node(root, "Antenna", Vector3(0.025, 0.06, 0.095))
	ant.rotation_degrees = Vector3(14, 0, -10)
	_cyl(ant, "Mast", 0.004, 0.004, 0.13, Vector3(0, 0.065, 0), carbon, 5)
	_box(ant, "Tip", Vector3(0.012, 0.012, 0.012), Vector3(0, 0.133, 0), orange)
	# strapped warhead
	var pay := _node(root, "Payload", Vector3(0, -0.058, -0.01))
	_cyl(pay, "Charge", 0.04, 0.04, 0.2, Vector3.ZERO, olive, 8, Vector3(90, 0, 0))
	_cyl(pay, "Cone", 0.0, 0.04, 0.06, Vector3(0, 0, -0.13), olive, 8, Vector3(90, 0, 0))
	_cyl(pay, "Tail", 0.03, 0.04, 0.03, Vector3(0, 0, 0.115), carbon_hi, 8, Vector3(90, 0, 0))
	for z in [-0.05, 0.05]:
		_box(pay, "Strap", Vector3(0.088, 0.088, 0.014), Vector3(0, 0, z), strap)
	_box(pay, "Mount", Vector3(0.03, 0.04, 0.1), Vector3(0, 0.045, 0.0), carbon)
	# arms, motors, propellers
	var reach := 0.16
	var names_xz := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
	for i in 4:
		var sx: float = names_xz[i].x
		var sz: float = names_xz[i].y
		var mp := Vector3(sx * reach, 0.0, sz * reach)
		var arm_len := Vector2(mp.x, mp.z).length()
		_box(root, "Arm_%d" % i, Vector3(0.03, 0.013, arm_len), Vector3(mp.x * 0.5, 0.0, mp.z * 0.5), carbon_hi, Vector3(0, rad_to_deg(atan2(mp.x, mp.z)), 0))
		_cyl(root, "Motor_%d" % i, 0.027, 0.027, 0.04, mp + Vector3(0, 0.022, 0), carbon, 8)
		_cyl(root, "MotorCap_%d" % i, 0.02, 0.02, 0.008, mp + Vector3(0, 0.046, 0), orange, 8)
		var prop := _node(root, "Prop_%d" % i, mp + Vector3(0, 0.056, 0))
		var tip := _m(Color(1.0, 0.42, 0.05), 0.5, 1.5) if sz < 0.0 else _m(Color(0.95, 0.95, 0.95), 0.5, 0.6)
		_box(prop, "BladeA", Vector3(0.19, 0.004, 0.02), Vector3.ZERO, blade, Vector3(0, 0, 5))
		_box(prop, "BladeB", Vector3(0.19, 0.004, 0.02), Vector3.ZERO, blade, Vector3(0, 90, 5))
		_box(prop, "TipA", Vector3(0.018, 0.005, 0.022), Vector3(0.088, 0, 0), tip)
		_box(prop, "TipB", Vector3(0.018, 0.005, 0.022), Vector3(-0.088, 0, 0), tip)
		var disc := _cyl(prop, "Blur", 0.095, 0.095, 0.002, Vector3(0, 0.003, 0), blur, 12)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# blinking LED with a soft glow so it reads at distance
	var led := _sphere(root, "Led", 0.014, Vector3(0, 0.07, 0.1), _m(Color(1.0, 0.05, 0.05), 0.3, 8.0, 1.0, true), 8, 4)
	led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := _sphere(led, "Glow", 0.05, Vector3.ZERO, _m(Color(1.0, 0.1, 0.05), 0.5, 0.0, 0.35, true, true), 8, 4)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


# ---------------------------------------------------------------- hero

## The rail rescuer faces -Z and stands on the root origin. Normalize importer
## suffixes once, keeping the same paths for both rigs in the animation loop.
static func hero() -> Node3D:
	if Models.exists("arkady"):
		var model := Models.instance("arkady")
		if model:
			if _prepare_hero(model):
				model.name = "Hero"
				return model
			model.free()
		push_warning("arkady.glb has no usable rescue rig; using the procedural hero")
	var spare := _hero_procedural()
	Models.mark_moving(spare)
	return spare


static func _rig_part(parent: Node, key: String) -> MeshInstance3D:
	var part := parent.get_node_or_null(key)
	if not part:
		part = _suffixed_part(parent.get_children(), key)
	return part as MeshInstance3D


static func _prepare_hero(root: Node3D) -> bool:
	if not _strip_non_visual(root):
		return false
	for key in ["Body", "Head", "Arm_L", "Arm_R", "Leg_L", "Leg_R", "Cape"]:
		var part := _rig_part(root, key)
		if not part or not part.mesh:
			return false
		part.name = key
	for key in ["CapeTail", "Glove_L", "Glove_R"]:
		var parent := root.get_node("Cape" if key == "CapeTail" else "Arm_" + key.right(1))
		var child := _rig_part(parent, key)
		if not child or not child.mesh or (key != "CapeTail" and parent.has_node("Glove")):
			return false
		child.name = "CapeTail" if key == "CapeTail" else "Glove"
	return true


## Procedural 1.35 m boy for missing or incomplete imports.
## Nodes: Body (torso mesh), Head (pivot at the neck), Arm_L/Arm_R (pivots at shoulders, mesh hangs
## along -Y), Leg_L/Leg_R (pivots at hips), Cape (pivot at the upper back, mesh hangs along -Y on the
## +Z side) with child pivot Cape/CapeTail for a flutter.
static func _hero_procedural() -> Node3D:
	var root := Node3D.new()
	root.name = "Hero"
	var skin := _m(Color(0.96, 0.78, 0.64), 0.85)
	var sweater := _m(Color(0.1, 0.58, 0.55), 0.95)
	var stripe := _m(Color(1.0, 0.6, 0.12), 0.9)
	var trousers := _m(Color(0.22, 0.2, 0.34), 0.9)
	var boots := _m(Color(0.75, 0.3, 0.1), 0.6)
	var red := _m(Color(0.85, 0.1, 0.16), 0.8)
	var red_dark := _m(Color(0.6, 0.06, 0.12), 0.8)
	var helmet := _m(Color(0.98, 0.72, 0.1), 0.45)
	var gold := _m(Color(1.0, 0.82, 0.2), 0.4, 0.5)
	var strap := _m(Color(0.12, 0.12, 0.15), 0.6)
	var glass := _m(Color(0.35, 0.9, 1.0), 0.15, 1.6)
	var dark := _m(Color(0.25, 0.05, 0.08), 0.8)

	# legs: pivot at hip, trousers + boots hang down (total 0.62 m)
	for side in [-1, 1]:
		var leg := _node(root, "Leg_L" if side < 0 else "Leg_R", Vector3(0.08 * side, 0.62, 0))
		_box(leg, "Trouser", Vector3(0.135, 0.5, 0.15), Vector3(0, -0.25, 0), trousers)
		_box(leg, "Boot", Vector3(0.15, 0.13, 0.23), Vector3(0, -0.555, -0.03), boots)
		_box(leg, "BootCuff", Vector3(0.155, 0.04, 0.16), Vector3(0, -0.47, 0), red_dark)

	# torso
	var body := _box(root, "Body", Vector3(0.3, 0.4, 0.18), Vector3(0, 0.82, 0), sweater)
	_box(body, "Stripe", Vector3(0.305, 0.05, 0.185), Vector3(0, -0.02, 0), stripe)
	_box(body, "Belt", Vector3(0.31, 0.04, 0.19), Vector3(0, -0.17, 0), red_dark)
	_box(body, "Buckle", Vector3(0.05, 0.045, 0.02), Vector3(0, -0.17, -0.1), gold)
	_cyl(body, "Emblem", 0.055, 0.055, 0.012, Vector3(0, 0.1, -0.094), gold, 10, Vector3(90, 0, 0))
	_box(body, "EmblemMark", Vector3(0.05, 0.05, 0.012), Vector3(0, 0.1, -0.102), red, Vector3(0, 0, 45))
	_box(body, "Collar", Vector3(0.2, 0.04, 0.14), Vector3(0, 0.215, 0), red)

	# head (pivot at the neck)
	var head := _node(root, "Head", Vector3(0, 1.03, 0))
	_sphere(head, "Skull", 0.12, Vector3(0, 0.13, 0), skin, 10, 6)
	_box(head, "Nose", Vector3(0.025, 0.03, 0.025), Vector3(0, 0.1, -0.118), skin)
	_box(head, "Mouth", Vector3(0.055, 0.012, 0.012), Vector3(0, 0.05, -0.092), dark)
	_box(head, "EarL", Vector3(0.02, 0.045, 0.035), Vector3(-0.12, 0.12, 0), skin)
	_box(head, "EarR", Vector3(0.02, 0.045, 0.035), Vector3(0.12, 0.12, 0), skin)
	# helmet-cap: dome, brim-less rim, crest and small side wings
	_sphere(head, "Helmet", 0.14, Vector3(0, 0.165, 0), helmet, 10, 5, 1.0, true)
	_cyl(head, "HelmetRim", 0.14, 0.14, 0.03, Vector3(0, 0.168, 0), red, 10)
	_box(head, "Crest", Vector3(0.03, 0.05, 0.22), Vector3(0, 0.3, 0), red)
	_box(head, "WingL", Vector3(0.03, 0.08, 0.1), Vector3(-0.14, 0.2, 0.0), gold, Vector3(0, 0, 20))
	_box(head, "WingR", Vector3(0.03, 0.08, 0.1), Vector3(0.14, 0.2, 0.0), gold, Vector3(0, 0, -20))
	# goggles
	_cyl(head, "GoggleBand", 0.127, 0.127, 0.032, Vector3(0, 0.13, 0), strap, 10)
	for side in [-1, 1]:
		var gx: float = 0.05 * side
		_cyl(head, "GoggleFrame", 0.044, 0.044, 0.03, Vector3(gx, 0.13, -0.115), strap, 8, Vector3(90, 0, 0))
		_cyl(head, "GoggleLens", 0.034, 0.034, 0.032, Vector3(gx, 0.13, -0.119), glass, 8, Vector3(90, 0, 0))

	# arms: pivot at the shoulder, hang along -Y
	for side in [-1, 1]:
		var arm := _node(root, "Arm_L" if side < 0 else "Arm_R", Vector3(0.19 * side, 0.99, 0))
		_box(arm, "Sleeve", Vector3(0.09, 0.22, 0.095), Vector3(0, -0.11, 0), sweater)
		_box(arm, "SleeveCuff", Vector3(0.095, 0.035, 0.1), Vector3(0, -0.215, 0), stripe)
		_box(arm, "Glove", Vector3(0.085, 0.08, 0.09), Vector3(0, -0.27, 0), red)

	# cape: pivot behind the neck, hangs along -Y on the +Z side, with a wavy tail
	var cape := _node(root, "Cape", Vector3(0, 1.01, 0.1))
	_box(cape, "CapeUpper", Vector3(0.3, 0.3, 0.02), Vector3(0, -0.15, 0.012), red)
	_box(cape, "CapeCollar", Vector3(0.22, 0.05, 0.03), Vector3(0, 0.0, -0.01), red_dark)
	_box(cape, "CapeMark", Vector3(0.09, 0.09, 0.01), Vector3(0, -0.2, 0.026), gold, Vector3(0, 0, 45))
	var tail := _node(cape, "CapeTail", Vector3(0, -0.3, 0.012))
	_box(tail, "CapeLower", Vector3(0.4, 0.36, 0.02), Vector3(0, -0.18, 0), red)
	_box(tail, "CapeHem", Vector3(0.4, 0.03, 0.024), Vector3(0, -0.35, 0), red_dark)
	return root


## Superman flying pose. Leans the whole hero forward by setting `hero.rotation.x` (pivot is the
## feet, so the caller positions/yaws the root only), arms stretched forward, legs trailing back,
## head looking ahead, cape streaming behind and fluttering with time `t` (seconds).
static func hero_pose_fly(hero: Node3D, t: float) -> void:
	var lean := -1.3
	hero.rotation.x = lean + 0.04 * sin(t * 2.3)
	var arm_l := hero.get_node_or_null("Arm_L") as Node3D
	var arm_r := hero.get_node_or_null("Arm_R") as Node3D
	var leg_l := hero.get_node_or_null("Leg_L") as Node3D
	var leg_r := hero.get_node_or_null("Leg_R") as Node3D
	var head := hero.get_node_or_null("Head") as Node3D
	var cape := hero.get_node_or_null("Cape") as Node3D
	# arm local angle + lean = PI/2 -> arms point straight ahead in the world
	if arm_l:
		arm_l.rotation = Vector3(PI / 2.0 - lean + 0.05 * sin(t * 3.1), 0, 0.1)
	if arm_r:
		arm_r.rotation = Vector3(PI / 2.0 - lean + 0.05 * sin(t * 3.1 + 1.0), 0, -0.1)
	if leg_l:
		leg_l.rotation = Vector3(0.06 * sin(t * 4.0), 0, 0.03)
	if leg_r:
		leg_r.rotation = Vector3(0.06 * sin(t * 4.0 + 1.5), 0, -0.03)
	if head:
		head.rotation = Vector3(-lean * 0.85, 0, 0)
	_flutter_cape(cape, t, 1.0)


## Blend from standing to a forward reach. Pivot the flight pose around the
## chest so that turning around never swings the torso into the camera.
static func hero_pose_carry(hero: Node3D, t: float, chest: Vector3, yaw: float, flying: float, grip: float) -> void:
	var lean := (-0.98 + 0.025 * sin(t * 5.0)) * flying
	hero.rotation = Vector3(lean, yaw, 0)
	hero.global_position = chest - hero.global_basis * hero.get_node("Body").position
	hero.get_node("Head").rotation.x = 0.12 - lean * 0.8
	hero.get_node("Leg_L").rotation.x = (0.15 + 0.08 * sin(t * 5.0)) * flying
	hero.get_node("Leg_R").rotation.x = (0.04 - 0.08 * sin(t * 5.0)) * flying
	# Reach forward for pickup, then sweep both hands down and back as the
	# torso turns. Only rotate the shoulder pivots; the gloves stay on the cuffs.
	var reach := lerpf(1.22, -0.72, flying)
	var swing := lerpf(PI * 0.5 * flying, reach, grip) - lean
	var spread := 0.12 + 0.24 * grip * flying
	hero.get_node("Arm_L").rotation = Vector3(swing, 0, -spread)
	hero.get_node("Arm_R").rotation = Vector3(swing, 0, spread)
	_flutter_cape(hero.get_node("Cape"), t, 0.4 + 0.6 * flying, flying * grip)


## A quick wave once the player is safely on the ground.
static func hero_wave(hero: Node3D, t: float) -> void:
	var raised := smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.78, 1.0, t))
	var arm := hero.get_node("Arm_R") as Node3D
	arm.rotation.z = 0.12 + raised * (2.42 + 0.42 * sin(TAU * 2.5 * t))
	# Sweep the elbow back as the hand crosses shoulder height, keeping
	# the glove in frame even in the square viewport.
	arm.rotation.y = -0.62 * sin(arm.rotation.z) * smoothstep(0.0, 0.3, raised)
	hero.get_node("Head").rotation.z = -0.12 * raised
	_flutter_cape(hero.get_node("Cape"), t, 0.4)


static func _flutter_cape(cape: Node3D, t: float, strength: float, carrying := 0.0) -> void:
	if cape == null:
		return
	# Let the pleats fall towards the boots so the player sees the broad face
	# of the cape. Hinge only around X to keep the seam together.
	var drape := lerpf(-0.09, 0.01, carrying)
	cape.rotation = Vector3(drape + strength * 0.045 * sin(t * 9.0), 0.03 * sin(t * 5.0), 0.04 * sin(t * 7.0 + 0.5))
	var tail := cape.get_node_or_null("CapeTail") as Node3D
	if tail:
		tail.rotation = Vector3(strength * (0.105 * sin(t * 12.0 + 1.0) + lerpf(-0.06, 0.1, carrying)), 0, 0)
