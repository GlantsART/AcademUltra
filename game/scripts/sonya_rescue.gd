extends Node3D
## Coordinates on the plaza: +X along the facade, -Z towards Morskoy.
## One local physics clock for the stunt. No global slow motion or changes to other missions.
const Coupe := preload("res://scripts/rescue_car.gd")
const FX := preload("res://scripts/rescue_fx.gd")
const LAND := 3.68
const SEAT := 7.38
const SHOVE := 15.3
const FIRE := 16.57
const BLAST := 17.18
const END := 20.28
const STOP := Vector3(-10.28, 0, -3.55)
const EXIT := Vector3(157, 0, -26.5)
const WRECK := Vector3(174, 0, -26.5)
const GROUND := Vector3(161.5, 0, -23.1)
const GUN := Vector3(176, 0, -39.2)
var cam := Camera3D.new()
var car := Coupe.new()
var player: Player
var gunner: Granny
var tube: Node3D
var missile: Node3D
var exhaust: CPUParticles3D
var tires: Array[CPUParticles3D] = []
var crowd: Array[Granny]
var initial: Vector3
var initial_view: Quaternion
var t := 0.0
var previous := 0.0
var motor := AudioStreamPlayer.new()
var impact := false
var muzzle: Vector3
var speech: Dialogue
const RELOAD := 7.5
var loading := 0.0
var target := Vector3.ZERO
var round_mesh: Node3D


func begin(d: Director, center: Vector3, front: Vector3, ring: Array[Granny]) -> void:
	set_physics_process(false)
	process_physics_priority = 2
	player = d.player
	crowd = ring
	global_transform = Transform3D(Basis(Vector3.UP.cross(front), Vector3.UP, front), center)
	initial = to_local(player.global_position) * Vector3(1, 0, 1)
	initial_view = (global_basis.inverse() * player.camera.global_basis).get_rotation_quaternion()
	cam.near = 0.022
	cam.far = player.camera.far
	add_child(cam)
	cam.transform = global_transform.affine_inverse() * player.camera.global_transform
	cam.make_current()
	add_child(car)
	car.position = Vector3(14, 0, 0)
	for wheel in car.wheels:
		var mist := FX.plume(car, Color(0.84, 0.88, 0.93, 0.43), 0.32, 1.3, 0.75, 22)
		mist.position = wheel.position * Vector3(1, 0, 1)
		tires.append(mist)
	for g in crowd:
		g.state = Granny.S.CHASE
	gunner = d.spawn_granny(to_global(GUN), 2, Granny.S.AMBUSH)
	gunner.look_at(to_global(WRECK))
	gunner.set_physics_process(false)
	for arm in ["Arm_L", "Arm_R"]:
		var tr: Transform3D = gunner.rest[arm]
		tr.basis = Basis.from_euler(Vector3(1.62, -0.71 if arm == "Arm_L" else 0.08, 0.0)) * tr.basis
		gunner.parts[arm].transform = tr
	tube = FX.launcher(gunner)
	missile = FX.rocket(self)
	missile.hide()
	round_mesh = FX.warhead(self)
	round_mesh.hide()
	exhaust = FX.plume(self, Color(0.77, 0.74, 0.71, 0.78), 0.178, 0.62, 0.96, 96)
	motor.stream = Audio.get_stream("car_engine_loop", true)
	motor.bus = "Effects"
	motor.volume_db = -40
	add_child(motor)
	motor.play()
	Audio.play("granny_scream_4", 3.0)
	Audio.play("granny_scream_1", 0.0)


func _cue(when: float) -> bool:
	return previous < when and t >= when


## Sonya's talk runs from the first line to the last: the music is off for all of it.
func _line(id: String, done := Callable(), fade := 0.4) -> void:
	# An outgoing line's silent tail must never clear the next line's subtitle.
	if is_instance_valid(speech):
		speech.queue_free()
	Audio.music_mute(fade)
	speech = Dialogue.play(self, ["rescue_" + id], done)


