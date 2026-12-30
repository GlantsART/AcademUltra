extends Node
## Substage of the House of Scientists. Route progression stays with the duel
## until the farewell and all three actions have finished.
const Pose := preload("res://scripts/rage_pose.gd")
const View := preload("res://scripts/duel_view.gd")
const FX := preload("res://scripts/rescue_fx.gd")
const HUD := preload("res://scripts/rage_hud.gd")
const PARTS := ["Leg_R", "Leg_L", "Arm_R", "Arm_L", "Head"] # facing Anton, screen left first
const DRAGS := [Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2.UP]
const FLAT := Vector3(1, 0, 1)
const WALLS := Game.LAYER_WORLD | Game.LAYER_PROP | Game.LAYER_VEHICLE
const REINFORCE_STEP := 0.5   # the reinforce timer (spawn_t) period
const SPOIL_LIMIT := 3.0      # a spoiled granny still in view this long falls dead by herself
enum Action { FREE, GRAB, PULL, SNAP, THROW, KICK, FLIGHT, BURN, DEFEND }
var action := Action.FREE
var director: Director
var player: Player
var wreck: Node3D
var hud: HUD
var view: View
var pose := Pose.new()
var held: Granny
var candidates: Array[Granny] = []
var legs_shot := {} # spawn order -> physics tick when the second leg was shot
var shot_target: Granny
var spawn_t := 0.0
var calling := false
var wheel := false
var age := 0.0
var index := 0
var dragging := false
var travel := 0.0
var effort := 0.0
var start_yaw := 0.0
var start_pitch := 0.0
var aim_yaw := 0.0
var aim_pitch := 0.0
var launch: Transform3D
var landing: Vector3
var flight_time := 0.0
var kick := false
var counter_target: Granny
var counter_slot := 0
var counter_fired := false
var _spoil_t := {}            # granny -> seconds spoiled and in view


func begin(d: Director, car: Node3D, hands: View) -> void:
	director = d
	player = d.player
	wreck = car
	view = hands
	d._marker.hide()
	Game.hud.set_arrow(false, 0, 0)
	Game.hud.set_prompt("")
	Game.hud.start_rage(true)
	hud = Game.hud.rage
	player.rage = self
	player.fury = 1.0
	player.add_trauma(0.55)
	player.dash_charges = Player.DASH_CHARGES
	player.died.connect(_on_death)
	Audio.play("heartbeat", -1)
	# the last scene's grannies are not part of this one: from now on only the tasks' count (the forest ambush aside)
	for g: Granny in d._living.duplicate():
		if g.state == Granny.S.AMBUSH:
			continue
		d._remove_granny(g)
		g.queue_free()


func _on_death(_cause: String) -> void:
	view.hide()
	if held:
		held.hide()


func tick(dt: float, farewell_over: bool) -> void:
	if hud.shot_progress > 0 and not hud.completed[0] and (not is_instance_valid(shot_target) or not shot_target.is_alive()):
		hud.shot_progress = 0
		hud.panel.queue_redraw()
	if busy():
		return
	if not hud.completed.has(false):
		if farewell_over and not calling:
			calling = true
			player.rage = null
			hud.panel.hide()
			Dialogue.call_agent(self, ["call_rage", "calm"], _calm)
		return
	spawn_t -= dt
	if spawn_t <= 0:
		spawn_t = REINFORCE_STEP
		_reinforce()
	if not hud.completed[1] and Director._flat_dist(player.global_position, wreck.global_position) > 29:
		Game.hud.set_prompt("Вернитесь к горящей машине")
	else:
		Game.hud.set_prompt("")


func _calm() -> void:
	player.calm_down()
	await get_tree().create_timer(0.72, false).timeout
	if not player.is_dead:
		view.queue_free()
		director.finish_mission()


