extends Node
## godot --headless --fixed-fps 60 --path game res://tests/mission_duel.tscn [-- --lose]
const TestExit := preload("res://tests/test_exit.gd")
const Encounter := preload("res://scripts/mission_duel.gd")
const Duel := preload("res://scripts/duel.gd")
const M := Duel.Move
const R := Duel.Result
var errors := 0


func _ready() -> void:
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
	print("PASS " if ok else "FAIL ", message)


func wait_frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func rules() -> void:
	var d := Duel.new()
	var h := d.hero
	var b := d.rival
	d.command(false, false, true, false, false)
	b.start(M.JAB, 0.4)
	check(d.contact(b, h, 1.5, true) == R.BLOCK and h.hp == 100, "guard stops jab")
	b.start(M.HEAVY, 0.14)
	check(d.contact(b, h, 1.5, true) == R.BREAK and h.hp < 100, "heavy breaks guard")
	h.start(M.IDLE)
	d.command(true, true, false, false, false)
	h.advance(0.73)
	d.command(false, false, false, false, false)
	b.start(M.GUARD)
	check(h.action == M.HEAVY and d.contact(h, b, 1.5, true) == R.BREAK, "hold and release")
	h.start(M.CHARGE)
	b.start(M.KICK, 0.4)
	d.contact(b, h, 1.5, true)
	check(h.action == M.STUN, "kick interrupts wind-up")
	h.advance(0.2)
	d.command(false, true, false, false, false)
	check(h.action == M.CHARGE and h.age == 0.0, "the button still held: a broken wind-up begins again")
	h.start(M.JAB, 0.14)
	d.command(true, true, false, false, false)
	h.advance(0.6)
	d.command(false, true, false, false, false)
	check(h.action == M.CHARGE, "pressed during the last punch and held: the wind-up begins after it")
	h.start(M.CHARGE)
	h.dodge_cd = 0.0
	d.command(false, true, false, false, true)
	check(h.action == M.DODGE, "a dash breaks off the wind-up")
	h.start(M.KICK, 0.28)
	h.dodge_cd = 0.0
	d.command(false, false, false, false, true)
	check(h.action == M.KICK, "no dash before the blow has landed")
	h.landed = true
	d.command(false, false, false, false, true)
	check(h.action == M.DODGE, "a dash cuts short the recovery of a blow")
	h.dodge_cd = 0.0
	h.start(M.DODGE)
	h.counter = 0.3
	h.advance(0.32)
	h.counter = 0.1
	d.command(false, true, false, false, false)
	check(h.action != M.CHARGE, "a held button does not waste the counter")
	h.start(M.IDLE)
	h.counter = 0.0
	h.start(M.DODGE)
	h.advance(0.1)
	b.start(M.KICK, 0.45)
	check(d.contact(b, h, 1.5, true) == R.EVADE, "timed dodge")
	d.command(true, true, false, false, false)
	b.start(M.GUARD)
	check(h.action == M.COUNTER and d.contact(h, b, 1.5, true) == R.RIPOSTE, "counter ignores guard")
	h.start(M.DODGE)
	h.advance(0.21)
	b.start(M.JAB, 0.3)
	check(d.contact(b, h, 1.5, true) == R.HIT, "early dodge gets punished")
	var last := M.IDLE
	var moves := {}
	for i in 6000:
		b.advance(0.0167)
		d.decide(0.0167, 1.65)
		if b.strikes():
			if last == b.action:
				check(false, "repeated strike")
				break
			last = b.action
			moves[last] = true
			b.landed = true
	check(moves.size() == 3, "AI uses all three attacks")
	for half in [1, 2]:
		b.hp = Duel.RIVAL_HP if half == 1 else Duel.RIVAL_HP / 2
		b.start(M.IDLE)
		var dodges := 0
		for i in 6000:
			b.advance(0.0167 * d.tempo())
			d.decide(0.0167 * d.tempo(), 1.65)
			b.landed = b.landed or b.strikes()
			dodges += int(b.action == M.DODGE and b.age == 0.0)
			if i % 40 == 0:   # Anton keeps punching: that is what she dodges
				h.start(M.JAB, 0.3)
			h.advance(0.0167)
		check(d.phase() == half and (d.tempo() < 1.0) == (half == 1) and (dodges == 0) == (half == 1), "phase %d: %d dodges" % [half, dodges])


