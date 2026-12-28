extends Node
## Регрессия сюжета и границы на настоящем main.tscn:
##   godot --headless --fixed-fps 60 --path game res://tests/plot_border.tscn
## Выход: 0 — всё прошло, 1 — есть проваленные проверки, 2 — лимит кадров.
##
## 1. Стена стоит в FOREST_BAND м за контуром города, а не на нём: из города можно выйти в лес.
## 2. Задание точки — «Зачистить точку от бабок», без счётчика бабок.
## 3. Во дворах Цветного проезда бабки стоят кругом; попадание в одну поднимает всё собрание,
##    к нему добавляются бабки из подъездов (arena_kills точки).
## 4. За городом через FOREST_DEATH с бабка появляется у игрока за спиной и убивает его («forest»).

const TestExit := preload("res://tests/test_exit.gd")
const MAX_TICKS := 2400

var _d: Director
var _p: Player
var _checks := 0
var _failed := PackedStringArray()
var _ticks := 0
var _death_cause := ""


func _ready() -> void:
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	_run.call_deferred()


func _physics_process(_delta: float) -> void:
	_ticks += 1
	if _ticks == MAX_TICKS:
		print("PLOT_BORDER timeout")
		TestExit.quit(get_tree(), 2, _p)


func _check(ok: bool, label: String, detail := "") -> void:
	_checks += 1
	if not ok:
		_failed.append(label)
	print("  [", "PASS" if ok else "FAIL", "] ", label, ("  (" + detail + ")") if detail != "" else "")


func _step(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Distance from p to the nearest edge of the ring.
static func _edge_dist(p: Vector2, ring: PackedVector2Array) -> float:
	var best := INF
	for i in ring.size():
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, ring[i], ring[(i + 1) % ring.size()]).distance_to(p))
	return best