func advance(dt: float) -> bool:
	previous = t
	t += dt
	if t < LAND:
		_jump(dt)
	elif t < SEAT:
		_slide(dt)
	elif t < SHOVE:
		_cabin(dt)
	else:
		_road(dt)
	if t >= END:
		gunner.set_physics_process(true)
		set_physics_process(true)
		player.camera.make_current()
		player.head.position.y = Player.EYE_HEIGHT
		player.camera.rotation.z = 0.0
		player.camera.fov = player._fov_base
		cam.queue_free()
		return true
	return false


func _jump(dt: float) -> void:
	if _cue(0.51):
		Audio.play("heartbeat", 0)
		Game.hud.blood_splash(0.42)
	if _cue(1.04):
		_line("duck", Callable(), 0.15)   # the first line is short: the music goes quiet at once
		Audio.play("hero_whoosh", -6)
	if _cue(1.42):
		player._set_crouched(true)
	if _cue(2.12):
		Audio.play("heartbeat", 2)
	if _cue(2.78):
		Audio.play("gore_splat_2", -1)
	if _cue(3.29):
		Audio.play("hero_whoosh", -2)
	var duck := smoothstep(1.38, 1.85, t)
	var slow := smoothstep(1.94, 2.25, t) - smoothstep(3.23, 3.54, t)
	var recoil := initial.lerp(Vector3.ZERO, smoothstep(0.08, 1.52, t))
	player.global_position = to_global(recoil)
	player.head.position.y = lerpf(Player.EYE_HEIGHT, Player.EYE_CROUCH, duck)
	motor.volume_db = lerpf(-35, -2, smoothstep(0.71, 2.01, t)) - 5.0*slow
	motor.pitch_scale = 1.64 - 0.93*slow
	# A parabolic jump sampled with a speed ramp near the crest.
	var x := 3.6 - (t-2.08)*5.28
	if t < 2.08:
		x = minf(17.0, 3.6+(2.08-t)*13.5)
	elif t > 3.45:
		x = -3.63 - (t-3.45)*12.04
	var air := maxf(0, 1.0 - x*x / 40.96)
	car.position = Vector3(x, air*1.23, 0)
	car.rotation = Vector3(0.086*air, 1.25*smoothstep(5.5, 12.5, x) - 0.21, 0.034*x*air)
	car.drive(dt, lerpf(14, 5.3, slow), -0.21)
	for i in crowd.size():
		var g := crowd[i]
		if not g.is_alive():
			continue
		var a := TAU*(i+0.5)/crowd.size()
		var ray := Vector3(sin(a), 0, cos(a))
		var near := ray * (1.39 if i%2 else 2.12) * Vector3(1.13, 1, 0.94)
		var close := smoothstep(0.015*(i%6), 1.4+0.126*(i%5), t)
		var dest := (ray*6.07).lerp(near, close)
		g.global_position = to_global(dest)
		g.look_at(to_global(recoil*maxf(0.0, 1.0-close)))
		g._animate(dt*(1-slow*0.71), 5.0*(1-close))
		for arm in ["Arm_L", "Arm_R"]:
			var tr: Transform3D = g.rest[arm]
			tr.basis = Basis(Vector3.RIGHT, 1.37 + 0.37*sin(t*7.1+i)) * tr.basis
			g.parts[arm].transform = tr
		if x - 0.91 <= dest.x:
			if not impact:
				impact = true
				Audio.play("car_hit", 3)
				Audio.play("head_pop", -1)
			g.swept_by_car(global_basis * Vector3(-1, 0, (0.3 if i%2 else -0.3) + ray.z*0.75).normalized())
	var turn := smoothstep(0.0, 1.08, t)
	cam.position = recoil + Vector3.UP * (lerpf(1.61, 0.56, duck) + 0.051*sin(26*t)*(1-duck))
	var over := smoothstep(2.16, 2.77, t) - smoothstep(2.77, 3.38, t)
	var yaw := lerp_angle(-PI/2, PI/2 - 0.01, smoothstep(2.45, 3.06, t))
	var pitch := -0.096 + 0.42*smoothstep(1.29, 1.95, t) + 1.14*over - 0.29*smoothstep(3.25, LAND, t)
	var aim := Basis.from_euler(Vector3(pitch, yaw, -0.108*sin(6*t)*(1-duck)+0.13*over))
	cam.quaternion = initial_view.slerp(aim.get_rotation_quaternion(), turn)
	cam.fov = 78 + 14*duck - 27*smoothstep(3.09, LAND, t)
	# Cut across the ring as the car leaves the ground. Back under the chassis for the apex.
	if t >= 1.79 and t < 2.61:
		var dolly := (t-1.79)/0.82
		cam.position = Vector3(-5.26, 2.33, 2.15).lerp(Vector3(-3.38, 1.69, 3.03), dolly)
		cam.look_at(to_global(Vector3(x*0.71, 1.52, 0)))
		cam.rotate_object_local(Vector3.BACK, -0.084+0.155*dolly)
		cam.fov = lerpf(27, 48, dolly)


