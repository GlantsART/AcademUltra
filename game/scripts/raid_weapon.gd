extends Node3D
## A single slot. Supplies belong to the items and survive every exchange.
const Art := preload("res://scripts/raid_models.gd")
const FX := preload("res://scripts/rescue_fx.gd")
const SOLID := Game.LAYER_WORLD | Game.LAYER_VEHICLE
const DEFS := [
	{"title":"Огнемёт", "capacity":12.0, "offset":Vector3(0.22,-0.21,-0.48),
	 "hint":"Зажми {fire} и веди огнём по толпе вблизи."},
	{"title":"Гранатомёт", "capacity":4.0, "offset":Vector3(0.21,-0.22,-0.51),
	 "hint":"{fire} — выстрел. Целься под ноги группе."},
	{"title":"Лазеры из глаз", "pickup":"Лазерные очки", "capacity":4.0, "offset":Vector3.ZERO,
	 "hint":"Зажми {fire} и проведи лучами сквозь строй."},
]
const REACH := 13.0
const FLAME_DPS := 515.0
const RADIUS := 6.5
var held := -1
var supply: Array[float] = []
var _gun: MeshInstance3D
var _plume: CPUParticles3D
var _light := OmniLight3D.new()
var _beams: Array[MeshInstance3D] = []
var _loop := AudioStreamPlayer.new()
var _active := false
var _beam_shape := CapsuleShape3D.new()


func _ready() -> void:
	for spec in DEFS:
		supply.append(spec.capacity)
	add_child(_light)
	_light.light_energy = 0
	_light.omni_range = 6.5
	_light.light_color = Color("ff8427")
	_loop.bus = "Effects"
	add_child(_loop)
	_plume = FX.plume(self, Color("ff5309"), 0.23, 34, 0.37, 170, true)
	_plume.direction = Vector3.FORWARD
	_plume.spread = 12
	_plume.gravity = Vector3.UP * 9
	_plume.scale_amount_min = 0.48
	_plume.scale_amount_max = 1.7
	_plume.scale_amount_curve = Curve.new()
	_plume.scale_amount_curve.add_point(Vector2(0, 0.13))
	_plume.scale_amount_curve.add_point(Vector2(0.34, 0.86))
	_plume.scale_amount_curve.add_point(Vector2(1, 1))
	_plume.color_ramp.colors = PackedColorArray([Color("fffed4d0"), Color("ffae29b5"), Color("f74204b0"), Color("5d283000")])
	_plume.color_ramp.offsets = PackedFloat32Array([0, 0.17, 0.49, 1])
	for i in 4:
		var beam := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		var core := i % 2 == 0
		mesh.top_radius = 0.014 if core else 0.046
		mesh.bottom_radius = 0.0015 if core else 0.005
		mesh.height = 1.0
		mesh.radial_segments = 8
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("ffebe5") if core else Color(1,0,0,0.65)
		mat.emission_enabled = true
		mat.emission = Color("ff0800")
		mat.emission_energy_multiplier = 5.0
		if not core:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mesh.material = mat
		beam.mesh = mesh
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.hide()
		add_child(beam)
		_beams.append(beam)
	Game.player.died.connect(func(_cause): stop())


func equip(item: int) -> void:
	stop()
	held = item
	if _gun:
		_gun.queue_free()
		_gun = null
	if held != Art.EYES:
		_gun = Art.make(item, true)
		add_child(_gun)
	if held != Art.DRUM:
		_loop.stream = _sound(held == Art.EYES)
	position = DEFS[held].offset


static func amount(item: int, n: float) -> String:
	if item == Art.DRUM:
		return "%d / %d" % [n, DEFS[item].capacity]
	return "%.1f с" % (ceilf(n * 10 - 0.00001) / 10.0)


func readout() -> String:
	return amount(held, remaining())


func remaining() -> float:
	return supply[held]


