extends Node
## A bot plays the route on foot: follows the navigation, presses E at prompts, shoots only what it can see.
## Finds what the teleporting tests cannot: places to get stuck, fights that never end, empty or crowded streets.
## godot --headless --path game res://tests/playthrough.tscn -- --from=0 --to=1
## No --fixed-fps: with it the navigation map often never builds. The bot speeds the game up itself, --speed=N times.
## --from: route point 0..7 or "rage" (the tasks at the wreck are ticked off at once). --to: stop when this point begins.
## --die=N: dies N s after every (re)start, --deaths=N times (1), and plays on from the checkpoint.
## --peaceful: never shoots on the way to the store. --limit=N: seconds of game time, --wall=N: of real time, --trace=N: where it is every N s.
const DT := 1.0 / 60.0
var opts := {}
var d: Director
var p: Player
var t := 0.0
var errors := 0
var kill_t := 0.0
var press_t := 0.0
var path := PackedVector3Array()
var path_t := 0.0
var still_from := Vector3.INF
var still_t := 0.0
var stuck := 0
var dodge_t := 0.0
var dodge := 1.0
var known := {}
var spawned := 0
var peak := 0
var peak_near := 0
var last_kill_t := 0.0
var last_kills := 0
var hang_said := false
var walked := 0.0
var was_at := Vector3.INF
var groups := []            # [metres walked, how many] of every group on the way to the store
var near_sum := 0.0
var near_n := 0
var road_peak := 0          # most within 30 m before the store
var crowd_n := 0            # steps with 7 or more within 30 m
var trace_t := 0.0


func say(text: String) -> void:
	print("BOT %6.1fs wp=%d %s" % [t, d.wp_index, text])


func bad(text: String) -> void:
	errors += 1
	say("FAIL " + text)


func _ready() -> void:
	seed(5)
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if opts.has("seed"):
		seed(int(opts.seed))
	if OS.get_cmdline_user_args().is_empty():
		print("BOT FAIL no arguments: such a run would overwrite the player's save")
		get_tree().quit(1)
		return
	run.call_deferred()


## The bot lives beside the game's scene, so the game can reload it after a death.
func run() -> void:
	get_tree().current_scene = null
	reparent(get_tree().root)
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await loaded()
	var from := String(opts.get("from", "0"))
	var last := int(opts.get("to", "8"))
	if from == "rage":
		StoryStart.rage(d)
	else:
		StoryStart.at_mission(d, int(from))
		d.skip_intro(int(from))
	var at := d.wp_index
	var began := 0.0
	var limit := float(opts.get("limit", "420"))
	say("start at %s, %d ms after launch" % [p.global_position, Time.get_ticks_msec()])
	var wall := Time.get_ticks_msec() + 1000 * int(opts.get("wall", "100000"))
	var deaths := int(opts.get("deaths", "1")) if opts.has("die") else 0
	var die_at := float(opts.get("die", "0"))
	while t < limit and Time.get_ticks_msec() < wall and d.wp_index < last and not p.is_dead and d.phase == Director.Phase.ROUTE:
		await get_tree().physics_frame
		t += DT
		think()
		if deaths > 0 and t >= die_at:
			deaths -= 1
			say("dies, spawned %d: %s" % [spawned, status()])
			p.fail("bot")
			Game.restart()
			await loaded()
			die_at = t + float(opts.die)
			say("back at %s, mission %s" % [p.global_position.round(), d.mission])
		if d.wp_index != at:
			say("point %d done in %.0f s: spawned %d, most alive %d, most within 30 m %d" % [at, t - began, spawned, peak, peak_near])
			if at == 6:
				walked = 0.0
			at = d.wp_index
			began = t
			spawned = 0
			peak = 0
			peak_near = 0
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump"]:
		Input.action_release(a)
	if p.is_dead:
		bad("the bot died")
	elif t >= limit or Time.get_ticks_msec() >= wall:
		bad("point %d is not finished: %s" % [d.wp_index, status()])
	else:
		say("finished point %d in %.0f s" % [d.wp_index, t - began])
	if not groups.is_empty():
		report_road()
	print("BOT RESULT from=%s errors=%d stuck=%d, %.0f s of play in %.0f s" % [from, errors, stuck, t, Time.get_ticks_msec() / 1000.0])
	await load("res://tests/test_exit.gd").quit(get_tree(), errors, p)


