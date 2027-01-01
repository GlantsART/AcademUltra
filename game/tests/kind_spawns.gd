extends Node
## New kinds of grannies by fight (Director.pick_variant, design.md "Где появляются") on the real main.tscn:
##   godot --headless --fixed-fps 60 --path game res://tests/kind_spawns.tscn
## Exit: 0 — all checks passed, 1 — a check failed, 2 — frame limit.

const TestExit := preload("res://tests/test_exit.gd")
const MAX_TICKS := 60 * 600
const PLACES := ["tsvetnoy_stop", "tsvetnoy", "ngu_new", "dorm4", "comein", "yarche"]
const PICKS := 60

var _d: Director
var _p: Player
var _checks := 0
var _failed := PackedStringArray()
var _ticks := 0
var _made: Array[Granny] = []   # grannies this test put into the world
var _done := false


func _ready() -> void:
	if TestExit.players_folder(get_tree()):
		return
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	_run.call_deferred()


func _physics_process(_delta: float) -> void:
	_ticks += 1
	if _ticks == MAX_TICKS:
		print("KIND_SPAWNS timeout")
		_finish(2)


func _check(ok: bool, label: String, detail := "") -> void:
	_checks += 1
	if not ok:
		_failed.append(label)
	print("  [", "PASS" if ok else "FAIL", "] ", label, ("  (" + detail + ")") if detail != "" else "")


func _step(n := 1) -> void:
	for i in n:
		await get_tree().physics_frame


func _finish(code := -1) -> void:
	if _done:
		return
	_done = true
	if code < 0:
		code = int(_failed.size() > 0)
	print("KIND_SPAWNS checks=%d failed=%d" % [_checks, _failed.size()])
	TestExit.quit(get_tree(), code, _p)


func _run() -> void:
	_d = Game.director as Director
	_p = Game.player as Player
	if _d == null or _p == null or _d.map == null:
		_check(false, "main.tscn built the director, the player and the map")
		_finish()
		return
	_p.invulnerable_until = 1.0e9   # grannies may catch him, never kill him
	_d._spawn_t = 1.0e9             # no ambient grannies
	_d.set_process(false)           # the tests drive the route by hand; the arena test turns it back on
	var t0 := _ticks
	while not _d.map.is_nav_ready and _ticks - t0 < 60 * 90:
		await _step(10)
	_check(_d.map.is_nav_ready, "navigation baked", "%.1f s" % ((_ticks - t0) / 60.0))

	await _test_kinds_in_table()
	await _test_every_fifth()
	await _test_limits()
	await _test_zero_places()
	await _test_street()
	await _test_meeting()
	await _test_hardest()
	_test_spawn_default()
	await _test_steroids_in_raid()
	await _test_goal_override()
	await _test_arena_pass()
	_finish()


## Route point id -> its index, -1 if there is none.
func _wp_index(id: String) -> int:
	for i in _d.map.waypoints.size():
		if String(_d.map.waypoints[i].get("id", "")) == id:
			return i
	return -1


## Puts the director on a route point, in the route phase, with the arena flag as given.
func _set_route(id: String, arena: bool) -> void:
	_d.wp_index = _wp_index(id)
	_d.phase = Director.Phase.ROUTE
	_d.arena_active = arena
	_d._front_stage = false


## A granny of kind v (0: ordinary) put far off in the world and frozen: she only counts.
func _put(v: int) -> Granny:
	var g := _d.spawn_granny(Vector3(900.0, -300.0, 900.0), v, Granny.S.WANDER)
	g.set_physics_process(false)
	_made.append(g)
	return g


func _clear_made() -> void:
	for g in _made:
		if is_instance_valid(g):
			g.queue_free()
	_made.clear()
	await _step(2)


## Non-zero picks out of n, without spawning anybody.
func _picks(n: int) -> int:
	var count := 0
	for i in n:
		if _d.pick_variant() != 0:
			count += 1
	return count


## Every place: 60 picks give only its kinds, every fifth one (the second first), all of them available.
func _test_kinds_in_table() -> void:
	for place in PLACES:
		_set_route(place, true)
		var table: Array = Director.VARIANT_PLACES[place]
		var usable := table.filter(_usable)
		_check(usable.size() == table.size(), "%s: every kind has a script and a model" % place,
			"%d of %d" % [usable.size(), table.size()])
		var bad := 0
		var new_at := []
		var first := []
		for n in PICKS:
			var v := _d.pick_variant()
			if v == 0:
				continue
			new_at.append(n + 1)
			if not table.has(v):
				bad += 1
			if first.size() < table.size():
				first.append(v)
		var expected := []
		for n in range(1, PICKS + 1):
			if n % (4 if place.begins_with("tsvetnoy") else 5) == 2:   # the first two fights have more of them
				expected.append(n)
		_check(bad == 0 and new_at == expected, "%s: only its kinds, every fourth or fifth from the second" % place,
			"new at %s" % str(new_at.slice(0, 4)))
		_check(first.size() == table.size() and _all_different(first), "%s: its kinds in turn" % place, str(first))
		await _clear_made()