func fill() -> void:
	for i in DEFS.size():
		supply[i] = DEFS[i].capacity


func _spend(n: float) -> void:
	if not Game.cheat(&"endless_ammo"):
		supply[held] -= n


func stop() -> void:
	if not _active:
		return
	_active = false
	_loop.stop()
	_plume.emitting = false
	_light.light_energy = 0
	for beam in _beams:
		beam.hide()
	Game.hud.laser_tint.hide()


func trigger(dt: float, ready_to_fire: bool) -> bool:
	var click := Input.is_action_just_pressed("fire")
	if not ready_to_fire or remaining() <= 0 or not (click or Input.is_action_pressed("fire")):
		stop()
		if ready_to_fire and click and remaining() <= 0:
			Audio.play("dry_fire", -4)
		return false
	var player := Game.player as Player
	var cam := player.camera
	var origin := cam.global_position
	var aim := -cam.global_basis.z
	if held == Art.DRUM:
		if not click:
			return false
		_spend(1)
		var weapons := player.weapons
		weapons._cooldown = 0.78
		weapons._kick = 0.085
		player.add_recoil(0.077)
		player.add_trauma(0.21)
		Audio.play("rocket_launch", -4)
		var grenade := Grenade.new()
		Game.main.add_child(grenade)
		grenade.launch(origin, aim, to_global(Vector3(0,0,-0.54)))
		return true
	if not _active:
		_active = true
		_loop.play()
		_plume.emitting = held == Art.FIRE
		Game.hud.laser_tint.visible = held == Art.EYES
	var duration := minf(dt, remaining())
	_spend(duration)
	if remaining() < 0.000001:
		supply[held] = 0
	if held == Art.FIRE:
		_flame(origin, aim, duration)
	else:
		_laser(origin, aim, cam.global_basis.x)
	return true


func _flame(origin: Vector3, aim: Vector3, dt: float) -> void:
	var space := get_world_3d().direct_space_state
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + aim * REACH, SOLID))
	var end: Vector3 = wall.get("position", origin + aim * REACH)
	var muzzle := to_global(Vector3(0,0,-0.55))
	_plume.global_position = muzzle
	_plume.global_basis = Basis(Quaternion(Vector3.FORWARD, muzzle.direction_to(end)))
	_plume.initial_velocity_max = maxf(1, (origin.distance_to(end) - 0.75) / _plume.lifetime)
	_plume.initial_velocity_min = _plume.initial_velocity_max * 0.63
	_light.global_position = muzzle + aim
	_light.light_energy = randf_range(3.2, 5.2)
	for g: Granny in Game.director.nearby_grannies(origin, REACH + 1):
		var at := (g.parts.Torso as Node3D).to_global(g.boxes.Torso.get_center())
		var delta := at - origin
		var depth := aim.dot(delta)
		if depth < 0 or depth > REACH or delta.cross(aim).length() > 0.94 + depth * 0.31:
			continue
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, at, SOLID)).is_empty():
			continue
		g.torso_hp -= dt * FLAME_DPS
		g._flinch = maxf(g._flinch, 0.18)
		Game.hud.hit_marker()
		if g.torso_hp <= 0:
			var burn := FX.plume(g, Color("ff5912"), 0.34, 2.5, 0.65, 32, true)
			burn.position.y = 0.55
			burn.one_shot = true
			burn.emitting = true
			g._die(aim, false)


