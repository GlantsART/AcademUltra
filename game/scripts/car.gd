class_name GetawayCar
extends VehicleBody3D
## Anton's orange Niva: responsive arcade handling on real suspension, runs grannies over.

const MAX_SPEED := 44.0
const ENGINE := 2400.0         # на каждое из 4 ведущих колёс: до ≈8 м/с², 0→10 м/с ≈ 2 с со сглаженным газом
const BRAKE := 60.0
const MAX_STEER := 0.34375     # угол поворота колёс на малой скорости (рад)
const MIN_STEER := 0.078125    # угол на высокой скорости (рад)
const STEER_RATE := 2.0        # скорость поворота руля (рад/с)
const STEER_RETURN_RATE := 2.8125 # скорость возврата руля в центр (рад/с)
const WHEEL_REST := 0.32
const COM_HEIGHT := 0.0        # на уровне начала модели, ниже осей колёс (м)
const WHEEL_TRAVEL := 0.30     # предельный ход подвески (м)
const SPRING_STIFFNESS := 30.0 # статическое сжатие ≈ 8 см на четырёх колёсах
const DAMP_COMPRESSION := 1.8  # сжатие; Godot умножает силы подвески на массу
const DAMP_RELAXATION := 2.2   # отбой выше сжатия: кузов выпрямляется без колебаний
const ROLL_INFLUENCE := 0.07   # плечо бокового импульса колеса
const FREE_TILT := deg_to_rad(9.0) # до этого наклона работает только подвеска и демпфер
const TILT_DAMPING := 1.0      # гашение крена и тангажа: физический крен в повороте есть, раскачки нет
const TILT_STIFFNESS := 90.0   # возвращающий момент на радиан сверх порога, на кг
const TILT_GUARD_DAMP := 6.0   # дополнительное гашение при угрозе переворота

const BODY_LIMIT := Vector2(deg_to_rad(4.0), deg_to_rad(6.0)) # наклон модели при полном ускорении: тангаж и крен
const BODY_ACCEL := Vector2(7.0, 7.0) # ускорение для полного наклона: вдоль и вбок (м/с²)
const BODY_ACCEL_FILTER := 6.0  # сглаживание ускорения от шума физики (с⁻¹)
const BODY_TILT_RATE := 5.0     # скорость следования наклона за целью (с⁻¹), около 0.3–0.5 с без перехлёста
const BODY_PITCH_UP := deg_to_rad(5.5) # наклон кузова назад (нос вверх) при полном разгоне (рад)
const BODY_ACCEL_UP := 5.0      # ускорение для полного наклона назад (м/с²)
const BODY_ROLL_FILTER := 14.0  # сглаживание бокового ускорения (с⁻¹), быстрее продольного
const BODY_ROLL_RETURN_RATE := 14.0 # скорость возврата крена к нулю после поворота (с⁻¹)

const THROTTLE_RISE := 1.2     # нарастание газа до полного за ≈0.85 с (с⁻¹)
const THROTTLE_FALL := 4.0     # сброс газа за ≈0.25 с (с⁻¹)
const LOW_SPEED_BOOST := 1.0   # множитель тяги ниже LOW_SPEED (1.0 — без буста)
const LOW_SPEED := 8.0         # порог скорости для буста (м/с)

const CAM_FOCUS_HEIGHT := 1.2  # высота центра орбиты и точки взгляда (м)
const CAM_PITCH_MIN := deg_to_rad(-12.0) # от штатного возвышения 14° над центром
const CAM_PITCH_MAX := deg_to_rad(45.0)  # суммарно около 59°
const CAM_AUTO_RETURN := true  # false — сохранять ракурс до следующей посадки
const CAM_RETURN_DELAY := 2.0  # пауза после движения мыши (с)
const CAM_RETURN_SPEED := 5.0  # минимальная скорость для возврата (м/с)
const CAM_RETURN_RATE := 2.5   # скорость сглаживания возврата (с⁻¹)
const CAM_FOCUS_RATE := 15.0   # скорость сглаживания центра орбиты (с⁻¹)
const CAM_CLIP_RADIUS := 0.3   # радиус сферы проверки столкновения камеры (м)
const CAM_MIN_DIST := 1.5      # ближе этого к центру орбиты камеру не подтягиваем (м)
const CAM_CLIP_RELEASE := 4.0  # скорость обратного удлинения орбиты (с⁻¹)

