extends Node3D
## Granny jumps. Synthetic cases on a flat field, then the real map: fence sections on the run, a pole pair,
## a road fence with a long way round, the rink boards, a one-storey house and the store's roof.
## Each check prints PASS or FAIL; the last line is the result. The seed is printed; set GJ_SEED=N to repeat a run.
##   godot --headless --fixed-fps 60 --path game res://tests/granny_jump.tscn

const TestExit := preload("res://tests/test_exit.gd")
## Flat open ground 60 x 30 m in the town, no colliders (found with shape and ray queries over the district).
var FIELD := Vector3(-65.0, 0.0, -626.0)
const BLOCK_LAYER := 513      # Game.LAYER_WORLD | Game.LAYER_NAV: blocks the grannies must not walk through
const BREAK_LAYER := 2048     # Game.LAYER_BREAKABLE
const WEST := Vector3(-1.0, 0.0, 0.0)
const RUN := 5.6              # her running speed, m/s (g.speed with pace 1)
## Rinks from data.rinks: [x, z, yaw deg, w, d, kind].
const RINKS := [[-276.74, 195.96, -179.5, 42.22, 21.13, 0], [498.71, -127.44, -73.3, 22.8, 16.25, 0]]

var errors := 0
var checks := 0
var d: Director
var p: Player
var made: Array = []      # blocks of the current case
var spawned: Array = []   # grannies of the current case
var state_prep := -1
var state_vault := -1


func check(ok: bool, what: String, detail := "") -> void:
	checks += 1
	errors += int(not ok)
	print("PASS " if ok else "FAIL ", what, "  ", detail)


func _ready() -> void:
	run.call_deferred()


func run() -> void:
	# the test node outlives the scene change of the new game
	get_tree().current_scene = null
	reparent(get_tree().root)
	var env := OS.get_environment("GJ_SEED")
	var s := int(env) if env != "" else int(Time.get_ticks_usec() % 1000000)
	seed(s)
	print("SEED %d" % s)
	state_prep = int(Granny.S.get("PREP", -1))
	state_vault = int(Granny.S.get("VAULT", -1))
	check(state_prep >= 0 and state_vault >= 0, "the granny has the states PREP and VAULT")
	Game.new_dev_game()
	await loaded()
	Game.dev.god = true
	Game.dev.random_spawns = false
	d = Game.director
	d.skip_intro()
	FIELD = AkademTerrain.ground(FIELD)
	var waited := 0
	while not M().is_nav_ready and waited < 120000:
		await get_tree().process_frame
		OS.delay_msec(2)
		waited += 1
	check(M().is_nav_ready, "the navigation of the district is baked", "%d frames" % waited)
	p = Game.player
	Game.main.get_node("StuckWatch").process_mode = Node.PROCESS_MODE_DISABLED   # nobody carries him away from a case
	await phys(3)

	await low_walls()
	await sloped_approach()
	await car()
	await grid()
	await house_field()
	await tall_wall()
	await no_jump()
	await roof_player()
	await interrupted()
	await crowd()
	await canopy()
	await hit_in_flight()
	await real_fences()
	await real_road_fence()
	await real_car()
	await rink_door()
	for rk in RINKS:
		await real_rink(rk)
	await real_house()
	await long_house()
	await tall_houses()
	await store_roof()
	await poles()   # last: it takes the district's navigation away

	print("RESULT: %s (%d checks)" % ["PASS" if errors == 0 else "FAIL", checks])
	TestExit.quit(get_tree(), 1 if errors > 0 else 0, p if is_instance_valid(p) else null)


func loaded() -> void:
	var waited := 0
	while (Game.main == null or Game.director == null or get_tree().current_scene != Game.main or Game.loading != null) and waited < 20000:
		await get_tree().process_frame
		waited += 1
	await get_tree().process_frame


func phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func M() -> AkademMap:
	return Game.map as AkademMap


func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Nav path length from a to b (INF when there is no path).
func detour(a: Vector3, b: Vector3) -> float:
	var path := NavigationServer3D.map_get_path(get_world_3d().navigation_map, a, b, true)
	if path.is_empty():
		return INF
	var n := 0.0
	for i in range(1, path.size()):
		n += path[i - 1].distance_to(path[i])
	return n


## Is a way round long enough for a jump over a tall (> 1.2 m) obstacle: she counts the time, the straight
## line costs 1.6 s more and she jumps when it is 0.4 s faster, so the way round must be 2.0 s of running longer.
func long_way_round(path: float, straight: float) -> bool:
	return path - straight >= 2.0 * RUN


## A box body; without a parent it goes into the level and is freed by clear().
func block(size: Vector3, at: Vector3, layer := BLOCK_LAYER, parent: Node3D = null) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	body.position = at
	if parent == null:
		Game.main.add_child(body)
		made.append(body)
	else:
		parent.add_child(body)


func spawn(at: Vector3) -> Granny:
	var g: Granny = d.spawn_granny(at, 1, Granny.S.CHASE)
	g.speed = RUN
	g.pace = 1.0
	g._weave_a = 0.0
	g._flank = 0.0
	g._leap_cd = 99.0
	spawned.append(g)
	return g


func clear() -> void:
	for g in spawned:
		if is_instance_valid(g):
			g.queue_free()
	spawned.clear()
	for b in made:
		if is_instance_valid(b):
			b.queue_free()
	made.clear()
	await phys(3)


func numbers(r: Dictionary) -> String:
	return "jumps %d, prep %.2f, min speed %.2f (run %.1f) at %+.2f, apex %.2f, top %.2f, crossed %s, legs %d, end state %s, %.1f s" % [
		int(r["jumps"]), float(r["prep"]), float(r["win_min"]), RUN, float(r["win_s"]), float(r["apex"]), float(r["top"]),
		str(r["crossed"]), int(r["legs"]), str(r["state"]), float(r["t"])]