func _usable(v: int) -> bool:
	return Models.exists("granny_%d" % v) and ResourceLoader.exists("res://scripts/kinds/%s.gd" % GrannyKind.NAMES[v - GrannyKind.JAR])


func _all_different(list: Array) -> bool:
	var seen := {}
	for v in list:
		if seen.has(v):
			return false
		seen[v] = true
	return true


## With every granny spawned, a due kind waits for a free place; the count is kept, not lost.
func _test_every_fifth() -> void:
	_set_route("ngu_new", true)
	var placed := 0
	var over := 0
	for n in PICKS:
		var v := _d.pick_variant()
		if v != 0:
			_put(v)
			placed += 1
		for k in [GrannyKind.BASIN, GrannyKind.JAR]:
			over = maxi(over, _d._alive_variant(k) - Director.VARIANT_LIMIT[k])
	_check(over <= 0, "ngu_new: the live count stays within the limits", "placed %d" % placed)
	_check(_d._alive_variant(GrannyKind.JAR) == 2 and _d._alive_variant(GrannyKind.BASIN) == 3,
		"ngu_new: both limits are full after 60 grannies (jars %d, basins %d)" % [
			_d._alive_variant(GrannyKind.JAR), _d._alive_variant(GrannyKind.BASIN)])
	var got := _d.pick_variant()
	_check(got == 0, "with every kind full the due one gives 0")
	await _step(2)
	var before := _d._alive_variant(GrannyKind.JAR)
	for g in _made:
		if is_instance_valid(g) and g.variant == GrannyKind.JAR:
			g.queue_free()
			break
	await _step(2)
	var next := _d.pick_variant()
	_check(next == GrannyKind.JAR and _d._alive_variant(GrannyKind.JAR) == before - 1,
		"a freed place goes to the next granny (it was due)", "next %d" % next)
	await _clear_made()


## The count and the live limits, for every place in turn.
func _test_limits() -> void:
	var worst := ""
	for place in PLACES:
		_set_route(place, true)
		for n in PICKS:
			var v := _d.pick_variant()
			if v != 0:
				_put(v)
			for k in Director.VARIANT_LIMIT:
				if _d._alive_variant(k) > Director.VARIANT_LIMIT[k]:
					worst = "%s kind %d: %d alive" % [place, k, _d._alive_variant(k)]
		await _clear_made()
	_check(worst == "", "live grannies of a kind never exceed its limit", worst)


## On the scooter's way, in the drive and on the avenue (no arena, or no route phase) nobody is a new kind.
func _test_zero_places() -> void:
	_set_route("ilyich", true)
	var stop := _picks(PICKS)
	_set_route("yarche", true)
	_d.phase = Director.Phase.DRIVE
	var drive := _picks(PICKS)
	_set_route("yarche", false)
	var avenue := _picks(PICKS)
	_d.phase = Director.Phase.ROUTE
	_check(stop == 0 and drive == 0 and avenue == 0, "ride, drive and avenue: always 0",
		"ride %d drive %d avenue %d" % [stop, drive, avenue])
	await _step(1)


## Between the fights: one in eight, only the kinds from the points behind him.
func _test_street() -> void:
	var met := {"tsvetnoy_stop": [], "tsvetnoy": [7], "ngu_new": [7, 4], "comein": [7, 4, 5]}
	for place: String in met:
		_set_route(place, false)
		var seen := {}
		var count := 0
		for n in 80:
			var v := _d.street_variant()
			if v != 0:
				seen[v] = true
				count += 1
		_check(count == (0 if met[place].is_empty() else 10) and seen.size() == met[place].size() and seen.keys().all(func(v: int) -> bool: return met[place].has(v)),
			"the street before %s: %d of 80, kinds %s" % [place, count, seen.keys()])
	await _step(1)