## The new scene, once the navigation is ready; then the game is sped up.
func loaded() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump"]:
		Input.action_release(a)
	set_speed(1)
	await get_tree().scene_changed
	d = Game.director
	p = Game.player
	known.clear()
	path.clear()
	last_kills = Game.kills
	last_kill_t = t
	still_from = Vector3.INF
	was_at = Vector3.INF
	var began := Time.get_ticks_msec()
	while not d.map.is_nav_ready and Time.get_ticks_msec() - began < 40000:
		p.invulnerable_until = 1.0e9
		await get_tree().physics_frame
	if not d.map.is_nav_ready:
		print("BOT FAIL navigation is not ready after 40 s")
	set_speed(int(opts.get("speed", "6")))


## More steps a second of the usual 1/60 s.
func set_speed(times: int) -> void:
	Engine.max_physics_steps_per_frame = 8 * times
	Engine.physics_ticks_per_second = 60 * times
	Engine.time_scale = times


func status() -> String:
	var left := []
	for g in d._living.slice(0, 5):
		left.append("%s state=%d dist=%.0f arena=%s" % [g.global_position.round(), g.state, g.global_position.distance_to(p.global_position), g.arena])
	return "spawned %d, player %s arena=%s budget=%d alive=%d mission=%s %s" % [spawned, p.global_position.round(), d.arena_active, d.arena_budget, d.alive_count(),
		d.mission.get("state") if d.mission else null, left]


func think() -> void:
	p.invulnerable_until = 1.0e9
	for c in d.get_children() + (d.mission.get_children() if d.mission else []):
		if c is Dialogue:
			c._t = minf(c._t, 0.4)
	count()
	if p.controls_enabled:
		shoot()
	if d.mission and d.mission.get("rage") and p.controls_enabled:
		var r: Node = d.mission.rage
		for i in 3:
			if not r.hud.completed[i]:
				r._complete(i)
	press_t -= DT
	if press_t <= 0.0 and not p.mount and not p.vehicle and Game.hud._prompt.text.contains("[E]"):
		press_t = 0.6
		d.on_interact()
	move()
	if opts.has("trace"):
		trace_t -= DT
		if trace_t <= 0.0:
			trace_t = float(opts.trace)
			say("at %s walked %.0f to %s next %s of %d, end %s" % [p.global_position.round(), walked, goal().round(), path[mini(1, path.size() - 1)].round() if not path.is_empty() else null, path.size(), path[-1].round() if not path.is_empty() else null])


func count() -> void:
	var near := 0
	var fresh := 0
	for g in d._living:
		if g.global_position.distance_to(p.global_position) < 30.0:
			near += 1
		if not known.has(g.spawn_order):
			known[g.spawn_order] = true
			spawned += 1
			if g.on_avenue:
				fresh += 1
	if fresh > 0:
		groups.append([walked, fresh])
	peak = maxi(peak, d.alive_count())
	peak_near = maxi(peak_near, near)
	if was_at != Vector3.INF:
		walked += minf(p.global_position.distance_to(was_at), 1.0)
	was_at = p.global_position
	if d.wp_index == 7 and not d.raid.guards_alerted:
		near_sum += near
		road_peak = maxi(road_peak, near)
		if near >= 7:
			crowd_n += 1
		near_n += 1
	if Game.kills != last_kills or not d.arena_active:
		last_kills = Game.kills
		last_kill_t = t
		hang_said = false
	elif t - last_kill_t > 25.0 and not hang_said:
		hang_said = true
		bad("nobody to fight for 25 s: " + status())


func shoot() -> void:
	kill_t -= DT
	if kill_t > 0.0 or (opts.has("peaceful") and d.wp_index == 7 and not d.raid.guards_alerted):
		return
	var best: Granny
	var dist := 75.0 if p.mount else 40.0
	for g in d._living:
		var r := g.global_position.distance_to(p.global_position)
		if r < dist and g.state != Granny.S.AMBUSH and (r < 3.0 or d._visible_from_player(g.global_position)):
			best = g
			dist = r
	if best:
		kill_t = 0.13 if p.mount else 0.45
		best.take_hit("Head", 5000.0, (best.global_position - p.global_position).normalized(), best.global_position + Vector3.UP * 1.4)


