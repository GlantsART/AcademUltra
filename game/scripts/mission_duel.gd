extends Node
## The ride hands off here only once Anton reaches the front steps.
const Duel := preload("res://scripts/duel.gd")
const View := preload("res://scripts/duel_view.gd")
const Rig := preload("res://scripts/duel_rig.gd")
const Board := preload("res://scripts/duel_hud.gd")
const SonyaRescue := preload("res://scripts/sonya_rescue.gd")
const Rage := preload("res://scripts/mission_rage.gd")
const M := Duel.Move
const R := Duel.Result
const RADIUS := 5.45
const CROWD := 38
const SOAK_TIME := 3.0
const DASH_WAIT := 0.3   # a dash pressed this much too early still comes
const JOLT := {M.JAB: 0.6, M.KICK: 0.8, M.HEAVY: 1.0, M.COUNTER: 1.0}   # how hard her blows rock the view
const LINES := ["anton_duel_1", "anton_duel_2", "anton_duel_3"]
enum Stage { APPROACH, SHOOT, PUSH, FALL, INTRO, FIGHT, DOWN, RUSH, LAUNCHER, GRIEF, RAGE, LOST }
var rescue: SonyaRescue
var rage: Rage
var stage := Stage.APPROACH
var director: Director
var wave: Array[Granny] = []
var rear: Array[Granny] = []
var shove_from: Vector3
var shove_dir: Vector3
var start_yaw: float
var start_pitch: float
const REQUIRED := 3
var player: Player
var center: Vector3
var front: Vector3
var boss: Granny
var rig: Rig
var ring: Array[Granny] = []
var duel := Duel.new()
var view := View.new()
var board: Board
var time := 0.0
var soaked := 0.0
var dodge_dir := Vector3.ZERO
var kick := false
var next_shove := 0.0
var dialogue_done := false
var _feedback := 0.0
var _phase := 1
var _dash_wait := 0.0
var _jolt := 0.0
var _jolt_t := 0.0
var _jolt_side := 1.0


func begin(d: Director, at: Vector3, toward: Vector3, skip: bool) -> void:
	player = d.player
	center = at
	front = toward
	director = d
	Game.hud.set_prompt("")
	if skip:
		_take_control()
		_surround()
		_fight()
		return
	Game.hud.set_objective("Подойди к дверям Дома учёных")
	Game.hud.set_objective_sub("")
	d._marker.global_position = goal() + Vector3.UP * 40
	d._marker.visible = true


func goal() -> Vector3:
	if rage:
		return rage.wreck.global_position
	if stage == Stage.LAUNCHER and is_instance_valid(rescue.gunner):
		return rescue.gunner.global_position
	return center + front * 12.3


func tick(delta: float) -> void:
	if stage == Stage.APPROACH and Director._flat_dist(player.global_position, goal()) < 2.2:
		stage = Stage.SHOOT
		director._marker.visible = false
		Game.hud.set_objective("Обернись! Отстреливайся со ступеней")
		Audio.play("granny_scream_2", 1.0)
		# Stagger the street arrivals and keep each flank on its side until the steps.
		var depths: Array[int] = [10, 14, 8, 12, 9, 15, 11, 7, 13, 10]
		for i in Game.crowd(depths.size()):
			# On a harder level the extra ones make a second row, in every other lane.
			var column := i if i < depths.size() else (i - depths.size()) * 2
			var lane := (column - 4.5) * 2.45
			var pos := center - front * (depths[column] + (4 if i >= depths.size() else 0)) + front.cross(Vector3.UP) * lane
			var g := director.spawn_granny(pos)
			g._flank = lane / 12.0
			g._flank_t = 6.0
			g.leash = INF
			g.speed = randf_range(3.1, 3.8)
			g.look_at(player.global_position * Vector3(1, 0, 1))
			wave.append(g)
	if stage == Stage.SHOOT:
		var kills := 0
		for g in wave:
			if not is_instance_valid(g) or not g.is_alive():
				kills += 1
		Game.hud.set_objective_sub("Бабок повержено   %d / %d" % [mini(kills, REQUIRED), REQUIRED])
		if kills >= REQUIRED:
			_take_control()
			_push()
	elif stage == Stage.LAUNCHER:
		if not is_instance_valid(rescue.gunner) or not rescue.gunner.is_alive():
			stage = Stage.GRIEF
			rescue.mourn(func(): start_rage(rescue.car))
	elif rage:
		rage.tick(delta, stage == Stage.RAGE)