## Выше этой скорости (по модулю, вдоль кузова) машина давит бабок бампером; на ней и ниже — только толкает.
const KILL_SPEED := 10.0
const TREE_HIT_DV := 1.5      # потеря скорости за тик о ствол, с которой дерево заметно качнётся (м/с)
const TELEPORT_DIST := 4.0     # больше за один тик (240 м/с) машина не проезжает — это перестановка
const CONTACT_TOL := 0.02    # допуск касания капсулы бабки и кузова
const REST_EPS := 0.01        # погрешность покоя: меньшая скорость к бабке — не толчок

## Godot's VehicleBody3D pushes along local +Z with positive engine force; our model's front is -Z.
## Calibrated with debug_tools.gd --cartest.
@export var engine_sign := -1.0
@export var steer_sign := 1.0

var active := false
var model: Node3D
var wheels: Array[VehicleWheel3D] = []
## Видимая часть машины (кузов и колёса) живёт отдельно от физического тела и рисуется между
## двумя последними физическими тиками: физика идёт 60 раз в секунду, кадры — чаще и неровно,
## без этого кузов на скорости прыгал бы по кадрам на полметра.
var _visual: Node3D
var _wheel_vis: Array[Node3D] = []
var _xf_prev := Transform3D.IDENTITY  # положение тела на предыдущем тике физики
var _xf_cur := Transform3D.IDENTITY   # на последнем (узел получает его в начале тика, после шага)
var _vis_xf := Transform3D.IDENTITY   # сглаженное положение, по нему рисуются кузов и камера
var cam: Camera3D
var _hit_area: Area3D
var _engine_snd: AudioStreamPlayer
var _cam_yaw := 0.0
var _cam_look_yaw := 0.0
var _cam_look_pitch := 0.0
var _cam_idle := 0.0
var _cam_arm := Vector2.ZERO
var _cam_focus := Vector3.ZERO    # сглаженный центр орбиты
var _cam_clip := 1.0              # доля орбиты, свободная от стен
var _cam_shape: SphereShape3D
var _model_rest := Transform3D.IDENTITY
var _body_pivot := Vector3.ZERO
var _body_tilt := Vector2.ZERO
var _last_velocity := Vector3.ZERO
var _accel_filtered := Vector2.ZERO # сглаженное ускорение: вдоль (+вперёд) и вбок (+вправо), м/с²
var _throttle := 0.0                # сглаженный газ вперёд, 0..1
var _engaged := false               # игрок был в машине: нужен однократный сброс при выходе
var _body_center := Vector3.ZERO  # центр коллайдера кузова (локально)
var _body_half := Vector3.ONE     # половины размеров коллайдера кузова
var _speed := 0.0
var _flip_t := 0.0
var _prev_vel := Vector3.ZERO     # скорость на прошлом тике: по её потере видно удар


func _ready() -> void:
	collision_layer = Game.LAYER_VEHICLE
	collision_mask = Game.LAYER_WORLD
	mass = 1150.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.UP * COM_HEIGHT
	angular_damp = 1.2
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE # без добавки проектного 0.1, иначе предел скорости падает
	linear_damp = 0.05
	continuous_cd = true
	contact_monitor = true          # во что врезались (дерево качается)
	max_contacts_reported = 8

	_visual = Node3D.new()
	_visual.name = "Visual"
	_visual.top_level = true
	add_child(_visual)
	_visual.global_transform = global_transform
	_xf_prev = global_transform
	_xf_cur = global_transform
	_vis_xf = global_transform
	model = Models.instance("car_niva_a")
	_visual.add_child(model)
	_model_rest = model.transform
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
		_body_pivot += center
		vw.position = center + Vector3(0, WHEEL_REST * 0.5, 0)
		vw.wheel_radius = maxf(radius, 0.2)
		vw.wheel_rest_length = WHEEL_REST
		vw.suspension_travel = WHEEL_TRAVEL
		vw.suspension_stiffness = SPRING_STIFFNESS
		vw.suspension_max_force = 12000.0
		vw.damping_compression = DAMP_COMPRESSION
		vw.damping_relaxation = DAMP_RELAXATION
		vw.wheel_friction_slip = 3.4
		vw.wheel_roll_influence = ROLL_INFLUENCE
		vw.use_as_steering = wn.contains("F")
		vw.use_as_traction = true
		add_child(vw)
		# Колесо: физика двигает VehicleWheel3D (подвеска, поворот, вращение), а меш едет
		# в держателе внутри сглаженного кузова и каждый кадр копирует положение колеса.
		var holder := Node3D.new()
		holder.name = "WheelVis_" + wn
		_visual.add_child(holder)
		holder.transform = vw.transform
		if wmesh:
			wmesh.reparent(vw, true)
			wmesh.position = Vector3.ZERO
			wmesh.reparent(holder, false)
		_wheel_vis.append(holder)
		wheels.append(vw)
	_body_pivot /= wheels.size()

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
	Breakables.ignore_by.call_deferred(self)


