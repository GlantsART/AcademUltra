extends MeshInstance3D
## Child of Player (yaw only). Trace and draw the same parabola after movement, before Weapons.

const ZIP_TIME := 0.35
const SEGMENTS := 24
const GRAVITY := 9.8
const MAX_REACH := 2.0
const MAX_DROP := 3.0
const SOLID := Game.LAYER_WORLD | Game.LAYER_VEHICLE
const MASK := SOLID | Game.LAYER_HITBOX

var weapons: Weapons
var _held := 0.0
var _ribbon := ImmediateMesh.new()
var _splash := CPUParticles3D.new()
var _loop := AudioStreamPlayer.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _last_splat := Vector3.INF
var _splat_cd := 0.0
var _start := Vector3.ZERO  # local endpoints of the current trace, including misses
var _tip := Vector3.ZERO


func _ready() -> void:
	visible = false
	_loop.name = "PissLoop"
	_loop.stream = Audio.get_stream("piss_stream_loop", true)
	_loop.volume_db = -6.0
	add_child(_loop)
	_ray.collision_mask = MASK
	_ray.collide_with_areas = true
	_ray.hit_from_inside = true
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.82, 0.06, 0.72)
	mesh = _ribbon
	var liquid := mat.duplicate() as StandardMaterial3D
	liquid.vertex_color_use_as_albedo = true
	liquid.albedo_color = Color.WHITE
	liquid.albedo_texture = _cross_section()
	material_override = liquid
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var drop := BoxMesh.new()
	drop.size = Vector3.ONE * 0.018
	drop.material = mat
	_splash.mesh = drop
	_splash.emitting = false
	_splash.local_coords = false
	_splash.amount = 16
	_splash.lifetime = 0.28
	_splash.spread = 52.0
	_splash.initial_velocity_min = 0.65
	_splash.initial_velocity_max = 1.8
	_splash.gravity = Vector3.DOWN * 10.0
	_splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_splash)


## Translucent edges and an off-centre highlight across the ribbon.
func _cross_section() -> Texture2D:
	var img := Image.create(48, 1, false, Image.FORMAT_RGBA8)
	for i in 48:
		var u := i / 47.0
		var glint := 1.0 - smoothstep(0.02, 0.15, absf(u - 0.32))
		var alpha := 0.86 * smoothstep(0.0, 0.21, minf(u, 1.0 - u))
		img.set_pixel(i, 0, Color(1.0, 0.83 + 0.17 * glint, 0.02 + 0.65 * glint, alpha))
	return ImageTexture.create_from_image(img)


func _notification(what: int) -> void:
	if _held <= 0.0:
		return
	if what == NOTIFICATION_PAUSED:
		visible = false  # hides the child splash too
		weapons.visible = true
	elif what == NOTIFICATION_UNPAUSED:
		if Game.is_playing() and Input.is_action_pressed("piss"):
			weapons.visible = false
			visible = _held >= ZIP_TIME
		else:
			stop()


func advance(delta: float, eye_height: float, camera: Camera3D) -> void:
	if _held == 0.0:
		weapons.set_holstered(true)
		Audio.play("zipper_down")
	_held += delta
	if _held < ZIP_TIME:
		return
	if not visible:
		if _loop.stream:
			_loop.play()
		visible = true
	_splat_cd -= delta
	var space := get_world_3d().direct_space_state
	var view := camera.get_camera_transform()
	var eye := to_local(view.origin)
	var aim := -view.basis.z
	# Keep the base near the body as the player looks down.
	_start = Vector3(0.12, eye_height * 0.60, -0.30 + clampf(-aim.y * 0.26, 0.0, 0.17))
	# A steep shot at the feet can be longer than two metres along the view ray.
	_ray.from = view.origin
	_ray.to = _ray.from + aim * 3.8
	var sight := space.intersect_ray(_ray)
	var offset := Vector3.ZERO
	var time := 0.0
	var free_weight := 1.0
	if sight:
		# Aim just inside the surface for reliable endpoint intersections, then clip to the
		# horizontal cylinder around the nozzle. There is no extra flight beyond that limit.
		offset = to_local(sight.position - sight.normal * 0.002) - _start
		var distance := Vector2(offset.x, offset.z).length()
		if distance > MAX_REACH:
			offset.x *= MAX_REACH / distance
			offset.z *= MAX_REACH / distance
		offset.y = clampf(offset.y, -MAX_DROP, MAX_DROP)
		time = maxf(0.15, maxf(minf(distance, MAX_REACH) / 3.6, absf(offset.y) / 4.0))
		# Ease from the clamped target into the free arc as the sight moves further away.
		free_weight = smoothstep(MAX_REACH, MAX_REACH + 1.0, distance)
	if free_weight > 0.0:
		# Probe the actual terrain; let the jet fall MAX_DROP if there is no floor.
		var reach := 1.8 + clampf(aim.y * 0.4, -0.26, 0.2)
		var up := 2.8 + aim.y * 3.0
		var end := Vector3(0, _start.y - MAX_DROP, -reach)
		_ray.collision_mask = SOLID
		_ray.from = to_global(Vector3(0, _start.y, -reach))
		_ray.to = to_global(end)
		var floor_hit := space.intersect_ray(_ray)
		_ray.collision_mask = MASK
		if floor_hit:
			end.y = maxf(end.y, to_local(floor_hit.position).y - 0.04)
		var flight := (up + sqrt(up * up + 2.0 * GRAVITY * (_start.y - end.y))) / GRAVITY
		offset = offset.lerp(end - _start, free_weight)
		time = lerpf(time, flight, free_weight)
	_trace(space, eye, offset, time)