## One granny runs from `center - along * lg` at the player at `center + along * lp`, across a line through
## `center` (a block of `size` if size is not zero, else a thin line of half-thickness `half`).
## hook(g) runs once she is spawned. With to_player she stops by him, else 3 m past the line.
## s is the distance past the line on her side: 0 at the line, negative on his side.
func cross(center: Vector3, along: Vector3, size: Vector3, lp: float, lg: float, secs: float,
		hook := Callable(), to_player := false, half := -1.0) -> Dictionary:
	center = AkademTerrain.ground(center)
	if size != Vector3.ZERO:
		block(size, center + Vector3(0.0, size.y * 0.5, 0.0))
		half = size.x * 0.5
	var at_p := center + along * lp
	p.global_position = AkademTerrain.ground(at_p, 0.05)
	await phys(3)
	var g := spawn(AkademTerrain.ground(center - along * lg))
	if hook.is_valid():
		hook.call(g)
	var samples: Array = []   # [s, feet y, horizontal speed, state] per physics frame
	var saw_prep := false
	var saw_onto := false   # the last jump of a roof run is the hop off it
	var t := 0
	while t < int(secs * 60.0):
		await phys(1)
		t += 1
		var v: Vector3 = g.velocity
		var s := -(g.global_position - center).dot(along)
		samples.append([s, g.global_position.y - AkademTerrain.at(g.global_position), Vector2(v.x, v.z).length(), g.state])
		saw_prep = saw_prep or g.state == state_prep
		saw_onto = saw_onto or bool(g.last_jump.get("onto", false))
		if not g.is_alive() or s < -half - 3.0:
			break
		if to_player and flat(g.global_position, p.global_position) < 1.5 and g.global_position.y - AkademTerrain.at(g.global_position) < 0.05:
			break
	var win_min := INF   # slowest speed from 2 m before the line to 2 m after it
	var win_s := 0.0     # where she was at that moment
	var apex := -INF     # highest feet over the line
	var top := -INF      # highest feet at all
	for smp in samples:
		var sv: float = float(smp[0])
		if absf(sv) <= half + 2.0 and float(smp[2]) < win_min:
			win_min = float(smp[2])
			win_s = sv
		if absf(sv) <= half + 0.5:
			apex = maxf(apex, float(smp[1]))
		top = maxf(top, float(smp[1]))
	var at_end: Vector3 = g.global_position
	var s_end := -(at_end - center).dot(along)
	var out := {
		"jumps": g.jumps, "prep": float(g.last_jump.get("prep", -1.0)), "onto": saw_onto,
		"saw_prep": saw_prep, "win_min": win_min, "win_s": win_s, "apex": apex, "top": top,
		"crossed": s_end < -half - 0.3, "reached": flat(at_end, p.global_position) < 2.0 and at_end.y - AkademTerrain.at(at_end) < 0.05,
		"legs": g.legs_left(), "t": t / 60.0, "state": Granny.S.find_key(g.state),
	}
	await clear()
	return out


## 1. Walls below her neck (a fence, a rink board): she vaults at the run, without a crouch.
func low_walls() -> void:
	for w in [["fence 0.86 m", Vector3(0.1, 0.86, 10.0)], ["rink board 1.15 m", Vector3(0.12, 1.15, 10.0)]]:
		var r: Dictionary = await cross(FIELD, WEST, w[1], 4.0, 4.0, 6.0)
		check(r["jumps"] > 0 and float(r["prep"]) == 0.0 and not r["saw_prep"] and float(r["win_min"]) >= 0.65 * RUN and r["crossed"],
			"%s: vaulted at the run, no crouch" % w[0], numbers(r))


## Find a real, unobstructed slope; use the same fence from both directions.
func sloped_approach() -> void:
	var space := get_world_3d().direct_space_state
	var nav := get_world_3d().navigation_map
	var center := Vector3.INF
	var rise := 0.0
	for x in range(-600, 701, 16):
		if center != Vector3.INF:
			break
		for z in range(-600, 501, 16):
			var c := AkademTerrain.ground(Vector3(x + 3, 0, z + 3))
			var a := AkademTerrain.ground(c + Vector3.LEFT * 4)
			var b := AkademTerrain.ground(c + Vector3.RIGHT * 4)
			var dy := b.y - a.y
			if absf(dy) < 0.25 or absf(dy) > 1.5:
				continue
			var usable := true
			for pt in [a, c, b]:
				if not M().in_town(pt) or M().in_building(pt, 5.5):
					usable = false
					break
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pt + Vector3.UP * 0.2, pt + Vector3.DOWN * 0.2, Game.LAYER_WORLD))
				var near := NavigationServer3D.map_get_closest_point(nav, pt)
				if hit.is_empty() or hit.collider != M().world._body or absf(hit.position.y - pt.y) > 0.05 or near.distance_to(pt) > 1.0:
					usable = false
					break
			if not usable:
				continue
			var line := PhysicsRayQueryParameters3D.create(a + Vector3.UP * 0.8, b + Vector3.UP * 0.8, Game.LAYER_WORLD | Game.LAYER_VEHICLE | Game.LAYER_BREAKABLE)
			if not space.intersect_ray(line).is_empty():
				continue
			center = c
			rise = dy
			break
	check(center != Vector3.INF, "found a clear navigable slope for the jump")
	if center == Vector3.INF:
		return
	for along in [Vector3.RIGHT, Vector3.LEFT]:
		var uphill: bool = rise * along.x > 0.0
		var r: Dictionary = await cross(center, along, Vector3(0.1, 0.86, 10.0), 4.0, 4.0, 8.0)
		check(int(r["jumps"]) > 0 and float(r["prep"]) == 0.0 and not r["saw_prep"] and r["crossed"],
			"fence approached %s on real slope" % ("uphill" if uphill else "downhill"),
			"rise %.2f m at %s; %s" % [rise, center, numbers(r)])