func forward() -> Vector3:
	return -global_basis.z


## Коробка кузова в локальных координатах машины (для поиска сбиваемых предметов).
func body_center() -> Vector3:
	return _body_center


func body_half() -> Vector3:
	return _body_half


func enter(rolling := false) -> void:
	active = true
	_engaged = true
	Breakables.ignore_by(self)
	_reset_state()
	_update_visual()
	_cam_yaw = global_rotation.y
	_cam_look_yaw = 0.0
	_cam_look_pitch = 0.0
	_cam_idle = 0.0
	_cam_arm = Vector2(8.0, 3.5 - CAM_FOCUS_HEIGHT)
	_cam_focus = global_position + Vector3.UP * CAM_FOCUS_HEIGHT
	_cam_clip = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_update_camera(0.0)
	cam.make_current()
	if not rolling:
		Audio.play("car_start", 0.0, 0.0)
	_engine_snd = Audio.start_loop("car_engine_loop", -16.0 if rolling else -8.0)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# Player в машине отключён, поэтому возвращаем захват мыши сами
		var click := event as InputEventMouseButton
		if click and click.pressed:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	var mm := event as InputEventMouseMotion
	if mm and mm.relative != Vector2.ZERO:
		var motion := mm.relative * Game.mouse_sensitivity
		_cam_look_yaw = wrapf(_cam_look_yaw - motion.x, -PI, PI)
		_cam_look_pitch = clampf(_cam_look_pitch + motion.y, CAM_PITCH_MIN, CAM_PITCH_MAX)
		_cam_idle = 0.0


func _physics_process(delta: float) -> void:
	# Godot кладёт в узел итог шага физики в начале следующего тика: здесь он самый свежий.
	_xf_prev = _xf_cur
	_xf_cur = global_transform
	_speed = linear_velocity.dot(forward())
	# Заборчики, знаки и фонари-«грибы» отлетают от машины; она теряет отданный им импульс.
	var given := Breakables.smash(self, delta)
	if given != Vector3.ZERO:
		apply_central_impulse(-Vector3(given.x, 0.0, given.z))
	_hit_trees()
	if not active:
		brake = 2.0
		if _engaged:
			_engaged = false
			_reset_state()
		return
	_update_body_tilt(delta)
	var throttle := Input.get_axis("move_back", "move_forward")
	var steer_in := Input.get_axis("move_right", "move_left")
	var handbrake := Input.is_action_pressed("handbrake")
	var speed_abs := absf(_speed)

	# Газ вперёд нарастает плавно и сбрасывается быстрее; тормоз и задний ход берут сырой ввод.
	# S обнуляет газ сразу; W при откате назад — это тормоз, газ не копится.
	if throttle < 0.0:
		_throttle = 0.0
	else:
		var gas_target := throttle if _speed >= -1.0 else 0.0
		var gas_rate := THROTTLE_RISE if gas_target > _throttle else THROTTLE_FALL
		_throttle = move_toward(_throttle, gas_target, gas_rate * delta)

	# throttle / brake / reverse
	var ef := 0.0
	var br := 0.0
	var gas_used := 0.0  # газ, реально пошедший в тягу или реверс (для звука)
	if throttle < 0.0:
		if _speed > 1.0:
			br = BRAKE * -throttle
		else:
			ef = ENGINE * 0.55 * throttle * clampf(1.0 + _speed / 14.0, 0.0, 1.0)
			gas_used = -throttle
	elif throttle > 0.0 and _speed < -1.0:
		br = BRAKE * throttle
	elif _throttle > 0.0:
		# остаточная тяга: и при нажатом W, и пока газ спадает после отпускания
		ef = ENGINE * _throttle * clampf(1.0 - _speed / MAX_SPEED, 0.0, 1.0)
		ef *= LOW_SPEED_BOOST if speed_abs < LOW_SPEED else 1.0
		gas_used = _throttle
	else:
		br = 1.5
	engine_force = ef * engine_sign
	brake = br

	# speed-sensitive steering, smoothed
	var max_steer := lerpf(MAX_STEER, MIN_STEER, clampf(speed_abs / 30.0, 0.0, 1.0))
	steering = move_toward(steering, steer_in * max_steer * steer_sign, delta * (STEER_RATE if absf(steer_in) > 0.0 else STEER_RETURN_RATE))

	for w in wheels:
		var rear := w.name.contains("_R")
		w.brake = (BRAKE * 0.8 if handbrake and rear else 0.0) + br
		w.wheel_friction_slip = (1.6 if handbrake and rear else 3.4)

	# downforce + yaw stabiliser for a planted, responsive feel
	apply_central_force(-global_basis.y * linear_velocity.length_squared() * 2.2)
	if not handbrake:
		var yaw_rate := angular_velocity.y
		apply_torque(Vector3.UP * -yaw_rate * mass * 0.6 * clampf(speed_abs / 20.0, 0.0, 1.0))

	# В обычном повороте не выпрямляем кузов. От одного до двух порогов
	# наращиваем момент и демпфирование, дальше ограничиваем их даже при перевороте.
	var up := global_basis.y
	var tilt_axis := up.cross(Vector3.UP)
	var excess := clampf(up.angle_to(Vector3.UP) - FREE_TILT, 0.0, FREE_TILT)
	var damping := TILT_DAMPING + TILT_GUARD_DAMP * (excess / FREE_TILT)
	var tilt_rate := Vector3(angular_velocity.x, 0.0, angular_velocity.z)
	apply_torque((tilt_axis.normalized() * excess * TILT_STIFFNESS - tilt_rate * damping) * mass)
	# if it still ends up on its side or roof, put it back on its wheels
	if up.y < 0.35:
		_flip_t += delta
		if _flip_t > 1.4:
			_flip_t = 0.0
			var yaw := global_rotation.y
			global_transform = Transform3D(Basis(Vector3.UP, yaw), global_position + Vector3.UP * 1.2)
			_xf_prev = global_transform
			_xf_cur = global_transform
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
			_reset_state()
	else:
		_flip_t = 0.0

	_run_over(delta)
	if _engine_snd:
		_engine_snd.pitch_scale = 0.75 + clampf(speed_abs / 22.0, 0.0, 1.6) + gas_used * 0.12


