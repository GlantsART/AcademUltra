extends Node
## Command-line test hooks (after "--"):
##   --shot=<abs path.png>  --frames=N  --view=player|top|yarche|car|grannies|forest|store|bench|door
##   --shots=45,67,112  additional frames saved next to --shot with a frame number
##   --skipintro  --cartest  --grannies=N  --shoot  --kill  --win  --novsync (FPS checks)
##   --stuck=under|building|wedge (skips the intro and exercises the stuck detector)
##   --drone (frame 20: the FPV drone of the "cheese" punishment is sent at the player; use with --skipintro)
##   --flowtest (store finale)  --ambienttest  --escapetest (button, car, autopilot out of the zone, ending)
##   --frametrace (real frame times: a long one means the main thread was blocked)  --restarttest (once, at frame 200)
##   --cam=x,y,z --look=x,y,z  free camera (screenshots of a place)
##   --smash=road_fence|sign_crossing|lamp_mushroom|fence_section|sign_bus|stop|tree  with --cartest: the Niva is put
##     30 m in front of the nearest such thing with a clear run and drives straight through it
##     (--smashcam: a fixed camera beside the thing, for --shots)
##   --smooth  with --escapetest: how evenly the drawn Niva moves from frame to frame (spread of speed per frame,
##     the drawn body against the raw physics body)
##   --fight  with --mission=3..6: skip to altar, minigun, cider or the duel at the House of Scientists
##   --rescue  with --mission=6: start with the angry crowd and Sonya's jump
##   --ride  (a route point past the bar, e.g. --mission=6) on the scooter at once, the throttle held
##   --lookat=yaw,pitch  with --ride: the gaze held at that angle to the riding direction (screenshots of the hands)
##   --via=x,z;x,z  with --ride / --clearraid: the riding bot goes through these road points first
##   --dodge  with --ride: Shift (a jink aside) whenever a granny near him leaps at him
##   --gdbg  with --ride: the chasing grannies' run against the road and against him, every 20 frames
##   --drunk  drunk at once (the cider's effect)
##   --clearraid=N  with --mission=5 --fight: the raid dies at frame N, then the scooter is taken and ridden on
##   --walkin  with --mission=5: opens the bar's door and walks down to the counter by himself, drinks
##   --god  grannies cannot kill him (route and ride tests)
##   --navprobe=N  at frame N: the navigation round the bar's door and stairs, and a path from the street to the bar
##   --mission=1..N|rage|yarche|button|escape|drive  start right before that part of the story (skips the intro;
##     N = number of waypoints, the last one is "yarche"; everything is played by hand)
## Example: godot --path game -- --view=grannies --grannies=6 --shot=D:/x.png --frames=240
## Video of the ending: godot --path game --write-movie D:/end.avi --fixed-fps 30 -- --skipintro --escapetest --frames=1500

var args := {}
var frame := 0
var _car_start := Vector3.ZERO
var _fire_hold := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100   # simulated input must land before the weapons read it
	process_physics_priority = -100   # (process_priority does not affect _physics_process)
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ("" if kv[0] == "mission" else "1")   # bare --mission is a mistake
	print("DEBUG args: ", args)


var _ft_last := 0
var _ft_max := 0
var _ft_t0 := 0