func _run() -> void:
	_d = Game.director as Director
	_p = Game.player as Player
	var map := Game.map as AkademMap
	if _d == null or _p == null or map == null:
		_check(false, "main.tscn built Game.director / player / AkademMap")
		_finish()
		return
	_p.died.connect(func(cause: String): _death_cause = cause)
	_p.invulnerable_until = 1.0e9   # бабки собрания не убивают его, пока идут проверки
	_d._spawn_t = 1.0e9             # без случайных бабок

	# --- 1. граница
	var town := map.town_poly
	var wall := map.world.wall_ring()
	var inside := true
	var min_gap := INF
	for v in town:
		inside = inside and Geometry2D.is_point_in_polygon(v, wall)
		min_gap = minf(min_gap, _edge_dist(v, wall))
	_check(inside and min_gap > AkademWorld.FOREST_BAND - 3.0, "outer wall runs a forest band outside the town outline",
		"town pts=%d wall pts=%d min gap=%.1f m" % [town.size(), wall.size(), min_gap])
	# луч от контура наружу: на самом контуре стены нет, она дальше
	var a := town[0]
	var b := town[1]
	var mid := (a + b) * 0.5
	var out := Vector2(b.y - a.y, a.x - b.x).normalized()
	if Geometry2D.is_point_in_polygon(mid + out * 2.0, town):
		out = -out
	var from := AkademTerrain.ground(Vector3(mid.x - out.x * 3.0, 0, mid.y - out.y * 3.0), 1.5)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(out.x, 0, out.y) * 200.0, Game.LAYER_WORLD)
	var hit_d := INF
	var exclude: Array[RID] = []
	for i in 30:   # past houses and trunks on the way: only the wall counts
		q.exclude = exclude
		var hit := get_viewport().get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			break
		if hit["collider"] == map.world.boundary_body:
			hit_d = from.distance_to(hit["position"]) - 3.0
			break
		exclude.append(hit["rid"])
	_check(absf(hit_d - AkademWorld.FOREST_BAND) < 6.0, "no wall on the town outline, the outer wall beyond it",
		"wall %.1f m out of the outline" % hit_d)

	# --- 2-3. собрание во дворах Цветного проезда (вторая точка)
	await _step(3)
	_d.skip_intro(1)
	await _step(2)
	var wp: Dictionary = map.waypoints[1]
	var center := MapBuilder.v3(wp["pos"])
	var meeting: Array = _d._meeting.duplicate()
	var n := int(wp.get("meeting", 0))
	var ok_ring := meeting.size() >= n - 2
	var facing := true
	for g in meeting:
		ok_ring = ok_ring and g.standing and g.state == Granny.S.WANDER and g.global_position.distance_to(Vector3(center.x, g.global_position.y, center.z)) < Director.MEETING_RADIUS + 3.0
		var fwd: Vector3 = -g.global_basis.z
		var to: Vector3 = (center - g.global_position) * Vector3(1, 0, 1)
		facing = facing and fwd.dot(to.normalized()) > 0.9
	_check(n > 0 and ok_ring, "the meeting stands at the yards point", "grannies=%d of %d" % [meeting.size(), n])
	_check(facing, "the meeting faces the middle of the circle")
	var positions := meeting.map(func(g): return g.global_position)
	await _step(60)
	var still := true
	for i in meeting.size():
		still = still and is_instance_valid(meeting[i]) and meeting[i].global_position.distance_to(positions[i]) < 0.3
	_check(still and not _d.arena_active, "the meeting waits in place while he is far", "player %.0f m away" % _p.global_position.distance_to(center))
	# попадание в одну бабку поднимает всё собрание и начинает зачистку
	var first: Granny = meeting[0]
	first.take_hit("Arm_L", 5.0, Vector3.FORWARD, first.global_position + Vector3.UP)
	await _step(2)
	var chasing := 0
	for g in meeting:
		if is_instance_valid(g) and g.state != Granny.S.WANDER:
			chasing += 1
	_check(_d.arena_active and chasing == meeting.size(), "a hit wakes the whole meeting and starts the fight",
		"arena=%s chasing=%d/%d" % [_d.arena_active, chasing, meeting.size()])
	_check(_d.arena_target == meeting.size() + int(wp.get("arena_kills", 0)), "more grannies join from doors and benches",
		"target=%d meeting=%d extra=%d" % [_d.arena_target, meeting.size(), int(wp.get("arena_kills", 0))])
	var hud = Game.hud
	_check(hud._obj_text.text == Director.OBJECTIVE_CLEAR and hud._obj_sub.text == "", "objective without a granny counter",
		"text='%s' sub='%s'" % [hud._obj_text.text, hud._obj_sub.text])
	_check(int(map.waypoints[0].get("arena_kills", 0)) == 16, "more grannies at the «Цветной проезд» stop")

	# --- 4. лес за городом
	var p2 := mid + out * (AkademWorld.FOREST_BAND * 0.5)
	_p.global_position = AkademTerrain.ground(Vector3(p2.x, 0, p2.y), 0.2)
	_p.velocity = Vector3.ZERO
	var t_out := _ticks
	var behind := false
	var seen := false
	while not _p.is_dead and _ticks - t_out < 60 * 10:
		await get_tree().physics_frame
		for g in _d.grannies:
			if not seen and is_instance_valid(g) and g.state == Granny.S.AMBUSH:
				seen = true
				var to: Vector3 = (g.global_position - _p.global_position) * Vector3(1, 0, 1)
				behind = to.length() < 2.0 and to.normalized().dot(_p.forward() * Vector3(1, 0, 1)) < -0.7
	var secs := (_ticks - t_out) / 60.0
	_check(not map.in_town(_p.global_position), "the player stands in the forest outside the town")
	_check(_p.is_dead and _death_cause == "forest", "the forest kills him", "dead=%s cause=%s after %.1f s" % [_p.is_dead, _death_cause, secs])
	_check(seen and behind, "the forest granny appears behind his back")
	_check(secs < Director.FOREST_DEATH + 1.0, "she kills him at once")
	_finish()


func _finish() -> void:
	print("PLOT_BORDER %s: %d checks, failed: %s" % ["PASS" if _failed.is_empty() else "FAIL", _checks, ", ".join(_failed)])
	TestExit.quit(get_tree(), 0 if _failed.is_empty() else 1, _p)
