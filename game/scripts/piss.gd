extends MeshInstance3D
signal soaked(granny: Granny, delta: float)
## Child of Player (yaw only). Trace and draw the same parabola after movement, before Weapons.

const ZIP_TIME := 0.35
const ZIP_DB := 4.0  # zipper recordings are quiet next to the stream
const GRAVITY := 9.8
const NOZZLE_RATIO := 0.60
# A level launch travels 3 m in the time it takes to fall from standing height.
const SPEED := 3.0 * sqrt(GRAVITY / (2.0 * Player.EYE_HEIGHT * NOZZLE_RATIO))
# Only a guard against endless flight over a void: the jet is traced until it hits something,
# or falls this far below the nozzle (about 4 s of flight, well below any rooftop).
const MAX_DROP := 50.0
# Rays per tick: at most MAX_RAYS coarse chords, REFINE finer ones in the chord that hit,
# plus one drip ray under a vehicle hit = 32.
const MAX_RAYS := 27
const REFINE := 4
const DRIP_REACH := 3.0
# A chord may leave the arc by NEAR_TOLERANCE at the nozzle, growing to FAR_TOLERANCE by TOLERANCE_RAMP seconds.
# The error is measured across the chord, so a steep fall (chord nearly along gravity) takes long chords.
const NEAR_TOLERANCE := 0.004
const FAR_TOLERANCE := 0.015
const TOLERANCE_RAMP := 0.6
const MAX_STEP := 0.35
const RIBBON_LENGTH := 6.0  # path length over which the ribbon thins out
const MAX_PUDDLES := 8  # recent puddles searched for one to keep growing
# A hit grows a puddle when it lands within PUDDLE_CORE of the decal's half-width (the blob without the
# droplets around it; 0.2 m for a fresh one) of its centre and PUDDLE_LEVEL of its height.
const PUDDLE_CORE := 0.59
const PUDDLE_LEVEL := 0.25
const MASK := Game.LAYER_WORLD | Game.LAYER_VEHICLE | Game.LAYER_HITBOX | Game.LAYER_WET

## A puddle this stream made: it widens only while the stream keeps hitting inside it.
class Puddle:
	var decal: Decal
	var serial: int
	var base: Vector3  # centre on the ground
	var age := 0.0  # seconds of being hit

	func _init(d: Decal, at: Vector3) -> void:
		decal = d
		serial = d.get_meta(Effects.PISS_META)
		base = at

	## False once the decal was freed or the pool gave it to another stain.
	func alive() -> bool:
		return is_instance_valid(decal) and decal.get_meta(Effects.PISS_META, 0) == serial


var weapons: Weapons
var _puddles: Array[Puddle] = []  # the last few, oldest first
var _dt := 0.0
var _held := 0.0
var _ribbon := ImmediateMesh.new()
var _splash := CPUParticles3D.new()
var _loop := AudioStreamPlayer.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _times := PackedFloat64Array()  # chord boundaries along the flight, seconds
var _rays := 0  # rays cast by the last tick (for tests)
var _splat_cd := 0.0
var _start := Vector3.ZERO  # local endpoints of the current trace, including misses
var _tip := Vector3.ZERO
var _prev := Vector3.ZERO  # last ribbon point and path length up to it
var _path := 0.0


func _ready() -> void:
	visible = false
	_loop.name = "PissLoop"
	_loop.stream = Audio.get_stream("piss_stream_loop", true)
	_loop.volume_db = -6.0
	_loop.bus = "Effects"  # the Effects slider; preferences.gd creates the buses before any level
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
		weapons.visible = not weapons.player.duel
	elif what == NOTIFICATION_UNPAUSED:
		if Game.is_playing() and Input.is_action_pressed("piss"):
			weapons.visible = false
			visible = _held >= ZIP_TIME
		else:
			stop()


func advance(delta: float, eye_height: float, camera: Camera3D) -> void:
	if _held == 0.0:
		weapons.set_holstered(true)
		Audio.play("zipper_down", ZIP_DB)
	_held += delta
	if _held < ZIP_TIME:
		return
	if not visible:
		if _loop.stream:
			_loop.play()
		visible = true
	_splat_cd -= delta
	_dt = delta
	# World view direction in the player's yaw-only frame. Nothing in the scene steers the jet.
	var aim := -camera.get_camera_transform().basis.z * global_basis
	# Keep the base near the body as the player looks down.
	_start = Vector3(0.10, eye_height * NOZZLE_RATIO, -0.30 + clampf(-aim.y * 0.26, 0.0, 0.17))
	var velocity := aim * SPEED
	# The jet flies until it hits something; MAX_DROP only bounds a flight over a void.
	var duration := (velocity.y + sqrt(velocity.y * velocity.y + 2.0 * GRAVITY * MAX_DROP)) / GRAVITY
	var eye := to_local(get_viewport().get_camera_3d().get_camera_transform().origin)
	_trace(get_world_3d().direct_space_state, eye, velocity, duration)


