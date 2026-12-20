class_name GetawayCar
extends VehicleBody3D
## Anton's orange Niva: responsive arcade handling on real suspension, runs grannies over.

const MAX_SPEED := 44.0
const ENGINE := 5200.0
const BRAKE := 60.0
const MAX_STEER := 0.55
const WHEEL_REST := 0.32
## Выше этой скорости (по модулю, вдоль кузова) машина давит бабок бампером; на ней и ниже — только толкает.
const KILL_SPEED := 10.0
const CONTACT_TOL := 0.02    # допуск касания капсулы бабки и кузова
const REST_EPS := 0.01        # погрешность покоя: меньшая скорость к бабке — не толчок

## Godot's VehicleBody3D pushes along local +Z with positive engine force; our model's front is -Z.
## Calibrated with debug_tools.gd --cartest.
@export var engine_sign := -1.0
@export var steer_sign := 1.0

var active := false
var model: Node3D
var wheels: Array[VehicleWheel3D] = []
var cam: Camera3D
var _hit_area: Area3D
var _engine_snd: AudioStreamPlayer
var _cam_yaw := 0.0
var _body_center := Vector3.ZERO  # центр коллайдера кузова (локально)
var _body_half := Vector3.ONE     # половины размеров коллайдера кузова
var _speed := 0.0
var _flip_t := 0.0


func _ready() -> void:
	collision_layer = Game.LAYER_VEHICLE
	collision_mask = Game.LAYER_WORLD
	mass = 1150.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, -0.15, 0)
	angular_damp = 1.2
	linear_damp = 0.05
	continuous_cd = true

	model = Models.instance("car_niva_a")
	add_child(model)
	var body_node := Models.find(model, "Body")
	var box := Models.local_aabb(body_node if body_node else model)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	var bottom := maxf(box.position.y, 0.45)
	sh.size = Vector3(box.size.x * 0.96, box.end.y - bottom, box.size.z * 0.97)
	cs.shape = sh
	cs.position = Vector3(box.get_center().x, (bottom + box.end.y) * 0.5, box.get_center().z)
	add_child(cs)
	_body_center = cs.position
	_body_half = sh.size * 0.5

	for wn in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
		var wmesh := Models.find(model, wn)
		var vw := VehicleWheel3D.new()
		vw.name = "VW_" + wn
		var center := Vector3(0.75 * (-1.0 if wn.ends_with("L") else 1.0), 0.33, 1.25 * (-1.0 if wn.contains("F") else 1.0))
		var radius := 0.33
		if wmesh:
			center = to_local(wmesh.global_position)
			var wb := Models.local_aabb(wmesh)
			radius = maxf(wb.size.y, wb.size.z) * 0.5
		vw.position = center + Vector3(0, WHEEL_REST * 0.5, 0)
		vw.wheel_radius = maxf(radius, 0.2)
		vw.wheel_rest_length = WHEEL_REST
		vw.suspension_travel = 0.28
		vw.suspension_stiffness = 48.0
		vw.suspension_max_force = 12000.0
		vw.damping_compression = 2.8
		vw.damping_relaxation = 3.8
		vw.wheel_friction_slip = 3.4
		vw.wheel_roll_influence = 0.02
		vw.use_as_steering = wn.contains("F")
		vw.use_as_traction = true
		add_child(vw)
		if wmesh:
			wmesh.reparent(vw, true)
			wmesh.position = Vector3.ZERO
		wheels.append(vw)

	_hit_area = Area3D.new()
	_hit_area.collision_layer = 0
	_hit_area.collision_mask = Game.LAYER_ENEMY
	var hcs := CollisionShape3D.new()
	var hsh := BoxShape3D.new()
	# грубый предварительный отбор; точная проверка в _run_over (запас по Z — на путь за физ. тик)
	hsh.size = Vector3(box.size.x + 1.0, 2.0, box.size.z + 3.0)
	hcs.shape = hsh
	hcs.position = Vector3(0, 1.0, box.get_center().z)
	_hit_area.add_child(hcs)
	add_child(_hit_area)

	cam = Camera3D.new()
	cam.fov = 78.0
	cam.far = 3000.0
	cam.top_level = true
	add_child(cam)


func forward() -> Vector3:
	return -global_basis.z


func enter() -> void:
	active = true
	_cam_yaw = global_rotation.y
	cam.global_position = global_position + global_basis.z * 8.0 + Vector3.UP * 3.5
	cam.make_current()
	Audio.play("car_start", 0.0, 0.0)
	_engine_snd = Audio.start_loop("car_engine_loop", -8.0)