## Exactly as many living grannies as unfinished tasks. A spoiled or strayed one goes (out of sight, so
## nobody sees her leave) and a fresh one takes her place; the shot-in-progress one is kept.
func _reinforce() -> void:
	var at := player.global_position
	for g: Granny in candidates.duplicate():
		if not is_instance_valid(g) or not g.is_alive():
			candidates.erase(g)
	for g: Granny in director._living.duplicate():
		if g.state == Granny.S.AMBUSH and not candidates.has(g):
			continue   # the forest ambush is no target of any task
		if _protected(g) or g == held:
			continue
		if not candidates.has(g):
			_discard(g)
		elif _usable(g, at):
			_spoil_t.erase(g)
		elif not _in_view(g):
			_discard(g)
		else:
			# spoiled, and in sight: she stays counted for a while, then gives up by herself (no kill credit)
			_spoil_t[g] = _spoil_t.get(g, 0.0) + REINFORCE_STEP
			if _spoil_t[g] >= SPOIL_LIMIT:
				g._die(g.global_position - player.global_position, false, false, false)
	for g: Granny in candidates.duplicate():
		if not g.is_alive():
			candidates.erase(g)   # the ones that just gave up
	var want := hud.completed.count(false)
	while candidates.size() > want:
		_discard(_extra(at))
	for i in want - candidates.size():
		if not _spawn_target():
			break


## The shot-in-progress granny: she keeps her progress whatever happens to her.
func _protected(g: Granny) -> bool:
	return g == shot_target and hud.shot_progress > 0


## Still good for a task: not blinded, no limb gone, not far off.
func _usable(g: Granny, at: Vector3) -> bool:
	return not g.blinded and g.lost.is_empty() and g.global_position.distance_to(at) <= 36.0


## Any part of her (feet, middle, head, a little across the view) in the frame and not hidden.
func _in_view(g: Granny) -> bool:
	var cam = player.camera
	var across: Vector3 = cam.global_basis.x * 0.4
	for h in [0.2, 0.9, 1.6]:
		for s in [-1.0, 0.0, 1.0]:
			var p: Vector3 = g.global_position + Vector3.UP * h + across * s
			if cam.is_position_in_frustum(p) and director._visible_from_player(p):
				return true
	return false


## The one to drop when there are too many: a spoiled one out of view first, then any spoiled, then the last.
func _extra(at: Vector3) -> Granny:
	for g in candidates:
		if not _usable(g, at) and not _in_view(g):
			return g
	for g in candidates:
		if not _usable(g, at):
			return g
	return candidates.back()


func _discard(g: Granny) -> void:
	candidates.erase(g)
	_spoil_t.erase(g)
	director._remove_granny(g)
	g.queue_free()


## One fresh granny in front of him: a loose arc across the road, biased towards the flames for the kick.
## The first attempts want her in sight; later ones take any clear spot, so the count is never left short.
func _spawn_target() -> bool:
	var at := player.global_position
	var toward := ((wreck.global_position-at)*FLAT).normalized()
	if toward.length_squared() < 0.5 or at.distance_to(wreck.global_position) < 7 or Game.fair_spawns():
		toward = player.forward()
	for attempt in 36:
		var angle := randf_range(-1.25, 1.25) if attempt > 0 or not candidates.is_empty() else 0.0
		var pos := at*FLAT + toward.rotated(Vector3.UP, angle)*randf_range(8, 14)
		var spot := director._snap_nav(pos)
		if spot == Vector3.INF or not director.map.in_town(spot) or spot.distance_to(wreck.global_position) < 2.8:
			continue
		if not director.nearby_grannies(spot, 1.6).is_empty():
			continue
		if attempt < 24 and not director._visible_from_player(spot):
			continue
		var g := director.spawn_granny(spot)
		g.face_off(randf_range(2.4, 3.6))
		g.look_at(Vector3(at.x, spot.y, at.z))
		g.limb_shot.connect(_shot.bind(g))
		g.tree_exiting.connect(_forget.bind(g))
		candidates.append(g)
		return true
	return false


