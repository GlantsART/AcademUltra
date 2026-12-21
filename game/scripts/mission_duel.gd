extends Node
## The ride hands off here only once Anton reaches the front steps.
const Duel := preload("res://scripts/duel.gd")
const View := preload("res://scripts/duel_view.gd")
const M := Duel.Move
const R := Duel.Result
const RADIUS := 5.45
const CROWD := 38
const SOAK_TIME := 3.0
const LINES := ["anton_duel_1", "anton_duel_2", "anton_duel_3"]
enum Stage { INTRO, FIGHT, DOWN, RUSH, LOST }
var stage := Stage.INTRO
var player: Player
var center: Vector3
var front: Vector3
var boss: Granny
var ring: Array[Granny] = []
var duel := Duel.new()
var view := View.new()
var time := 0.0
var soaked := 0.0
var dodge_dir := Vector3.ZERO
var kick := false
var next_shove := 0.0
var dialogue_done := false
var _feedback := 0.0


func begin(d: Director, at: Vector3, toward: Vector3, skip: bool) -> void:
	player = d.player
	center = at
	front = toward
	player.controls_enabled = false
	player.duel = self
	player.velocity = Vector3.ZERO
	player._dash_t = 0
	player._set_crouched(false)
	player.dash_charges = Player.DASH_CHARGES
	player.global_position = center - front * 1.4
	player.set_look(atan2(-front.x, -front.z), 0.04)
	player.weapons.set_holstered(true)
	player.piss.soaked.connect(_on_soaked)
	player.camera.add_child(view)
	view.visible = false
	Game.hud.set_prompt("")
	Game.hud.set_objective("Засада у Дома учёных")
	Game.hud.set_objective_sub("")
	Audio.play("granny_scream_2", 0, 0.05)
	for i in CROWD:
		var g := d.spawn_granny(_spot(i, 0.0), 0, Granny.S.AMBUSH)
		g.set_physics_process(false)
		g.look_at(center)
		ring.append(g)
	boss = d.spawn_granny(center + front * 8.4, 3, Granny.S.AMBUSH)
	var prop := Models.find(boss.model, "Weapon")
	if prop:
		prop.visible = false
	boss.model.scale = Vector3.ONE * 1.13
	boss.set_physics_process(false)
	boss.look_at(center)
	if skip:
		_form(1.0, 0.0)
		_fight()
	else:
		Dialogue.play(self, LINES, func(): dialogue_done = true)


func _spot(i: int, t: float) -> Vector3:
	# Two files pour out past the champion and split around Anton.
	var sign_side := -1.0 if i % 2 else 1.0
	var order := floori(i / 2.0)
	var a := (order + 0.5) * TAU / CROWD
	var start := center + front * (8.2 + (order % 4) * 1.12) + front.cross(Vector3.UP) * sign_side * (1.2 + floorf(order / 4.0) * 1.14)
	start.y = 0.48
	var radial := front.rotated(Vector3.UP, -sign_side * lerpf(0.48 + a * 0.27, a, t))
	return start.lerp(center + radial * (RADIUS + 0.62), smoothstep(0.0, 0.48, t))


func _form(t: float, dt: float) -> void:
	for i in ring.size():
		var g := ring[i]
		var pos := _spot(i, t)
		var travel := pos - g.global_position
		g.global_position = pos
		if t == 1:
			g.look_at(center)
		else:
			g._face(travel if t < 0.85 else center - pos, dt * 8)
		g._animate(dt, 3.2 if travel.length_squared() > 0.00001 else 0.0)
	boss.global_position = center + front * lerpf(8.4, 1.65, smoothstep(0.0, 1.0, t))
	boss._animate(dt, 2.0 if t < 1.0 else 0.0)


func _fight() -> void:
	stage = Stage.FIGHT
	time = 0
	player.controls_enabled = true
	player.set_look(atan2(-front.x, -front.z), -0.105)
	view.visible = true
	Game.hud.set_objective("Один на один")
	Game.hud.set_objective_sub("ЛКМ  Удар · зажми и отпусти для пробития\nПКМ  Блок     Колесо  Пинок\nShift  Уклонение → ЛКМ  Контрудар")
	Game.hud.duel_health(duel.hero.hp)
	Audio.play("granny_cackle_1", 0.0)
	Game.hud.flash_message("БОЙ!", 0.65)


func wants_ambient() -> bool:
	return false


func arrow_hidden() -> bool:
	return true


func interact() -> bool:
	return true


func tick(_delta: float) -> void:
	pass  # The player advances the encounter in physics steps, before the guns.


func handle_input(event: InputEvent) -> void:
	if stage == Stage.FIGHT and event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			kick = true