func start_rage(wreck: Node3D) -> void:
	stage = Stage.RAGE
	if not Game.respawn.is_empty():
		Game.respawn["rage"] = true   # a death from here on does not replay the duel
	if not view.is_inside_tree():
		player.camera.add_child(view)
	view.hide()
	rage = Rage.new()
	add_child(rage)
	rage.begin(director, wreck, view)


func _take_control() -> void:
	player.controls_enabled = false
	player.duel = self
	player.velocity = Vector3.ZERO
	player._dash_t = 0
	player._set_crouched(false)
	player.dash_charges = Player.DASH_CHARGES
	player.weapons.set_holstered(true)
	player.piss.soaked.connect(_on_soaked)
	player.camera.add_child(view)
	view.visible = false


func _push() -> void:
	stage = Stage.PUSH
	time = 0
	shove_from = player.global_position
	shove_dir = player.forward()
	start_yaw = player._yaw
	start_pitch = player._pitch
	Game.hud.set_objective("Сзади!")
	Game.hud.set_objective_sub("")
	for g in wave:
		if is_instance_valid(g) and g.is_alive():
			g.set_physics_process(false)
	for i in range(-1, 2):
		var pos := shove_from - shove_dir * 1.82 + player.global_basis.x * i * 1.08
		var g := director.spawn_granny(pos, 0, Granny.S.AMBUSH)
		g.set_physics_process(false)
		g.look_at(shove_from)
		rear.append(g)
	Audio.play_at("granny_cackle_2", rear[1].global_position + Vector3.UP, 3)


func _fall(dt: float) -> void:
	if stage == Stage.PUSH:
		# Look over the shoulder, hold the attackers in view, then recoil into the fall.
		var glance := smoothstep(0.06, 0.47, time)
		player.set_look(start_yaw + PI * glance, lerpf(start_pitch, -0.18, glance))
		player.camera.rotation.z = -0.1 * sin(PI * glance)
		for i in rear.size():
			var g := rear[i]
			var reach := 0.74 + absf(i - 1) * 0.68
			var step_size := minf(dt * (0.65 if time < 0.6 else 3.7), maxf(g.global_position.distance_to(shove_from) - reach, 0.0))
			g.global_position = g.global_position.move_toward(shove_from, step_size)
			g._animate(dt, 3.2)
			var thrust := smoothstep(0.54, 0.8, time)
			for arm in ["Arm_L", "Arm_R"]:
				var tr: Transform3D = g.rest[arm]
				tr.basis = Basis(Vector3.RIGHT, 0.57 + thrust*1.23) * tr.basis
				g.parts[arm].transform = tr
		if time < 0.84:
			return
		stage = Stage.FALL
		time = 0
		player.add_trauma(0.8)
		Audio.play("hit_flesh_2", 3)
	var drop := smoothstep(0.0, 0.48, time)
	var up := smoothstep(1.18, 2.38, time)
	# Brief blackout masks the transition from the steps to the snowy circle.
	Game.hud._overlay.color.a = smoothstep(0.38, 0.49, time) * (1.0 - smoothstep(0.98, 1.36, time))
	if not boss:
		player.velocity = shove_dir * 5.0 + Vector3.DOWN
		player.move_and_slide()
		if time >= 0.5:
			Audio.play("land", 2)
			for g in wave + rear:
				if is_instance_valid(g):
					g.queue_free()
			wave.clear()
			rear.clear()
			_surround()
	var yaw := lerp_angle(start_yaw, atan2(-front.x, -front.z), smoothstep(0.54, 1.15, time))
	yaw += PI * (1.0 - smoothstep(0.0, 0.34, time))
	player.set_look(yaw, lerpf(lerpf(-0.18, -1.53, drop), -0.08, up))
	player.head.position.y = lerpf(Player.EYE_HEIGHT, 0.16, drop - up)
	player.camera.rotation.z = 0.22 * (drop - up)
	if time >= 2.38:
		stage = Stage.INTRO
		Game.hud.set_objective("Засада у Дома учёных")
		Dialogue.play(self, LINES, func(): dialogue_done = true)