## One of each kind of the yard stands in the meeting and joins the fight.
func _test_meeting() -> void:
	_set_route("tsvetnoy", false)
	var at := MapBuilder.v3(_d.map.waypoints[_d.wp_index]["pos"])
	_d._spawn_meeting(at, 12)
	var kinds := _d._meeting.map(func(g: Granny) -> int: return g.variant).filter(func(v: int) -> bool: return v > 3)
	kinds.sort()
	_check(kinds == [GrannyKind.JAR, GrannyKind.BASIN], "a jar and a basin in the meeting of %d" % _d._meeting.size(), str(kinds))
	await _step(30)
	_check(not _d._meeting_alarmed(at, 1000.0), "they stand and talk like the rest")
	for g: Granny in _d._meeting:
		if g.variant == GrannyKind.BASIN:
			g.take_hit("Weapon", 34.0, Vector3.FORWARD, g.global_position + Vector3.UP)
	_check(_d._meeting_alarmed(at, 1000.0), "a bullet in the basin starts the fight")
	_made.append_array(_d._meeting)
	_d._meeting.clear()
	await _clear_made()


## Alexey must die: twice as many of them in the fights, in the street and in the meeting; more of a kind at once.
func _test_hardest() -> void:
	const Difficulty := preload("res://scripts/difficulty.gd")
	var level := Game.difficulty
	Game.difficulty = Difficulty.ALEKSEI
	for place: String in ["tsvetnoy", "dorm4"]:
		_set_route(place, true)
		_d._variant_wp = -1
		var at := []
		for n in range(1, 21):
			if _d.pick_variant() != 0:
				at.append(n)
		_check(at == ([2, 4, 6, 8, 10, 12, 14, 16, 18, 20] if place == "tsvetnoy" else [2, 5, 7, 10, 12, 15, 17, 20]),
			"Alexey must die, %s: twice as often, evenly" % place, str(at))
	_set_route("comein", false)
	_d._street_n = 0
	var street := 0
	for n in 80:
		street += int(_d.street_variant() != 0)
	_check(street == 20, "Alexey must die, the street: one in four", "%d of 80" % street)
	_set_route("yarche", true)
	_d._variant_wp = -1
	for n in PICKS * 2:
		var v := _d.pick_variant()
		if v != 0:
			_put(v)
	var alive := [GrannyKind.ELDER, GrannyKind.JAR, GrannyKind.MOON, GrannyKind.BASIN].map(_d._alive_variant)
	_check(alive == [1, 3, 5, 5], "Alexey must die: still one elder, more of the others at once", str(alive))
	await _clear_made()
	_set_route("tsvetnoy", false)
	_d._spawn_meeting(MapBuilder.v3(_d.map.waypoints[_d.wp_index]["pos"]), Game.crowd(12))
	var kinds := _d._meeting.map(func(g: Granny) -> int: return g.variant).filter(func(v: int) -> bool: return v > 3)
	kinds.sort()
	_check(kinds == [GrannyKind.JAR, GrannyKind.JAR, GrannyKind.BASIN, GrannyKind.BASIN], "Alexey must die: two of each in the meeting", str(kinds))
	_made.append_array(_d._meeting)
	_d._meeting.clear()
	await _clear_made()
	Game.difficulty = level


## Outside the places (and by default) a spawn is an ordinary granny, 1-3.
func _test_spawn_default() -> void:
	var bad := 0
	for i in 30:
		var g := _put(0)
		if g.variant < 1 or g.variant > 3:
			bad += 1
	_check(bad == 0, "spawn_granny(pos, 0) gives an ordinary granny (1-3)", "bad %d" % bad)
	_d.arena_active = false
	_clear_made_now()


func _clear_made_now() -> void:
	for g in _made:
		if is_instance_valid(g):
			g.queue_free()
	_made.clear()


## The Yarche raid: its steroid grannies stay ordinary, the others take the kinds of the store.
func _test_steroids_in_raid() -> void:
	_set_route("yarche", false)
	if _d.raid == null:
		_d.raid = preload("res://scripts/yarche_raid.gd").new(_d)
	_d._start_arena(_d._front_point(), _d.raid.total, true)
	var steroids := {}   # instance id -> variant, each granny once
	var others := {}
	var ticks := 0
	while ticks < 1200 and (steroids.size() < 2 or others.size() < 3):
		_d.raid.tick(0.1)
		await _step(1)
		ticks += 1
		for g: Granny in _d._living:
			if not g.raider or g.standing:
				continue
			if g.steroid:
				steroids[g.get_instance_id()] = g.variant
			else:
				others[g.get_instance_id()] = g.variant
		if ticks % 15 == 0:
			for g: Granny in _d._living.duplicate():
				if g.raider and not g.standing:
					g._die(Vector3.FORWARD, false, true, true)
	var steroid_kinds := 0
	for v in steroids.values():
		if v >= 4:
			steroid_kinds += 1
	var kinds := 0
	for v in others.values():
		if v >= 4:
			kinds += 1
	_check(steroids.size() >= 2 and steroid_kinds == 0,
		"yarche: steroid grannies stay ordinary (%d seen)" % steroids.size(), "new kinds among them %d" % steroid_kinds)
	_check(kinds >= 3, "yarche: the others take new kinds (%d)" % kinds)
	_d._front_stage = false
	_d.arena_active = false
	_d.arena_budget = 0
	for g: Granny in _d._living.duplicate():
		if g.raider and not g.standing:
			g._die(Vector3.FORWARD, false, true, false)
	await _clear_made()