## 2. A car roof (1.5 m): she crouches 0.25-0.45 s, then vaults.
func car() -> void:
	var r: Dictionary = await cross(FIELD, WEST, Vector3(1.8, 1.5, 4.5), 4.0, 4.0, 6.0)
	var prep := float(r["prep"])
	check(r["saw_prep"] and prep >= 0.25 and prep <= 0.45 and r["crossed"], "car 1.5 m: crouch 0.25-0.45 s, then over", numbers(r))


## 3. A 3 m mesh fence: a crouch longer than 0.4 s, and her feet clear the top.
func grid() -> void:
	var r: Dictionary = await cross(FIELD, WEST, Vector3(0.1, 3.0, 10.0), 4.0, 4.0, 7.0)
	check(r["saw_prep"] and float(r["prep"]) > 0.4 and r["crossed"] and float(r["apex"]) > 3.0,
		"mesh 3.0 m: crouch over 0.4 s, feet above 3.0 m over it", numbers(r))


## 4. A one-storey house, 8 m deep (3.3 m top): she climbs onto the roof, crosses it and comes down to him.
func house_field() -> void:
	var r: Dictionary = await cross(FIELD, WEST, Vector3(8.0, 3.3, 10.0), 4.5, 4.4, 15.0, Callable(), true)
	check(r["onto"] and float(r["apex"]) > 3.0 and r["reached"], "house 3.3 m: onto the roof, down to him on the far side", numbers(r))


## 5. A 5 m wall is above her reach: no jump in 5 s, her feet stay low.
func tall_wall() -> void:
	var r: Dictionary = await cross(FIELD, WEST, Vector3(0.5, 5.0, 10.0), 4.0, 4.0, 5.0)
	check(int(r["jumps"]) == 0 and float(r["top"]) <= 0.6, "wall 5 m: no jump, feet below 0.6 m", numbers(r))


## 6. No jump: can_jump off, one leg gone, a raider (the fence of case 1).
func no_jump() -> void:
	var hooks := {
		"can_jump off": func(g): g.can_jump = false,
		"one leg gone": func(g): g._detach("Leg_L", Vector3.ZERO, false),
		"raider": func(g): g.raider = true,
	}
	for key in hooks:
		var r: Dictionary = await cross(FIELD, WEST, Vector3(0.1, 0.86, 10.0), 4.0, 4.0, 6.0, hooks[key])
		check(int(r["jumps"]) == 0, "no jump: %s" % key, numbers(r))


## 7. The player on a 3.3 m roof: she jumps up to him.
func roof_player() -> void:
	block(Vector3(4.0, 3.3, 4.0), FIELD + Vector3(0.0, 1.65, 0.0))
	p.global_position = FIELD + Vector3(0.0, 3.35, 0.0)
	await phys(3)
	var g := spawn(FIELD + Vector3(7.5, 0.0, 0.0))
	var got := false
	var t := 0
	while t < 8 * 60 and not got:
		await phys(1)
		t += 1
		got = g.global_position.y - FIELD.y > 2.5 or flat(g.global_position, p.global_position) < 1.8
	check(got and g.jumps > 0, "roof 3.3 m: she jumps up to the player",
		"%.1f s, jumps %d, feet %.2f" % [t / 60.0, g.jumps, g.global_position.y])
	await clear()


## 8. A knockback while she crouches (PREP) or flies (VAULT): no hanging in the air. A death: on the ground 3 s later.
func interrupted() -> void:
	var cases := [[state_prep, "knockback", "PREP"], [state_vault, "knockback", "VAULT"],
		[state_prep, "death", "PREP"], [state_vault, "death", "VAULT"]]
	for c in cases:
		block(Vector3(0.1, 3.0, 10.0), FIELD + Vector3(0.0, 1.5, 0.0))
		p.global_position = FIELD + Vector3(-4.0, 0.05, 0.0)
		await phys(3)
		var g := spawn(FIELD + Vector3(4.0, 0.0, 0.0))
		var t := 0
		while t < 8 * 60 and g.state != c[0]:
			await phys(1)
			t += 1
		var reached: bool = g.state == c[0]
		if c[1] == "knockback":
			g.knockback(Vector3.RIGHT, 12.0)
		else:
			g.take_hit("Torso", 150.0, Vector3.FORWARD, g.global_position + Vector3.UP)
		# longest airborne stretch (feet above 5 cm) in the 3 s, and whether she touched the ground again
		var air_run := 0
		var longest := 0
		var landed := false
		for i in 180:
			await phys(1)
			if g.global_position.y - AkademTerrain.at(g.global_position) > 0.05:
				air_run += 1
				longest = maxi(longest, air_run)
			else:
				air_run = 0
				landed = true
		var st: int = g.state
		var on_ground: bool = g.global_position.y - AkademTerrain.at(g.global_position) <= 0.05
		if c[1] == "knockback":
			check(reached and longest < 1.5 * 60 and landed, "knockback in %s: no hanging in the air" % c[2],
				"state %s, feet %.2f, longest airborne %.2f s, landed %s, reached %s" % [Granny.S.find_key(st), g.global_position.y, longest / 60.0, landed, reached])
		else:
			check(reached and st == Granny.S.DEAD and on_ground, "death in %s: lies on the ground 3 s later" % c[2],
				"state %s, feet %.2f, reached %s" % [Granny.S.find_key(st), g.global_position.y, reached])
		await clear()