func _surround() -> void:
	player.global_position = center - front * 1.4
	player.velocity = Vector3.ZERO
	for i in CROWD:
		var pos := center + front.rotated(Vector3.UP, TAU * (i + 0.5) / CROWD) * (RADIUS + 0.62)
		var g := director.spawn_granny(pos, 0, Granny.S.AMBUSH)
		g.set_physics_process(false)
		g.look_at(center)
		ring.append(g)
	boss = director.spawn_granny(center + front * 1.65, 3, Granny.S.AMBUSH)
	var prop := Models.find(boss.model, "Weapon")
	if prop:
		prop.visible = false
	boss.model.scale = Vector3.ONE * 1.13
	boss.set_physics_process(false)
	boss.look_at(center)
	rig = Rig.new(boss)


func _fight() -> void:
	stage = Stage.FIGHT
	time = 0
	player.controls_enabled = true
	player.set_look(atan2(-front.x, -front.z), -0.105)
	view.visible = true
	Game.hud._obj_panel.hide()   # the cards take its place, the bar says who to beat
	board = Board.new()
	Game.hud.root.add_child(board)
	Game.hud.root.move_child(board, 0)
	_show_health()
	Game.hud.duel_health(duel.hero.hp)
	Audio.play("granny_cackle_1", 0.0)
	Game.hud.flash_message("БОЙ!", 0.65)


func _show_health() -> void:
	board.health(duel.rival.hp, Duel.RIVAL_HP)
	if _phase == 1 and duel.phase() == 2 and duel.rival.hp > 0:
		_phase = 2
		board.rage()
		Game.hud.flash_message("БАБКА РАЗОЗЛИЛАСЬ!", 1.3)
		Audio.play("granny_cackle_1", 2.0)


func wants_ambient() -> bool:
	return false


func arrow_hidden() -> bool:
	return stage not in [Stage.APPROACH, Stage.LAUNCHER]


func interact() -> bool:
	return true


func handle_input(event: InputEvent) -> void:
	if stage == Stage.FIGHT and is_kick(event):
		kick = true


## The kick has its own key, a turn of the wheel does the same.
static func is_kick(event: InputEvent) -> bool:
	return event.is_action_pressed("kick") or (event is InputEventMouseButton and event.pressed
		and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN])


func step(dt: float) -> void:
	time += dt
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish := player.global_basis * Vector3(input.x, 0, input.y)
	match stage:
		Stage.RUSH:
			if rescue.advance(dt):
				stage = Stage.LAUNCHER
				player.duel = null
				player.controls_enabled = true
				player.weapons.set_holstered(false)
				Game.hud.set_objective("Убей бабку с гранатомётом")
			return
		Stage.PUSH, Stage.FALL:
			_fall(dt)
			return
		Stage.INTRO:
			rig.talk(dt)
			if dialogue_done:
				_fight()
		Stage.FIGHT:
			_box(dt, wish)
		Stage.DOWN:
			rig.fall(dt)
			_finish_step(dt, wish)
	if not player.is_dead:
		player._bob_t += dt * wish.length() * 4.0
		player._update_camera(dt, wish.length() * 3.0, input)
		_rock(dt)
	if stage in [Stage.INTRO, Stage.FIGHT, Stage.DOWN]:
		for i in ring.size():
			View.spectator(ring[i], dt, time + i * 1.73, player.global_position)


## Her blow rocks the head: thrown back and aside at once, swings to rest in 0.4 s. The aim stays where it was.
func _rock(dt: float) -> void:
	player.camera.rotation.x = 0.07 * _jolt * cos(_jolt_t * 42.0)
	player.camera.rotation.y = 0.05 * _jolt * _jolt_side * cos(_jolt_t * 34.0)
	_jolt_t += dt
	_jolt = maxf(_jolt - dt * 2.5, 0.0)