func _slide(dt: float) -> void:
	if _cue(LAND):
		Audio.play("car_crash", -3)
		Audio.play("tire_screech", 0)
		crowd.clear()
		for tire in tires:
			tire.emitting = true
			Effects.snow_puff(tire.global_position, Vector3.UP)
	if _cue(4.58):
		for tire in tires:
			tire.emitting = false
		player._set_crouched(false)
	if _cue(4.87):
		Audio.play("car_door", -2)
		_line("getin")
	var age := t-LAND
	var k := clampf(age/0.97, 0.0, 1.0)
	var old := car.position
	car.position = Vector3(-6.4, 0, 0).bezier_interpolate(Vector3(-10.19, 0, -0.17), Vector3(-10.28, 0, -2.71), STOP, k)
	car.rotation = Vector3.ZERO
	car.rotation.y = -0.21 + 0.855*sin(k*PI)*(1-k*0.42) + 0.21*k
	car.body.position.y = -0.137*sin(age*25.0)*exp(-age*6)
	car.body.rotation.z = 0.139*sin(age*13.0)*exp(-age*3.7)
	car.drive(dt, old.distance_to(car.position)/dt, -0.53*(1-k))
	motor.pitch_scale = 1.61 - k*0.78
	motor.volume_db = -4 - 12*k
	if k < 1:
		for tire in tires:
			if Engine.get_physics_frames()%4 == 0:
				Effects.snow_puff(tire.global_position, Vector3.UP)
	var open := smoothstep(4.86, 5.39, t)
	car.door.rotation.y = 1.14 * open
	car.driver.pose(t, open, 0, t > 4.95 and t < 7.03)
	var approach := smoothstep(4.98, SEAT, t)
	var stand := smoothstep(4.14, 5.02, t)
	var eye := Vector3(0, lerpf(0.58, 1.61, stand), 0)
	var end := STOP + Vector3(1.52, 1.09, 0.51)
	eye = eye.lerp(end, approach)
	eye.y += sin(approach*PI*11.0)*0.065*sin(approach*PI)
	cam.position = eye
	cam.look_at(to_global(car.position + Vector3(-0.36*approach, 0.77 + 0.24*approach, 0.12)))
	cam.rotate_object_local(Vector3.BACK, 0.105*exp(-age*5.0)*sin(age*32))
	cam.fov = 65.0 - 25*smoothstep(0, 0.63, age) + 24*approach
	Game.hud._overlay.color.a = smoothstep(SEAT-0.16, SEAT, t)


## Plaza driveway, right turn opposite Ilyicha, then the near lane of Morskoy.
## About 190 m of the roughly 950 m street route. Brake before opening the door.
func _route(age: float) -> Vector3:
	var bend := Vector3(-6.7, 0, -20)
	if age < 1.7:
		var k := maxf(0, age/1.7)
		return STOP.bezier_interpolate(STOP + Vector3.FORWARD*1.5, Vector3(-6.7, 0, -12), bend, k)
	if age < 2.45:
		return bend.bezier_interpolate(Vector3(-6.7, 0, -23.6), Vector3(-3.8, 0, -26.5), Vector3(0, 0, -26.5), (age-1.7)/0.75)
	var u := (age-2.45)/(SHOVE-SEAT-2.45)
	return Vector3(0, 0, -26.5).bezier_interpolate(Vector3(27, 0, -26.5), Vector3(136, 0, -26.5), EXIT, u)