## Only actual intersections along the drawn arc cause splashes or blindness.
func _trace(space: PhysicsDirectSpaceState3D, eye: Vector3, offset: Vector3, duration: float) -> void:
	var velocity := offset / duration + Vector3.UP * (0.5 * GRAVITY * duration)
	_ray.from = to_global(_start)
	_ribbon.clear_surfaces()
	_ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	_edge(_start, eye, velocity, 0.0)
	var hit := {}
	for i in range(1, SEGMENTS + 1):
		var fraction := float(i) / SEGMENTS
		var t := duration * fraction
		_tip = _start + offset * fraction + Vector3.UP * (0.5 * GRAVITY * t * (duration - t))
		_ray.to = to_global(_tip)
		hit = space.intersect_ray(_ray)
		if hit:
			_tip = to_local(hit.position)
		_edge(_tip, eye, velocity + Vector3.DOWN * (GRAVITY * t), fraction)
		if hit:
			break
		_ray.from = _ray.to
	_ribbon.surface_end()
	_splash.emitting = not hit.is_empty()
	if hit:
		_impact(hit.collider, hit.position, hit.normal)


func _edge(point: Vector3, eye: Vector3, tangent: Vector3, t: float) -> void:
	var side := tangent.cross(eye - point).normalized()
	var ripple := sin(t * 37.0 - _held * 26.0)
	var half_width := side * (lerpf(0.023, 0.011, t) + 0.003 * ripple)
	var alpha := (0.87 + 0.13 * ripple) * smoothstep(0.0, 0.07, t)
	_ribbon.surface_set_color(Color(1.0, 0.82 + 0.18 * ripple, 1.0, alpha))
	_ribbon.surface_set_uv(Vector2(0, 0.5))
	_ribbon.surface_add_vertex(point - half_width)
	_ribbon.surface_set_uv(Vector2(1, 0.5))
	_ribbon.surface_add_vertex(point + half_width)


func _impact(collider: Object, at: Vector3, normal: Vector3) -> void:
	_splash.global_transform = Transform3D(Basis.IDENTITY, at)
	_splash.direction = (normal + Vector3.UP * 0.5).normalized()
	if collider is Area3D and collider.has_meta("granny"):
		var granny: Granny = collider.get_meta("granny")
		if is_instance_valid(granny) and granny.above_chest(collider.get_meta("part"), at):
			granny.blind()
		return
	if _splat_cd > 0.0 or at.distance_squared_to(_last_splat) <= 0.04:
		return
	if collider is CollisionObject3D and collider.collision_layer & Game.LAYER_VEHICLE:
		# Drips land on the ground on the struck side, not on a decal left floating as the car moves.
		_ray.collision_mask = Game.LAYER_WORLD
		_ray.from = at + normal * 0.12
		_ray.to = _ray.from + Vector3.DOWN * MAX_DROP
		var floor_hit := get_world_3d().direct_space_state.intersect_ray(_ray)
		_ray.collision_mask = MASK
		if floor_hit:
			Effects.piss_splat(floor_hit.position)
	elif normal.y > 0.75:
		Effects.piss_splat(at)
	else:
		return
	_last_splat = at
	_splat_cd = 0.25


func stop() -> void:
	if _held == 0.0:
		return
	_held = 0.0
	_splash.emitting = false
	visible = false
	_loop.stop()
	Audio.play("zipper_up")
	weapons.set_holstered(false)