## Chord boundaries (seconds). Each chord stays within the tolerance of the parabola, the apex is a
## boundary, and the total never exceeds MAX_RAYS chords: if it would, the tolerance is loosened.
func _plan(velocity: Vector3, duration: float) -> void:
	var horizontal := Vector2(velocity.x, velocity.z).length()
	var apex := velocity.y / GRAVITY
	var loosen := 1.0
	while true:
		_times.clear()
		_times.append(0.0)
		var t := 0.0
		while t < duration - 1.0e-4 and _times.size() <= MAX_RAYS:
			var tolerance := loosen * lerpf(NEAR_TOLERANCE, FAR_TOLERANCE, minf(t / TOLERANCE_RAMP, 1.0))
			var step := MAX_STEP
			for k in 60:
				# Vertical sagitta g*h^2/8, seen across the chord: times cos of its tilt, horizontal / speed.
				var vy := velocity.y - GRAVITY * (t + 0.5 * step)
				var speed := sqrt(horizontal * horizontal + vy * vy)
				if speed < 1.0e-4 or 0.125 * GRAVITY * step * step * horizontal / speed <= tolerance:
					break
				step *= 0.9
			if apex > t + 1.0e-3 and apex < t + step - 1.0e-3:
				step = apex - t
			t = minf(t + step, duration)
			_times.append(t)
		if t >= duration - 1.0e-4 and _times.size() <= MAX_RAYS + 1:
			return
		loosen *= 1.3


func _arc(velocity: Vector3, t: float) -> Vector3:
	return _start + velocity * t + Vector3.DOWN * (0.5 * GRAVITY * t * t)


func _probe(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = to_global(from)
	_ray.to = to_global(to)
	_rays += 1
	return space.intersect_ray(_ray)


## Only actual intersections along the drawn arc cause splashes or blindness.
func _trace(space: PhysicsDirectSpaceState3D, eye: Vector3, velocity: Vector3, duration: float) -> void:
	_plan(velocity, duration)
	_rays = 0
	_prev = _start
	_path = 0.0
	_ribbon.clear_surfaces()
	_ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	_edge(_start, eye, velocity)
	var hit := {}
	var from := _start
	_tip = _start
	for i in range(1, _times.size()):
		var t := _times[i]
		_tip = _arc(velocity, t)
		hit = _probe(space, from, _tip)
		if hit:
			# The chord lies under the arc: locate the hit on the arc itself with finer chords.
			# If none of them touches (a grazing pass), keep the coarse hit.
			var t0 := _times[i - 1]
			for k in range(1, REFINE + 1):
				var a_t := lerpf(t0, t, float(k - 1) / REFINE)
				var b_t := lerpf(t0, t, float(k) / REFINE)
				var fine := _probe(space, _arc(velocity, a_t), _arc(velocity, b_t))
				if fine:
					hit = fine
					break
				if k < REFINE:
					_edge(_arc(velocity, b_t), eye, velocity + Vector3.DOWN * (GRAVITY * b_t))
			_tip = to_local(hit.position)
		_edge(_tip, eye, velocity + Vector3.DOWN * (GRAVITY * t))
		if hit:
			break
		from = _tip
	_ribbon.surface_end()
	_splash.emitting = not hit.is_empty()
	if hit:
		_impact(hit.collider, hit.position, hit.normal)


## Width, fade and ripple follow the path length from the nozzle.
func _edge(point: Vector3, eye: Vector3, tangent: Vector3) -> void:
	_path += _prev.distance_to(point)
	_prev = point
	var t := minf(_path / RIBBON_LENGTH, 1.0)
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
		if is_instance_valid(granny) and granny.state == Granny.S.DEAD:
			soaked.emit(granny, _dt)
			return
		if not weapons.player.duel and is_instance_valid(granny) and granny.kind:
			granny.kind.wet()
		if not weapons.player.duel and is_instance_valid(granny) and granny.above_chest(collider.get_meta("part"), at):
			granny.blind()
		return
	if collider.has_meta("soak"):   # Ildar, the car with Sonya: no puddle on them
		Achievements.soaked(collider.get_meta("soak"), _dt)
		return
	var ground := at
	if collider is CollisionObject3D and collider.collision_layer & Game.LAYER_VEHICLE:
		# Drips land on the ground on the struck side, not on a decal left floating as the car moves.
		_ray.collision_mask = Game.LAYER_WORLD
		_ray.from = at + normal * 0.12
		_ray.to = _ray.from + Vector3.DOWN * DRIP_REACH
		_rays += 1
		var floor_hit := get_world_3d().direct_space_state.intersect_ray(_ray)
		_ray.collision_mask = MASK
		if not floor_hit:
			return
		ground = floor_hit.position
	elif normal.y <= 0.75:
		return
	var puddle := _puddle_at(ground)
	if puddle:
		puddle.age += _dt
		if not Effects.grow_piss(puddle.decal, puddle.serial, puddle.age):
			_puddles.erase(puddle)
		return
	if _splat_cd > 0.0:
		return
	var decal := Effects.piss_splat(ground)
	if decal:
		_puddles.append(Puddle.new(decal, ground))
		if _puddles.size() > MAX_PUDDLES:
			_puddles.pop_front()
	_splat_cd = 0.25


## The recent puddle that this point of the floor lies in (nearest centre first), if it is still ours.
func _puddle_at(ground: Vector3) -> Puddle:
	var best: Puddle = null
	var best_d2 := INF
	for i in range(_puddles.size() - 1, -1, -1):
		var p := _puddles[i]
		if not p.alive():
			_puddles.remove_at(i)
			continue
		var offset := ground - p.base
		var radius := p.decal.size.x * 0.5 * PUDDLE_CORE
		var flat := offset.x * offset.x + offset.z * offset.z
		if flat <= radius * radius and absf(offset.y) <= PUDDLE_LEVEL and flat < best_d2:
			best = p
			best_d2 = flat
	return best


func stop() -> void:
	if _held == 0.0:
		return
	_held = 0.0
	_splash.emitting = false
	visible = false
	_loop.stop()
	Audio.play("zipper_up", ZIP_DB)
	weapons.set_holstered(false)