## 9. Eight grannies through one fence 12 m long: all on the far side within 6 s.
func crowd() -> void:
	block(Vector3(0.1, 0.86, 12.0), FIELD + Vector3(0.0, 0.43, 0.0))
	p.global_position = FIELD + Vector3(-4.0, 0.05, 0.0)
	await phys(3)
	for i in 8:   # 7-8 m from him: the outer ones at 2.6 m from the fence
		spawn(FIELD + Vector3(2.6, 0.0, (i - 3.5) * 1.3))
	await phys(360)
	var over := 0
	var left := ""   # the ones still on her side: x, state, jumps
	for g: Granny in spawned:
		if not is_instance_valid(g):
			continue
		if g.global_position.x < FIELD.x - 0.1:
			over += 1
		else:
			left += " [x%+.2f %s jumps %d]" % [g.global_position.x - FIELD.x, Granny.S.find_key(g.state), g.jumps]
	check(over == 8, "eight grannies over a 12 m fence in 6 s", "%d over;%s" % [over, left])
	await clear()


## 17. A 3 m fence under a canopy: no room for the flight. She crouches once or twice, then goes by the path.
func canopy() -> void:
	block(Vector3(0.1, 3.0, 10.0), FIELD + Vector3(0.0, 1.5, 0.0))
	block(Vector3(8.0, 0.2, 10.0), FIELD + Vector3(0.0, 3.6, 0.0))
	p.global_position = FIELD + Vector3(-4.0, 0.05, 0.0)
	await phys(3)
	var g := spawn(FIELD + Vector3(4.0, 0.0, 0.0))
	var crouches := 0
	var last := -1
	for i in 60 * 10:
		await phys(1)
		if g.state == state_prep and last != state_prep:
			crouches += 1
		last = g.state
	check(crouches <= 3 and g.jumps == 0, "fence under a canopy: no endless crouching", "%d crouches in 10 s, jumps %d" % [crouches, g.jumps])
	await clear()


## 18. Shot in the air on her way to a roof: she is not left in the roof state on the ground.
func hit_in_flight() -> void:
	block(Vector3(8.0, 3.3, 10.0), FIELD + Vector3(0.0, 1.65, 0.0))
	p.global_position = FIELD + Vector3(-4.5, 0.05, 0.0)
	await phys(3)
	var g := spawn(FIELD + Vector3(8.0, 0.0, 0.0))
	var t := 0
	while t < 480 and g.state != state_vault:
		await phys(1)
		t += 1
	await phys(8)
	g.take_hit("Torso", 30.0, Vector3.RIGHT, g.global_position + Vector3.UP)
	await phys(90)
	check(g.is_alive() and not (g._roof and g.global_position.y - AkademTerrain.at(g.global_position) < 1.0), "shot in flight: no roof state on the ground",
		"feet %.2f, roof %s, state %s" % [g.global_position.y, g._roof, Granny.S.find_key(g.state)])
	await clear()


## 19. Tall houses (12 m and up) between them: nothing to jump, she goes round and gets to him in about the time
## of the way round. The second run is with can_jump off (the dorm's raid).
func tall_houses() -> void:
	var m := M()
	var nav := get_world_3d().navigation_map
	var done := 0
	var seen: Array = []
	for bd: Dictionary in m.world.data.get("buildings", []):
		if done >= 4:
			break
		if float(bd.get("base", 1.0)) != 0.0 or float(bd.get("top", 0.0)) < 12.0:
			continue
		var box := footprint_box(bd["v"])
		if box.is_empty() or float(box["short"]) > 20.0:
			continue
		var c: Vector2 = box["centre"]
		if seen.any(func(o: Vector2): return o.distance_to(c) < 200.0):
			continue
		var off: Vector2 = box["across"] * (float(box["short"]) * 0.5 + 3.0)
		var a := NavigationServer3D.map_get_closest_point(nav, Vector3(c.x - off.x, 0.0, c.y - off.y))
		var b := NavigationServer3D.map_get_closest_point(nav, Vector3(c.x + off.x, 0.0, c.y + off.y))
		var path := detour(a, b)
		if path > 70.0 or path < flat(a, b) + 12.0 or m.in_building(a, 0.4) or m.in_building(b, 0.4) or not m.in_town(a) or not m.in_town(b):
			continue
		seen.append(c)
		done += 1
		for may in [true, false]:
			var r: Dictionary = await chase_real(a, b, 40.0, may)
			check(r["reached"] and float(r["t"]) < path / RUN + 6.0 and not r["inside"],
				"tall house (%.0f, %.0f), jumps %s: round it" % [c.x, c.y, may],
				"reached %s in %.1f s, path %.1f m = %.1f s, jumps %d, state %s, %.1f m from him" % [r["reached"], float(r["t"]), path, path / RUN, int(r["jumps"]), str(r["state"]), float(r["dist"])])
	check(done == 4, "four tall houses found", "%d" % done)