func _forget(g: Granny) -> void:
	legs_shot.erase(g.spawn_order)
	candidates.erase(g)
	_spoil_t.erase(g)


func _shot(_part: String, g: Granny) -> void:
	if hud.completed[0]:
		return
	var progress := 2 - g.legs_left()
	var arms := int(g.lost.has("Arm_L")) + int(g.lost.has("Arm_R"))
	if arms == 0 and progress == 2:
		legs_shot[g.spawn_order] = Engine.get_physics_frames()
	elif arms > 0:
		# A shotgun blast applies several hits in pellet order. It cannot be
		# both the last leg shot and the first arm shot.
		if not legs_shot.has(g.spawn_order) or legs_shot[g.spawn_order] == Engine.get_physics_frames():
			legs_shot.erase(g.spawn_order)
			Game.hud.flash_message("Сначала обе ноги!", 0.9)
			progress = 0
		else:
			progress += arms
	shot_target = g
	hud.shot_progress = progress
	hud.panel.queue_redraw()
	if progress == 4:
		g._die(player.forward(), false)
		_complete(0)


func _complete(task: int) -> void:
	hud.completed[task] = true
	if not hud.completed.has(false):
		Achievements.unlock(&"revenge")
		for g: Granny in director._living.duplicate():
			if g.state != Granny.S.AMBUSH or candidates.has(g):
				_discard(g)   # no tasks left: none of them stays (the forest ambush is not a task's)
	hud.panel.queue_redraw()
	Audio.play("hint", -2.0, 0.0)


func busy() -> bool:
	return action != Action.FREE


## The revenge is on: some of its tasks are still to do (a finished one is no longer a checkpoint's reason to replay it).
func unfinished() -> bool:
	return hud.completed.has(false)


func handle_input(event: InputEvent) -> bool:
	if not busy():
		if not hud.completed[1] and (event.is_action_pressed("kick") or (event is InputEventMouseButton and event.pressed
				and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN])):
			wheel = true
			return true
		return false
	if event.is_action("fire"):
		dragging = event.is_pressed()
	if action == Action.PULL and dragging and event is InputEventMouseMotion:
		var dir: Vector2 = DRAGS[index].normalized()
		# Relative motion keeps the pointer captured, including in windowed mode.
		var motion: Vector2 = event.relative
		var along := motion.dot(dir) - 0.42*absf(motion.dot(dir.orthogonal()))
		travel = clampf(travel + along/118.0, 0, 1)
	return true


func try_grab(dashing: bool) -> bool:
	var burn := wheel
	wheel = false
	if not burn and (not dashing or hud.completed[2]):
		return false
	var target := _nearest(burn)
	if not target:
		if burn:
			Game.hud.flash_message("Подойдите ближе и наведитесь на бабку", 1.0)
		return false
	var to_fire := (wreck.global_position - player.global_position)*FLAT
	if burn:
		if to_fire.length() > 29 or not _clear(player.eye_position(), wreck.global_position + Vector3.UP*1.5, Game.LAYER_WORLD):
			Game.hud.flash_message("Подойдите к огню без преград", 1.2)
			return false
		# Hit the near end of the hood. The cabin's opaque smoke hides the far side.
		var local := wreck.to_local(player.global_position)*FLAT
		var edge := local / maxf(1.0, maxf(absf(local.x)/1.09, absf(local.z)/2.07))
		landing = wreck.to_global(edge + Vector3.UP*1.59)
		var offset := (target.global_position - player.global_position)*FLAT
		var along := offset.dot(to_fire.normalized())
		kick = along > 0 and along < to_fire.length() and offset.cross(to_fire.normalized()).length() < minf(1.05, along*0.44)
	held = target
	held.set_physics_process(false)
	held.state = Granny.S.AMBUSH
	held.velocity = Vector3.ZERO
	held.collision_layer = 0
	for area in held.hitboxes.values():
		area.collision_layer = 0
	player.controls_enabled = false
	player.weapons.set_holstered(true)
	player._dash_t = 0
	player.velocity = Vector3.ZERO
	player._set_crouched(false)
	start_yaw = player._yaw
	start_pitch = player._pitch
	var aim := to_fire if burn else (held.global_position - player.global_position)*FLAT
	aim_yaw = atan2(-aim.x, -aim.z)
	aim_pitch = -0.12 if not burn else -atan2(0.52, maxf(to_fire.length(), 1.0))
	index = 0
	dragging = false
	view.show()
	pose.begin(player.camera, held, view)
	_change((Action.KICK if kick else Action.THROW) if burn else Action.GRAB)
	Audio.play("hero_whoosh", -6)
	Game.hud.set_prompt("")
	return true


