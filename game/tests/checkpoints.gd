extends SceneTree
## Run with --script res://tests/checkpoints.gd -- --mission=3 (or 1..8, scooter, yarche, wreck).
## Every run checks the fixed checkpoint table (story_start.gd SPOTS). A debug launch (--mission=N) sets the route point
## up; then checked: the reach threshold (57 m is not yet, 53 m is), the start of a fight from afar, the facing along the
## route on both sides of reaching, and a death that brings him back to the spot.
## --mission=wreck: the rage at the wreck is over, the checkpoint moves on.
## --mission=order: SUNC stays locked after a death once Order 67 is done, and is open before it.
## No class names in typed vars: --script mode cannot compile scripts that use the Game autoload, so story_start.gd is loaded at run time.
var game
var ss
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func settle():
	for i in 20:
		await process_frame
	game.player.invulnerable_until = INF   # the grannies must not kill him before the test does
	for i in 900:
		if game.map.is_nav_ready:
			return
		await physics_frame

func v3(p: Array, y := 0.0) -> Vector3:
	return Vector3(float(p[0]), y, float(p[1]))

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func spot_of(id: String) -> Vector3:
	var s: Array = ss.SPOTS[id]
	return Vector3(s[0], ss.SPOT_Y, s[1])

func mission_point(k: int):
	var n: int = game.map.waypoints.size()
	return game.director.store_capture_point() if k == n - 1 else v3(game.map.waypoints[k].pos)

## The checkpoint of route point k: its own spot once reached, else the spot of the point before it (the start for 0).
func expected(k: int, reached: bool) -> Vector3:
	if reached:
		return spot_of(String(game.map.waypoints[k].id))
	if k == 0:
		var o: Vector3 = game.map.spawn_xf.origin
		return Vector3(o.x, 0, o.z)
	return spot_of(String(game.map.waypoints[k - 1].id))

## Horizontal direction he looks in for a yaw (set_look convention).
func forward_of(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))

## The nav path from `from` to `to`, its direction ~10 m on: the route he should look along.
func path_dir(from: Vector3, to: Vector3) -> Vector3:
	var nav: RID = game.map.get_world_3d().navigation_map
	var pts := NavigationServer3D.map_get_path(nav, game.director._snap_nav(from), game.director._snap_nav(to), true)
	var ahead: Vector3 = pts[pts.size() - 1]
	for q in pts:
		if flat(q, from) >= 10.0:
			ahead = q
			break
	return Vector3(ahead.x - from.x, 0, ahead.z - from.z).normalized()

## Facing the route: the saved yaw of the checkpoint looks along the nav path to the current point.
func check_facing(k: int, label: String) -> void:
	var at := Vector3(game.respawn.x, 0, game.respawn.z)
	var to: Vector3 = mission_point(k)
	var along := forward_of(float(game.respawn.yaw)).dot(path_dir(at, to))
	check(along > 0.98, "%s: looks along the route to the point (dot %.3f)" % [label, along])

## Every spot: 45-55 m from its point (the first may be the start itself), free, in town, reachable on the navmesh.
func table() -> void:
	var m = game.map
	var d = game.director
	var nav: RID = m.get_world_3d().navigation_map
	var ids := []
	for w in m.waypoints:
		ids.append(String(w.id))
	check(ids.size() == 8 and ss.SPOTS.size() == 8 and ids.all(func(id): return ss.SPOTS.has(id)), "eight fixed spots, one per route point")
	for k in ids.size():
		var id: String = ids[k]
		var at := spot_of(id)
		var target = mission_point(k)
		var start: Vector3 = m.spawn_xf.origin
		var from_start: bool = k == 0 and flat(start, target) < 50.0
		var dist := flat(at, target)
		check((dist >= 45.0 and dist <= 55.0) or (from_start and flat(at, start) < 0.01), "%s: %.1f m from the point" % [id, dist])
		var along := Vector3(target.x - at.x, 0, target.z - at.z).normalized()
		var free: Vector3 = ss.free_spot(game.player, at, along, false)
		check(free != Vector3.INF and flat(free, at) < 0.05, "%s: free spot" % id)
		check(m.in_town(at), "%s: in town" % id)
		var route := NavigationServer3D.map_get_path(nav, d._snap_nav(at), d._snap_nav(target), true)
		check(not route.is_empty() and flat(route[route.size() - 1], target) < 8.0, "%s: navigation path to the point" % id)

## Puts him at a horizontal distance `dist` from point k, on the side of its checkpoint (no physics: only the distance matters).
func put_at(k: int, dist: float) -> void:
	var target = mission_point(k)
	var side: Vector3 = spot_of(String(game.map.waypoints[k].id)) - target
	side.y = 0.0
	side = side.normalized()
	game.player.global_position = target + side * dist + Vector3.UP * ss.SPOT_Y