func _process(_delta: float) -> void:
	frame += 1
	if args.has("frametrace"):
		var now := Time.get_ticks_msec()
		if _ft_t0 == 0:
			_ft_t0 = now
		if _ft_last > 0:
			_ft_max = maxi(_ft_max, now - _ft_last)
		if frame <= 30:
			print("FTF frame=%d dt_ms=%d t=%d" % [frame, now - _ft_last if _ft_last > 0 else -1, now])
		_ft_last = now
		if frame % 30 == 0:
			print("FT t=%.1fs frame=%d max_frame_ms=%d fps=%d state=%d" % [(now - _ft_t0) / 1000.0, frame, _ft_max, Engine.get_frames_per_second(), Game.state])
			_ft_max = 0
	var d: Director = Game.director
	var p: Player = Game.player
	if d == null or p == null:
		return
	if frame == 5:
		if args.has("novsync"):
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var started := args.has("mission") and _start_mission(d, p, String(args["mission"]))
		if not started and (args.has("skipintro") or args.has("stuck")):
			d.skip_intro()
		_apply_view(args.get("view", "player"))
		if args.has("cam"):   # a free camera for screenshots: --cam=x,y,z --look=x,y,z
			var a := String(args["cam"]).split_floats(",")
			var l := String(args.get("look", "0,0,0")).split_floats(",")
			var cam := Camera3D.new()
			cam.fov = 70.0
			get_tree().current_scene.add_child(cam)
			cam.global_position = Vector3(a[0], a[1], a[2])
			cam.look_at(Vector3(l[0], l[1], l[2]), Vector3.UP)
			cam.make_current()
		if args.has("stuck"):
			_place_stuck(p, args["stuck"])
		if args.has("grannies"):
			var n := int(args["grannies"])
			var fwd := p.forward()
			fwd.y = 0
			fwd = fwd.normalized()
			for i in n:
				var side := fwd.cross(Vector3.UP)
				var g := d.spawn_granny(p.global_position + fwd * (7.0 + i * 1.5) + side * (float(i % 3) - 1.0) * 2.2, (i % 3) + 1)
				g.state = Granny.S.AMBUSH if args.has("freeze") else Granny.S.CHASE
		if args.has("flowtest"):
			d.wp_index = Game.map.waypoints.size() - 1
			d._show_waypoint()
			p.global_position = d.store_capture_point() + Vector3(0, 0.2, 0)
		if args.has("cartest"):
			p.global_position = Game.car.global_position + Vector3(2, 0, 0)
			if args.has("crowd"):
				d.phase = Director.Phase.BUTTON
				p.global_position = Game.map.red_button.global_position + Vector3(0, 0, 0.5)
				d.on_interact()   # press the button: timer + crowd
				p.global_position = Game.car.global_position + Vector3(2, 0, 0)
			d.phase = Director.Phase.ESCAPE_FOOT
			d.on_interact()
			_car_start = Game.car.global_position
			if args.has("runover"):
				var c: GetawayCar = Game.car
				for i in 8:
					var g := d.spawn_granny(c.global_position + c.forward() * (14.0 + i * 3.0) + c.global_basis.x * randf_range(-0.6, 0.6), (i % 3) + 1)
					g.state = Granny.S.AMBUSH
	if args.has("smash") and frame == 6:
		_smash_setup(String(args["smash"]))
	if args.has("smash") and frame > 6:
		_smash_log()
	if args.has("smooth") and frame > 6:
		_smooth_log()
	if args.has("cartest") and frame > 5:
		Input.action_press("move_forward")
		if frame > 120 and not args.has("runover") and not args.has("smash") and not args.has("smooth"):
			Input.action_press("move_left")
		if frame == 119 or frame == 240:
			var c: GetawayCar = Game.car
			var moved := c.global_position - _car_start
			print("CARTEST frame=%d speed_fwd=%.2f moved_along_forward=%.2f yaw=%.2f vel=%s" % [frame, c.linear_velocity.dot(c.forward()), moved.dot(c.forward()), c.global_rotation.y, c.linear_velocity])
	if args.has("flowtest") and frame > 5:
		_flow_test(d, p)
	if args.has("escapetest") and frame > 5:
		_escape_test(d, p)
	if args.has("ambienttest") and frame > 5:
		p.invulnerable_until = Time.get_ticks_msec() / 1000.0 + 5.0
		if frame % 120 == 0:
			var wander := 0
			for g in d.grannies:
				if is_instance_valid(g) and g.is_alive() and g.state == Granny.S.WANDER:
					wander += 1
			print("AMBIENT frame=%d t=%.0f alive=%d wandering=%d nearest=%.1f arena=%s kills=%d/%d budget=%d" % [frame, d.elapsed, d.alive_count(), wander, _nearest(d, p), d.arena_active, d.arena_kills, d.arena_target, d.arena_budget])
		if frame == int(args.get("jumpat", "1800")):
			# run off: strays must not trail behind
			var obj := d.objective_position()
			p.global_position = Vector3(obj.x, 0.3, obj.z) + Vector3(-6, 0, 0)
			print("AMBIENT teleported towards objective")
	if args.has("fight") and frame == 12:
		_start_fight(d, p)
	if args.has("rescue") and frame == 12 and d.map.waypoints[d.wp_index].get("id") == "dom_uchenyh":
		d.start_duel(true)
		d.mission._down()
		d.mission._rush()
	if args.has("fight") and frame > 12 and frame % int(args.get("every", "120")) == 0:
		var near: Node3D = null
		for g in d.grannies:
			if is_instance_valid(g) and g.is_alive() and (near == null
					or g.global_position.distance_to(p.global_position) < near.global_position.distance_to(p.global_position)):
				near = g
		print("FIGHT frame=%d drunk=%.2f alive=%d kills=%d/%d dead=%s nearest=%s" % [frame, p.drunk, d.alive_count(), d.arena_kills,
			d.arena_target, p.is_dead, "-" if near == null else "%.1fm y=%.1f" % [near.global_position.distance_to(p.global_position), near.global_position.y]])
	if args.has("navprobe") and frame == int(args["navprobe"]) and Game.map.mission_props.has("bar"):
		var kit: Dictionary = Game.map.mission_props["bar"]
		var nm := p.get_world_3d().navigation_map
		var xf: Transform3D = kit["xf"]
		for lp: Vector3 in [Vector3(8.8, 0, 1.62), Vector3(6.2, 0, 1.62), Vector3(4.0, -1.3, 1.2), Vector3(0.3, BarSet.V, 1.0),
				Vector3(0.3, BarSet.V, -0.9), Vector3(-3.0, BarSet.F, -6.0), BarSet.hall_xf() * BarSet.DRINK_AT]:
			var wp3: Vector3 = xf * lp
			var cp := NavigationServer3D.map_get_closest_point(nm, wp3)
			print("NAVPROBE local=%s closest_off=%.2f closest=%s" % [lp, cp.distance_to(wp3), xf.affine_inverse() * cp])
		var path := NavigationServer3D.map_get_path(nm, xf * Vector3(9.5, 0, 5.0), kit["drink_at"], true)
		var pts := []
		for q in path:
			pts.append(xf.affine_inverse() * q)
		print("NAVPROBE path(local)=", pts)
	if args.has("drunk") and frame == 12:
		p.get_drunk(0.5)
	if args.has("ride") and frame == 14:
		if d.scooter == null and Game.map.mission_props.has("bar"):
			d.scooter = Game.map.mission_props["bar"]["scooter"]
		if d.scooter:
			d.scooter.global_transform = Transform3D(Basis(Vector3.UP, p.rotation.y), p.global_position * Vector3(1, 0, 1))
			p.ride(d.scooter)
	if args.has("clearraid") and d.mission is MissionBar:
		_clear_raid(d, p, frame - int(args["clearraid"]))
	if (args.has("ride") or args.has("clearraid")) and frame > 14 and frame % 60 == 0 and p.vehicle:
		var hit := p.get_last_slide_collision()
		print("RIDE frame=%d pos=%s speed=%.1f alive=%d wp=%d hit=%s" % [frame, p.global_position, p._ride_speed, d.alive_count(), d.wp_index,
			"-" if hit == null else "%s n=%s" % [(hit.get_collider() as Node).get_path() if hit.get_collider() is Node else "?", hit.get_normal()]])
		if hit and hit.get_collider() is CollisionObject3D:
			var co := hit.get_collider() as CollisionObject3D
			var sh := co.shape_find_owner(hit.get_collider_shape_index())
			var own := co.shape_owner_get_owner(sh) as Node3D
			print("RIDE hit shape owner=%s pos=%s shape=%s" % [own.name, own.global_position, co.shape_owner_get_shape(sh, 0)])
	if (args.has("walkin") or args.has("walkout")) and d.mission is MissionBar:
		_walk_in(d, p)
	if args.has("god"):
		p.invulnerable_until = Time.get_ticks_msec() / 1000.0 + 1.0
	if (args.has("ride") or args.has("clearraid")) and d.mission and d.mission.get_script() == preload("res://scripts/mission_duel.gd"):
		for action in ["move_forward", "move_left", "move_right", "dash"]:
			Input.action_release(action)
		args.erase("ride")
		args.erase("clearraid")
		print("RIDE arrived at the House of Scientists")
	if (args.has("ride") or args.has("clearraid")) and frame > 20 and p.vehicle:
		Input.action_press("move_forward")
		var to := _ride_aim(d, p) - p.global_position
		var fwd := -Basis(Vector3.UP, p._ride_heading).z
		var err := atan2(fwd.cross(Vector3(to.x, 0, to.z)).y, fwd.dot(Vector3(to.x, 0, to.z)))
		Input.action_release("move_left")
		Input.action_release("move_right")
		if absf(err) > 0.05:
			Input.action_press("move_left" if err > 0.0 else "move_right", clampf(absf(err) * 2.0, 0.2, 1.0))
	if args.has("dodge") and p.vehicle and frame > 20:   # --dodge: Shift as soon as a granny near him leaps
		if Input.is_action_pressed("dash"):
			Input.action_release("dash")
		else:
			for g in d.nearby_grannies(p.global_position, 14.0):
				if g.state == Granny.S.LEAP and p.dash_charges >= 1.0 and not g.has_meta("dodged"):
					g.set_meta("dodged", true)
					Input.action_press("dash")
					print("DODGE frame=%d granny at %.1fm" % [frame, g.global_position.distance_to(p.global_position)])
					break
	if args.has("gdbg") and p.vehicle and frame % 20 == 0:   # --gdbg: how the roadside grannies run at him
		var fwd := -Basis(Vector3.UP, p._ride_heading).z
		for g in d.nearby_grannies(p.global_position, 45.0):
			if g.state != Granny.S.CHASE:
				continue
			var to: Vector3 = p.global_position - g.global_position
			to.y = 0.0
			var gv := Vector3(g.velocity.x, 0.0, g.velocity.z)
			print("GDBG frame=%d dist=%.1f ahead=%.1f lateral=%.1f speed=%.1f run_vs_road=%.0fdeg run_vs_him=%.0fdeg" % [frame, to.length(),
				-to.dot(fwd), absf(to.dot(fwd.cross(Vector3.UP))), gv.length(),
				rad_to_deg(gv.angle_to(fwd)) if gv.length() > 0.5 else -1.0, rad_to_deg(gv.angle_to(to)) if gv.length() > 0.5 else -1.0])
	if args.has("lookat") and p.vehicle and frame > 20:   # --lookat=yaw,pitch: the gaze against the riding direction
		var lk := String(args["lookat"]).split_floats(",")
		p.set_look(p._ride_heading + lk[0], lk[1])
	if args.has("shoot") and frame > 30 and frame % 20 == 0:
		_fire_pulse()
	if args.has("kill") and frame == 60:
		p.kill("granny", null)
	if args.has("drone") and frame == 20:   # after --skipintro (frame 5): sends the FPV drone of the "cheese" punishment
		var cheese := Game.main.get_node_or_null("CheeseWatch") as CheeseWatch
		if cheese:
			cheese.launch_drone()
	if args.has("restarttest") and frame == 200 and not Engine.has_meta("restarted"):
		Engine.set_meta("restarted", true)   # once: the reloaded scene makes a new debug node
		print("RESTART now")
		Game.restart()
	if args.has("win") and frame == 30:
		d._finish(true)
	var frames := int(args.get("frames", "0"))
	if args.has("shot") and str(frame) in String(args.get("shots", "")).split(","):
		var still := get_viewport().get_texture().get_image()
		still.save_png(String(args["shot"]).get_basename() + "-%d.png" % frame)
	if frames > 0 and frame == frames:
		if args.has("shot"):
			var img := get_viewport().get_texture().get_image()
			img.save_png(String(args["shot"]))
			print("SHOT saved ", args["shot"], " fps=", Engine.get_frames_per_second(), " grannies=", d.alive_count(), " kills=", Game.kills)
		get_tree().quit()