func _shake(power: float) -> void:
	_jolt = maxf(_jolt, power)
	_jolt_t = 0.0
	_jolt_side = -_jolt_side
	player.camera.rotation.z += 0.08 * power * _jolt_side   # _update_camera levels it again


func _move_player(v: Vector3, dt: float) -> void:
	player.velocity = v + Vector3.DOWN
	player.move_and_slide()
	var offset := (player.global_position - center) * Vector3(1, 0, 1)
	next_shove -= dt
	if offset.length() > RADIUS:
		var n := offset.normalized()
		player.global_position = center + n * (RADIUS - 0.12)
		duel.hero.push = -n * 7.8
		dodge_dir = Vector3.ZERO
		if next_shove <= 0:
			next_shove = 0.43
			player.add_trauma(0.35)
			Audio.play("granny_cackle_2", -5.0)
			Audio.play("door_bang", -9.0)


func _box(dt: float, wish: Vector3) -> void:
	var h := duel.hero
	var b := duel.rival
	var tempo := duel.tempo()
	h.advance(dt)
	b.advance(dt * tempo)
	player.dash_charges = minf(Player.DASH_CHARGES, player.dash_charges + dt / Player.DASH_REGEN)
	_dash_wait -= dt
	if Input.is_action_just_pressed("dash") and not Input.is_action_pressed("jump"):
		_dash_wait = DASH_WAIT
	var dash := _dash_wait > 0.0 and player.dash_charges >= 1
	duel.command(Input.is_action_just_pressed("fire"), Input.is_action_pressed("fire"),
		Input.is_action_pressed("block"), kick, dash)
	kick = false
	if h.age == 0:   # begun in this step
		board.done(h.action)
	if h.action == M.DODGE and h.age == 0:
		_dash_wait = 0.0
		player.dash_charges -= 1
		dodge_dir = wish.normalized() if wish.length() > 0.1 else player.global_basis.x
		Audio.play("dash", -5.0)
	var speed := 3.45 if h.action == M.IDLE else 1.75
	var velocity := wish * speed
	if h.action == M.STUN:
		velocity = Vector3.ZERO
	elif h.action == M.DODGE:
		velocity = dodge_dir * (6.0 if h.age < 0.18 else 0.0)
	_move_player(velocity + h.push, dt)
	var to := (player.global_position - boss.global_position) * Vector3(1, 0, 1)
	var dist := to.length()
	var dir := to.normalized() if dist > 0.001 else -front
	duel.decide(dt * tempo, dist)
	var forward := clampf((dist - 1.46) * 4.5, -2.6, 4.45)
	var side := duel.sidestep * 0.92
	if b.action == M.DODGE:
		side = duel.dash_side * (5.3 if b.age < 0.19 else 0.0)
		forward = 0.0
	elif not b.ready():
		forward = 0.0 if b.action == M.STUN else clampf(forward, -0.75, 1.25)
		side = 0.0
	var walk := (dir * forward + dir.cross(Vector3.UP) * side) * tempo + b.push
	var pos := boss.global_position + walk * dt
	if dist < 1.02:
		pos -= dir * (1.02 - dist)
	boss.global_position = center + (pos - center).limit_length(RADIUS - 0.2)
	dist = Director._flat_dist(boss.global_position, player.global_position)
	boss.look_at(boss.global_position + dir)
	rig.fight(b, dt, walk, player.eye_position())
	view.pose(dt, h)
	var face := (-player.global_basis.z).dot(-dir) > 0.55 and absf(player._pitch) < 1.12
	if h.strikes():
		_hit(h, b, dist, face or h.action == M.COUNTER, -dir)
	if b.strikes() and b.hp > 0:
		_hit(b, h, dist, true, dir)
	_feedback -= dt
	if _feedback <= 0:
		var hint := ""
		if h.counter > 0:
			hint = "{fire}   КОНТРУДАР"
		elif h.action == M.CHARGE:
			hint = "ПРОБИТИЕ!" if h.age >= Duel.CHARGE_TIME else "ЗАМАХ   %d%%" % (100 * h.age / Duel.CHARGE_TIME)
		elif b.action == M.CHARGE:
			hint = "ТЯЖЁЛЫЙ УДАР!"
		elif b.action == M.GUARD:
			hint = "СОПЕРНИЦА В БЛОКЕ"
		elif h.action == M.GUARD:
			hint = "БЛОК"
		Game.hud.set_prompt(hint)
	if h.hp <= 0:
		_lose()
	elif b.hp <= 0:
		_down()