## Real map: she starts at a, the player stands at b; until she is by him or secs pass.
func chase_real(a: Vector3, b: Vector3, secs: float, may_jump := true) -> Dictionary:
	p.global_position = AkademTerrain.ground(b, 0.05)
	await phys(3)
	var g := spawn(AkademTerrain.ground(a))
	g.can_jump = may_jump
	var inside := false
	var reached := false
	var top := -INF
	var roof_s := 0.0   # time with her feet above 3 m
	var t := 0
	# what she was like on her last frame: the node is freed 21 s after a death
	var freed := false
	var last_pos := a
	var last_state := ""
	var jumps := 0
	var last_jump: Dictionary = {}
	var straight_flag := false
	var detour_flag := false
	var onto := false   # the last jump of a roof run is the hop off it
	while t < int(secs * 60.0) and not reached:
		await phys(1)
		t += 1
		if not is_instance_valid(g):
			freed = true
			break
		var at := g.global_position
		last_pos = at
		last_state = Granny.S.find_key(g.state)
		jumps = g.jumps
		last_jump = g.last_jump.duplicate()
		onto = onto or bool(last_jump.get("onto", false))
		straight_flag = g._straight
		detour_flag = g._detour
		var above := at.y - AkademTerrain.at(at)
		top = maxf(top, above)
		if above > 3.0:
			roof_s += 1.0 / 60.0
		inside = inside or (above < 0.5 and M().in_building(at, 0.0))
		reached = flat(at, p.global_position) < 2.0 and absf(at.y - p.global_position.y) < 1.0
	var out := {"jumps": jumps, "reached": reached, "inside": inside, "t": t / 60.0, "end": last_pos,
		"state": last_state, "dist": flat(last_pos, p.global_position), "prep": float(last_jump.get("prep", -1.0)),
		"top": top, "onto": onto, "landed": last_pos.y - AkademTerrain.at(last_pos) < 1.0, "roof_s": roof_s,
		"straight_flag": straight_flag, "detour_flag": detour_flag, "pos": last_pos, "him": p.global_position, "freed": freed}
	await clear()
	return out


## Real fence sections (data.props.fence_section, [x, z, yaw, scale, flag]): up to 3 in different places,
## with a clear line of sight across each, 7 m apart. Returns [center, side] (side = the run's direction).
func fence_spots() -> Array:
	var arr: Array = M().world.data.get("props", {}).get("fence_section", [])
	var space := get_world_3d().direct_space_state
	var out: Array = []
	var spots: Array = []
	for i in range(0, arr.size() - 4, 5):
		if spots.size() >= 3:
			break
		var side := Basis(Vector3.UP, deg_to_rad(float(arr[i + 2]))) * Vector3.BACK
		var c := AkademTerrain.ground(Vector3(float(arr[i]), 0.0, float(arr[i + 1])))
		var q := PhysicsRayQueryParameters3D.create(c - side * 3.5 + Vector3.UP * 0.6, c + side * 3.5 + Vector3.UP * 0.6, 1 | 32 | 1024)
		if not space.intersect_ray(q).is_empty():
			continue
		var far := true
		for o: Vector3 in out:
			far = far and o.distance_to(c) > 120.0
		if far:
			out.append(c)
			spots.append([c, side])
	return spots


## 10a. Real fence sections (loose breakables, nav runs straight through them): she vaults them at the run.
func real_fences() -> void:
	var spots := fence_spots()
	check(spots.size() == 3, "three real fence sections with a clear line are found", "found %d" % spots.size())
	for k in spots.size():
		var c: Vector3 = spots[k][0]
		var side: Vector3 = spots[k][1]
		var r: Dictionary = await cross(c, side, Vector3.ZERO, 3.5, 3.5, 6.0, Callable(), false, 0.1)
		check(r["jumps"] >= 1 and float(r["prep"]) == 0.0 and float(r["apex"]) > 0.7 and float(r["win_min"]) >= 0.65 * RUN and r["crossed"],
			"real fence %d at (%.0f, %.0f): vaulted at the run" % [k + 1, c.x, c.z], numbers(r))


## 12. A pole 0.2 x 0.2 x 4 m (world and nav) and a breakable pole in the midline between her and him:
## no jumps, and she gets to him at most 2 s later than without the poles.
## The city's navigation regions are off while the field's own navigation (local_nav) is up.
var city_regions: Array = []
var local_region := RID()


func city_nav(on: bool) -> void:
	if on:
		for n in city_regions:
			if is_instance_valid(n):
				NavigationServer3D.region_set_enabled(n.get_rid(), true)
		city_regions.clear()
		var spawn_at: Vector3 = M().spawn_xf.origin
		for i in 3000:   # the district's map is built again on a thread
			await phys(1)
			OS.delay_msec(2)
			if flat(NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, spawn_at), spawn_at) < 4.0:
				break
		return
	for n in M().find_children("*", "NavigationRegion3D", true, false):
		NavigationServer3D.region_set_enabled(n.get_rid(), false)
		city_regions.append(n)


## Bakes the colliders under `root` (LAYER_NAV ones) into a navigation region of their own.
func local_nav(root: Node3D) -> void:
	if local_region.is_valid():
		NavigationServer3D.free_rid(local_region)
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 512   # Game.LAYER_NAV
	nm.cell_size = 0.5
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 40.0
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, root)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	local_region = NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(local_region, get_world_3d().navigation_map)
	NavigationServer3D.region_set_navigation_mesh(local_region, nm)
	var map_rid := get_world_3d().navigation_map
	var before := NavigationServer3D.map_get_iteration_id(map_rid)
	for i in 600:   # the map rebuilds on a thread of its own
		await phys(1)
		OS.delay_msec(2)
		if NavigationServer3D.map_get_iteration_id(map_rid) != before:
			break
	await phys(10)