var _smash_seen := 0
var _smash_swaying := {}
var _smooth_last := Vector3.ZERO
var _smooth_raw_last := Vector3.ZERO
var _smooth_v: Array[float] = []
var _smooth_raw: Array[float] = []


func _smash_setup(kind: String) -> void:
	var c: GetawayCar = Game.car
	var br := get_tree().get_first_node_in_group("breakables") as Breakables
	var best := {}
	var best_d := INF
	var space := c.get_world_3d().direct_space_state
	var skip: Array[RID] = []
	for sb in get_tree().get_nodes_in_group("breakable_static"):
		skip.append((sb as CollisionObject3D).get_rid())
	var targets: Array[Transform3D] = []
	if kind == "stop":
		for st: Dictionary in br._stops:
			var sx := (st.node as Node3D).global_transform
			targets.append(Transform3D(Basis(Vector3.UP, PI) * sx.basis, sx.origin))   # from the road (-Z side)
	elif kind == "tree":
		var ts := TreeSway.current
		for k in ts._cells:
			for entry: Array in ts._cells[k]:
				var mmi := entry[0] as MultiMeshInstance3D
				for i in mmi.multimesh.instance_count:
					var o := mmi.position + mmi.multimesh.get_instance_transform(i).origin
					if o.distance_to(c.global_position) < 250.0:
						targets.append(Transform3D(Basis.IDENTITY, o))
	else:
		for it: Dictionary in br._items:
			if String(it.kind).trim_prefix("kit:") == kind:
				targets.append(it.xf)
	var steps := 30 if kind == "tree" else 36   # a trunk is solid: the run ends 3 m short of it
	for xf: Transform3D in targets:
		var d := xf.origin.distance_to(c.global_position)
		if d >= best_d:
			continue
		var dirs := [xf.basis.z] if kind == "stop" else [xf.basis.z, -xf.basis.z, xf.basis.x, -xf.basis.x]
		for dv in dirs:
			var dir: Vector3 = (dv as Vector3).normalized()
			var start: Vector3 = xf.origin + dir * 30.0
			# a car-wide corridor up to the thing (its own collider excluded), and room behind the start
			var q := PhysicsShapeQueryParameters3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(2.4, 1.2, 1.0)
			q.shape = box
			q.collision_mask = Game.LAYER_WORLD
			q.transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), start + dir * 3.0 + Vector3.UP * 0.9)
			var free := true
			q.exclude = skip
			for step in steps:   # boxes along the run and past the thing (a sweep misses thin tree-trunk shells)
				q.transform.origin = start + dir * 3.0 - dir * float(step) + Vector3.UP * 0.9
				if not space.intersect_shape(q, 1).is_empty():
					free = false
					break
			if free:
				best = {"start": start, "at": xf.origin}
				best_d = d
				break
	if best.is_empty():
		print("SMASH no clear target for ", kind)
		return
	var at: Vector3 = best.at
	var start: Vector3 = best.start
	c.global_transform = Transform3D(Basis.looking_at(at - start, Vector3.UP), start + Vector3.UP * 0.6)
	c.linear_velocity = Vector3.ZERO
	c.angular_velocity = Vector3.ZERO
	print("SMASH target ", kind, " at ", at, " from ", start)
	if args.has("smashcam"):
		var cam := Camera3D.new()
		cam.fov = 60.0
		get_tree().current_scene.add_child(cam)
		var side := (at - start).normalized().cross(Vector3.UP)
		cam.global_position = at + side * 9.0 + (start - at).normalized() * 4.0 + Vector3.UP * 2.5
		cam.look_at(at + Vector3.UP * 1.0 + (at - start).normalized() * 3.0, Vector3.UP)
		cam.make_current()