## A jar granny sent away by the altar's ticket runs like an ordinary one; back on his ring she throws again.
func _test_goal_override() -> void:
	_set_route("ngu_new", true)
	var mid := MapBuilder.v3(_d.map.waypoints[_d.wp_index]["pos"])
	var s := _walkable_ring(mid, 16.0)
	_check(s != Vector3.INF, "a walkable spot 16 m from the altar")
	if s == Vector3.INF:
		return
	_p.global_position = _snap_or(mid) + Vector3.UP * 0.1
	_p.velocity = Vector3.ZERO
	var g := _d.spawn_granny(s, GrannyKind.JAR, Granny.S.CHASE)
	_made.append(g)
	g.arena = true
	var away := (g.global_position - _p.global_position) * Vector3(1, 0, 1)
	away = away.normalized() * 14.0 if away.length() > 0.1 else Vector3.FORWARD * 14.0
	var ticket := g.global_position + away
	g.goal_override = ticket   # set before her first tick: no windup is in progress
	var d0 := g.global_position.distance_to(ticket)
	await _step(120)
	var d1 := g.global_position.distance_to(ticket)
	var thrown := _throws(g)
	_check(d1 < d0 - 2.0 and thrown == 0, "sent to the ticket, she runs like an ordinary one",
		"%.1f -> %.1f m, throws %d" % [d0, d1, thrown])
	g.goal_override = Vector3.INF
	var ok := false
	for i in 900:
		await _step(1)
		if _throws(g) >= 1:
			ok = true
			break
	_check(ok, "back on the ring she keeps her own way and throws", "throws %d" % _throws(g))
	await _clear_made()


## Jars thrown so far by a jar granny (the kind's own counter, read untyped).
func _throws(g: Granny) -> int:
	var k = g.kind
	return int(k.throws) if k != null else 0


## A spot on a ring round c, walkable; INF if none.
func _walkable_ring(c: Vector3, r: float) -> Vector3:
	for k in 16:
		var a := TAU * k / 16.0
		var s := _d._snap_nav(c + Vector3(cos(a), 0.0, sin(a)) * r)
		if s != Vector3.INF:
			return s
	return Vector3.INF


func _snap_or(p: Vector3) -> Vector3:
	var s := _d._snap_nav(p)
	return s if s != Vector3.INF else p


## The yard (tsvetnoy): the director runs it itself, a jar among the packs. Only grannies that come within 9 m
## are shot; the others have to come to him or, the jars, throw out and run down. It must end by itself.
func _test_arena_pass() -> void:
	_set_route("tsvetnoy", false)
	var wp: Dictionary = _d.map.waypoints[_d.wp_index]
	var at := MapBuilder.v3(wp["pos"])
	_p.global_position = _snap_or(at) + Vector3.UP * 0.1
	_p.velocity = Vector3.ZERO
	_d.set_process(true)
	_d._start_arena(at, int(wp.get("arena_kills", 18)), false)
	var kinds_seen := {}
	var t0 := _ticks
	while _d.arena_active and _ticks - t0 < 60 * 150:
		for g: Granny in _d._living.duplicate():
			if not is_instance_valid(g) or not g.is_alive() or not g.arena:
				continue
			if g.variant >= 4:
				kinds_seen[g.variant] = true
			var to := g.global_position - _p.global_position
			if Vector2(to.x, to.z).length() < 9.0:
				g.take_hit("Head", 200.0, Vector3.FORWARD, g.global_position + Vector3.UP)
		await _step(1)
	var left := []
	for g: Granny in _d._living:
		if g.is_alive():
			var to := g.global_position - _p.global_position
			left.append("%d@%.0fm" % [g.variant, Vector2(to.x, to.z).length()])
	_check(not _d.arena_active, "the yard's arena ends by itself", "budget %d, left %s" % [_d.arena_budget, str(left)])
	_check(kinds_seen.has(GrannyKind.JAR) and kinds_seen.has(GrannyKind.BASIN), "the yard has its jars and basins", str(kinds_seen.keys()))
	_d.set_process(false)
	_d.arena_budget = 0