func step(dt: float) -> void:
	time += dt
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish := player.global_basis * Vector3(input.x, 0, input.y)
	match stage:
		Stage.INTRO:
			_form(minf(1.0, time / (1.8 if dialogue_done else 6.0)), dt)
			if dialogue_done and time >= 1.8:
				_fight()
		Stage.FIGHT:
			_box(dt, wish)
		Stage.DOWN:
			_finish_step(dt, wish)
	if not player.is_dead:
		player._bob_t += dt * wish.length() * 4.0
		player._update_camera(dt, wish.length() * 3.0, input)
	if stage in [Stage.FIGHT, Stage.DOWN]:
		for i in ring.size():
			View.spectator(ring[i], dt, time + i * 1.73, player.global_position)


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
	h.advance(dt)
	b.advance(dt)
	player.dash_charges = minf(Player.DASH_CHARGES, player.dash_charges + dt / Player.DASH_REGEN)
	var dash := Input.is_action_just_pressed("dash") and player.dash_charges >= 1 and not Input.is_action_pressed("jump")
	duel.command(Input.is_action_just_pressed("fire"), Input.is_action_pressed("fire"),
		Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT), kick, dash)
	kick = false
	if h.action == M.DODGE and h.age == 0:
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
	duel.decide(dt, dist)
	var forward := clampf((dist - 1.46) * 4.5, -2.6, 4.45)
	var side := duel.sidestep * 0.92
	if b.action == M.DODGE:
		side = duel.dash_side * (5.3 if b.age < 0.19 else 0.0)
		forward = 0.0
	elif not b.ready():
		forward = 0.0 if b.action == M.STUN else clampf(forward, -0.75, 1.25)
		side = 0.0
	var walk := dir * forward + dir.cross(Vector3.UP) * side + b.push
	var pos := boss.global_position + walk * dt
	if dist < 1.02:
		pos -= dir * (1.02 - dist)
	boss.global_position = center + (pos - center).limit_length(RADIUS - 0.2)
	dist = Director._flat_dist(boss.global_position, player.global_position)
	boss.look_at(boss.global_position + dir)
	View.opponent(boss, b, dt, walk.length())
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
			hint = "ЛКМ   КОНТРУДАР"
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
		return
	target.push = dir * (5.8 if a.action == M.KICK else 4.2 if a.action == M.HEAVY else 2.4)
	Audio.play(Audio.pick("hit_flesh", 3), 1.0)
	if result in [R.BREAK, R.RIPOSTE]:
		Game.hud.set_prompt("БЛОК ПРОБИТ" if result == R.BREAK else "КОНТРУДАР!")
		_feedback = 0.38
	if target == duel.hero:
		player.add_trauma(0.64)
		Game.hud.blood_splash(0.28)
		Game.hud.duel_health(target.hp)
	else:
		player.add_trauma(0.2)
		Game.hud.hit_marker()


func _lose() -> void:
	stage = Stage.LOST
	view.visible = false
	player.fail("плесень отправила вас с спячку")
	var tw := player.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(player.head, "position:y", 0.21, 0.68)
	tw.parallel().tween_property(player.camera, "rotation:z", 1.33, 0.72)
	tw.tween_callback(func(): Audio.play("land", 0))


func _down() -> void:
	stage = Stage.DOWN
	time = 0
	view.visible = false
	Game.hud.duel_health(0)
	Game.hud.set_objective("обоссыте бабку на F (обязательно)")
	Game.hud.set_objective_sub("Направь струю на лежащую бабку")
	Game.hud.set_prompt("")
	Audio.play("granny_death_1", -3.0)
	boss.state = Granny.S.DEAD
	boss.collision_layer = 0
	Game.director.untrack_granny(boss)
	# Keep her real hitboxes with the fallen limbs. No automatic corpse timer.
	if (boss.global_position + boss.global_basis.z * 1.9).distance_to(center) > RADIUS:
		boss.look_at(boss.global_position + (boss.global_position - center))
	for part in boss.parts:
		boss.parts[part].transform = boss.rest[part]
	var tw := boss.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(boss.model, "rotation:x", PI / 2, 0.56)
	tw.parallel().tween_property(boss.model, "position:y", 0.24, 0.56)
	tw.tween_callback(func(): Audio.play("land", -1))


func _on_soaked(g: Granny, dt: float) -> void:
	if stage == Stage.DOWN and g == boss and time >= 0.56:
		soaked += dt
		Game.hud.set_objective_sub("Удерживай F   ·   %d%%" % mini(100, roundi(100 * soaked / SOAK_TIME)))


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
	player.piss.stop()
	player.weapons.set_holstered(false)
	player.duel = null
	stage = Stage.RUSH
	Game.hud.set_objective("Отбивайся от толпы!")
	Game.hud.set_objective_sub("")
	Game.hud.flash_message("БАБКИ В ЯРОСТИ!", 1.5)
	Audio.play("granny_scream_4", 4.0)
	Audio.play("granny_scream_1", 2.0)
	for g in ring:
		g.state = Granny.S.CHASE
		g.leash = INF
		g.arena = true
		g.set_physics_process(true)
	ring.clear()