func _laser(origin: Vector3, aim: Vector3, right: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var far := origin + aim * 135.0
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, far, SOLID))
	var end: Vector3 = hit.get("position", far)
	for i in _beams.size():
		var beam := _beams[i]
		var start := origin + aim * 0.04 + right * (-0.105 if i < 2 else 0.105) - Vector3.UP * 0.013
		var axis := end - start
		beam.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, axis.normalized())), (start+end)*0.5)
		beam.scale.y = axis.length()
		beam.show()
	# Query the whole segment once. No per-enemy hit limit, and walls stop the sweep.
	var query := PhysicsShapeQueryParameters3D.new()
	_beam_shape.radius = 0.26
	_beam_shape.height = maxf(0.52, origin.distance_to(end))
	query.shape = _beam_shape
	query.transform = Transform3D(Basis(Quaternion(Vector3.UP, aim)), (origin+end)*0.5)
	query.collision_mask = Game.LAYER_HITBOX
	query.collide_with_areas = true
	query.collide_with_bodies = false
	for contact in space.intersect_shape(query, 128):
		var g := contact.collider.get_meta("granny", null) as Granny
		if g and g.is_alive():
			var point := Geometry3D.get_closest_point_to_segment(g.global_position + Vector3.UP, origin, end)
			g.shatter(aim, point, 4.0)
			Game.hud.hit_marker()


# Local loops, paused and freed with the player. A noisy burner and a modulated electric hum.
func _sound(laser: bool) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = wav.mix_rate / 2
	var data := PackedByteArray()
	data.resize(2 * wav.loop_end)
	var noise := 0.0
	for i in wav.loop_end:
		var t := TAU * i / wav.mix_rate
		noise = noise * 0.86 + randf_range(-0.14, 0.14)
		var sample := (sin(216*t + 2*sin(38*t)) + 0.4*sin(434*t)) * 0.15 if laser else noise * (1.1 + 0.36*sin(14*t))
		data.encode_s16(2*i, int(clampf(sample, -1, 1) * 18000))
	wav.data = data
	return wav


class Grenade extends Node3D:
	var velocity: Vector3
	var life := 2.5
	var active := true

	func launch(origin: Vector3, aim: Vector3, muzzle: Vector3) -> void:
		global_position = origin
		velocity = aim * 46.0
		var shell := Models._cyl(self, "Round", 0.066,0.066,0.16,Vector3.ZERO,Color("ffc641"))
		shell.rotation.x = PI / 2
		var trail := FX.plume(self, Color("ffae5c"),0.085,0.3,0.22,20,true)
		trail.emitting = true
		Effects.tracer(muzzle, origin + aim * 3.5)

	func _physics_process(dt: float) -> void:
		if not active:
			return
		life -= dt
		velocity.y -= 9.8 * dt
		var to := global_position + velocity * dt
		var q := PhysicsRayQueryParameters3D.create(global_position, to, SOLID | Game.LAYER_HITBOX)
		q.collide_with_areas = true
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		global_position = hit.get("position", to)
		if hit or life <= 0:
			explode(hit.get("normal", Vector3.UP))

	func explode(normal: Vector3) -> void:
		active = false
		var center := global_position + normal * 0.08
		var space := get_world_3d().direct_space_state
		for g: Granny in Game.director.nearby_grannies(center, RADIUS+2):
			var point := (g.parts.Torso as Node3D).to_global(g.boxes.Torso.get_center())
			if point.distance_to(center) > RADIUS or not space.intersect_ray(PhysicsRayQueryParameters3D.create(center, point, SOLID)).is_empty():
				continue
			g.shatter(center.direction_to(point), point, 12.0)
			Game.hud.hit_marker()
		Audio.play_at("explosion_big", center, -3)
		(Game.player as Player).add_trauma(clampf(0.6 - center.distance_to(Game.player.global_position)*0.018,0.0,0.55))
		for child in get_children():
			child.queue_free()
		var burst := FX.plume(self, Color("ff6414"),1.06,9.0,0.64,68,true)
		burst.spread = 110
		burst.explosiveness = 0.95
		burst.one_shot = true
		burst.emitting = true
		var light := OmniLight3D.new()
		add_child(light)
		light.light_color = Color("ffa53f")
		light.light_energy = 65
		light.omni_range = 12
		var tw := create_tween()
		tw.tween_property(light,"light_energy",0.0,0.36)
		tw.tween_interval(0.5)
		tw.tween_callback(queue_free)