func _nearest(burn: bool) -> Granny:
	var best: Granny
	var score := INF
	for g in candidates:
		if not is_instance_valid(g) or not g.is_alive() or g.is_queued_for_deletion():
			continue
		if not burn and (not g.lost.is_empty() or g.parts.size() != Granny.PARTS.size()):
			continue
		var delta := g.global_position-player.global_position
		if absf(delta.y) > (1.35 if burn else 2.4):
			continue
		var flat := delta*FLAT
		var facing := flat.normalized().dot(player.forward() if burn else player._dash_dir)
		if facing < (0.61 if burn else 0.38) or flat.length() > (4.1 if burn else 1.48):
			continue
		var rank := flat.length() + (1.0-facing)*5
		if rank < score and _clear(player.eye_position(), g.parts.Torso.global_position, WALLS):
			best = g
			score = rank
	return best


func _clear(a: Vector3, b: Vector3, mask: int) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(a, b, mask)
	return player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _change(next: Action) -> void:
	action = next
	age = 0.0


func step(dt: float) -> void:
	age += dt
	player.velocity.y -= Player.GRAVITY*dt
	player.move_and_slide()
	player._was_on_floor = player.is_on_floor()
	player.dash_charges = minf(Player.DASH_CHARGES, player.dash_charges + dt/Player.DASH_REGEN)
	if action in [Action.GRAB, Action.KICK, Action.THROW]:
		var turn := smoothstep(0, 0.29 if action != Action.THROW else 0.62, age)
		player.set_look(lerp_angle(start_yaw, aim_yaw, turn), lerpf(start_pitch, aim_pitch, turn))
	player._update_camera(dt, 0, Vector2.ZERO)
	var framing := 80.0
	if action in [Action.FLIGHT, Action.BURN]:
		var zoom := smoothstep(0.12, 0.86, age/flight_time) if action == Action.FLIGHT else 1.0 - smoothstep(0.88, 1.35, age)
		framing -= zoom * lerpf(18.0, 53.0, smoothstep(3, 18, landing.distance_to(player.global_position)))
	player.camera.fov = lerpf(player.camera.fov, framing, minf(1, dt*24))
	pose.clock += dt
	match action:
		Action.GRAB:
			pose.lift(smoothstep(0, 0.37, age))
			if age >= 0.42:
				_begin_pull()
		Action.PULL:
			_pull(dt)
		Action.SNAP:
			pose.recover(index, smoothstep(0, 0.38, age))
			if age >= 0.39:
				index += 1
				if index == PARTS.size():
					_defend_or_finish()
				else:
					_begin_pull()
		Action.THROW, Action.KICK:
			if kick:
				pose.kick(smoothstep(0.04, 0.31, age))
			else:
				pose.lift(smoothstep(0, 0.32, age), smoothstep(0.34, 0.68, age))
			if age >= (0.31 if kick else 0.68):
				_launch()
		Action.FLIGHT:
			_fly()
		Action.BURN:
			pose.burn(age)
			if age >= 1.35:
				held._die(player.forward(), false, true)
				held.queue_free()
				_complete(1)
				_release()
		Action.DEFEND:
			_defend(dt)