## 12. A pole 0.2 x 0.2 x 4 m (world and nav) and a breakable pole in the midline between her and him:
## no jumps, and she gets to him at most 2 s later than without the poles. 12a: the solid pole alone.
func poles() -> void:
	var a := FIELD + Vector3(4.0, 0.0, 0.0)
	var b := FIELD + Vector3(-4.0, 0.0, 0.0)
	var root := Node3D.new()
	Game.main.add_child(root)
	city_nav(false)
	block(Vector3(40.0, 1.0, 40.0), FIELD + Vector3(0.0, -0.5, 0.0), BLOCK_LAYER, root)
	await local_nav(root)
	var base: Dictionary = await chase_real(a, b, 25.0)
	block(Vector3(0.2, 4.0, 0.2), FIELD + Vector3(0.0, 2.0, 0.0), BLOCK_LAYER, root)
	await local_nav(root)
	var solid: Dictionary = await chase_real(a, b, 25.0)
	check(int(solid["jumps"]) == 0 and solid["reached"] and float(solid["t"]) <= float(base["t"]) + 2.0,
		"12a pole 4 m (solid): no jump, to him at most 2 s later",
		"jumps %d, reached %s in %.1f s; without: %.1f s" % [int(solid["jumps"]), solid["reached"], float(solid["t"]), float(base["t"])])
	block(Vector3(0.2, 4.0, 0.2), FIELD + Vector3(0.0, 2.0, 0.6), BREAK_LAYER, root)
	await local_nav(root)
	var both: Dictionary = await chase_real(a, b, 25.0)
	check(int(both["jumps"]) == 0 and both["reached"] and float(both["t"]) <= float(base["t"]) + 2.0,
		"12 poles (solid + breakable in the midline): no jump, to him at most 2 s later",
		"jumps %d, reached %s in %.1f s (end %.1f m from him); without: reached %s in %.1f s" % [
			int(both["jumps"]), both["reached"], float(both["t"]), float(both["dist"]), base["reached"], float(base["t"])])
	NavigationServer3D.free_rid(local_region)
	local_region = RID()
	root.queue_free()
	await phys(3)
	await city_nav(true)


## A car (data.props car_*, flag 1) with a short way round: 5.5 m from him, the car between. [a, b, path, straight, model] or [].
func car_pick() -> Array:
	var props: Dictionary = M().world.data.get("props", {})
	var nav := get_world_3d().navigation_map
	for model in props.keys():
		if not String(model).begins_with("car_"):
			continue
		var arr: Array = props[model]
		for i in range(0, arr.size() - 4, 5):
			if int(arr[i + 4]) != 1:
				continue
			var basis := Basis(Vector3.UP, deg_to_rad(float(arr[i + 2])))
			var c := Vector3(float(arr[i]), 0.0, float(arr[i + 1]))
			for dir in [basis * Vector3.RIGHT, basis * Vector3.BACK]:
				var a := NavigationServer3D.map_get_closest_point(nav, c - dir * 3.0)
				var b := NavigationServer3D.map_get_closest_point(nav, c + dir * 2.5)
				var straight := flat(a, b)
				var path := detour(a, b)
				# the nav must know the car (a way round longer than the straight line), and it must be short
				if path < INF and path > straight + 0.5 and path <= straight + 3.0:
					return [a, b, path, straight, model]
	return []


## 14. A solid car on the real map with a short way round: no jump, she gets to him.
func real_car() -> void:
	var pick := car_pick()
	if pick.is_empty():
		print("SKIP car: no solid car_* with a short way round found")
		return
	var r: Dictionary = await chase_real(pick[0], pick[1], 20.0)
	check(int(r["jumps"]) == 0 and r["reached"], "car %s: short way round, no jump" % String(pick[4]),
		"jumps %d, reached %s in %.1f s, detour %.1f m for %.1f m, end state %s" % [
			int(r["jumps"]), r["reached"], float(r["t"]), float(pick[2]), float(pick[3]), str(r["state"])])


## 15. The rink door: she starts outside across from the door (the 1.6 m gap of side 0), he stands inside
## just behind it: no jump, she goes in. Both rinks.
func rink_door() -> void:
	for rk in RINKS:
		var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(rk[2]))), Vector3(float(rk[0]), 0.0, float(rk[1])))
		var hd := float(rk[4]) * 0.5
		var a := xf * Vector3(0.0, 0.0, -hd - 3.0)
		var b := xf * Vector3(0.0, 0.0, -hd + 1.5)
		if M().in_building(AkademTerrain.ground(a), 0.5):
			print("SKIP rink door (%.0f, %.0f): a house stands before it" % [rk[0], rk[1]])
			continue
		var r: Dictionary = await chase_real(a, b, 20.0)
		var at: Vector3 = r["pos"]
		var him: Vector3 = r["him"]
		check(int(r["jumps"]) == 0 and r["reached"], "rink (%.0f, %.0f): through the door, no jump" % [rk[0], rk[1]],
			"jumps %d, reached %s in %.1f s, inside %s, state %s, end (%.2f, %.2f, %.2f) him (%.2f, %.2f, %.2f), dist %.2f m, _straight %s, _detour %s" % [
				int(r["jumps"]), r["reached"], float(r["t"]), r["inside"], str(r["state"]),
				at.x, at.y, at.z, him.x, him.y, him.z, float(r["dist"]), str(r["straight_flag"]), str(r["detour_flag"])])


