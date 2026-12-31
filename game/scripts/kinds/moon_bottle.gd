extends Node3D

const FX := preload("res://scripts/rescue_fx.gd")
const BELLY := Vector3(0, -0.229, -0.014)
const WICK := Vector3(0.105, 0.136, -0.040)
const CHAIN_TIME := 0.15
const FALL_TIME := 0.8         # s a dead body takes to lie down (Granny._process_dead)
const DROP_MIN := 0.5          # s before a bottle torn out of her hand may go off: time to step back
const DROP_MAX := 1.5          # it lies on something that is no ground
const FALL_LIMIT := 10.0
const PLAYER_RADIUS := 3.2
const GRANNY_RADIUS := 4.5
const SOLID := Game.LAYER_WORLD | Game.LAYER_VEHICLE
const GLASS_SHADER := """
shader_type spatial;
uniform vec4 tint : source_color = vec4(1.0);
uniform bool vertex_tint = false;
instance uniform float glow = 0.65;

void fragment() {
	vec3 color = vertex_tint ? pow(COLOR.rgb, vec3(2.2)) : tint.rgb;
	float green = smoothstep(0.13, 0.42, color.g - max(color.r, color.b));
	ALBEDO = color;
	ROUGHNESS = 0.32;
	EMISSION = color * green * glow;
}
"""

static var _glass_shader: Shader
static var _glass: Dictionary = {}
static var _flame_mesh: SphereMesh
static var _sparks_scene: PackedScene
static var _smoke_scene: PackedScene
static var _blast_scene: PackedScene

static var self_lit := false   # a blast of her own fuse is running: not his kills from a height (cheese_watch.gd)

var by_shot := false
var source: Granny
var mesh: MeshInstance3D
var spent := false
var _debris: RigidBody3D
var _timer: SceneTreeTimer
var _flame: MeshInstance3D
var _sparks: CPUParticles3D
var _smoke: CPUParticles3D
var _hiss: AudioStreamPlayer3D
var _fuse_duration := 0.0
var _chain := false
var _falling := false          # she is dead: it goes off on the ground
var _fall_t := 0.0


func _ready() -> void:
	mesh = get_parent() as MeshInstance3D
	position = WICK
	for i in mesh.mesh.get_surface_count():
		var material := mesh.mesh.surface_get_material(i) as StandardMaterial3D
		if not material:
			continue
		var batched := material.vertex_color_use_as_albedo
		if batched or material.resource_name in ["GreenGlassBase", "MoonshineGlass"]:
			mesh.set_surface_override_material(i, _glass_material(material.albedo_color, batched))
	set_physics_process(false)


static func _glass_material(tint: Color, batched: bool) -> ShaderMaterial:
	var key: Variant = "vertices" if batched else tint
	if not _glass.has(key):
		if not _glass_shader:
			_glass_shader = Shader.new()
			_glass_shader.code = GLASS_SHADER
		var material := ShaderMaterial.new()
		material.shader = _glass_shader
		material.set_shader_parameter("tint", tint)
		material.set_shader_parameter("vertex_tint", batched)
		_glass[key] = material
	return _glass[key]


func burning() -> bool:
	return _timer != null


func ignite(seconds: float) -> void:
	_stop_timer()
	_timer = get_tree().create_timer(seconds, false, true)
	_timer.timeout.connect(explode)
	_fuse_duration = seconds
	if not _flame:
		_fuse_fx()
	_flame.show()
	_sparks.emitting = true
	_smoke.emitting = true
	if not _hiss.playing and _hiss.stream:
		_hiss.play()
	set_physics_process(true)


func chain() -> void:
	if not _chain:
		_chain = true
		ignite(CHAIN_TIME)


## She died with it. held: still in her hand, it falls with her body.
func fall(held: bool) -> void:
	_falling = true
	if not _chain:
		by_shot = true   # his kill, not her fuse
	if not burning():
		ignite(FALL_LIMIT)
	if not held:
		drop()