## Резко потеряли скорость, упершись в ствол: дерево качается от удара (тем сильнее, чем больше потеря).
func _hit_trees() -> void:
	var dv := _prev_vel - linear_velocity
	var push := _prev_vel
	_prev_vel = linear_velocity
	dv.y = 0.0
	push.y = 0.0
	if dv.length() < TREE_HIT_DV or TreeSway.current == null:
		return
	var st := PhysicsServer3D.body_get_direct_state(get_rid())
	if st == null:
		return
	for i in st.get_contact_count():
		var o := st.get_contact_collider_object(i)
		if o and o.has_meta("trees"):
			TreeSway.current.hit(st.get_contact_collider_position(i), push, clampf(dv.length() / 12.0, 0.15, 1.0))
			return


## Полный сброс динамического состояния: газ, тяга, фильтр ускорения и наклон кузова.
func _reset_state() -> void:
	_throttle = 0.0
	engine_force = 0.0
	_last_velocity = linear_velocity
	_accel_filtered = Vector2.ZERO
	_body_tilt = Vector2.ZERO
	model.transform = _model_rest


func _update_body_tilt(delta: float) -> void:
	# Сначала разность мировых скоростей, чтобы учесть поворот даже при ровном газе.
	var accel := global_basis.transposed() * (linear_velocity - _last_velocity) / delta
	_last_velocity = linear_velocity
	# Нос направлен по -Z: разгон поднимает нос, ускорение вправо кренит влево.
	# Продольная и боковая составляющие фильтруются с разной скоростью: крен реагирует быстрее.
	var accel_target := Vector2(-accel.z, accel.x)
	var k_pitch := 1.0 - exp(-BODY_ACCEL_FILTER * delta)
	var k_roll := 1.0 - exp(-BODY_ROLL_FILTER * delta)
	_accel_filtered = Vector2(lerpf(_accel_filtered.x, accel_target.x, k_pitch), lerpf(_accel_filtered.y, accel_target.y, k_roll))
	# Наклон — плавная функция ускорения, без пружины и колебаний.
	var target := (_accel_filtered / BODY_ACCEL).clamp(-Vector2.ONE, Vector2.ONE) * BODY_LIMIT
	# При разгоне нос поднимается сильнее: свой предел и своё ускорение для полного наклона.
	if _accel_filtered.x > 0.0:
		target.x = clampf(_accel_filtered.x / BODY_ACCEL_UP, 0.0, 1.0) * BODY_PITCH_UP
	# Крен, который уменьшается (или сменил знак), возвращается быстрее.
	var roll_returning := absf(target.y) < absf(_body_tilt.y) or target.y * _body_tilt.y < 0.0
	var roll_rate := BODY_ROLL_RETURN_RATE if roll_returning else BODY_TILT_RATE
	_body_tilt = Vector2(
		lerpf(_body_tilt.x, target.x, 1.0 - exp(-BODY_TILT_RATE * delta)),
		lerpf(_body_tilt.y, target.y, 1.0 - exp(-roll_rate * delta)))

	# Вращаем только модель вокруг середины осей. Колёса уже принадлежат VehicleWheel3D.
	var tilt := Basis(Vector3.RIGHT, _body_tilt.x) * Basis(Vector3.BACK, _body_tilt.y)
	model.transform = Transform3D(tilt, _body_pivot - tilt * _body_pivot) * _model_rest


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
	_update_visual()
	if active:
		_update_camera(delta)