func run() -> void:
	seed(111)
	rules()
	var d := Game.director as Director
	var p := Game.player as Player
	d.skip_intro(6)
	var wp: Dictionary = d.map.waypoints[6]
	var center := MapBuilder.v3(wp.pos)
	var door := MapBuilder.v3(wp.door)
	var world := (d.map as AkademMap).world
	check(world.in_building(door + center.direction_to(door) * 2.0, 0.2), "foyer has walls")
	check(not world.in_building(door - center.direction_to(door) * 3.0, 0.2), "canopy leaves passage")
	d.scooter.global_position = center
	p.ride(d.scooter)
	await wait_frames(5)
	var m := d.mission as Encounter
	check(m != null and p.vehicle == null and m.stage == Encounter.Stage.APPROACH, "ride -> ambush")
	if not m:
		TestExit.quit(get_tree(), 1, p)
		return
	p.global_position = m.goal() + Vector3.UP * 0.5
	p.set_look(atan2(m.front.x, m.front.z), -0.045)
	await wait_frames(5)
	check(m.wave.size() == 10 and not p.duel and p.weapons.visible, "armed defence at entrance")
	check(m.wave.front().global_position.distance_to(m.wave.back().global_position) > 19.0, "attackers spread across the street")
	await wait_frames(55)
	check(m.wave.front().global_position.distance_to(m.wave.back().global_position) > 14.0, "flanks stay apart on the run")
	var facing := p.forward()
	for i in 3:
		m.wave[i].take_hit("Head", 1000, Vector3.FORWARD, m.wave[i].global_position + Vector3.UP)
	await wait_frames(39)
	check(m.stage == Encounter.Stage.PUSH and p.forward().dot(facing) < -0.95 and m.rear.size() == 3, "Anton sees attackers before the shove")
	check(m.rear.all(func(g): return not p.camera.is_position_behind(g.global_position + Vector3.UP)), "all three attackers in front of the turned camera")
	await wait_frames(55)
	check(m.stage == Encounter.Stage.FALL and p.head.position.y < 0.3 and m.ring.size() == Encounter.CROWD, "pushed face down and surrounded")
	await wait_frames(110)
	check(Game.hud.subtitle_text().contains("СТОЙТЕ"), "Anton interrupts the crowd")
	for c in m.get_children():
		if c is Dialogue:
			for i in 4:
				if is_instance_valid(c):
					c._t = 0.0
					await get_tree().process_frame
	await wait_frames(120)
	check(m.stage == Encounter.Stage.FIGHT and p.duel == m and not p.weapons.visible, "fight starts")
	check(m.board.amount.text == "300 / 300" and not Game.hud._obj_panel.visible, "opponent health visible")
	var bar := (m.board.title.get_parent() as Control).get_global_rect()
	check(absf(bar.get_center().x - p.get_viewport().get_visible_rect().size.x * 0.5) < 1.0 and not bar.intersects(m.board.cards.get_global_rect())
		and m.board.cards.get_child_count() == 5, "her bar in the middle of the top, clear of the cards")
	# Test clean hits independently of the AI's randomly chosen guard or dodge.
	m.duel.rival.start(M.IDLE)
	m.duel.hero.start(M.JAB, 0.14)
	m._hit(m.duel.hero, m.duel.rival, 1.5, true, m.front)
	check(m.board.amount.text == "293 / 300", "jab deals 7 damage and updates opponent health")
	m.duel.hero.start(M.KICK, 0.28)
	m._hit(m.duel.hero, m.duel.rival, 1.5, true, m.front)
	check(m.board.amount.text == "282 / 300", "kick deals 11 damage and updates opponent health")
	# Her blow is felt: the view rocks, the screen reddens, both pass.
	p._trauma = 0.0
	Game.hud._blood.color.a = 0.0
	m.duel.hero.start(M.IDLE)
	m.duel.rival.start(M.JAB, 0.3)
	m._hit(m.duel.rival, m.duel.hero, 1.5, true, -m.front)
	m.duel.rival.start(M.STUN, 5.0)
	var rocked := 0.0
	for i in 6:
		await wait_frames(1)
		rocked = maxf(rocked, p.camera.rotation.length())
	check(rocked > 0.025 and Game.hud._blood.color.a > 0.1, "her blow rocks the view and reddens the screen: %.3f" % rocked)
	await wait_frames(60)
	check(absf(p.camera.rotation.x) + absf(p.camera.rotation.y) < 0.001 and Game.hud._blood.color.a == 0.0, "the view comes to rest")
	m.duel.rival.hp = Duel.RIVAL_HP / 2 + 3
	m.duel.rival.start(M.IDLE)
	m.duel.hero.start(M.JAB, 0.14)
	m._hit(m.duel.hero, m.duel.rival, 1.5, true, m.front)
	check(m.duel.phase() == 2 and m._phase == 2 and m.board.title.text.contains("ЯРОСТИ"), "half of her health gone: the second phase")
	m.duel.rival.start(M.STUN, 5.0)
	# Real input: a dash asked for while stunned comes right after it.
	m.duel.hero.start(M.STUN, 0.2)
	Input.action_press("dash")
	await wait_frames(2)
	Input.action_release("dash")
	var dashed := false
	for i in 20:
		await wait_frames(1)
		dashed = dashed or m.duel.hero.action == M.DODGE
	check(dashed, "a dash pressed while stunned is not lost")
	await wait_frames(75)
	check(m.board.cards.get_child_count() == 4 and not m.board._left.has(M.DODGE), "the dodge is done: its card is gone, the others stay")
	for action in ["fire", "block"]:   # a tap: a jab, then the guard
		Input.action_press(action)
		await wait_frames(4)
		Input.action_release(action)
		await wait_frames(50)
	Input.action_press("fire")
	await wait_frames(50)
	check(m.board._left.has(M.HEAVY) and m.board._left.size() == 2, "a held button is not yet a heavy blow")
	Input.action_release("fire")
	await wait_frames(60)
	m.kick = true
	await wait_frames(75)
	check(m.board._left.is_empty() and m.board.cards.get_child_count() == 0, "every move made: no cards left")
	p.dash_charges = 3.0
	check(m.ring.all(func(g): return absf(g.global_position.distance_to(center) - (Encounter.RADIUS + 0.62)) < 0.01), "closed circle")
	if "--lose" in OS.get_cmdline_user_args():
		m.duel.hero.hp = 1
		m.duel.rival.start(M.JAB, 0.02)
		m.boss.global_position = p.global_position + m.front * 1.36
		await wait_frames(145)
		check(p.is_dead and p.head.position.y < 0.3 and Game.hud._big.text == "плесень отправила вас с спячку", "knockdown and caption")
		TestExit.quit(get_tree(), errors, p)
		return
	var ammo: Array = p.weapons.mags.duplicate()
	Input.action_press("piss")
	Input.action_press("fire")
	Input.action_press("jump")
	Input.action_press("dash")
	await wait_frames(25)
	check(not p.piss.visible and ammo == p.weapons.mags and p.global_position.y < 0.2 and p.dash_charges == 3, "no gun, jet or super dash")
	for key in ["jump", "dash", "fire", "piss"]:
		Input.action_release(key)
	p.global_position = center - m.front * (Encounter.RADIUS + 0.1)
	await wait_frames(9)
	check(p.global_position.distance_to(center) < Encounter.RADIUS - 0.5, "crowd shoves Anton back")
	m.duel.hero.start(M.IDLE)
	m.duel.hero.push = Vector3.ZERO
	p.global_position = center - m.front * 1.4
	m.boss.global_position = center
	m.duel.rival.hp = 1
	m.duel.rival.start(M.STUN, 1)
	m.kick = true
	await wait_frames(65)
	check(m.stage == Encounter.Stage.DOWN and m.boss.state == Granny.S.DEAD, "kick knocks her out")
	check(Game.hud._obj_text.text.contains("обязательно"), "required F prompt")
	p.set_look(p.rotation.y + PI, 0)
	Input.action_press("piss")
	await wait_frames(60)
	check(m.soaked == 0.0, "misses do not count")
	var to := m.boss.global_position + m.boss.global_basis.z * 0.9 - p.global_position
	p.set_look(atan2(-to.x, -to.z), -0.09)
	await wait_frames(85)
	print("on body seconds=", m.soaked)
	check(m.soaked > 0.8 and m.stage == Encounter.Stage.DOWN, "actual stream hits the body, early release does not trigger rush")
	Input.action_release("piss")
	await wait_frames(4)
	check(not p.weapons.visible, "weapons stay hidden between attempts")
	Input.action_press("piss")
	for i in 240:
		if m.stage == Encounter.Stage.RUSH:
			break
		await wait_frames(1)
	Input.action_release("piss")
	check(p.duel == m and not p.controls_enabled and m.stage == Encounter.Stage.RUSH, "full soak triggers rescue")
	check(not p.weapons.visible, "the guns do not show in the scene with Sonya")
	var scene := m.rescue
	var shooter := scene.gunner
	var kills := Game.kills
	await wait_frames(112)
	check(p._crouched and Game.hud.subtitle_text().contains("ПРИГНИСЬ"), "Sonya shouts and Anton ducks without input")
	check(m.ring.all(func(g): return g.global_position.distance_to(center) < 2.6), "all spectators rush Anton")
	await wait_frames(55)
	check(scene.car.position.y > 1.1 and scene.car.position.y > p.head.position.y and Game.kills > kills and Game.kills < kills + Encounter.CROWD, "airborne lateral sweep")
	await wait_frames(174)
	check(d.alive_count() == 1 and Game.kills == kills + Encounter.CROWD and shooter.is_alive(), "only the rocket shooter remains")
	check(scene.car.door.rotation.y > 1 and not p._crouched, "passenger door opens after drift")
	await wait_frames(181)
	check(scene.cam.position.distance_to(scene.car.position) < 1.3 and Game.hud.subtitle_text().contains("Спасибо"), "passenger view and thanks")
	await wait_frames(300)
	check(scene.car.position.x > 85 and absf(scene.car.position.z + 26.5) < 0.1 and p.global_position.distance_to(scene.car.global_position) < 0.2, "driving along Morskoy during conversation")
	await wait_frames(172)
	check(scene.car.position.distance_to(scene.cam.position) > 3 and not p.controls_enabled, "Anton lands outside")
	await wait_frames(18)
	check(scene.missile.visible and scene.car.cabin.visible, "rocket in flight towards car")
	check(Game.hud.rage == null, "no red border before the car explodes")
	await wait_frames(78)
	check(not scene.car.cabin.visible and not scene.missile.visible and not p.is_dead, "car explodes after Anton is safe")
	check(Game.hud.rage != null and Game.hud.rage.border.visible and not Game.hud.rage.panel.visible, "red border starts at the blast, before the tasks")
	await wait_frames(169)
	check(p.duel == null and p.weapons.visible and p.controls_enabled and p.camera.current and m.stage == Encounter.Stage.LAUNCHER, "weapons and control restored")
	check(d.wp_index == 6 and not Game.hud.subtitle_text().contains("как же так"), "no grief or route advance before shooter dies")
	check(p.global_position.distance_to(center) > 160, "ejected down the avenue")
	if "--blind" in OS.get_cmdline_user_args():
		await wait_frames(120)
		shooter.blind()
		var fired := false
		for i in 900:
			await wait_frames(1)
			fired = fired or scene.missile.visible
		check(not fired and not scene.tube.visible and not scene.round_mesh.visible and not p.is_dead, "blinded: no more rockets")
		shooter.take_hit("Head", 500.0, Vector3.FORWARD, shooter.global_position)
		await wait_frames(12)
		check(m.stage == Encounter.Stage.GRIEF, "killed blind: the story goes on")
		TestExit.quit(get_tree(), errors, p)
		return
	await wait_frames(300)
	check(scene.round_mesh.visible and not scene.missile.visible and not p.is_dead, "slow reload before next shot")
	var seat := scene.tube.to_global(Vector3.FORWARD * scene.Rig.SEAT)
	check(scene.round_mesh.global_position.distance_to(seat) < 0.02 and scene.round_mesh.scale.is_equal_approx(Vector3.ONE), "the grenade sits in the muzzle")
	await wait_frames(130)
	check(scene.missile.visible and not p.is_dead, "shot fired at Anton")
	if "--rocket" in OS.get_cmdline_user_args():
		await wait_frames(80)
		check(p.is_dead and d.wp_index == 6, "rocket kills a stationary player")
		TestExit.quit(get_tree(), errors, p)
		return
	p.global_position -= scene.global_basis.x*4.5
	await wait_frames(83)
	check(not p.is_dead and not scene.missile.visible and scene.loading > 0, "missed rocket starts next reload")
	var safe := p.global_position
	p.global_position = scene.to_global(Vector3(173, 0.1, -23))
	await wait_frames(465)
	check(not p.is_dead and not scene.missile.visible and scene.loading >= scene.RELOAD, "wreck blocks the next launch")
	p.global_position = safe
	await wait_frames(4)
	check(scene.missile.visible, "gunner fires again when Anton leaves cover")
	p.global_position -= scene.global_basis.x*4.5
	await wait_frames(93)
	var at := shooter.hitboxes["Head"].get_child(0) as CollisionShape3D
	var ray := PhysicsRayQueryParameters3D.create(p.eye_position(), at.global_position, Game.LAYER_WORLD | Game.LAYER_HITBOX)
	ray.collide_with_areas = true
	var hit := p.get_world_3d().direct_space_state.intersect_ray(ray)
	check(hit.get("collider") in shooter.hitboxes.values(), "clear shooting line to launcher")
	p.weapons.switch_to(1)
	await wait_frames(28)
	seed(12)   # the AK spread is random: without this the kill sometimes takes longer than the loop
	Input.action_press("fire")
	for i in 120:
		if not shooter.is_alive():
			break
		var dir := p.eye_position().direction_to(at.global_position)
		p.set_look(atan2(-dir.x, -dir.z), asin(dir.y))
		await wait_frames(1)
	Input.action_release("fire")
	check(not shooter.is_alive(), "Anton can shoot the launcher with his AK")
	await wait_frames(12)
	check(m.stage == Encounter.Stage.GRIEF and Game.hud.subtitle_text().contains("как же так") and d.wp_index == 6, "Anton grieves only after launcher kill")
	check(not Game.hud._obj_panel.visible, "the old objective is gone")
	check(p.rage == null and not Game.hud.rage.panel.visible and not d._marker.visible, "no tasks during farewell")
	await wait_frames(560)
	check(d.mission == m and m.stage == Encounter.Stage.RAGE and d.wp_index == 6 and not d._marker.visible and not Game.hud._arrow.visible, "farewell alone cannot unlock Yarche")
	check(m.rage.candidates.size() == 3 and d.alive_count() == 3 and not p.is_dead and is_instance_valid(m.rage.wreck), "only three targets close in at the wreck, one per task")
	TestExit.quit(get_tree(), errors, p)