## A one-storey house (base 0, top 3-4 m), short side 8-16 m, long side 30 m or more: the two points across its
## short side, at the middle of the long sides. [a, b, path, straight] or [].
func long_house_pick() -> Array:
	var m := M()
	var nav := get_world_3d().navigation_map
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var n := 0
	var rejected := ""
	for bd: Dictionary in m.world.data.get("buildings", []):
		var top := float(bd.get("top", 0.0))
		if float(bd.get("base", 1.0)) != 0.0 or top < 3.0 or top > 4.0:
			continue
		n += 1
		var box := footprint_box(bd["v"])
		if box.is_empty():
			continue
		var c: Vector2 = box["centre"]
		var along: Vector2 = box["along"]   # the long side's direction
		var across: Vector2 = box["across"]
		var long_len: float = box["long"]
		var short_len: float = box["short"]
		if short_len < 8.0 or short_len > 16.0 or long_len < 30.0:
			continue
		# the middle of the two long sides, one on each side of the house
		var a2: Vector2 = c - across * (short_len * 0.5 + 1.5)
		var b2: Vector2 = c + across * (short_len * 0.5 + 1.5)
		var a := NavigationServer3D.map_get_closest_point(nav, Vector3(a2.x, 0.0, a2.y))
		var b := NavigationServer3D.map_get_closest_point(nav, Vector3(b2.x, 0.0, b2.y))
		var path := detour(a, b)
		if path == INF or path <= 30.0:
			rejected += " (%.0f,%.0f) path %.1f;" % [c.x, c.y, path]
			continue
		if m.in_building(a, 0.0) or m.in_building(b, 0.0) or not m.in_town(a) or not m.in_town(b):
			rejected += " (%.0f,%.0f) point in a building;" % [c.x, c.y]
			continue
		# a wall (collider) stands between the two points at 1 m height
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(a + Vector3.UP, b + Vector3.UP, 1 | 32 | 1024)).is_empty():
			rejected += " (%.0f,%.0f) no collider between the points;" % [c.x, c.y]
			continue
		# the house is between them: the straight line runs through its footprint for at least 4 m
		var inside_m := 0.0
		var steps := 40
		for i in steps:
			var pt := a.lerp(b, (i + 0.5) / steps)
			if m.in_building(AkademTerrain.ground(pt), 0.0):
				inside_m += flat(a, b) / steps
		if inside_m < 4.0:
			rejected += " (%.0f,%.0f) only %.1f m of wall;" % [c.x, c.y, inside_m]
			continue
		return [a, b, path, flat(a, b), long_len, short_len]
	print("  one-storey houses checked %d; rejected:%s" % [n, rejected])
	return []


## The smallest oriented rectangle of a footprint polygon (v = [[x, z], ...]): {centre, along, across, long, short}.
func footprint_box(v: Array) -> Dictionary:
	var pts: Array[Vector2] = []
	for q in v:
		pts.append(Vector2(float(q[0]), float(q[1])))
	var best := {}
	var best_area := INF
	for i in pts.size():
		var e: Vector2 = pts[(i + 1) % pts.size()] - pts[i]
		if e.length() < 0.01:
			continue
		var u := e.normalized()
		var w := Vector2(-u.y, u.x)
		var lo_u := INF
		var hi_u := -INF
		var lo_w := INF
		var hi_w := -INF
		for pt in pts:
			lo_u = minf(lo_u, pt.dot(u))
			hi_u = maxf(hi_u, pt.dot(u))
			lo_w = minf(lo_w, pt.dot(w))
			hi_w = maxf(hi_w, pt.dot(w))
		var area := (hi_u - lo_u) * (hi_w - lo_w)
		if area < best_area:
			best_area = area
			var mid := u * (lo_u + hi_u) * 0.5 + w * (lo_w + hi_w) * 0.5
			var du := hi_u - lo_u
			var dw := hi_w - lo_w
			best = {"centre": mid, "along": u if du >= dw else w, "across": w if du >= dw else u,
				"long": maxf(du, dw), "short": minf(du, dw)}
	return best


## 16. A long one-storey house across its short side: she climbs on the roof, runs over it, comes down and
## gets to him sooner than the way round would take (path / run speed).
func long_house() -> void:
	var pick := long_house_pick()
	if pick.is_empty():
		print("SKIP long house: no one-storey house 8-16 m across and 30 m long")
		return
	var r: Dictionary = await chase_real(pick[0], pick[1], 60.0)
	var by_road: float = float(pick[2]) / RUN
	var at: Vector3 = r["pos"]
	check(r["reached"] and r["onto"] and float(r["top"]) > 3.0 and r["landed"] and float(r["t"]) < by_road and int(r["jumps"]) >= 1,
		"long house (%.1f x %.1f m, path %.1f m): over the roof, down, sooner than the way round" % [float(pick[5]), float(pick[4]), float(pick[2])],
		"jumps %d, onto %s, top %.2f, roof %.1f s, reached %s in %.1f s (way round %.1f s, straight %.1f m), landed %s, state %s, freed %s, end (%.2f, %.2f, %.2f), dist %.2f m, _straight %s, _detour %s" % [
			int(r["jumps"]), r["onto"], float(r["top"]), float(r["roof_s"]), r["reached"], float(r["t"]), by_road, float(pick[3]), r["landed"],
			str(r["state"]), r["freed"], at.x, at.y, at.z, float(r["dist"]), str(r["straight_flag"]), str(r["detour_flag"])])


## Long way round for a solid prop of data.props[model] (flag 1): [her point, his point, path, straight] or []; and how many.
func long_way(model: String) -> Dictionary:
	var arr: Array = M().world.data.get("props", {}).get(model, [])
	var nav := get_world_3d().navigation_map
	var n := 0
	var best := [0.0, 0.0]
	for i in range(0, arr.size() - 4, 5):
		if int(arr[i + 4]) != 1:
			continue
		n += 1
		var side := Basis(Vector3.UP, deg_to_rad(float(arr[i + 2]))) * Vector3.BACK * 2.5
		var c := Vector3(float(arr[i]), 0.0, float(arr[i + 1]))
		var a := NavigationServer3D.map_get_closest_point(nav, c - side)
		var b := NavigationServer3D.map_get_closest_point(nav, c + side)
		var straight := flat(a, b)
		var path := detour(a, b)
		if path < INF and long_way_round(path, straight):
			return {"pair": [a, b, path, straight], "flagged": n}
		if path < INF and path - straight > best[0] - best[1]:
			best = [path, straight]
	return {"pair": [], "flagged": n, "best": best}


