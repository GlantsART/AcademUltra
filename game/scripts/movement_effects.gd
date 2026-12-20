extends RefCounted
## Snow emitters for the player's hard fall and slide. Built once by player.gd, particles live in
## world space. Tiny blue-white crumbs plus soft dust sprites; both fade out near the camera.
## Geometry, materials and gradients are created once and shared by all emitters. No class_name.

static var _soft_tex: Texture2D
static var _crumb: Mesh
static var _dust: Mesh
static var _crumb_colors: Gradient
static var _dust_fade: Gradient


static func _soft() -> Texture2D:
	if _soft_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.0)])
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_soft_tex = t
	return _soft_tex


## Faceted 5-sided lump, about 2-3.5 cm after the particle scale range.
static func crumb_mesh() -> Mesh:
	if _crumb == null:
		var m := SphereMesh.new()
		m.radius = 0.014
		m.height = 0.028
		m.radial_segments = 5
		m.rings = 3
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 1.0
		mat.emission_enabled = true
		mat.emission = Color(0.34, 0.48, 0.70)
		mat.emission_energy_multiplier = 0.5
		mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		mat.distance_fade_min_distance = 0.35
		mat.distance_fade_max_distance = 0.9
		m.material = mat
		_crumb = m
		_crumb_colors = Gradient.new()
		_crumb_colors.offsets = PackedFloat32Array([0.0, 1.0])
		_crumb_colors.colors = PackedColorArray([Color(0.58, 0.72, 0.92), Color(0.98, 0.99, 1.0)])
	return _crumb


## Soft billboard slightly brighter than the snow; invisible closer than 0.5 m to the camera.
## Size and alpha are set per emitter (scale_amount, color); the fade-out gradient is shared.
static func _dust_mesh() -> Mesh:
	if _dust == null:
		var q := QuadMesh.new()
		q.size = Vector2(0.5, 0.5)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = _soft()
		mat.albedo_color = Color(1.15, 1.18, 1.25)
		mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		mat.distance_fade_min_distance = 0.5
		mat.distance_fade_max_distance = 1.6
		q.material = mat
		_dust = q
		_dust_fade = Gradient.new()
		_dust_fade.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
		_dust_fade.colors = PackedColorArray([Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.0)])
	return _dust


static func _base(node_name: String, amount: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = node_name
	p.amount = amount
	p.lifetime = life
	p.lifetime_randomness = 0.35
	p.local_coords = false
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


static func _crumbs(p: CPUParticles3D) -> void:
	p.mesh = crumb_mesh()
	p.color_initial_ramp = _crumb_colors
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.25
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	p.gravity = Vector3(0, -10, 0)


static func _dust_puffs(p: CPUParticles3D, alpha: float, scale_min: float, scale_max: float) -> void:
	p.mesh = _dust_mesh()
	p.color = Color(1, 1, 1, alpha)
	p.color_ramp = _dust_fade
	p.scale_amount_min = scale_min
	p.scale_amount_max = scale_max


## Burst from a patch of ground ahead of the feet; flies outward and low, never at the camera.
static func slam_chunks() -> CPUParticles3D:
	var p := _base("SlamChunks", 90, 0.9)
	_crumbs(p)
	p.one_shot = true
	p.explosiveness = 0.95
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.9, 0.02, 0.9)
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.2
	p.radial_accel_min = 3.0
	p.radial_accel_max = 8.0
	p.damping_min = 0.4
	p.damping_max = 1.4
	return p


static func slam_powder() -> CPUParticles3D:
	var p := _base("SlamPowder", 36, 1.0)
	_dust_puffs(p, 0.42, 0.6, 1.3)
	p.one_shot = true
	p.explosiveness = 0.9
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.9, 0.02, 0.9)
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 2.4
	p.radial_accel_min = 2.0
	p.radial_accel_max = 5.0
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.gravity = Vector3(0, -0.6, 0)
	return p


## side: -1.0 left, 1.0 right. Short life and a forward lean keep the jets dense at 15 m/s.
static func slide_chunks(side: float) -> CPUParticles3D:
	var p := _base("SlideChunksL" if side < 0.0 else "SlideChunksR", 70, 0.5)
	_crumbs(p)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.2, 0.02, 0.45)  # short zone close to the player
	p.direction = Vector3(side * 0.55, 1.0, -0.6).normalized()
	p.spread = 25.0
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 4.0
	return p


## The left emitter keeps the name "SlidePowder", the right one is "SlidePowderR".
static func slide_powder(side: float) -> CPUParticles3D:
	var p := _base("SlidePowder" if side < 0.0 else "SlidePowderR", 50, 0.5)
	_dust_puffs(p, 0.6, 0.57, 1.24)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.25, 0.02, 0.45)
	p.direction = Vector3(side * 0.5, 1.0, -0.3).normalized()
	p.spread = 40.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.3
	p.gravity = Vector3(0, -1.5, 0)
	p.damping_min = 0.5
	p.damping_max = 1.5
	return p