func _cabin(dt: float) -> void:
	if _cue(SEAT):
		Audio.play("car_door", -1)
	if _cue(7.58):
		_line("thanks")
	if _cue(11.51):
		_line("kiss")
	if _cue(14.16):
		_line("out", Audio.music_unmute)
	if _cue(14.76):
		Audio.play("car_door", 0)
	var age := t-SEAT
	var look := 1.0 - smoothstep(8.08, 8.78, t) + 0.89*smoothstep(11.55, 12.37, t) - 0.89*smoothstep(13.33, 13.77, t) + smoothstep(14.12, 14.56, t)
	var push := smoothstep(14.88, SHOVE, t)
	car.position = _route(age)
	var velocity := (_route(age+0.01)-_route(age-0.01))*50
	car.rotation.y = atan2(-velocity.x, -velocity.z)
	car.drive(dt, velocity.length(), -0.36*(smoothstep(1.4, 1.8, age)-smoothstep(2.3, 2.65, age)))
	player.global_position = car.global_position
	car.door.rotation.y = 1.14*(1-smoothstep(0, 0.31, age) + smoothstep(14.7, 15.08, t))
	car.driver.pose(t, look, push, t >= 14.19)
	motor.pitch_scale = 0.79 + velocity.length()*0.022
	motor.volume_db = -17
	cam.global_position = car.to_global(Vector3(0.405, 1.069 + sin(age*9)*0.004, 0.188))
	var glance := smoothstep(8.16, 9.05, t) - smoothstep(10.97, 11.92, t)
	var aim := Vector3(-0.388, 1.028, 0.119).lerp(Vector3(0.32, 1.01, -1.27), glance)
	cam.look_at(car.to_global(aim))
	cam.fov = 51.4 - 9.3*smoothstep(11.2, 13.76, t) + 23.0*push
	cam.rotate_object_local(Vector3.BACK, push*0.14)
	Game.hud._overlay.color.a = 1.0-smoothstep(0.0, 0.2, age)