## 13. A solid road fence with a long way round (nav goes round it): she jumps it.
func real_road_fence() -> void:
	var info := long_way("kit:road_fence")
	if info["pair"].is_empty():
		print("SKIP road fence: no solid kit:road_fence with a long way round (flag 1 count %d)" % int(info["flagged"]))
		return
	var pr: Array = info["pair"]
	var r: Dictionary = await chase_real(pr[0], pr[1], 25.0)
	check(int(r["jumps"]) >= 1 and r["reached"] and not r["inside"], "road fence: she jumps it, not round",
		"jumps %d, reached %s in %.1f s, detour %.1f m for %.1f m, end state %s" % [
			int(r["jumps"]), r["reached"], float(r["t"]), float(pr[2]), float(pr[3]), str(r["state"])])


## A rink: the player inside by the long board, she outside across it.
func real_rink(rk: Array) -> void:
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(rk[2]))), Vector3(float(rk[0]), 0.0, float(rk[1])))
	var hd := float(rk[4]) * 0.5
	var a := xf * Vector3(0.0, 0.0, hd + 3.0)
	var b := xf * Vector3(0.0, 0.0, hd - 4.5)   # out of her arms' reach from outside
	if M().in_building(AkademTerrain.ground(a), 0.5):
		a = xf * Vector3(0.0, 0.0, -hd - 3.0) + xf.basis * Vector3(6.0, 0.0, 0.0)
		b = xf * Vector3(0.0, 0.0, -hd + 4.5) + xf.basis * Vector3(6.0, 0.0, 0.0)
	var r: Dictionary = await chase_real(a, b, 20.0)
	check(r["reached"] and int(r["jumps"]) > 0 and not r["inside"], "rink (%.0f, %.0f): she gets to him over the board" % [rk[0], rk[1]],
		"jumps %d, reached %s in %.1f s, inside %s" % [int(r["jumps"]), r["reached"], float(r["t"]), r["inside"]])


## Houses: base 0, top 3-4 m, 4-14 m across. Her point and his, 1.5 m outside on both sides, across the shorter way round.
func house_pick() -> Array:
	var m := M()
	var nav := get_world_3d().navigation_map
	for bd: Dictionary in m.world.data.get("buildings", []):
		var top := float(bd.get("top", 0.0))
		if float(bd.get("base", 1.0)) != 0.0 or top < 3.0 or top > 4.0:
			continue
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for q in bd["v"]:
			lo = lo.min(Vector2(float(q[0]), float(q[1])))
			hi = hi.max(Vector2(float(q[0]), float(q[1])))
		var c := (lo + hi) * 0.5
		var h := (hi - lo) * 0.5
		if minf(h.x, h.y) < 2.5 or maxf(h.x, h.y) > 7.0:
			continue
		for axis in [Vector2(1.0, 0.0), Vector2(0.0, 1.0)]:
			var ext: float = h.x if axis.x > 0.0 else h.y
			var a2: Vector2 = c - axis * (ext + 1.5)
			var b2: Vector2 = c + axis * (ext + 1.5)
			var a := NavigationServer3D.map_get_closest_point(nav, Vector3(a2.x, 0.0, a2.y))
			var b := NavigationServer3D.map_get_closest_point(nav, Vector3(b2.x, 0.0, b2.y))
			var straight := flat(a, b)
			var path := detour(a, b)
			if path < INF and long_way_round(path, straight) and not m.in_building(a, 0.0) and not m.in_building(b, 0.0):
				return [a, b, path, straight]
	return []


## 10c. A one-storey house between the player and her, the way round is long.
func real_house() -> void:
	var pick := house_pick()
	if pick.is_empty():
		check(false, "a one-storey house with a long way round is on the map")
		return
	var r: Dictionary = await chase_real(pick[0], pick[1], 45.0)
	check(r["reached"] and int(r["jumps"]) > 0 and not r["inside"], "real house: she gets to him, not through the walls",
		"jumps %d, reached %s in %.1f s, detour %.1f m for %.1f m, inside %s, end state %s, %.1f m from him" % [int(r["jumps"]), r["reached"], float(r["t"]), float(pick[2]), float(pick[3]), r["inside"], str(r["state"]), float(r["dist"])])


## 11. The player inside the store, she in the street by the door: no jump onto the roof.
func store_roof() -> void:
	var m := M()
	var out: Vector3 = m.yarche_door - m.yarche.global_position
	out.y = 0.0
	out = out.normalized()
	var side := Vector3(-out.z, 0.0, out.x)
	p.global_position = m.yarche_door - out * 3.0 + Vector3(0.0, 0.05, 0.0)
	check(m.in_yarche(p.global_position, 0.0), "the player is inside the store")
	await phys(3)
	var g := spawn(m.yarche_door + out * 3.0 + side * 4.0)
	var max_y := 0.0
	var t := 0
	var freed := false
	var jumps := 0
	var state := ""
	var last_pos := g.global_position
	while t < 8 * 60:
		await phys(1)
		t += 1
		if not is_instance_valid(g):
			freed = true
			break
		max_y = maxf(max_y, g.global_position.y - AkademTerrain.at(g.global_position))
		jumps = g.jumps
		state = Granny.S.find_key(g.state)
		last_pos = g.global_position
	check(jumps == 0 and max_y < 0.6, "store: no jump onto the roof",
		"jumps %d, highest feet %.2f, state %s, freed %s, end (%.2f, %.2f, %.2f), %.1f m from him" % [
			jumps, max_y, state, freed, last_pos.x, last_pos.y, last_pos.z, flat(last_pos, p.global_position)])
	await clear()