## Кузов и колёса — между двумя последними тиками физики, по доле времени, прошедшей с последнего
## (как встроенная интерполяция Godot: на один тик позади). Переставили машину скриптом или
## скачок больше нескольких метров за тик — показываем сразу, без протяжки.
func _update_visual() -> void:
	var now := global_transform
	if not now.is_equal_approx(_xf_cur) or _xf_prev.origin.distance_squared_to(_xf_cur.origin) > TELEPORT_DIST * TELEPORT_DIST:
		_xf_prev = now
		_xf_cur = now
	var f := Engine.get_physics_interpolation_fraction()
	var q := _xf_prev.basis.get_rotation_quaternion().slerp(_xf_cur.basis.get_rotation_quaternion(), f)
	_vis_xf = Transform3D(Basis(q), _xf_prev.origin.lerp(_xf_cur.origin, f))
	_visual.global_transform = _vis_xf
	for i in wheels.size():
		_wheel_vis[i].transform = wheels[i].transform


func _update_camera(delta: float) -> void:
	_cam_idle += delta
	if CAM_AUTO_RETURN and _cam_idle >= CAM_RETURN_DELAY and absf(_speed) > CAM_RETURN_SPEED:
		var weight := 1.0 - exp(-CAM_RETURN_RATE * delta)
		_cam_look_yaw = lerpf(_cam_look_yaw, 0.0, weight)
		_cam_look_pitch = lerpf(_cam_look_pitch, 0.0, weight)

	var target_yaw := _vis_xf.basis.get_euler().y
	_cam_yaw = lerp_angle(_cam_yaw, target_yaw, clampf(delta * 3.5, 0.0, 1.0))
	var back := Basis(Vector3.UP, _cam_yaw + _cam_look_yaw) * Vector3.BACK
	var speed01 := clampf(absf(_speed) / MAX_SPEED, 0.0, 1.0)
	# Сглаживаем размеры орбиты, чтобы при резком движении мыши не срезать путь через кузов.
	var arm := Vector2(7.0 + speed01 * 2.0, 2.9 + speed01 * 0.6 - CAM_FOCUS_HEIGHT)
	_cam_arm = _cam_arm.lerp(arm, clampf(delta * 8.0, 0.0, 1.0))
	var orbit := _cam_arm.rotated(_cam_look_pitch)
	_cam_focus = _cam_focus.lerp(_vis_xf.origin + Vector3.UP * CAM_FOCUS_HEIGHT, 1.0 - exp(-CAM_FOCUS_RATE * delta))
	var focus := _cam_focus
	var offset := back * orbit.x + Vector3.UP * orbit.y
	_cam_clip = _clip_orbit(focus, offset, delta)
	cam.global_position = focus + offset * _cam_clip
	cam.look_at(focus - back * 4.0, Vector3.UP)
	cam.fov = lerpf(cam.fov, float(Prefs.values.fov) - 6.0 + speed01 * 18.0, delta * 3.0)


## Доля орбиты до стены: укорачивание мгновенное, удлинение сглаженное.
func _clip_orbit(focus: Vector3, offset: Vector3, delta: float) -> float:
	var length := offset.length()
	if length < 0.001:
		return 1.0
	if _cam_shape == null:
		_cam_shape = SphereShape3D.new()
		_cam_shape.radius = CAM_CLIP_RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _cam_shape
	query.transform = Transform3D(Basis.IDENTITY, focus)
	query.motion = offset
	query.collision_mask = Game.LAYER_WORLD
	var safe := 1.0
	var result := get_world_3d().direct_space_state.cast_motion(query)
	if result.size() >= 2:
		safe = result[0]
	safe = clampf(safe, minf(CAM_MIN_DIST / length, 1.0), 1.0)
	if safe < _cam_clip:
		return safe
	return lerpf(_cam_clip, safe, 1.0 - exp(-CAM_CLIP_RELEASE * delta))