func _road(dt: float) -> void:
	var age := t-SHOVE
	if _cue(SHOVE):
		Audio.play("hit_flesh_1", 0)
		Audio.play("dash", -2)
		player.global_position = to_global(GROUND)
		player.head.position.y = Player.EYE_HEIGHT
	if _cue(SHOVE+0.69):
		Audio.play("land", 2)
		Game.hud.blood_splash(0.25)
	var floor_eye := GROUND+Vector3.UP*0.29
	var fly := clampf(age/0.71, 0, 1)
	cam.position = (EXIT + Vector3(-0.188, 1.05, 0.405)).lerp(floor_eye, 1.0-(1.0-fly)*(1.0-fly))
	cam.position.y += 1.44*fly*(1.0-fly) + 0.51*smoothstep(16.12, 16.68, t) + 0.82*smoothstep(18.48, END, t)
	if t < BLAST:
		var k := age/(BLAST-SHOVE)
		car.position = EXIT.lerp(WRECK, k*(1.27 - 0.27*k))
		car.door.rotation.y = 1.14*(1.0-smoothstep(0.5, 0.93, age))
		car.driver.pose(t, 1.0-smoothstep(0, 0.28, age), 1.0-smoothstep(0.0, 0.26, age), t < 15.66)
		car.drive(dt, 11.48 - 4.88*k, 0.0)
		motor.pitch_scale = 1.28 + 0.36*k
		motor.volume_db = -7
		tube.look_at(to_global(WRECK+Vector3.UP*0.85))
		round_mesh.visible = t < FIRE
		round_mesh.global_transform = tube.global_transform.translated_local(Vector3.FORWARD*1.01)
		if _cue(FIRE):
			muzzle = to_local(tube.to_global(Vector3.FORWARD*0.92))
			missile.show()
			Audio.play("rocket_launch", 0, 0)
			Audio.play("hero_whoosh", 1)
			Effects.sparks(to_global(muzzle), -tube.global_basis.z)
			exhaust.position = muzzle
			exhaust.emitting = true
		if t >= FIRE:
			var impact_point := WRECK + Vector3.UP*0.85
			missile.position = muzzle.lerp(impact_point, (t-FIRE)/(BLAST-FIRE))
			missile.look_at(to_global(impact_point))
			exhaust.position = missile.position
	else:
		_blast()
	var pan := smoothstep(15.86, 16.52, t) - smoothstep(16.65, BLAST+0.19, t)
	var reveal := smoothstep(18.54, 19.84, t)
	var aim := (car.position + Vector3.UP*0.93).lerp(GUN+Vector3.UP*1.31, pan*0.51 + reveal)
	cam.look_at(to_global(aim))
	var shake := exp(-maxf(0, t-BLAST)*3.5) if t >= BLAST else 0.0
	var roll := -0.67*sin(fly*PI*1.53)*(1.0-smoothstep(0.7, 1.3, age))
	cam.rotate_object_local(Vector3.BACK, roll + shake*0.154*sin(t*61.0))
	cam.v_offset = shake*0.196*sin(t*80)
	cam.fov = 77 - 23*smoothstep(0.57, 1.22, age) - 34*reveal + (player._fov_base-20)*smoothstep(19.88, END, t)
	# Show the tube in profile before cutting back to the rocket crossing Anton's view.
	if t > FIRE-0.55 and t < FIRE+0.08:
		cam.position = GUN + Vector3(1.42, 1.07, 2.6)
		cam.look_at(tube.global_position - tube.global_basis.z*0.18)
		cam.fov = 37 - 9*smoothstep(FIRE-0.55, FIRE, t)
		cam.rotate_object_local(Vector3.BACK, -0.095)
	var to := gunner.global_position - player.global_position
	player.set_look(atan2(-to.x, -to.z), -0.027)


static func ignite_wreck(coupe: Coupe) -> void:
	coupe.burn()
	FX.ignite(coupe)
	var obstacle := StaticBody3D.new()
	obstacle.collision_layer = Game.LAYER_PROP | Game.LAYER_WET
	obstacle.set_meta("soak", "sonya")   # Piss, the achievement
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.05, 1.02, 4.44)
	shape.shape = box
	shape.position.y = 0.51
	obstacle.add_child(shape)
	coupe.add_child(obstacle)


func _blast() -> void:
	if _cue(BLAST):
		car.position = WRECK
		ignite_wreck(car)
		motor.stop()
		exhaust.emitting = false
		missile.hide()
		Audio._music.volume_db = -42
		Audio.play("explosion_big", 4, 0)
		player.fury = 1.0
		Game.hud.start_rage(false)
		Game.hud.white_flash(0.41)
	if _cue(BLAST+0.49):
		Audio.play("explosion_far", 1.0, 0.0)
	var hop := clampf((t-BLAST)/0.83, 0, 1)
	car.position.y = hop*(1.0-hop)*2.3
	car.rotation.z = 0.4*sin(hop*PI)
	var turn := smoothstep(18.88, 19.91, t)
	var aim := to_global(WRECK).lerp(player.global_position, turn)
	gunner.look_at(aim)
	tube.look_at(aim + Vector3.UP*1.03)