## 57 m is not yet the point, 53 m is: then the checkpoint is the point's own spot, facing its route.
func threshold(k: int) -> void:
	var d = game.director
	var id := String(game.map.waypoints[k].id)
	d._mission_reached = false
	d._save_route()
	put_at(k, 57.0)
	d._route_logic()
	check(game.respawn.reached == false and d._mission_reached == false, "%s: 57 m: not reached yet" % id)
	put_at(k, 53.0)
	d._route_logic()
	var at := Vector3(game.respawn.x, 0, game.respawn.z)
	check(game.respawn.reached == true and flat(at, spot_of(id)) < 0.01, "%s: 53 m: reached, checkpoint is its own spot" % id)
	check_facing(k, "%s own" % id)

## A fight begun from afar (100 m) is the start of the point: the checkpoint is its spot too.
func fight_start(k: int) -> void:
	var d = game.director
	var id := String(game.map.waypoints[k].id)
	d._mission_reached = false
	d._save_route()
	put_at(k, 100.0)
	d._start_arena(mission_point(k), 0, false)
	var at := Vector3(game.respawn.x, 0, game.respawn.z)
	check(game.respawn.reached == true and flat(at, spot_of(id)) < 0.01, "%s: a fight from 100 m reaches the point" % id)
	d.arena_active = false

## The launched route point: on both sides of reaching it, then a death brings him back to it.
func launch() -> void:
	var d = game.director
	var k: int = d.wp_index
	var id := String(game.map.waypoints[k].id)
	var reached: bool = d._mission_reached
	d._save_route()
	var at := Vector3(game.respawn.x, 0, game.respawn.z)
	check(game.respawn.wp == k and game.respawn.reached == reached and flat(at, expected(k, reached)) < 0.01, "%s: checkpoint on launch (reached %s)" % [id, reached])
	threshold(k)
	if k < game.map.waypoints.size() - 1:
		fight_start(k)
	# before reaching it: the previous point's spot, facing this point
	d._mission_reached = false
	d._save_route()
	at = Vector3(game.respawn.x, 0, game.respawn.z)
	check(game.respawn.reached == false and flat(at, expected(k, false)) < 0.01, "%s: before reaching it, the one before" % id)
	if k > 0:
		check_facing(k, "%s on the way" % id)
	d._mission_reached = true
	d._save_route()
	await retry(id)

func retry(label: String) -> void:
	var snapshot: Dictionary = game.respawn.duplicate()
	if snapshot.is_empty():
		check(false, "missing checkpoint")
		return
	var pos := Vector3(snapshot.x, snapshot.y, snapshot.z)
	var deaths: int = game.deaths
	game.player.fail("checkpoint test")
	game.restart()
	await scene_changed
	await settle()
	check(game.deaths == deaths + 1 and game.director.wp_index == snapshot.wp, label + ": stage and death count")
	check(game.player.global_position.distance_to(pos) < 2.0, label + ": back at the checkpoint")
	check((game.player.vehicle != null) == snapshot.get("riding", false), label + ": vehicle")
	if game.player.vehicle == null:
		check(absf(wrapf(game.player.rotation.y - float(snapshot.yaw), -PI, PI)) < 0.05, label + ": facing the route")

## The rage tasks are over and the route moves on: the checkpoint is the point before the store's, not the wreck.
func after_wreck() -> void:
	game.director.finish_mission()
	check(game.respawn.wp == 7 and not game.respawn.reached, "the way to the store begins")
	check(flat(Vector3(game.respawn.x, 0, game.respawn.z), spot_of("dom_uchenyh")) < 0.01, "checkpoint is the spot before the duel point")
	check_facing(7, "the store, from the spot before the duel point")
	await retry("after the tasks")

## Order 67 is done once a game: a death does not open the school again.
func order_done() -> void:
	game.director._save_route()
	check(not game.respawn.has("order") and not game.director.order._entry.locked, "before the order the school is open")
	game.director.order._go(6)
	game.director.order._ui = {"text": "", "sub": "", "marker": true}
	game.director.order._finish()
	check(game.respawn.get("order", false) == true, "the finished order is in the checkpoint")
	await retry("after the order")
	check(game.director.order.is_done() and game.director.order._entry.locked and not game.director.order._prop.visible,
		"after a death the school is still locked")
	check(game.respawn.get("order", false) == true, "and the next checkpoint keeps it")

func run():
	var mode := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mission="):
			mode = arg.trim_prefix("--mission=")
	game = root.get_node("Game")
	ss = load("res://scripts/story_start.gd")
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await settle()
	table()
	if mode == "wreck":
		ss.rage(game.director)
		await physics_frame
		await after_wreck()
	elif mode == "order":
		await order_done()
	elif mode != "":
		await launch()
	print("CHECKPOINT FAILURES ", failures)
	await load("res://tests/test_exit.gd").quit(self, failures, game.player)