func _smash_log() -> void:
	var br := get_tree().get_first_node_in_group("breakables") as Breakables
	var c: GetawayCar = Game.car
	for key in TreeSway.current._active:
		if not _smash_swaying.has(key):
			_smash_swaying[key] = true
			print("SMASH tree sways frame=%d %s" % [frame, TreeSway.current._active[key]])
	while _smash_seen < br._debris.size():
		var rb := br._debris[_smash_seen]
		print("SMASH hit frame=%d car_speed=%.1f piece_v=%s piece_w=%s" % [frame, c.linear_velocity.length(), rb.linear_velocity, rb.angular_velocity])
		_smash_seen += 1
	if frame % 30 == 0 and c.linear_velocity.length() < 1.0 and frame > 60:
		# the car stopped on its own: what holds it (another thing on the run, not the target)
		var q := PhysicsShapeQueryParameters3D.new()
		var bx := BoxShape3D.new()
		bx.size = c.body_half() * 2.0 + Vector3(0.4, 0.6, 0.6)
		q.shape = bx
		q.transform = c.global_transform * Transform3D(Basis.IDENTITY, c.body_center())
		q.exclude = [c.get_rid()]
		q.collision_mask = 0xFFFFF
		for h in c.get_world_3d().direct_space_state.intersect_shape(q, 8):
			var o: Object = h.collider
			print("SMASH touching ", o.get_path() if o is Node else o, " layer=", (o as CollisionObject3D).collision_layer if o is CollisionObject3D else -1)
	if frame % 30 == 0:
		print("SMASH car frame=%d pos=%s speed=%.1f active=%s" % [frame, c.global_position, c.linear_velocity.length(), c.active])
	if frame % 30 == 0 and not br._debris.is_empty():
		var rb := br._debris[-1]
		print("SMASH piece frame=%d pos=%s up=%s v=%.1f car_speed=%.1f" % [frame, rb.global_position, rb.global_basis.y, rb.linear_velocity.length(), c.linear_velocity.length()])


func _smooth_log() -> void:
	var c: GetawayCar = Game.car
	c._update_visual()   # this node runs before the car: take this frame's drawn position
	var vis := c._vis_xf.origin
	var raw := c.global_position
	var dt := get_process_delta_time()
	if frame > 150 and frame < 900 and dt > 0.0:
		_smooth_v.append(vis.distance_to(_smooth_last) / dt)
		_smooth_raw.append(raw.distance_to(_smooth_raw_last) / dt)
	_smooth_last = vis
	_smooth_raw_last = raw
	if frame == 900:
		for pair in [["drawn", _smooth_v], ["physics", _smooth_raw]]:
			var a: Array[float] = pair[1]
			var mean := 0.0
			for x in a:
				mean += x
			mean /= a.size()
			var dev := 0.0
			var worst := 0.0
			for x in a:
				dev += (x - mean) * (x - mean)
				worst = maxf(worst, absf(x - mean))
			print("SMOOTH %s frames=%d mean_speed=%.2f spread=%.2f worst=%.2f fps=%d" % [pair[0], a.size(), mean, sqrt(dev / a.size()), worst, Engine.get_frames_per_second()])