func goal() -> Vector3:
	var m := d.mission
	if m is MissionDorm:
		if m.state == MissionDorm.St.RAID:
			return m.minigun.seat_position()
		return m.ildar_pos + m._front * 1.5
	if m is MissionAltar:
		return m.center + Vector3(1.2 if m.state == MissionAltar.St.TAKE else 2.5, 0, 0)
	if m is MissionBar and m.state in [MissionBar.St.DRINK, MissionBar.St.TIPSY, MissionBar.St.RAID]:
		return p.global_position
	if d.arena_active:
		if t - last_kill_t > 8.0 and d.alive_count() > 0:   # go and look for the rest
			return d._living[0].global_position
		return d._front_point() if d._front_stage else d.arena_center
	return d.objective_position()


func move() -> void:
	var to := goal()
	if to == Vector3.INF or not p.controls_enabled or p.mount:
		Input.action_release("move_forward")
		still_t = 0.0
		return
	if p.vehicle and d.map.waypoints[d.wp_index].id == "dom_uchenyh":
		# Navigation ignores trunks. Stay on Ilyicha up to the crossing with Morskoy (as in debug_tools.gd).
		var junction := AkademTerrain.ground(Vector3(127.88, 0, 388.36))
		var lane := AkademTerrain.ground(Vector3(-277.48, 0, -140.24))
		if p.global_position.z < 376.0:
			to = Geometry3D.get_closest_point_to_segment(p.global_position, lane, junction) + lane.direction_to(junction) * 28.0
		elif p.global_position.z < 389.0:
			to = AkademTerrain.ground(Vector3(139.18, 0, 389.7))
		path = PackedVector3Array([to])
	else:
		path_t -= DT
		if path_t <= 0.0 or path.is_empty():
			path_t = 0.5
			path = NavigationServer3D.map_get_path(p.get_world_3d().navigation_map, p.global_position, to, true)
			if path.size() > 1:
				path.remove_at(0)   # where he stands
	while path.size() > 1 and Director._flat_dist(path[0], p.global_position) < (4.0 if p.vehicle else 0.6):
		path.remove_at(0)   # passed: never turn back to it
	var next := path[0] if not path.is_empty() else to
	var arrived := Director._flat_dist(p.global_position, to) < 1.0
	var dir := (next - p.global_position).slide(Vector3.UP).normalized()
	if p.vehicle:
		var fwd := -Basis(Vector3.UP, p._ride_heading).z
		dodge_t -= DT
		if dodge_t > 0.0:   # up against a tree: back away, then round it
			dir = dir.rotated(Vector3.UP, dodge * 1.0)
		var err := fwd.signed_angle_to(dir, Vector3.UP)
		Input.action_release("move_left")
		Input.action_release("move_right")
		if absf(err) > 0.05:
			Input.action_press("move_left" if err > 0.0 else "move_right", clampf(absf(err) * 2.0, 0.2, 1.0))
		if dodge_t > 1.2:
			Input.action_release("move_forward")
			Input.action_press("move_back")
		else:
			Input.action_release("move_back")
			Input.action_press("move_forward")
	elif arrived:
		Input.action_release("move_forward")
	else:
		dodge_t -= DT
		if dodge_t > 0.0:
			dir = dir.rotated(Vector3.UP, dodge * 1.2)
		p.set_look(atan2(-dir.x, -dir.z), -0.05)
		Input.action_press("move_forward")
	if arrived or still_from == Vector3.INF or p.global_position.distance_to(still_from) > 2.0:
		still_from = p.global_position
		still_t = 0.0
		Input.action_release("jump")
		return
	still_t += DT
	if still_t > 3.0:
		still_t = 0.0
		stuck += 1
		dodge = -dodge
		dodge_t = 3.4 if p.vehicle else 0.7
		Input.action_press("jump")
		if stuck <= 6:
			var by := []
			for i in p.get_slide_collision_count():
				by.append(String((p.get_slide_collision(i).get_collider() as Node).get_path()).right(60))
			say("held up at %s on the way to %s by %s, mission state %s" % [p.global_position, to.round(), by, d.mission.get("state") if d.mission else null])


func report_road() -> void:
	var total := 0
	var gap := float(groups[0][0])
	for i in groups.size():
		total += groups[i][1]
		if i > 0:
			gap = maxf(gap, groups[i][0] - groups[i - 1][0])
	say("road to the store: %d grannies in %d groups, last one at %.0f m, longest empty stretch %.0f m, %.1f within 30 m on average, %d at most, 7 or more for %.0f%% of the way" % [
		total, groups.size(), groups[-1][0], gap, near_sum / maxf(near_n, 1), road_peak, 100.0 * crowd_n / maxf(near_n, 1)])
	print("BOT groups (metres:size) ", " ".join(groups.map(func(g): return "%d:%d" % [g[0], g[1]])))