func _landed() -> bool:
	if not _debris:
		return not is_instance_valid(source) or source.state == Granny.S.DEAD
	if _fall_t < DROP_MIN:
		return false
	var at := mesh.to_global(BELLY)
	return _fall_t > DROP_MAX or not clear_ray(get_world_3d().direct_space_state, at, at + Vector3.DOWN * 0.3)


func extinguish() -> void:
	_stop_timer()
	set_physics_process(false)
	mesh.set_instance_shader_parameter(&"glow", 0.65)
	if _flame:
		_flame.hide()
		_sparks.emitting = false
		_smoke.emitting = false
		_hiss.stop()


func _stop_timer() -> void:
	if _timer:
		_timer.timeout.disconnect(explode)
		_timer = null


func _fuse_fx() -> void:
	if not _flame_mesh:
		_flame_mesh = SphereMesh.new()
		_flame_mesh.radius = 0.027
		_flame_mesh.height = 0.125
		_flame_mesh.radial_segments = 7
		_flame_mesh.rings = 3
		var hot := StandardMaterial3D.new()
		hot.albedo_color = Color("ffab30")
		hot.emission_enabled = true
		hot.emission = Color("ff731c")
		hot.emission_energy_multiplier = 4.4
		_flame_mesh.material = hot
	_flame = MeshInstance3D.new()
	_flame.mesh = _flame_mesh
	_flame.position.y = 0.055
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Models.mark_moving(_flame)
	add_child(_flame)
	if not _sparks_scene:
		_sparks = FX.plume(self, Color("ff901d"), 0.014, 1.9, 0.26, 14, true)
		_smoke = FX.plume(self, Color(0.22, 0.24, 0.22, 0.45), 0.045, 0.48, 0.48, 10)
		_sparks_scene = _pack_plume(_sparks)
		_smoke_scene = _pack_plume(_smoke)
	else:
		_sparks = _sparks_scene.instantiate()
		_smoke = _smoke_scene.instantiate()
		add_child(_sparks)
		add_child(_smoke)
	_hiss = AudioStreamPlayer3D.new()
	_hiss.bus = "Effects"
	_hiss.stream = Audio.get_stream("fuse_loop", true)
	_hiss.unit_size = 5.0
	_hiss.max_distance = 24.0
	add_child(_hiss)


static func _pack_plume(particles: CPUParticles3D) -> PackedScene:
	Models.mark_moving(particles)
	var scene := PackedScene.new()
	scene.pack(particles)
	return scene


func _physics_process(delta: float) -> void:
	var progress := clampf(1.0 - _timer.time_left / _fuse_duration, 0.0, 1.0)
	if _falling:
		_fall_t += delta
		if _landed():
			explode()
			return
		progress = maxf(progress, minf(_fall_t / FALL_TIME, 1.0))
	var pulse := 0.5 + 0.5 * cos(TAU * (1.7 * progress + 4.6 * progress * progress))
	mesh.set_instance_shader_parameter(&"glow", 0.65 + pulse * lerpf(1.7, 5.5, progress))
	_flame.scale.y = lerpf(0.7, 1.25, pulse)


func drop() -> void:
	mesh.global_position += _center() - mesh.to_global(BELLY)
	_debris = Effects.make_debris(mesh, source.velocity * 0.15)
	if not burning():
		queue_free()


func _center() -> Vector3:
	var at := mesh.to_global(BELLY)
	if _debris or not is_instance_valid(source):
		return at
	# An animated bottle can protrude into cover without a physics body.
	var inside := source.global_position + Vector3.UP * 0.9
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(inside, at, SOLID))
	return at if hit.is_empty() else hit.position + (inside - at).normalized() * 0.04


static func player_center(player: Player) -> Vector3:
	return player.global_position + Vector3.UP * (0.65 if player._crouched else 1.05)


static func clear_ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, SOLID)
	ray.hit_from_inside = true
	return space.intersect_ray(ray).is_empty()