## Exercise the normal detector, including its delays and input checks.
func _place_stuck(p: Player, mode: String) -> void:
	p.velocity = Vector3.ZERO
	match mode:
		"under":
			p.global_position.y = -5.0
		"building":
			var map := Game.map as AkademMap
			var nearest := INF
			var start := p.global_position
			for chunk in map.world._foot.values():
				for fp: Dictionary in chunk:
					var c := (fp.rect as Rect2).get_center()
					var pos := Vector3(c.x, 0.05, c.y)
					var d := pos.distance_squared_to(start)
					if d < nearest and map.in_town(pos) and map.in_building(pos, 0.0):
						nearest = d
						p.global_position = pos
		"wedge":
			# Pin him in mid-air with movement held, as if caught between two edges.
			var pin := p.global_position + Vector3.UP * 4
			Input.action_press("move_forward")
			for i in 210:
				if not is_instance_valid(p) or not p.controls_enabled or Game.intervention != "":
					break
				p.global_position = pin
				p.velocity = Vector3.ZERO
				await get_tree().physics_frame
			Input.action_release("move_forward")
		_:
			push_warning("--stuck: use under, building or wedge")


## Simulated click: "fire" is held for exactly one physics step, which is when Weapons reads it.
func _fire_pulse() -> void:
	Input.action_press("fire")
	_fire_hold = 2


func _physics_process(_delta: float) -> void:
	# runs before Player/Weapons in the tree: release lands before the next read
	if _fire_hold > 0:
		_fire_hold -= 1
		if _fire_hold == 0:
			Input.action_release("fire")
	# the tick after the shot still carries the impulse (Player has not moved yet)
	var p: Player = Game.player
	if p and args.has("_fire_y0") and not args.has("_jump") and p.weapons._cooldown > 0.0:
		print("FLOW shotgun at feet: vel=%s y0=%.2f" % [p.velocity, float(args["_fire_y0"])])
		args["_jump"] = args["_fire_y0"]


## Store finale: front-square arena -> quiet store -> crowd outside -> shotgun jump.
func _flow_test(d: Director, p: Player) -> void:
	p.invulnerable_until = Time.get_ticks_msec() / 1000.0 + 5.0
	if frame % 30 == 0:
		print("FLOW frame=%d phase=%d arena=%s front_cleared=%s budget=%d kills=%d/%d alive=%d crowd=%s in_store=%s" % [
			frame, d.phase, d.arena_active, d._front_cleared, d.arena_budget, d.arena_kills, d.arena_target,
			d.alive_count(), d._crowd_spawned, Game.map.in_yarche(p.global_position)])
	# Fast-forward each pack for the short escape smoke test. The separate
	# yarche_balance scenario plays the entire raid at combat speed.
	if d.phase == Director.Phase.ROUTE and d.raid and frame % 10 == 0:
		if not d.arena_active and d.raid.alive_count() == 0:
			p.global_position = d.map.yarche_door + Vector3.UP * 0.2
		d.raid.delay = 0.0
		for g in d._living:
			if g.raider:
				g.take_hit("Head", Granny.HEAVY_HP, Vector3.FORWARD, g.global_position)
				break
	if d.phase == Director.Phase.BUTTON and not args.has("_btn"):
		args["_btn"] = frame
		p.global_position = Game.map.red_button.global_position + Vector3(0, -1.0, 0.8)
	if args.has("_btn") and frame == int(args["_btn"]) + 60:
		p.global_position = Game.map.red_button.global_position + Vector3(0, -1.0, 0.8)
		d.on_interact()
		print("FLOW pressed button, alive=%d in_store=%s" % [d.alive_count(), Game.map.in_yarche(p.global_position)])
	if args.has("_btn") and frame == int(args["_btn"]) + 150:
		print("FLOW still inside: crowd=%s alive=%d" % [d._crowd_spawned, d.alive_count()])
		p.global_position = Game.map.yarche_door + Vector3(0, 0.2, 0)
	if args.has("_btn") and frame == int(args["_btn"]) + 160:
		print("FLOW stepped out: crowd=%s alive=%d dist_to_car=%.1f" % [d._crowd_spawned, d.alive_count(), p.global_position.distance_to(Game.car.global_position)])
		p.set_look(p.rotation.y, -1.45)
		p.weapons.switch_to(0)
	if args.has("_btn") and frame == int(args["_btn"]) + 200:
		args["_fire_y0"] = p.global_position.y
		p.weapons._cooldown = 0.0
		_fire_pulse()   # the shot happens in the next physics step; reported in _physics_process
	if args.has("_jump") and frame == int(args["_btn"]) + 225:
		print("FLOW after jump: height gain=%.2f" % (p.global_position.y - float(args["_jump"])))


## Button pressed, into the car, then an autopilot drives the escape road until the ending starts.
func _escape_test(d: Director, p: Player) -> void:
	if frame == 6:
		d.phase = Director.Phase.BUTTON
		p.global_position = Game.map.red_button.global_position + Vector3(0, -1.0, 0.8)
		d.on_interact()
		p.global_position = Game.car.global_position + Vector3(2, 0, 0)
		d.phase = Director.Phase.ESCAPE_FOOT
		d.on_interact()
		print("ESCAPE in car: phase=%d timer=%.1f road=%d pts" % [d.phase, d.timer_left, Game.map.highway.size()])
		return
	if d.phase != Director.Phase.DRIVE:
		Input.action_release("move_forward")
		Input.action_release("move_left")
		Input.action_release("move_right")
		return
	var c: GetawayCar = Game.car
	var hw: PackedVector2Array = Game.map.highway
	var q := Vector2(c.global_position.x, c.global_position.z)
	# pure pursuit: a point on the road some metres ahead of the car's spot on it
	var along := d._highway_progress(c.global_position).x + 7.0 + c.linear_velocity.length() * 0.35
	var aim := hw[hw.size() - 1]
	var acc := 0.0
	for i in hw.size() - 1:
		var seg := hw[i].distance_to(hw[i + 1])
		if acc + seg >= along:
			aim = hw[i].lerp(hw[i + 1], (along - acc) / maxf(seg, 0.01))
			break
		acc += seg
	var to := Vector3(aim.x - q.x, 0, aim.y - q.y)
	var fwd := c.forward()
	fwd.y = 0
	var ang := fwd.normalized().signed_angle_to(to.normalized(), Vector3.UP)
	# slow down before sharp turns: look at the road 35 m ahead
	var ahead_at := d._highway_progress(c.global_position).x + 35.0
	var ahead := hw[hw.size() - 1]
	var acc2 := 0.0
	for i in hw.size() - 1:
		var seg2 := hw[i].distance_to(hw[i + 1])
		if acc2 + seg2 >= ahead_at:
			ahead = hw[i].lerp(hw[i + 1], (ahead_at - acc2) / maxf(seg2, 0.01))
			break
		acc2 += seg2
	var bend := absf(fwd.normalized().signed_angle_to(Vector3(ahead.x - q.x, 0, ahead.y - q.y).normalized(), Vector3.UP))
	var speed := c.linear_velocity.length()
	Input.action_release("move_back")
	if bend > 0.45 and speed > 14.0:
		Input.action_release("move_forward")
		Input.action_press("move_back", 0.6)
	else:
		Input.action_press("move_forward", 0.8 if absf(ang) < 0.5 else 0.45)
	Input.action_release("move_left")
	Input.action_release("move_right")
	if ang > 0.04:
		Input.action_press("move_left", clampf(ang * 2.0, 0.0, 1.0))
	elif ang < -0.04:
		Input.action_press("move_right", clampf(-ang * 2.0, 0.0, 1.0))
	if frame % 60 == 0:
		print("ESCAPE f=%d pos=%s speed=%.1f left=%.0f m timer=%.1f in_town=%s" % [frame, c.global_position, c.linear_velocity.length(),
			d._highway_progress(c.global_position).y, d.timer_left, Game.map.in_town(c.global_position)])


