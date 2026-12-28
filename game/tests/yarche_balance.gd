extends Node
## Exercise the actual entrance, weapons, AI and objective with simulated player input.
const Exit := preload("res://tests/test_exit.gd")
var d: Director
var p: Player
var shop: Node3D
var errors := 0


func _ready() -> void:
	add_child(preload("res://scenes/main.tscn").instantiate())
	run.call_deferred()


func aim(at: Vector3) -> void:
	var a := p.eye_position().direction_to(at)
	p.set_look(atan2(-a.x, -a.z), asin(a.y))


func run() -> void:
	d = Game.director
	p = d.player
	shop = d.map.yarche
	seed(721)
	var capture := d.store_capture_point()
	p.global_position = capture + (capture - d._front_point()).normalized() * 10.0 + Vector3.UP * 0.2
	d.skip_intro(d.map.waypoints.size()-1)
	aim(shop.to_global(Vector3(0,1.35,0)))
	# Keep the stationary test player alive to exercise the guards and every pack.
	p.invulnerable_until = INF
	var raid := d.raid
	var w := p.weapons
	var grabbed := false
	var at_line := false
	var guards_alerted_by_shooting := false
	var overlapping_packs := false
	var last := d._spawn_order
	var counts := [Vector2i.ZERO,Vector2i.ZERO,Vector2i.ZERO,Vector2i.ZERO]
	var space := p.get_world_3d().direct_space_state
	for frame in 14400:
		await get_tree().physics_frame
		var pos := shop.to_local(p.global_position)
		if p.is_dead or d.phase == Director.Phase.BUTTON:
			print("END t=",frame/60.0," p=",pos," kills=",d.arena_kills," dead=",p.is_dead)
			break
		if last != d._spawn_order:
			var pack := d._living.filter(func(g): return g.spawn_order > last)
			var big := pack.filter(func(g): return g.steroid).size()
			counts[raid.wave] += Vector2i(pack.size()-big,big)
			var alive := raid.alive_count()
			overlapping_packs = overlapping_packs or alive > pack.size()
			print("PACK ",raid.wave,"/",raid.group," size=",pack.size()," big=",big," t=",frame/60.0," at=",shop.to_local(pack[0].home)," alive=",d.alive_count())
			if alive > raid.MAX_ACTIVE or pack.size() != raid.SIZES[raid.wave] or not pack.all(func(g): return raid.hidden(g.home) and g.home.distance_to(p.global_position) >= raid.MIN_DISTANCE):
				print("FAIL visible, incomplete or over-cap group")
				errors += 1
			last = d._spawn_order
		if w.current != Weapons.SPECIAL_SLOT or frame % 4 < 2:
			Input.action_release("fire")
		if not d.arena_active and raid.guards_alerted:
			if raid.alive_count() == 0:
				aim(d.map.yarche_door + Vector3.UP * 1.5)
				Input.action_press("move_forward")
				continue
			guards_alerted_by_shooting = p.global_position.distance_to(capture) > d.STORE_CAPTURE_RADIUS
		if d.arena_active and not grabbed:
			if pos.z < -7.4:
				aim(shop.to_global(Vector3(0,1.4,-2)))
				Input.action_press("move_forward")
			else:
				aim(raid.rack.displays[1].global_position)
				Input.action_press("move_forward")
				if raid.rack._aimed() == 1:
					d.on_interact()
					grabbed = true
					Input.action_release("move_forward")
					print("PICKUP ",pos," t=",frame/60.0)
			continue
		if grabbed and not at_line:
			var line := Vector3(0,1.6,3.2)
			if pos.slide(Vector3.UP).distance_to(line.slide(Vector3.UP)) > 0.72:
				aim(shop.to_global(line))
				Input.action_press("move_forward")
				continue
			Input.action_release("move_forward")
			at_line = true
		var best := INF
		var target: Granny
		for g in d._living:
			var point: Vector3 = g.hitboxes.Torso.get_child(0).global_position
			var dist := point.distance_to(p.eye_position())
			if dist >= best or not space.intersect_ray(PhysicsRayQueryParameters3D.create(p.eye_position(),point,Game.LAYER_WORLD)).is_empty():
				continue
			best = dist
			target = g
		if not target:
			aim(shop.to_global(Vector3(0,1.3,-21)))
			if w.mags[1] < 22 and w.current == 1:
				w.reload()
			continue
		if grabbed and w.special.remaining() > 0 and target.steroid and best < 15:
			w.switch_to(Weapons.SPECIAL_SLOT)
		else:
			w.switch_to(1)
		if w.current == Weapons.SPECIAL_SLOT:
			aim(target.global_position + Vector3.UP*0.95)
			if best < 14 and w._cooldown <= 0 and w._switch_t <= 0 and frame % 4 >= 2:
				Input.action_press("fire")
		else:
			var part := "Torso" if target.steroid else "Head"
			aim(target.hitboxes[part].get_child(0).global_position)
			Input.action_press("fire")
	Input.action_release("fire")
	Input.action_release("move_forward")
	print("TOTAL ",counts," kills=",d.arena_kills," escapes=",raid.escapes," button=",d.phase == Director.Phase.BUTTON)
	if not guards_alerted_by_shooting:
		print("FAIL shooting did not alert the guards before reaching the capture marker")
		errors += 1
	if not overlapping_packs or counts != [Vector2i(20,0),Vector2i(23,2),Vector2i(25,5),Vector2i(25,10)] \
			or d.phase != Director.Phase.BUTTON or d.arena_kills != 119:
		errors += 1
		for g in d._living:
			print("REMAINING ", shop.to_local(g.global_position), " home=", shop.to_local(g.home),
				" state=", g.state, " goal=", shop.to_local(g._goal_pos()), " wall=", g.is_on_wall())
	if d.phase == Director.Phase.BUTTON:
		Input.action_press("move_forward")
		aim(d.map.red_button.global_position)
		for i in 16:
			await get_tree().physics_frame
		Input.action_release("move_forward")
		d.on_interact()
		if d.phase != Director.Phase.ESCAPE_FOOT:
			print("FAIL pressing button")
			errors += 1
	Exit.quit(get_tree(),errors,p)
