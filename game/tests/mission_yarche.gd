extends Node
## godot --headless --fixed-fps 60 --path game res://tests/mission_yarche.tscn
const Exit := preload("res://tests/test_exit.gd")
const Art := preload("res://scripts/raid_models.gd")
var p: Player
var d: Director
var w: Weapons
var shop: Node3D
var errors := 0


func _ready() -> void:
	add_child(preload("res://scenes/main.tscn").instantiate())
	run.call_deferred()


func wait_frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
	print("PASS " if ok else "FAIL ", message)


func shot(label: String) -> void:
	if "--shots-raid" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path("res://../build/yarche-%s.png" % label)
		get_viewport().get_texture().get_image().save_png(path)


func place(x: float, z: float) -> void:
	p.global_position = shop.to_global(Vector3(x,0.20,z))
	p.velocity = Vector3.ZERO


func aim(at: Vector3) -> void:
	var a := p.eye_position().direction_to(at)
	p.set_look(atan2(-a.x, -a.z), asin(a.y))


func key(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	p._unhandled_input(event)


func take(item: int) -> void:
	place(0.64,-4.6)
	await wait_frames(6)
	aim(d.raid.rack.displays[item].global_position)
	await wait_frames(2)
	check(d.raid.rack._aimed() == d.raid.rack.items.find(item), "crosshair selects item %d" % item)
	key("interact")
	await wait_frames(22)
	check(w.current == 2 and w.special.held == item and Game.hud._special_hint.visible, "pickup equips slot 3 and shows instructions")


func dummy(x: float, z: float, big := false) -> Granny:
	var g := d.spawn_granny(shop.to_global(Vector3(x,0.12,z)))
	g.join_raid(big)
	g.set_physics_process(false)
	g.rotation.y = shop.global_rotation.y + PI
	g._animate(0.0,0.0)
	return g


func run() -> void:
	seed(48)
	d = Game.director
	p = d.player
	w = p.weapons
	shop = d.map.yarche
	var capture := d.store_capture_point()
	var approach := (capture - d._front_point()).normalized()
	p.global_position = capture + approach * 10.0 + Vector3.UP * 0.2
	d.skip_intro(d.map.waypoints.size()-1)
	aim(shop.to_global(Vector3(0,1.6,-9)))
	await wait_frames(10)
	check(not d.arena_active and d.alive_count() == 9 and d._living.filter(func(g): return g.steroid).size() == 2, "7 + 2 guards already waiting")
	check(not d.raid.guards_alerted and d.objective_position().is_equal_approx(capture)
		and capture.distance_to(d.map.yarche_door) > d._front_point().distance_to(d.map.yarche_door)
		and Game.hud._obj_text.text == "Отбейте «Ярче!»" and Game.hud._obj_sub.text.ends_with(" м"),
		"capture objective marks the approach and shows distance only")
	await shot("approach")
	key("weapon_3")
	await wait_frames(2)
	check(w.current == 0, "no third slot before pickup")
	p.invulnerable_until = INF
	p.global_position = capture + Vector3.UP * 0.2
	p.velocity = Vector3.ZERO
	await wait_frames(3)
	check(not d.arena_active and d.raid.guards_alerted and d.raid.alive_count() == 9
		and d._living.all(func(g): return g.state == Granny.S.CHASE)
		and not d._marker.visible and Game.hud._obj_sub.text.is_empty(),
		"reaching the capture marker sends the guards charging before defense")
	check(d.left_text() == "Осталось охраны: 9", "the guards are counted: " + d.left_text())
	for g in d._living:
		g.set_physics_process(false)
	aim(shop.to_global(Vector3(0,1.5,-10)))
	await wait_frames(4)
	await shot("guards")
	var guards := d._living.duplicate()
	var a: Granny = guards[0]
	var b: Granny = guards[1]
	check(a.model.scale.x >= 1.86 and a.speed > 6.3 and a.get_child(0).shape.radius > Granny.BODY_RADIUS, "larger, faster and wider")
	for i in 2:
		a.take_hit("Torso", 340, p.forward(), a.global_position)
	for i in 20:
		b.take_hit(Granny.PARTS[i%6], 34, p.forward(), b.global_position)
	check(a.is_alive() and b.is_alive() and a.torso_hp == b.torso_hp, "two full shotgun blasts equal 20 AK hits to any body parts")
	a.take_hit("Head", 340, p.forward(), a.global_position)
	b.take_hit("Arm_L", 34, p.forward(), b.global_position)
	check(not a.is_alive() and not b.is_alive(), "third blast or 21st bullet kills")
	for i in range(2,8):
		guards[i]._die(p.forward(),false,true)
		guards[i].queue_free()
	await wait_frames(2)
	check(not d.arena_active and d.raid.alive_count() == 1, "the last guard still blocks the raid")
	guards[8]._die(p.forward(),false,true)
	guards[8].queue_free()
	await wait_frames(180)
	check(not d.arena_active and d.raid.alive_count() == 0 and d._marker.visible
		and d.objective_position().is_equal_approx(d.map.yarche_door)
		and Game.hud._arrow.visible, "clearing guards leaves the entrance marked without spawning waves")
	p.global_position = d.map.yarche_door + Vector3.UP * 0.2
	await wait_frames(3)
	check(d.arena_active and not d._front_cleared and d.arena_kills == 9
		and Game.hud._obj_text.text == "Защитите «Ярче!»" and not d._marker.visible
		and not Game.hud._arrow.visible, "reaching the entrance starts defense and hides both markers")
	check(d.left_text() == "Волна 1 из 4\nОсталось бабок: 110", "the waves are counted: " + d.left_text().replace("\n", ", "))
	d.raid.delay = 1000
	place(0,5)
	key("interact")
	check(d.phase == Director.Phase.ROUTE, "button locked until raid cleared")
	place(0.4,-5.35)
	await wait_frames(8)
	aim(shop.to_global(Vector3(2.87,1.45,-4.6)))
	await wait_frames(4)
	await shot("rack")
	aim(d.raid.rack.displays[Art.EYES].global_position)
	await wait_frames(3)
	check(d.raid.rack.prompt().contains("лазерные очки"), "glasses on the counter equip eye lasers")
	await shot("glasses")
	aim(shop.to_global(Vector3(0,1.4,3)))
	key("interact")
	check(w.special == null,"near the till without aiming cannot pick up")
	await take(Art.FIRE)
	if not w.special:
		Exit.quit(get_tree(),1,p)
		return
	var s := w.special
	check(s.remaining() == 12.0, "flamethrower starts with twelve seconds of fuel")
	place(0,2)
	aim(shop.to_global(Vector3(0,1.3,-8)))
	var normal := dummy(0,-2.5)
	var heavy := dummy(0.58,-4.3,true)
	var away := dummy(-2.5,1)
	normal.global_position -= Vector3.UP * 10
	normal.velocity = Vector3.DOWN * 20
	d.raid.tick(0.2)
	check(normal.global_position.is_equal_approx(normal.home) and normal.velocity == Vector3.ZERO, "a raider below the map returns to the fight")
	await wait_frames(6)
	await shot("torch")
	Input.action_press("fire")
	await wait_frames(6)
	check(normal.is_alive() and normal.torso_hp < Granny.TORSO_HP and heavy.is_alive(), "a short burst burns without instantly killing")
	await shot("fire")
	await wait_frames(54)
	Input.action_release("fire")
	await wait_frames(2)
	check(not normal.is_alive() and heavy.is_alive() and absf(heavy.torso_hp - 199.0) < 9.0 and away.is_alive(),
		"one second of fire deals 515 damage across the cone and spares the flank")
	heavy.queue_free()
	var fuel := s.remaining()
	check(absf(fuel - 11.0) < 0.02 and not s._active, "one second of fuel used")
	await take(Art.DRUM)
	check(d.raid.rack.items == [-1,Art.FIRE,Art.EYES], "old weapon placed at exact exchanged position")
	check(s.remaining() == 4.0, "launcher starts with four grenades")
	place(0,2)
	var pair := [dummy(0,-4,true),dummy(1.7,-3.4)]
	aim(shop.to_global(Vector3(0,1.35,-4)))
	await wait_frames(6)
	await shot("launcher")
	Input.action_press("fire")
	await wait_frames(23)
	await shot("blast")
	await wait_frames(35)
	Input.action_release("fire")
	check(pair.all(func(g): return not g.is_alive()) and s.remaining() == 3.0, "one shot per click, grenade kills a group")
	w.reload()
	key("weapon_1")
	await wait_frames(22)
	check(w.current == 0, "regular weapons still available")
	key("weapon_3")
	await wait_frames(22)
	check(w.current == 2 and s.remaining() == 3 and w._reload_t < 0, "R and re-equipping do not refill grenades")
	await take(Art.EYES)
	check(s.remaining() == 4.0, "laser glasses start with four seconds")
	place(0,2)
	var line := [dummy(0,-2),dummy(0,-4,true),dummy(0,-6)]
	aim(shop.to_global(Vector3(0,1.45,-9)))
	await wait_frames(5)
	Input.action_press("fire")
	await wait_frames(8)
	check(Game.hud.laser_tint.visible and line.size() == 3 and line.all(func(g): return not g.is_alive() and g.parts.is_empty()), "tinted piercing beam dismembers the whole line")
	await shot("laser")
	key("weapon_2")
	await wait_frames(2)
	Input.action_release("fire")
	check(not Game.hud.laser_tint.visible and not s._active, "switch clears laser effects")
	await wait_frames(22)
	await take(Art.FIRE)
	check(s.remaining() == fuel, "fuel survives a round trip to the counter")
	await take(Art.EYES)
	check(s.remaining() < 4.0 and s.remaining() > 3.75, "laser retains its exact time")
	if "--shots-raid" in OS.get_cmdline_user_args():
		Exit.quit(get_tree(),errors,p)
		return
	place(3,-6.6)
	var behind := dummy(3,-10,true)
	aim(shop.to_global(Vector3(3,1.55,-10)))
	await wait_frames(5)
	Input.action_press("fire")
	await wait_frames(245)
	Input.action_release("fire")
	check(behind.is_alive() and s.remaining() == 0 and not Game.hud.laser_tint.visible, "wall blocks lasers, four seconds total")
	await take(Art.FIRE)
	Input.action_press("fire")
	await wait_frames(665)
	Input.action_release("fire")
	check(s.remaining() == 0 and not s._active, "burner runs dry after twelve seconds total")
	Exit.quit(get_tree(), errors, p)
