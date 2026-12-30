extends Node
## godot --headless --fixed-fps 60 --path game res://tests/mission_rage.tscn [-- --throw]
const Rage := preload("res://scripts/mission_rage.gd")
const TestExit := preload("res://tests/test_exit.gd")
var errors := 0
var p: Player
var d: Director
var m: Rage


func _ready() -> void:
	add_child(preload("res://scenes/main.tscn").instantiate())
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
	print("PASS " if ok else "FAIL ", message)


func wait_frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func shot(label: String) -> void:
	if "--rage-shots" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path("res://../build/rage-%s.png" % label)
		get_viewport().get_texture().get_image().save_png(path)


func key(button: MouseButton, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	if button == MOUSE_BUTTON_LEFT:   # the tearing asks whether the button is held
		if pressed:
			Input.action_press("fire")
		else:
			Input.action_release("fire")
	p._unhandled_input(e)


func drag(dir: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = dir * 164.0
	p._unhandled_input(e)


func damage(g: Granny, part: String) -> void:
	g.take_hit(part, 34, p.forward(), g.parts[part].global_position)


func shoot(g: Granny, part: String) -> void:
	# Single AK taps through the real weapon and physics queries.
	for i in 4:
		if g.lost.has(part) or not g.is_alive():
			break
		var at: Vector3 = g.hitboxes[part].get_child(0).global_position
		var aim := p.eye_position().direction_to(at)
		p.set_look(atan2(-aim.x, -aim.z), asin(aim.y))
		Input.action_press("fire")
		await wait_frames(2)
		Input.action_release("fire")
		await wait_frames(14)
	check(g.lost.has(part), "AK removes " + part)


func run() -> void:
	seed(174)
	d = Game.director
	p = d.player
	StoryStart.rage(d)
	m = p.rage
	await wait_frames(280)
	check(m.candidates.size() == 3 and d.alive_count() == 3 and not d._marker.visible and not p.is_dead, "three targets at the wreck, one per open task")
	check(m.hud.panel.position.x > m.hud.size.x*0.5 and m.hud.panel.get_rect().end.x <= m.hud.size.x, "checklist in top right")
	if m.candidates.size() != 3:
		TestExit.quit(get_tree(), 1, p)
		return
	await shot("start")
	var direction := p.forward()
	var yaw := p._yaw
	var side := p.global_basis.x
	var origin := p.global_position
	var road := m.wreck.global_basis.z
	if road.dot(direction) < 0:
		road = -road
	var reverse := "--throw" in OS.get_cmdline_user_args()
	var prev := p.head.position.y
	await wait_frames(16)
	check(absf(p.head.position.y-prev) > 0.005, "stationary breathing")
	var wrong: Granny = m.candidates[0]
	var victim: Granny = m.candidates[1]
	wrong.set_physics_process(false)
	victim.set_physics_process(false)
	m.spawn_t = INF   # no replacement while the first two are handled here (it runs again below)
	victim.global_position = origin + side*6
	for part in ["Arm_L", "Leg_L", "Leg_R", "Arm_R"]:
		damage(wrong, part)
		await wait_frames(2)
	check(not m.hud.completed[0], "arm before legs is invalid")
	wrong.global_position = origin + direction*1.1
	p._dash_dir = direction
	check(not m.try_grab(true), "missing limbs prevent dash capture")
	wrong.global_position = origin - direction*38
	victim.global_position = origin + direction*3
	victim.look_at(origin)
	victim._animate(0.0, 0.0)
	p.weapons.switch_to(1)
	await wait_frames(25)
	await shoot(victim, "Leg_L")
	await shoot(victim, "Leg_R")
	if not victim.is_alive() or victim.legs_left() != 0:
		TestExit.quit(get_tree(), 1, p)
		return
	victim.set_physics_process(true)
	await wait_frames(42)
	p.set_look(yaw, -0.4)
	await shot("crawl")
	check(m.hud.shot_progress == 2 and not m.hud.completed[0], "both legs, same target")
	for arm in ["Arm_L", "Arm_R"]:
		var at: Vector3 = victim.hitboxes[arm].get_child(0).global_position
		var ray := PhysicsRayQueryParameters3D.create(p.eye_position(), at, Game.LAYER_WORLD | Game.LAYER_HITBOX)
		ray.collide_with_areas = true
		var hit := p.get_world_3d().direct_space_state.intersect_ray(ray)
		check(hit.get("collider") == victim.hitboxes[arm], "exposed crawling hitbox " + arm)
		await shoot(victim, arm)
	check(m.hud.completed[0] and not victim.is_alive() and not d._marker.visible, "ordered limb shots count once")
	check(d.alive_count() == m.hud.completed.count(false) and d.alive_count() == 2, "one living granny per open task after the first task")
	m.spawn_t = 0.0
	await wait_frames(230)
	check(m.candidates.size() == 2 and d.alive_count() == 2 and not is_instance_valid(wrong), "the spoiled granny is replaced by a fresh one")
	if m.candidates.size() != 2:
		TestExit.quit(get_tree(), 1, p)
		return
	# Item 5: a spoiled granny (arm torn off, no shot in progress on her) who stays in view falls by herself
	# after about 3 s: no kill credit, no task closed, a fresh granny in her place at once. He keeps her in the
	# frame the whole time (the look is set every frame); she is frozen so she stays where he can see her.
	p.invulnerable_until = INF
	var spoiled: Granny = m.candidates[0]
	var keep: Granny = m.candidates[1]
	spoiled.set_physics_process(false)
	spoiled.global_position = p.global_position + p.forward()*6.0
	spoiled.look_at(Vector3(p.global_position.x, spoiled.global_position.y, p.global_position.z))
	damage(spoiled, "Arm_L")
	check(spoiled.lost.has("Arm_L") and not m._protected(spoiled), "spoiled granny: arm torn off, no shot in progress on her")
	var kills: int = Game.kills
	var done: Array = m.hud.completed.duplicate()
	var early_ok := true      # first 2.5 s: alive, living == open tasks
	var in_view_all := true   # first 2.5 s: she is in the frame
	var excess := -99         # the most living above open tasks in any frame
	var short := -99          # the most open tasks above candidates in any frame
	var dead_at := -1
	var death_state := -1
	for f in 240:            # 4 s at 60 Hz
		if dead_at < 0:
			var aim := p.eye_position().direction_to(spoiled.global_position + Vector3.UP*0.9)
			p.set_look(atan2(-aim.x, -aim.z), asin(aim.y))
		await wait_frames(1)
		var open_now: int = m.hud.completed.count(false)
		excess = maxi(excess, d.alive_count() - open_now)
		short = maxi(short, open_now - m.candidates.size())
		if f < 150:
			if not (is_instance_valid(spoiled) and spoiled.is_alive() and d.alive_count() == open_now):
				early_ok = false
			if not (is_instance_valid(spoiled) and m._in_view(spoiled)):
				in_view_all = false
		if dead_at < 0 and (not is_instance_valid(spoiled) or not spoiled.is_alive()):
			dead_at = f + 1
			death_state = spoiled.state
			spoiled.set_physics_process(true)   # let the death animation play
	check(early_ok, "first 2.5 s: she is alive and living equals open tasks in every frame")
	check(in_view_all, "first 2.5 s: she stays in the frame")
	check(dead_at > 0 and dead_at <= 240, "she falls by herself within 4 s (frame %d)" % dead_at)
	check(death_state in [Granny.S.DYING, Granny.S.DEAD], "her death is the normal death, not a vanish")
	check(Game.kills == kills, "no kill credit for her")
	check(m.hud.completed == done, "no task is closed by her")
	check(excess <= 0, "living is never above open tasks in any frame (worst %d)" % excess)
	check(short <= 0, "a replacement is there in every frame (worst gap %d)" % short)
	var fresh: Granny = null
	for g: Granny in m.candidates:
		if g != keep:
			fresh = g
	check(m.candidates.size() == 2 and m.candidates.has(keep) and fresh != null and fresh.is_alive() and fresh != spoiled, "a fresh granny took her place")
	check(d.alive_count() == 2 and d.alive_count() == m.hud.completed.count(false), "after the swap: living equals open tasks")
	if m.candidates.size() != 2:
		TestExit.quit(get_tree(), 1, p)
		return
	var fire: Granny = m.candidates[0]
	var target: Granny = m.candidates[1]
	fire.set_physics_process(false)
	target.set_physics_process(false)
	target.global_position = origin - direction*6
	fire.global_position = origin + direction*2.6 + (side*1.8 if reverse else Vector3.ZERO)
	fire.look_at(origin)
	p.set_look(yaw, -0.16)
	key(MOUSE_BUTTON_WHEEL_UP if reverse else MOUSE_BUTTON_MIDDLE, true)
	await wait_frames(10)
	check(m.action == (Rage.Action.THROW if reverse else Rage.Action.KICK) and m.held == fire, "throw off axis or kick in line")
	await shot("wheel")
	await wait_frames(53)
	check(m.action in [Rage.Action.FLIGHT, Rage.Action.BURN] and not m.hud.completed[1], "no credit before burning")
	check(d.alive_count() == m.hud.completed.count(false), "in flight: the thrown granny still counts as open")
	await shot("air")
	await wait_frames(29)
	await shot("burn")
	await wait_frames(100)
	check(m.hud.completed[1] and not d._marker.visible and p.controls_enabled, "burn complete, gate stays locked")
	check(d.alive_count() == m.hud.completed.count(false) and d.alive_count() == 1, "one living granny left for the dash")
	target.global_position = origin + p.forward()*(7.3 if reverse else 4.1)
	target.look_at(origin)
	p.dash_charges = 3.0
	if reverse:
		Input.action_press("jump")
	Input.action_press("dash")
	await wait_frames(2)
	Input.action_release("jump")
	Input.action_release("dash")
	await wait_frames(47)
	check(m.action == Rage.Action.PULL and not p.controls_enabled and not p.weapons.visible and m.held == target, "dash capture")
	if not m.busy():
		TestExit.quit(get_tree(), 1, p)
		return
	await shot("grip")
	key(MOUSE_BUTTON_LEFT, true)
	drag(Vector2(1,-1))
	await wait_frames(14)
	check(m.travel == 0 and m.index == 0 and target.lost.is_empty(), "wrong drag is ignored")
	key(MOUSE_BUTTON_LEFT, false)
	var other := d.spawn_granny(p.global_position - p.global_basis.x*2.6)
	other.face_off(2.6)
	other.look_at(Vector3(p.global_position.x, other.global_position.y, p.global_position.z))
	other.set_physics_process(false)
	var shotgun_ammo := p.weapons.mags[0] if not reverse else 0
	p.weapons.mags[0] = shotgun_ammo
	for i in 5:
		key(MOUSE_BUTTON_LEFT, true)
		drag(Rage.DRAGS[i])
		await wait_frames(48)
		check(m.index == i and m.effort > 0.2 and target.lost.size() == i, "resistance before snap %d" % i)
		if i == 4:
			await wait_frames(49)
			check(m.pose.spine.visible and m.pose.spine.scale.y > 0.7, "spine emerges from torso")
		await shot("pull%d" % i)
		await wait_frames(35)
		key(MOUSE_BUTTON_LEFT, false)
		check(target.lost.has(Rage.PARTS[i]), "released " + Rage.PARTS[i])
		await wait_frames(24)
	check(m.action == Rage.Action.DEFEND and not p.controls_enabled and p.weapons.current == 0, "Anton automatically turns to the nearby granny with the shotgun")
	await wait_frames(36)
	check(not other.is_alive() and p.weapons.mags[0] == maxi(0, shotgun_ammo - 1), "one automatic shot removes the close threat")
	check(p.weapons.current == 1, "the player's previous weapon returns after the shot")
	check(not target.is_alive() and p.controls_enabled and p.weapons.visible and m.hud.completed.count(true) == 3, "all actions restore control")
	check(d.alive_count() == 0 and m.candidates.all(func(g): return not g.is_alive()), "no granny is left after the last task")
	check(m.hud.border.visible and p.fury > 0, "red border remains until the call ends")
	# Keep the runner alive long enough to observe attacks from successive groups.
	p.invulnerable_until = INF
	await wait_frames(75)
	check(Game.hud._phone.visible and p.fury > 0, "agent calls before Anton calms down")
	await wait_frames(300)
	check(d.wp_index == 7 and d.mission == null and d._marker.visible and Game.hud._arrow.visible and not p.rage, "Yarche unlocked")
	check(Game.hud.rage == null and p.fury == 0.0, "no red border and no rage shake on the way to Yarche")
	p.set_look(atan2(-road.x, -road.z), -0.05)
	await wait_frames(260)
	check(d._living.all(func(g): return not g.on_avenue), "waiting after tasks does not spawn a crowd")
	Input.action_press("move_forward")
	var seen := 0
	var saw_leap := false
	var first_wave: Array = []
	for i in 900:
		await wait_frames(1)
		if d._living.any(func(g): return g.on_avenue and g.state == Granny.S.LEAP):
			saw_leap = true
		if seen >= 2:
			break
		if d._avenue_group == seen:
			continue
		seen = d._avenue_group
		var flank := d._avenue_heading.cross(Vector3.UP) * -d._avenue_next_side
		var wave := d._living.filter(func(g): return g.on_avenue and g.spawn_order >= d._avenue_group_start)
		check(wave.all(func(g): return d._avenue_entry_hidden(g.home, true)), "new group enters from outside the view or behind cover")
		check(wave.all(func(g): return g.speed >= 5.0 and g.speed <= 6.3 and g.leap_range == Granny.LEAP_RANGE), "new group has normal speed and leap range")
		check(wave.size() in range(1, 6) and wave.all(func(g): return (g.home - d._avenue_anchor).dot(flank) > 0), "group %d comes from the correct side" % seen)
		if seen == 1:
			first_wave = wave
			check(Director._flat_dist(origin, p.global_position) >= 20.0, "first group only after running down the road")
			var saved := p.velocity
			p.velocity = (p.global_position - first_wave[0].global_position).slide(Vector3.UP).normalized() * Player.WALK
			d._avenue_spawn(1.0/60.0)
			p.velocity = saved
			check(first_wave.all(func(g): return not g.is_queued_for_deletion()), "changing direction does not delete nearby enemies")
			await shot("avenue")
	Input.action_release("move_forward")
	check(seen >= 2 and not p.is_dead, "can run past successive small groups")
	if not saw_leap and not first_wave.is_empty():
		# The runner may outrun a hidden entry on a straight sprint. Get into
		# range at an unobstructed spot to exercise the normal jump there.
		var chaser: Granny = first_wave[0]
		var at := chaser.global_position
		for heading: Vector3 in [road, -road, road.cross(Vector3.UP), -road.cross(Vector3.UP)]:
			var point := d._snap_nav(at + heading*4.5)
			if point == Vector3.INF or not d._avenue_path_clear(at, point):
				continue
			p.global_position = point
			for i in 135:
				await wait_frames(1)
				if chaser.state == Granny.S.LEAP:
					saw_leap = true
					break
			break
	check(saw_leap, "a road granny jumps when Anton comes within range")
	check(first_wave.all(func(g): return is_instance_valid(g) and g.is_alive()), "passed enemies remain alive")
	p.global_position = d.store_capture_point() + Vector3.UP*0.1
	await wait_frames(4)
	check(d.raid.guards_alerted and not d.arena_active, "approach triggers the store guards before the raid")
	for g in d._living.duplicate():
		if g.raider:
			g._die(p.forward(), false, true)
	await wait_frames(4)
	check(not d.arena_active and d._marker.visible, "defense waits for arrival at the entrance")
	p.global_position = d.map.yarche_door + Vector3.UP * 0.2
	await wait_frames(4)
	check(d.arena_active and d.arena_target == d.raid.total and Game.hud.rage == null and p.fury == 0, "store fight excludes street crowd")
	check(first_wave.all(func(g): return is_instance_valid(g) and g.is_alive()), "store fight preserves grannies from previous waves")
	var yard := d._snap_nav(MapBuilder.v3(d.map.waypoints[1].pos))
	var yard_entry := false
	if yard != Vector3.INF:
		p.global_position = yard
		for heading: Vector3 in [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]:
			p.set_look(atan2(-heading.x, -heading.z), 0.0)
			if d._spawn_avenue_group(yard, heading, heading.cross(Vector3.UP), 2):
				yard_entry = true
				break
	check(yard_entry, "a group can emerge from cover in a courtyard")
	TestExit.quit(get_tree(), errors, p)