func explode() -> void:
	if spent or not is_inside_tree() or not is_instance_valid(Effects.root) \
			or Effects.root.is_queued_for_deletion() or not Effects.root.is_ancestor_of(self):
		return
	spent = true
	self_lit = not by_shot
	extinguish()
	var at := _center()
	var space := get_world_3d().direct_space_state
	var director := Game.director as Director
	if is_instance_valid(source):
		var target := source.target
		if is_instance_valid(target):
			target.add_trauma(clampf(0.6 - at.distance_to(target.global_position) * 0.018, 0.0, 0.55))
			var point := player_center(target)
			if not target.is_invulnerable() and at.distance_squared_to(point) <= PLAYER_RADIUS * PLAYER_RADIUS \
					and clear_ray(space, at, point):
				# Death untracked the owner, but the dropped bottle still counts as her attack.
				var crowd := source.crowd
				source.crowd = director
				source._catch_player()
				source.crowd = crowd
		if source.is_alive():
			if not _debris:
				source.shatter(Vector3.UP, at)
		elif at.distance_to(source.global_position) < GRANNY_RADIUS:
			_tear_apart()
	if director:
		for other: Granny in director.nearby_grannies(at, GRANNY_RADIUS + 2.0):
			var torso := other.parts["Torso"] as Node3D
			var point := torso.to_global(other.boxes["Torso"].get_center())
			if at.distance_squared_to(point) > GRANNY_RADIUS * GRANNY_RADIUS or not clear_ray(space, at, point):
				continue
			var area: Area3D = other.hitboxes.get("Weapon")
			if area:
				var bottle := area.get_parent().get_node_or_null("MoonBottle")
				if bottle:
					bottle.by_shot = by_shot
					bottle.chain()
			other.shatter(at.direction_to(point), point)
	self_lit = false
	_blast_fx(at)
	if _debris:
		_debris.queue_free()
	else:
		mesh.hide()
		mesh.queue_free()


## Her body on the ground: the torso last, so that its debris does not carry the rest.
func _tear_apart() -> void:
	if source.parts.is_empty():
		return
	Effects.blood_burst(source.global_position + Vector3.UP * 0.4, Vector3.UP, 60, true)
	for part in ["Head", "Arm_L", "Arm_R", "Leg_L", "Leg_R", "Torso"]:
		source._detach(part, Vector3(randf_range(-4.0, 4.0), randf_range(4.0, 8.0), randf_range(-4.0, 4.0)))


static func _blast_fx(at: Vector3) -> void:
	var burst := Node3D.new()
	burst.name = "MoonBlast"
	Effects.root.add_child(burst, true)
	burst.global_position = at
	Audio.play_at("moon_blast", at)
	_fire(burst).emitting = true
	Effects.sparks(at, Vector3.UP)
	var light := OmniLight3D.new()
	light.light_color = Color("ffa53f")
	light.light_energy = 45.0
	light.omni_range = 9.0
	burst.add_child(light)
	var fade := burst.create_tween()
	fade.tween_property(light, "light_energy", 0.0, 0.36)
	fade.tween_interval(0.5)
	fade.tween_callback(burst.queue_free)


static func _fire(burst: Node3D) -> CPUParticles3D:
	var fire: CPUParticles3D
	if not _blast_scene:
		fire = FX.plume(burst, Color("ff6414"), 0.63, 8.0, 0.64, 55, true)
		fire.spread = 110
		fire.explosiveness = 0.95
		fire.one_shot = true
		fire.scale_amount_curve = Curve.new()
		fire.scale_amount_curve.add_point(Vector2(0.0, 0.36))
		fire.scale_amount_curve.add_point(Vector2(0.36, 1.0))
		fire.scale_amount_curve.add_point(Vector2(1.0, 0.55))
		fire.color_ramp.colors = PackedColorArray([Color("fff1afc0"), Color("ff6414a0"), Color("58292700")])
		_blast_scene = _pack_plume(fire)
	else:
		fire = _blast_scene.instantiate()
		burst.add_child(fire)
	return fire


## Her bottle, the fuse and the blast, drawn once while the level loads: the first one in a fight would stop a frame.
static func warm(root: Node3D) -> void:
	var model := Models.instance("granny_5")
	root.add_child(model)
	var bottle := new()
	Models.find(model, "Weapon").add_child(bottle)
	bottle._fuse_fx()
	bottle._sparks.emitting = true
	bottle._smoke.emitting = true
	_fire(root).emitting = true