func _defend_or_finish() -> void:
	var best := INF
	for g: Granny in director.nearby_grannies(player.global_position, 4.3):
		if not g.is_alive() or g.blinded or g.legs_left() == 0:
			continue
		var point := _torso_centre(g)
		var d := player.eye_position().distance_squared_to(point)
		if d < best and _clear(player.eye_position(), point, WALLS):
			best = d
			counter_target = g
	if not counter_target:
		_complete(2)
		_release()
		return
	held = null
	view.hide()
	counter_slot = player.weapons.current
	counter_fired = false
	player.weapons.draw_reaction_shotgun()
	_change(Action.DEFEND)


func _torso_centre(g: Granny) -> Vector3:
	var box: AABB = g.boxes.Torso
	return (g.parts.Torso as Node3D).to_global(box.get_center())


func _defend(dt: float) -> void:
	if not counter_fired and is_instance_valid(counter_target) and counter_target.is_alive():
		var point := _torso_centre(counter_target)
		var dir := player.eye_position().direction_to(point)
		var turn := minf(1.0, dt * 18.0)
		player.set_look(lerp_angle(player._yaw, atan2(-dir.x, -dir.z), turn),
			lerpf(player._pitch, asin(dir.y), turn))
		if age >= 0.24 and _clear(player.eye_position(), point, WALLS):
			player.weapons.fire_reaction_shot(counter_target, point)
			counter_fired = true
	if age >= 0.52:
		counter_target = null
		_complete(2)
		_release()
		player.weapons._switch_t = 0.0
		player.weapons.switch_to(counter_slot)


func _begin_pull() -> void:
	travel = 0
	effort = 0
	_change(Action.PULL)
	hud.pull(index, DRAGS[index].normalized(), 0, 0)


func _pull(dt: float) -> void:
	dragging = Input.is_action_pressed("fire")   # held before the grab, let go in a pause: no event tells
	if not dragging:
		travel = move_toward(travel, 0.0, 3.4*dt)
	var old := effort
	var head := index == 4
	# A fast flick cannot skip the strain. Hold the handle out against resistance.
	var limit := smoothstep(0.12, 0.91, travel)
	effort = move_toward(effort, limit, dt / (1.86 if head else 1.24))
	if old < 0.18 and effort >= 0.18:
		Audio.play(Audio.pick("granny_scream", 4), -1, 0.15)
	if old < 0.56 and effort >= 0.56:
		Audio.play("limb_rip", -6, 0.16)
		player.add_trauma(0.31)
	pose.pull(index, PARTS[index], travel, effort)
	hud.pull(index, DRAGS[index].normalized(), travel, effort)
	if effort < 1:
		return
	hud.gesture.hide()
	pose.snap(index, PARTS[index])
	player.add_trauma(0.67 if head else 0.48)
	Game.hud.blood_splash(0.24 if head else 0.13)
	Audio.play("bone_crack", 2.0, 0.14)
	Audio.play("head_pop" if head else Audio.pick("gore_splat", 3), -2)
	_change(Action.SNAP)


func _launch() -> void:
	launch = held.global_transform
	flight_time = clampf(launch.origin.distance_to(landing)/19, 0.42, 1.38)
	player.add_trauma(0.47)
	Audio.play("hit_flesh_3" if kick else "dash", 1.0)
	Audio.play(Audio.pick("granny_scream", 4))
	_change(Action.FLIGHT)


func _fly() -> void:
	var k := minf(1, age/flight_time)
	pose.fly(launch, landing, k, flight_time, kick)
	if k >= 1:
		Audio.play_at("granny_scream_2", landing, 2)
		Effects.sparks(landing, Vector3.UP)
		var flame := FX.plume(held, Color("ff4909"), 0.19, 1.45, 0.43, 17, true)
		flame.position = Vector3.UP*0.47
		flame.emitting = true
		pose.scorch()
		_change(Action.BURN)


func _release() -> void:
	view.hide()
	player.weapons.set_holstered(false)
	player.controls_enabled = true
	held = null
	_change(Action.FREE)