## --fight (with --mission=3 or 4): straight into the stage's fight, past the talk — the ambush at the altar
## (he stands by it), the raid at the dormitory (he stands at the minigun). For tuning the balance.
func _start_fight(d: Director, p: Player) -> void:
	if d.wp_index < d.map.waypoints.size() and d.map.waypoints[d.wp_index].get("id") == "dom_uchenyh":
		d.start_duel(true)
	elif d.mission is MissionAltar:
		var m := d.mission as MissionAltar
		p.global_position = m.center + Vector3(3.0, 0.1, 0.0)
		p.set_look(PI * 0.5, -0.05)   # facing the altar from the east
		m._start_ambush()
	elif d.mission is MissionDorm:
		var m := d.mission as MissionDorm
		m._start_raid()
		p.global_position = m.minigun.seat_position()
		m.minigun.mount(p)
		m._show_gun_objective()
	elif d.mission is MissionBar:
		var m := d.mission as MissionBar
		m._open_door()
		p.global_position = (m._kit["drink_at"] as Vector3) + Vector3(0, 0.1, 0)
		p.velocity = Vector3.ZERO
		var to: Vector3 = (m._kit["cider_pos"] as Vector3) - p.global_position
		p.set_look(atan2(-to.x, -to.z), -0.25)
		m._drink()
	else:
		push_warning("--fight: the current route point is not a story stage (use --mission=3, 4, 5 or 6)")


## --clearraid=N (with --mission=5 --fight): at frame N every granny of the raid dies, then he walks out to the
## scooter, gets on with E and rides on with the throttle held (RIDE lines).
func _clear_raid(d: Director, p: Player, f: int) -> void:
	var m := d.mission as MissionBar
	if f == 0:
		d.arena_budget = 0
		for g in d.grannies:
			if is_instance_valid(g) and g.is_alive():
				g.take_hit("Head", 1000.0, Vector3.FORWARD, g.global_position + Vector3.UP * 1.5)
		print("CLEARRAID frame=%d state=%d" % [frame, m.state])
	elif f == 90:
		var s: Node3D = m._kit["scooter"]
		p.global_position = s.global_position + (m._kit["out"] as Vector3) * 1.2 + Vector3.UP * 0.1
		p.velocity = Vector3.ZERO
		print("CLEARRAID frame=%d state=%d drunk=%.2f prompt_ok=%s" % [frame, m.state, p.drunk, m.state == MissionBar.St.SOBER])
	elif f == 100:
		d.on_interact()
		print("CLEARRAID frame=%d riding=%s wp=%d" % [frame, p.vehicle != null, d.wp_index])


## --walkin (with --mission=5): from outside the door he opens it with E and walks down into the bar on his own
## legs to the counter, then drinks with E (WALKIN lines). Checks the stairs and the doorway for the player.
var _walk_i := 0
const WALK_PATH := [Vector3(6.0, 0.0, 1.62), Vector3(4.6, 0.0, 1.3), Vector3(3.0, -1.7, 1.2), Vector3(0.3, -2.6, 1.0),
	Vector3(-0.4, -2.6, -1.2), Vector3(-2.0, -3.0, -4.2), Vector3(-2.0, -3.0, -9.75), Vector3(-1.15, -3.0, -9.75)]
const WALK_OUT := [Vector3(-2.0, -3.0, -9.75), Vector3(-2.0, -3.0, -4.2), Vector3(-0.4, -2.6, -1.2), Vector3(0.3, -2.6, 1.0),
	Vector3(3.0, -1.7, 1.2), Vector3(5.6, 0.0, 1.62), Vector3(8.4, 0.0, 1.62), Vector3(9.8, 0.0, 1.62)]