func _physics_process(dt: float) -> void:
	if player.is_dead or not is_instance_valid(gunner) or not gunner.is_alive():
		return
	if missile.visible:
		_fly(dt)
		return
	if gunner.blinded:   # she has dropped the launcher and stumbles about like the others
		if tube.visible:
			tube.hide()
			round_mesh.hide()
			Game.hud.set_objective_sub("Ослепла! Добей её")
		return
	var old := loading
	loading = minf(RELOAD, loading+dt)
	var aim := player.global_position + Vector3.UP*0.72
	var flat := Vector3(aim.x, gunner.global_position.y, aim.z)
	if gunner.global_position.distance_squared_to(flat) > 0.01:
		gunner.look_at(flat)
	var lift := smoothstep(0, 1.3, loading) - smoothstep(5.2, 6.6, loading)
	tube.look_at(aim)
	tube.rotate_object_local(Vector3.RIGHT, 0.83*lift)
	round_mesh.visible = loading >= 1.4
	var insert := smoothstep(1.4, 5.2, loading)
	round_mesh.global_transform = tube.global_transform.translated_local(Vector3(0.41*(1-insert), -0.85*(1-insert), -1.58+0.57*insert))
	for arm in ["Arm_L", "Arm_R"]:
		if gunner.parts.has(arm):
			var tr: Transform3D = gunner.rest[arm]
			var reach := 1.6 + (0.94*insert if arm == "Arm_L" else 0.51)*lift
			tr.basis = Basis.from_euler(Vector3(reach, -0.71 if arm == "Arm_L" else 0.08, 0)) * tr.basis
			gunner.parts[arm].transform = tr
	if old < 4.6 and loading >= 4.6:
		Audio.play_at("ak_reload", gunner.global_position, 2)
	Game.hud.set_objective_sub("Перезарядка   %.1f с" % (RELOAD-loading) if loading < 6.5 else "Прицелилась! Уклоняйся!")
	if loading >= RELOAD:
		var start := tube.to_global(Vector3.FORWARD*0.95)
		if not _trace(tube.global_position, aim).is_empty():
			Game.hud.set_objective_sub("Ты в укрытии. Гранатомёт заряжен")
			return
		target = aim
		loading = 0
		round_mesh.hide()
		missile.global_position = start
		missile.look_at(target)
		missile.show()
		exhaust.global_position = start
		exhaust.emitting = true
		Audio.play("rocket_launch", 0, 0)
		Effects.sparks(start, -tube.global_basis.z)


func _trace(a: Vector3, b: Vector3, mask := Game.LAYER_WORLD | Game.LAYER_PROP | Game.LAYER_VEHICLE) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, mask))


func _fly(dt: float) -> void:
	var a := missile.global_position
	var b := a.move_toward(target, 19*dt)
	var hit := _trace(a, b, Game.LAYER_WORLD | Game.LAYER_PROP | Game.LAYER_VEHICLE | Game.LAYER_PLAYER)
	missile.global_position = hit.get("position", b)
	exhaust.global_position = missile.global_position
	if hit.is_empty() and not b.is_equal_approx(target):
		return
	var at := missile.global_position
	missile.hide()
	exhaust.emitting = false
	Audio.play_at("explosion_big", at, 2)
	Effects.sparks(at, Vector3.UP)
	var fire := FX.plume(self, Color("ff6017"), 0.84, 3.9, 0.64, 28, true)
	fire.global_position = at
	fire.spread = 112
	fire.one_shot = true
	fire.explosiveness = 0.95
	fire.finished.connect(fire.queue_free)
	fire.emitting = true
	var chest := player.global_position + Vector3.UP*0.72
	var dist := at.distance_to(chest)
	player.add_trauma(clampf(1-dist/10, 0, 1))
	if dist < 2.65 and _trace(at + missile.global_basis.z*0.08, chest).is_empty() and not player.is_invulnerable():
		player.kill("rocket", gunner)


func mourn(finished: Callable) -> void:
	set_physics_process(false)
	Game.hud._obj_panel.hide()   # "kill the granny with the launcher" is done
	round_mesh.hide()
	missile.hide()
	exhaust.emitting = false
	if is_instance_valid(tube):
		tube.hide()
	Audio.play("sonya_farewell", -8, 0)
	Audio.music_mute()
	Dialogue.play(self, ["rescue_grief", "rescue_goodbye"], func():
		Audio.music_unmute(2.4)
		# Keep the wreck in the square when the route advances.
		car.reparent(player.get_parent())
		finished.call()
	)
