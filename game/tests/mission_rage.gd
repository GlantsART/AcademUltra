extends Node
## godot --headless --fixed-fps 60 --path game res://tests/mission_rage.tscn [-- --throw]
const Debug := preload("res://scripts/debug_tools.gd")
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
	Debug.start_rage(d)
	m = p.rage
	await wait_frames(280)
	check(m.candidates.size() >= 4 and not d._marker.visible and not p.is_dead, "fresh targets and hidden marker")
	check(m.hud.panel.position.x > m.hud.size.x*0.5 and m.hud.panel.get_rect().end.x <= m.hud.size.x, "checklist in top right")
	if m.candidates.size() < 4:
		TestExit.quit(get_tree(), 1, p)
		return
	await shot("start")
	var direction := p.forward()
	var yaw := p._yaw
	var side := p.global_basis.x
	var origin := p.global_position
	var reverse := "--throw" in OS.get_cmdline_user_args()
	var prev := p.head.position.y
	await wait_frames(16)
	check(absf(p.head.position.y-prev) > 0.005, "stationary breathing")
	# Place deterministic targets here so both the throw and kick branches are tested.
	var group := m.candidates.duplicate()
	m.spawn_t = INF
	for i in group.size():
		var g: Granny = group[i]
		g.set_physics_process(false)
		g.global_position = origin + direction*5 + side*(i*2.6-4.0)
		g.look_at(origin)
	var wrong: Granny = group[0]
	for part in ["Arm_L", "Leg_L", "Leg_R", "Arm_R"]:
		damage(wrong, part)
		await wait_frames(2)
	check(not m.hud.completed[0], "arm before legs is invalid")
	wrong.global_position = origin + direction*1.1
	p._dash_dir = direction
	check(not m.try_grab(true), "missing limbs prevent dash capture")
	wrong.global_position = origin - direction*4
	var victim: Granny = group[1]
	victim.global_position = origin + direction*3
	victim.look_at(origin)
	victim.set_physics_process(true)
	p.weapons.switch_to(1)
	await wait_frames(25)
	await shoot(victim, "Leg_L")
	await shoot(victim, "Leg_R")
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
	var fire: Granny = group[2]
	fire.global_position = origin + direction*2.6 + (side*1.8 if reverse else Vector3.ZERO)
	fire.look_at(origin)
	p.set_look(yaw, -0.16)
	key(MOUSE_BUTTON_WHEEL_UP if reverse else MOUSE_BUTTON_MIDDLE, true)
	await wait_frames(10)
	check(m.action == (Rage.Action.THROW if reverse else Rage.Action.KICK) and m.held == fire, "throw off axis or kick in line")
	await shot("wheel")
	await wait_frames(53)
	check(m.action in [Rage.Action.FLIGHT, Rage.Action.BURN] and not m.hud.completed[1], "no credit before burning")
	await shot("air")
	await wait_frames(29)
	await shot("burn")
	await wait_frames(100)
	check(m.hud.completed[1] and not d._marker.visible and p.controls_enabled, "burn complete, gate stays locked")
	var target: Granny = group[3]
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
	check(not target.is_alive() and p.controls_enabled and p.weapons.visible and m.hud.completed.count(true) == 3, "all actions restore control")
	await wait_frames(65)
	check(d.wp_index == 7 and d.mission == null and d._marker.visible and Game.hud._arrow.visible and not p.rage, "Yarche unlocked")
	var to_goal := d._front_point() - p.global_position
	p.set_look(atan2(-to_goal.x,-to_goal.z), -0.05)
	await wait_frames(165)
	check(d.alive_count() >= 10 and d._living.all(func(g): return g.on_avenue and (g.global_position-p.global_position).dot(p.forward()) > 0), "dense groups from ahead")
	await shot("avenue")
	Input.action_press("move_forward")
	await wait_frames(206)
	Input.action_release("move_forward")
	check(not p.is_dead and (p.global_position-origin).dot(p.forward()) > 20, "can run through the crowd")
	p.global_position = d._front_point() + Vector3.UP*0.1
	await wait_frames(4)
	check(d.arena_active and d.arena_target == Director.FRONT_EXTRA and Game.hud.rage == null and p.fury == 0, "store fight excludes street crowd")
	TestExit.quit(get_tree(), errors, p)