func _walk_in(d: Director, p: Player) -> void:
	var m := d.mission as MissionBar
	var kit: Dictionary = m._kit
	var xf: Transform3D = kit["xf"]
	var out := args.has("walkout")
	var path: Array = WALK_OUT if out else WALK_PATH
	if frame == 20 and out:
		m._open_door()
		p.global_position = (kit["drink_at"] as Vector3) + Vector3.UP * 0.1
	elif frame == 20:
		p.global_position = (kit["door_out"] as Vector3) + (kit["door_dir"] as Vector3) * 0.6 + Vector3.UP * 0.1
		var to: Vector3 = (kit["door_in"] as Vector3) - p.global_position
		p.set_look(atan2(-to.x, -to.z), 0.0)
	elif frame == 40 and not out:
		d.on_interact()
		print("WALKIN frame=%d state=%d (1=inside)" % [frame, m.state])
	elif frame > 80 and _walk_i < path.size():
		var goal: Vector3 = xf * (path[_walk_i] as Vector3)
		var to := goal - p.global_position
		to.y = 0.0
		if to.length() < 0.5:
			_walk_i += 1
			print("WALKIN frame=%d reached %d at %s" % [frame, _walk_i - 1, xf.affine_inverse() * p.global_position])
			if _walk_i == path.size() and out:
				Input.action_release("move_forward")
				print("WALKOUT done frame=%d" % frame)
			elif _walk_i == path.size():
				Input.action_release("move_forward")
				var c: Vector3 = (kit["cider_pos"] as Vector3) - p.global_position
				p.set_look(atan2(-c.x, -c.z), -0.25)
				d.on_interact()
				print("WALKIN drink state=%d (2=drink)" % m.state)
			return
		p.set_look(atan2(-to.x, -to.z), 0.0)
		Input.action_press("move_forward")
		if frame % 30 == 0:
			print("WALKIN frame=%d leg=%d local=%s" % [frame, _walk_i, xf.affine_inverse() * p.global_position])
			for i in p.get_slide_collision_count():
				var c := p.get_slide_collision(i)
				var co := c.get_collider() as CollisionObject3D
				var own: Node = co.shape_owner_get_owner(co.shape_find_owner(c.get_collider_shape_index())) if co else null
				print("  hit %s/%s n_local=%s at=%s" % [co.name if co else "?", own.name if own else "?",
					xf.basis.inverse() * c.get_normal(), xf.affine_inverse() * c.get_position()])


## --mission: puts the player right before a part of the story and brings the Director there through
## its own steps; nothing is played automatically. Returns false (normal start) for an unknown value.
func _start_mission(d: Director, p: Player, value: String) -> bool:
	var m: MapBuilder = Game.map
	if m.waypoints.is_empty() or m.yarche == null:
		push_warning("--mission: the map has no waypoints or no store")
		return false
	var key := value.to_lower()
	var last := m.waypoints.size() - 1
	var idx := -1
	if key == "rage":
		start_rage(d)
		return true
	if key == "6" and not args.has("ride"):
		idx = m.waypoints.find_custom(func(w): return w.get("id") == "dom_uchenyh")
	elif key.is_valid_int() and int(key) >= 1 and int(key) <= last + 1:
		idx = int(key) - 1
	elif key == "yarche":
		idx = last
	elif not ["button", "escape", "drive"].has(key):
		push_warning("--mission='%s' is unknown. Use 1..%d, rage, yarche, button, escape or drive. Normal start." % [value, last + 1])
		return false
	var door := m.yarche_door
	var out := door - m.yarche.global_position   # from the store outwards, as in Director._front_point
	out.y = 0.0
	out = out.normalized()
	if idx >= 0:
		# outside the activation radius, on the side of the previous point (the start for the first one)
		var front := idx == last
		var target := d.store_capture_point() if front else MapBuilder.v3(m.waypoints[idx]["pos"])
		var radius := Director.STORE_CAPTURE_RADIUS if front else float(m.waypoints[idx].get("radius", 12.0))
		var prev := m.spawn_xf.origin if idx == 0 else MapBuilder.v3(m.waypoints[idx - 1]["pos"])
		var back := out if front else prev - target
		back.y = 0.0
		back = back.normalized() if back.length() > 0.1 else out
		if not _place(p, target + back * (radius + 6.0), back, door if front else target):
			return false
		d.skip_intro(idx)
		return true
	var button := m.red_button.global_position
	var to_door := door - button
	to_door.y = 0.0
	to_door = to_door.normalized()
	var placed := true
	match key:
		"button":   # inside by the entrance, facing the button
			placed = _place(p, door - out * 6.0, -out, button, true)
		"escape":   # at the button, facing the exit
			placed = _place(p, button + to_door * 1.2, to_door, door, true)
		_:   # drive: next to the car
			p.global_position = Game.car.global_position + Game.car.global_basis.x * 2.0
	if not placed:
		return false
	d._front_cleared = true   # the square is clear: past the last waypoint the button phase starts
	d.skip_intro(m.waypoints.size())
	if key != "button":
		d._press_button()
	if key == "drive":
		d._spawn_escape_crowd()
		d._enter_car()
	return true


## Jump directly to the smouldering car without playing the duel or the stunt.
static func start_rage(d: Director) -> void:
	const Rescue := preload("res://scripts/sonya_rescue.gd")
	d.skip_intro(d.map.waypoints.find_custom(func(w): return w.get("id") == "dom_uchenyh"))
	d.start_duel()
	var front: Vector3 = d.mission.front
	var plaza := Transform3D(Basis(Vector3.UP.cross(front), Vector3.UP, front), d.mission.center)
	var coupe := Rescue.Coupe.new()
	d.get_parent().add_child(coupe)
	coupe.global_transform = plaza * Transform3D(Basis(Vector3.UP, -PI/2), Rescue.WRECK)
	Rescue.ignite_wreck(coupe)
	d.player.global_position = plaza * Rescue.GROUND + Vector3.UP*0.1
	d.player.velocity = Vector3.ZERO
	var dir := coupe.global_position - d.player.global_position
	d.player.set_look(atan2(-dir.x, -dir.z), -0.12)
	d.mission.start_rage(coupe)


## Puts the player on a free spot near `pos` and looks at `focus`. False (and a warning) if there is none.
func _place(p: Player, pos: Vector3, along: Vector3, focus: Vector3, inside := false) -> bool:
	var spot := _free_spot(p, pos, along, inside)
	if spot == Vector3.INF:
		push_warning("--mission: no free spot near %s, normal start" % pos)
		return false
	p.global_position = spot
	p.velocity = Vector3.ZERO
	var to := focus - spot
	p.set_look(atan2(-to.x, -to.z), -0.05)
	return true