func _physics_process(delta: float) -> void:
	_speed = linear_velocity.dot(forward())
	if not active:
		engine_force = 0.0
		brake = 2.0
		return
	var throttle := Input.get_axis("move_back", "move_forward")
	var steer_in := Input.get_axis("move_right", "move_left")
	var handbrake := Input.is_action_pressed("handbrake")
	var speed_abs := absf(_speed)

	# throttle / brake / reverse
	var ef := 0.0
	var br := 0.0
	if throttle > 0.0:
		if _speed < -1.0:
			br = BRAKE * throttle
		else:
			ef = ENGINE * throttle * clampf(1.0 - _speed / MAX_SPEED, 0.0, 1.0)
			ef *= 1.35 if speed_abs < 8.0 else 1.0
	elif throttle < 0.0:
		if _speed > 1.0:
			br = BRAKE * -throttle
		else:
			ef = ENGINE * 0.55 * throttle * clampf(1.0 + _speed / 14.0, 0.0, 1.0)
	else:
		br = 1.5
	engine_force = ef * engine_sign
	brake = br

	# speed-sensitive steering, smoothed
	var max_steer := lerpf(MAX_STEER, 0.1, clampf(speed_abs / 30.0, 0.0, 1.0))
	steering = move_toward(steering, steer_in * max_steer * steer_sign, delta * (3.2 if absf(steer_in) > 0.0 else 4.5))

	for w in wheels:
		var rear := w.name.contains("_R")
		w.brake = (BRAKE * 0.8 if handbrake and rear else 0.0) + br
		w.wheel_friction_slip = (1.6 if handbrake and rear else 3.4)

	# downforce + yaw stabiliser for a planted, responsive feel
	apply_central_force(-global_basis.y * linear_velocity.length_squared() * 2.2)
	if not handbrake:
		var yaw_rate := angular_velocity.y
		apply_torque(Vector3.UP * -yaw_rate * mass * 0.6 * clampf(speed_abs / 20.0, 0.0, 1.0))

	# anti-roll: pull the body back upright (arcade stability)
	var up := global_basis.y
	var tilt_axis := up.cross(Vector3.UP)
	apply_torque(tilt_axis * mass * 14.0 - Vector3(angular_velocity.x, 0, angular_velocity.z) * mass * 1.2)
	# if it still ends up on its side or roof, put it back on its wheels
	if up.y < 0.35:
		_flip_t += delta
		if _flip_t > 1.4:
			_flip_t = 0.0
			var yaw := global_rotation.y
			global_transform = Transform3D(Basis(Vector3.UP, yaw), global_position + Vector3.UP * 1.2)
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
	else:
		_flip_t = 0.0

	_run_over(delta)
	if _engine_snd:
		_engine_snd.pitch_scale = 0.75 + clampf(speed_abs / 22.0, 0.0, 1.6) + absf(throttle) * 0.12


## Быстро (> KILL_SPEED) ведущий бампер давит бабку; остальных (и при любой скорости) машина
## только двигает по внешней нормали ближайшей грани кузова.
func _run_over(delta: float) -> void:
	var impact_velocity := linear_velocity  # штраф за убийство не должен менять расчёт для остальных бабок тика
	var v_flat := Vector3(impact_velocity.x, 0.0, impact_velocity.z)
	var fast := absf(_speed) > KILL_SPEED
	var dir_z := -1.0 if _speed > 0.0 else 1.0  # ведущий бампер: вперёд = -Z
	var travel := global_basis.z * dir_z         # направление движения вдоль кузова
	var roof := _body_center.y + _body_half.y - 0.2
	var underside := _body_center.y - _body_half.y
	for b in _hit_area.get_overlapping_bodies():
		if not (b is Granny and b.is_alive()):
			continue
		var p := to_local(b.global_position)  # origin бабки — на земле
		if p.y >= roof or p.y + Granny.BODY_HEIGHT <= underside:  # на крыше / под кузовом
			continue
		var q := Vector3(p.x - _body_center.x, 0.0, p.z - _body_center.z)

		if fast:
			var ahead := (q.z - dir_z * _body_half.z) * dir_z  # расстояние от плоскости бампера до центра капсулы
			var relative: Vector3 = impact_velocity - b.velocity  # скорость машины относительно бабки
			var sweep := maxf(relative.dot(travel), 0.0) * delta  # сближение за тик
			if ahead <= Granny.BODY_RADIUS + CONTACT_TOL and ahead >= Granny.BODY_RADIUS - sweep - CONTACT_TOL:
				# при заносе берём X бабки в момент касания бампера, а не в конце тика
				var t := delta * clampf((Granny.BODY_RADIUS - ahead) / maxf(sweep, 0.001), 0.0, 1.0)
				if absf(q.x + relative.dot(global_basis.x) * t) <= _body_half.x:
					b.run_over(impact_velocity)
					linear_velocity *= 0.985
					if Game.hud:
						Game.hud.blood_splash(0.2)
					continue

		# толчок: только вдоль внешней нормали ближайшей грани, без касательной составляющей
		var out := q - q.clamp(-_body_half, _body_half)
		if out.length() > Granny.BODY_RADIUS + CONTACT_TOL:
			continue
		var n := Vector3.ZERO
		if absf(q.x) - _body_half.x > absf(q.z) - _body_half.z:
			n.x = signf(q.x)
		else:
			n.z = signf(q.z)
		n = global_basis * n
		n = Vector3(n.x, 0.0, n.z).normalized()
		var push := v_flat.dot(n)  # >0 — машина идёт на бабку; иначе удаляется или едет вдоль
		if push > REST_EPS:
			b.move_and_collide(n * push * delta)


func _process(delta: float) -> void:
	if not active:
		return
	# chase camera
	var target_yaw := global_rotation.y
	_cam_yaw = lerp_angle(_cam_yaw, target_yaw, clampf(delta * 3.5, 0.0, 1.0))
	var back := Basis(Vector3.UP, _cam_yaw) * Vector3(0, 0, 1)
	var speed01 := clampf(absf(_speed) / MAX_SPEED, 0.0, 1.0)
	var want := global_position + back * (7.0 + speed01 * 2.0) + Vector3.UP * (2.9 + speed01 * 0.6)
	cam.global_position = cam.global_position.lerp(want, clampf(delta * 8.0, 0.0, 1.0))
	cam.look_at(global_position + Vector3.UP * 1.2 - back * 4.0, Vector3.UP)
	cam.fov = lerpf(cam.fov, 74.0 + speed01 * 18.0, delta * 3.0)