func _hit(a: Duel.Fighter, target: Duel.Fighter, dist: float, face: bool, dir: Vector3) -> void:
	var result := duel.contact(a, target, dist, face)
	if result == R.MISS or result == R.EVADE:
		Audio.play("sword_slash", -10.0)
		if result == R.EVADE:
			_feedback = 0
		return
	if result == R.BLOCK:
		Audio.play("door_bang", -10)
		target.push = dir * (5.0 if a.action == M.KICK else 2.2)
		if target == duel.hero:
			_shake(0.3)
		return
	target.push = dir * (5.8 if a.action == M.KICK else 4.2 if a.action == M.HEAVY else 2.4)
	Audio.play(Audio.pick("hit_flesh", 3), 1.0)
	if result in [R.BREAK, R.RIPOSTE]:
		Game.hud.set_prompt("БЛОК ПРОБИТ" if result == R.BREAK else "КОНТРУДАР!")
		_feedback = 0.38
	if target == duel.hero:
		var power: float = JOLT[a.action]
		_shake(power)
		player.add_trauma(0.64)
		Game.hud.blood_splash(0.12 + 0.16 * power)
		Game.hud.duel_health(target.hp)
	else:
		player.add_trauma(0.2)
		Game.hud.hit_marker()
		_show_health()


func _lose() -> void:
	stage = Stage.LOST
	board.queue_free()
	view.visible = false
	player.camera.rotation.x = 0.0
	player.camera.rotation.y = 0.0
	player.fail("плесень отправила вас с спячку")
	var tw := player.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(player.head, "position:y", 0.21, 0.68)
	tw.parallel().tween_property(player.camera, "rotation:z", 1.33, 0.72)
	tw.tween_callback(func(): Audio.play("land", 0))


func _down() -> void:
	stage = Stage.DOWN
	board.queue_free()
	Achievements.unlock(&"duel")
	time = 0
	view.visible = false
	Game.hud.duel_health(0)
	Game.hud.set_objective("обоссыте бабку на {piss} (обязательно)")
	Game.hud.set_objective_sub("Направь струю на лежащую бабку")
	Game.hud.set_prompt("")
	Audio.play("granny_death_1", -3.0)
	boss.state = Granny.S.DEAD
	boss.collision_layer = 0
	Game.director.untrack_granny(boss)
	# Keep her real hitboxes with the fallen limbs. No automatic corpse timer.
	if (boss.global_position + boss.global_basis.z * 1.9).distance_to(center) > RADIUS:
		boss.look_at(boss.global_position + (boss.global_position - center))
	var tw := boss.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(boss.model, "rotation:x", PI / 2, 0.56)
	tw.parallel().tween_property(boss.model, "position:y", 0.24, 0.56)
	tw.tween_callback(func(): Audio.play("land", -1))


func _on_soaked(g: Granny, dt: float) -> void:
	if stage == Stage.DOWN and g == boss and time >= 0.56:
		soaked += dt
		Game.hud.set_objective_sub("Удерживай {piss}   ·   %d%%" % mini(100, roundi(100 * soaked / SOAK_TIME)))


func _finish_step(dt: float, wish: Vector3) -> void:
	duel.hero.advance(dt)
	_move_player(wish * 3.1 + duel.hero.push, dt)
	if time >= 0.56 and Input.is_action_pressed("piss"):
		player.piss.advance(dt, player._eye_y, player.camera)
	else:
		player.piss.stop()
		player.weapons.visible = false
	if soaked < SOAK_TIME:
		return
	_rush()


func _rush() -> void:
	player.piss.stop()
	player.weapons.set_holstered(true)   # stop() has taken them out
	player.controls_enabled = false
	player.velocity = Vector3.ZERO
	stage = Stage.RUSH
	Game.hud.hide_gameplay()
	Game.hud.set_objective_sub("")
	rescue = SonyaRescue.new()
	add_child(rescue)
	rescue.begin(director, center, front, ring)