## The wanted point or the nearest free one (further along `along`, then aside); Vector3.INF if none. The
## player's capsule is tested 0.2 m above the ground, then 1.2 m as a fallback; any overlap counts as busy.
func _free_spot(p: Player, pos: Vector3, along: Vector3, inside: bool) -> Vector3:
	var m: MapBuilder = Game.map
	var side := along.cross(Vector3.UP)
	for y in [0.2, 1.2]:
		for push in [0.0, 3.0, 6.0]:
			for shift in [0.0, 2.0, -2.0, 4.0, -4.0]:
				var c: Vector3 = pos + along * push + side * shift
				c.y = y
				if m.in_town(c) and m.in_yarche(c, 0.0 if inside else 1.0) == inside and not m.in_building(c, 0.4) \
						and not p.test_move(Transform3D(Basis.IDENTITY, c), Vector3.DOWN * 0.05, null, 0.001, true):
					return c
	return Vector3.INF


func _nearest(d: Director, p: Player) -> float:
	var best := INF
	for g in d.grannies:
		if is_instance_valid(g) and g.is_alive():
			best = minf(best, g.global_position.distance_to(p.global_position))
	return best


func _apply_view(view: String) -> void:
	var p: Player = Game.player
	var m: MapBuilder = Game.map
	match view:
		"top":
			var cam := Camera3D.new()
			var r := MapBuilder._rect_of(m.town_poly)
			add_child(cam)
			cam.global_position = Vector3(r.get_center().x, maxf(r.size.x, r.size.y) * 0.95, r.get_center().y + 1.0)
			cam.look_at(Vector3(r.get_center().x, 0, r.get_center().y), Vector3.FORWARD)
			cam.far = 5000
			cam.make_current()
		"yarche":
			var door := m.yarche_door
			var dir := (door - m.yarche.global_position)
			dir.y = 0
			dir = dir.normalized()
			p.global_position = door + dir * 22.0
			p.set_look(atan2(dir.x, dir.z), 0.08)
		"store":
			var dir2 := (m.yarche_door - m.yarche.global_position)
			dir2.y = 0
			dir2 = dir2.normalized()
			p.global_position = m.yarche_door - dir2 * 4.0
			p.set_look(atan2(dir2.x, dir2.z), -0.1)
		"car":
			var c: GetawayCar = Game.car
			p.global_position = c.global_position + c.global_basis.x * 6.0 + c.global_basis.z * 4.0
			var to := c.global_position - p.global_position
			p.set_look(atan2(-to.x, -to.z), -0.15)
		"forest":
			var pt := m.town_poly[0]
			var c := MapBuilder._rect_of(m.town_poly).get_center()
			var out := pt + (pt - c).normalized() * 40.0
			p.global_position = Vector3(out.x, 0.5, out.y)
		"elevated":
			p.global_position += Vector3(0, 25, 0)
			p.set_look(p.rotation.y, -0.35)
		"bench", "door":
			# grannies on the bench / at the door nearest to the start, seen from a few metres away
			var d: Director = Game.director
			var kind := 1 if view == "bench" else 0
			var best := -1
			for i in m.spots.size():
				if int(m.spots[i][2]) == kind and (best < 0 or (m.spots[i][0] as Vector3).distance_to(p.global_position)
						< (m.spots[best][0] as Vector3).distance_to(p.global_position)):
					best = i
			var sp: Array = m.spots[best]
			var yaw: float = sp[1]
			var look_dir := Vector3(-sin(yaw), 0, -cos(yaw)) if kind == 1 else Vector3(sin(yaw), 0, cos(yaw))
			d._spawn_at_spot(best, 2 if kind == 1 else 3, Granny.S.WANDER)
			for g in d.grannies:
				g.aggro_radius = 0.0
			var at: Vector3 = (sp[0] as Vector3) + look_dir * 6.5 + look_dir.cross(Vector3.UP) * 2.0
			p.global_position = at + Vector3(0, 0.2, 0)
			var to: Vector3 = (sp[0] as Vector3) - at
			p.set_look(atan2(-to.x, -to.z), -0.12)


## The point the riding bot steers at: along the navigation path to the marker, 4 m ahead, so it goes round
## trees and fences instead of straight through the woods.
var _aim_path := PackedVector3Array()
var _aim_t := 0
var _via_i := 0


func _ride_aim(d: Director, p: Player) -> Vector3:
	var goal := d.objective_position()
	if args.has("via"):   # --via=x,z;x,z: road points ridden through first, in order
		var vias := String(args["via"]).split(";", false)
		while _via_i < vias.size():
			var v := vias[_via_i].split_floats(",")
			if Vector2(v[0] - p.global_position.x, v[1] - p.global_position.z).length() > 6.0:
				return Vector3(v[0], p.global_position.y, v[1])
			_via_i += 1
	if d.map.waypoints[d.wp_index].id == "dom_uchenyh":
		# Navigation ignores trunks. Stay on Ильича up to the crossing on Морской.
		var junction := Vector3(127.88, 0, 388.36)
		var lane := Vector3(-277.48, 0, -140.24)
		if p.global_position.z < 376.0:
			var near := Geometry3D.get_closest_point_to_segment(p.global_position, lane, junction)
			return near + lane.direction_to(junction) * 28.0
		if p.global_position.z < 389.0:
			return Vector3(139.18, 0, 389.7)
		return goal
	if frame - _aim_t > 30 or _aim_path.is_empty():
		_aim_t = frame
		_aim_path = NavigationServer3D.map_get_path(p.get_world_3d().navigation_map, p.global_position, goal, true)
	for q in _aim_path:
		if Vector2(q.x - p.global_position.x, q.z - p.global_position.z).length() > 4.0:
			return q
	return goal
