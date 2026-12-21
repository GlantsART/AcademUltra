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
	p.global_position = shop.to_global(Vector3(0,0.2,-40))
	d.skip_intro(d.map.waypoints.size()-1)
	aim(shop.to_global(Vector3(0,1.35,0)))
	var raid := d.raid
	var w := p.weapons
	var jumped := false
	var grabbed := false
	var at_line := false
	var last := d._spawn_order
	var counts := [Vector2i.ZERO,Vector2i.ZERO,Vector2i.ZERO,Vector2i.ZERO]
	var space := p.get_world_3d().direct_space_state
	for frame in 14400:
		# Dash invulnerability uses wall time. Keep its real duration during
		# the entry even when the rest of the fight runs at --fixed-fps.
		if frame < 330:
			OS.delay_msec(16)
		await get_tree().physics_frame
		var pos := shop.to_local(p.global_position)
		if p.is_dead or d.phase == Director.Phase.BUTTON:
			print("END t=",frame/60.0," p=",pos," kills=",d.arena_kills," dead=",p.is_dead)
			break
		if last != d._spawn_order:
			var pack := d._living.filter(func(g): return g.spawn_order > last)
			var big := pack.filter(func(g): return g.steroid).size()
			counts[raid.wave] += Vector2i(pack.size()-big,big)
			print("PACK ",raid.wave,"/",raid.group," size=",pack.size()," big=",big," t=",frame/60.0," at=",shop.to_local(pack[0].home)," alive=",d.alive_count())
			if pack.size() < 3 or not pack.all(func(g): return raid.hidden(g.home) and g.home.distance_to(p.global_position) >= raid.MIN_DISTANCE):
				print("FAIL visible or incomplete group")
				errors += 1
			last = d._spawn_order
		Input.action_release("jump")
		Input.action_release("dash")
		if w.current != 2 or frame % 4 < 2:
			Input.action_release("fire")
		if not grabbed:
			if pos.z < -7.4:
				aim(shop.to_global(Vector3(0,1.4,-2)))
				Input.action_press("move_forward")
				if not jumped and not d.nearby_grannies(p.global_position,6.1).is_empty():
					jumped = true
					Input.action_press("dash")
					Input.action_press("jump")
			else:
				aim(raid.rack.displays[1].global_position)
				Input.action_press("move_forward")
				if raid.rack._aimed() == 1:
					d.on_interact()
					grabbed = true
					Input.action_release("move_forward")
					print("PICKUP ",pos," t=",frame/60.0)
			continue
		if not at_line:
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
		if w.special.remaining() > 0 and ((target.steroid and best < 15) or d.arena_kills < 9):
			w.switch_to(2)
		elif w.current != 2 or w._cooldown <= 0 or w.special.remaining() == 0:
			w.switch_to(1)
		if w.current == 2:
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
	if counts != [Vector2i(12,0),Vector2i(15,1),Vector2i(20,5),Vector2i(20,10)] or d.phase != Director.Phase.BUTTON or d.arena_kills != 92:
		errors += 1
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
