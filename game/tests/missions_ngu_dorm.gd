extends Node
## Миссии 3 (алтарь во дворе нового корпуса НГУ) и 4 (оборона общаги №4) на настоящем main.tscn:
##   godot --headless --max-fps 120 --path game res://tests/missions_ngu_dorm.tscn
## Выход: 0 — всё прошло, 1 — есть проваленные проверки, 2 — лимит кадров.
##
## 1. Наборы сцен стоят на карте: алтарь с билетом в центре двора, у общаги баррикады с коллизией
##    (и в навигации), колючая проволока, миниган, Ильдар с лужей крови; деревья/лавки вокруг убраны.
## 2. Алтарь: бабки на подходе, Антон читает билет, «Засада», бабки со всех сторон; ушёл из круга — бабки
##    бегут к билету, вернулся — снова за ним; после зачистки билет забирается, дальше общага.
## 3. Общага: Ильдар говорит, рейд из сектора спереди, [E] — встать за миниган, поворот медленнее мыши,
##    стрельба убивает бабок, проволока замедляет; после рейда прощание, Ильдар умирает, дальше маршрут.
## 4. Ушёл от алтаря, бабка дошла до билета — «Билет утрачен, всё пропало», это смерть (died "fail").

const TestExit := preload("res://tests/test_exit.gd")
const MAX_TICKS := 60 * 240

var _d: Director
var _p: Player
var _map: AkademMap
var _checks := 0
var _failed := PackedStringArray()
var _ticks := 0
var _death_cause := ""
static var _starts := 0   # a death screen left alone restarts the scene, and this test with it


func _ready() -> void:
	_starts += 1
	if _starts > 1:
		print("MISSIONS FAIL: the scene restarted (the player died or failed in the middle of the test)")
		TestExit.quit(get_tree(), 1, null)
		return
	add_child((load("res://scenes/main.tscn") as PackedScene).instantiate())
	_run.call_deferred()


func _physics_process(_delta: float) -> void:
	_ticks += 1
	if _ticks == MAX_TICKS:
		print("MISSIONS timeout")
		_finish()


func _check(ok: bool, label: String, detail := "") -> void:
	_checks += 1
	if not ok:
		_failed.append(label)
	print("  [", "PASS" if ok else "FAIL", "] ", label, ("  (" + detail + ")") if detail != "" else "")


func _step(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _put(pos: Vector3) -> void:
	_p.global_position = AkademTerrain.ground(pos, 0.1)
	_p.velocity = Vector3.ZERO


## Plays the lines of the stage's dialogue one per frame (as if Enter were pressed on each).
func _skip_dialogue(owner: Node, limit := 60) -> void:
	for i in limit:
		if not is_instance_valid(owner):
			return
		var dl: Dialogue = null
		for c in owner.get_children():
			if c is Dialogue:
				dl = c
		if dl == null:
			return
		dl._t = 0.0
		await get_tree().process_frame


func _alive() -> Array:
	return _d.grannies.filter(func(g): return is_instance_valid(g) and g.is_alive())


func _kill_all() -> void:
	for g in _alive():
		g.take_hit("Head", 100.0, Vector3.FORWARD, g.global_position + Vector3.UP)


## Kills every granny of the running arena as they come, until it ends (or the limit runs out).
func _clear_arena(limit_ticks: int) -> void:
	var t0 := _ticks
	while _d.arena_active and _ticks - t0 < limit_ticks:
		_kill_all()
		await _step(5)
	await _step(2)


func _run() -> void:
	_d = Game.director as Director
	_p = Game.player as Player
	_map = Game.map as AkademMap
	if _d == null or _p == null or _map == null:
		_check(false, "main.tscn built Game.director / player / AkademMap")
		_finish()
		return
	_p.died.connect(func(cause: String): _death_cause = cause)
	_p.invulnerable_until = 1.0e9   # бабки его не убивают, пока идут проверки
	_d._spawn_t = 1.0e9             # без случайных бабок

	# --- 1. наборы сцен на карте
	var ngu: Dictionary = _map.waypoints[2]
	var dorm: Dictionary = _map.waypoints[3]
	_check(ngu.get("mission", "") == "altar" and dorm.get("mission", "") == "dorm", "route points 3 and 4 are story stages",
		"%s / %s" % [ngu.get("mission", ""), dorm.get("mission", "")])
	var altar_kit: Dictionary = _map.mission_props.get("altar", {})
	var dorm_kit: Dictionary = _map.mission_props.get("dorm", {})
	if altar_kit.is_empty() or dorm_kit.is_empty():
		_check(false, "the map built both story sets")
		_finish()
		return
	var center: Vector3 = altar_kit["pos"]
	var ticket: Node3D = altar_kit["ticket"]
	_check(center.distance_to(MapBuilder.v3(ngu["pos"])) < 0.01 and absf(ticket.global_position.y - MissionAltar.TICKET_Y) < 0.05,
		"the altar stands at the point, the ticket on top", "ticket y=%.2f" % ticket.global_position.y)
	_check(_nav_bodies(altar_kit["root"]) >= 1, "the altar is solid and in the navigation")
	var spots_in := 0
	for sp in _map.spots:
		if _map.world.cleared((sp[0] as Vector3).x, (sp[0] as Vector3).z):
			spots_in += 1
	_check(_map.world.cleared(center.x, center.z) and spots_in == 0, "trees, props and spawn spots are cleared round the sets")
	var gun: Minigun = dorm_kit["minigun"]
	var ildar: Node3D = dorm_kit["ildar"]
	var face: Vector3 = dorm_kit["face"]
	_check(gun is Minigun and ildar != null and ildar.find_child("BloodPool", true, false) != null, "minigun, Ildar and his pool of blood")
	_check((-ildar.global_basis.z).dot(face) > 0.99 and (-gun.global_basis.z).dot(face) > 0.99, "Ildar and the minigun face out of the door")
	var forts := 0
	for n in (dorm_kit["root"] as Node).get_children():
		var file := n.scene_file_path.get_file()   # sibling names get numbered, the model file does not
		if file.begins_with("fort_") and not file.begins_with("fort_wire"):
			forts += 1
	_check(forts == MissionDorm.FORTS.size() and _nav_bodies(dorm_kit["root"]) >= forts, "the barricade is solid and in the navigation",
		"forts=%d nav bodies=%d" % [forts, _nav_bodies(dorm_kit["root"])])
	var coils := 0
	for row: Array in MissionDorm.WIRE_ROWS:
		coils += int(row[2])
	_check((dorm_kit["wire"] as Array).size() == coils and coils >= 12, "barbed wire in front and along the barricade",
		"coils=%d" % (dorm_kit["wire"] as Array).size())

	# навигация нужна бабкам и спавну
	var t_nav := _ticks
	while not _map.is_nav_ready and _ticks - t_nav < 60 * 90:
		await _step(10)
	_check(_map.is_nav_ready, "navigation baked", "%.1f s" % ((_ticks - t_nav) / 60.0))
	_check(_barricade_path_ok(dorm_kit), "grannies' paths go round the front barricade, through the gap on the left")
	_check(_side_path_ok(dorm_kit), "from the right side they go round the far end of the wall, not past the corner")

	_d.skip_intro(0)
	_d._advance()
	await _step(55)
	_check(Game.hud._phone.visible and Game.hud._phone_text.text.contains("во дворе"), "yard call after the first arena")
	await _skip_dialogue(_d)

	# --- 2. алтарь
	_d.skip_intro(2)
	await _step(2)
	var ma := _d.mission as MissionAltar
	_check(ma != null and ma.state == MissionAltar.St.APPROACH, "the director hands point 3 to MissionAltar")
	if ma == null:
		_finish()
		return
	_put(center + Vector3(60.0, 0, 0))
	await _step(3)
	var guards := 0
	for g in _alive():
		if g.state == Granny.S.WANDER and g.global_position.distance_to(center) < 55.0:
			guards += 1
	_check(guards >= 3, "a few grannies wait on the approach", "guards=%d" % guards)
	_put(center + Vector3(4.0, 0, 0.5))
	await _step(3)
	_check(ma.state == MissionAltar.St.READING and Game.hud.subtitle_text().contains("билет"), "at the altar Anton reads the ticket",
		"sub='%s'" % Game.hud.subtitle_text())
	var before := _d.grannies.duplicate()
	var look := _p.forward()
	await _skip_dialogue(ma)
	await _step(2)
	_check(ma.state == MissionAltar.St.AMBUSH and _d.arena_active and _d.arena_target == int(ngu["arena_kills"]) and _d.arena_cap == MissionAltar.AMBUSH_CAP,
		"then the ambush", "arena=%s target=%d cap=%d" % [_d.arena_active, _d.arena_target, _d.arena_cap])
	_check(Game.hud._msg.text == "ЗАСАДА, ЗАЩИТИТЕ АВТОМАТ!" and Game.hud._obj_text.text == "Защити автомат по ОРГ",
		"«Засада, защитите автомат»", "msg='%s' obj='%s'" % [Game.hud._msg.text, Game.hud._obj_text.text])
	var alive_max := 0
	for i in 12:
		await _step(30)
		alive_max = maxi(alive_max, _d.alive_count())
	var n_amb := 0
	var amb_widest := 0.0
	for g in _d.grannies:
		if is_instance_valid(g) and g.arena and g.home != Vector3.INF and not before.has(g):
			var to: Vector3 = g.home - center   # where she appeared
			to.y = 0.0
			n_amb += 1
			amb_widest = maxf(amb_widest, rad_to_deg(look.angle_to(to)))
	_check(n_amb >= 2 and amb_widest < 100.0, "the ambush comes into view, not at his back",
		"%d grannies, widest %.0f° from his look" % [n_amb, amb_widest])
	_check(alive_max <= MissionAltar.AMBUSH_CAP + 6, "not too many at once", "alive at most %d" % alive_max)
	_put(center + Vector3(MissionAltar.ZONE_R + 5.0, 0, 0))
	await _step(2)
	var all_go := _alive().size() > 0
	for g in _alive():
		all_go = all_go and g.goal_override == center
	_check(ma.away and all_go and not _p.is_dead, "out of the ring: every granny runs for the ticket")
	_put(center + Vector3(3.0, 0, 0))
	await _step(2)
	var all_back := true
	for g in _alive():
		all_back = all_back and g.goal_override == Vector3.INF
	_check(not ma.away and all_back, "back in the ring: they come for him again")
	await _clear_arena(60 * 60)
	_check(not _d.arena_active and is_instance_valid(ma) and ma.state == MissionAltar.St.TAKE and not _p.is_dead,
		"the ambush is dead, the ticket is safe", "arena=%s" % _d.arena_active)
	_put(center + Vector3(1.6, 0, 0))
	await _step(3)
	_check(is_instance_valid(ma) and ma.state == MissionAltar.St.DONE, "he takes the ticket")
	await _skip_dialogue(ma)
	await _step(3)
	await _step(55)
	_check(Game.hud._phone.visible and Game.hud._phone_text.text.contains("общаге"), "dorm call after collecting the ticket")
	await _skip_dialogue(_d)
	var md := _d.mission as MissionDorm
	_check(_d.wp_index == 3 and md != null, "on to dormitory No.4", "wp=%d" % _d.wp_index)
	if md == null:
		_finish()
		return

	# --- 3. общага
	_put(md.ildar_pos + face * 5.0 - face.cross(Vector3.UP) * 1.0)
	await _step(3)
	_check(md.state == MissionDorm.St.TALK and Game.hud.subtitle_text() != "", "Ildar talks when Anton comes")
	await _skip_dialogue(md)
	await _step(2)
	_check(md.state == MissionDorm.St.RAID and _d.arena_active and _d.arena_target == int(dorm["arena_kills"]) and Game.hud._obj_text.text == "Встань за миниган",
		"then the raid", "target=%d obj='%s'" % [_d.arena_target, Game.hud._obj_text.text])
	# first the bus: it drives up, stops off to the side and the first grannies run out of it
	var bus := md.bus
	_check(bus != null and bus.visible and md.bus_state == MissionDorm.Bus.DRIVE and _alive().is_empty(),
		"a bus drives up the street, the crowd waits", "bus=%s state=%d alive=%d" % [bus, md.bus_state, _alive().size()])
	if bus == null:
		_finish()
		return
	var bus_t := 0
	while md.bus_state != MissionDorm.Bus.EMPTY and bus_t < 60 * 15:
		await _step(5)
		bus_t += 5
	var to_bus: Vector3 = (bus.global_position - gun.global_position) * Vector3(1, 0, 1)
	var bus_ang := rad_to_deg(face.signed_angle_to(to_bus, Vector3.UP))
	# the minigun sees both doors: nothing solid between it and a granny jumping out
	var bus_space := _map.get_world_3d().direct_space_state
	var skip: Array[RID] = []
	for c: CollisionObject3D in md._bus_bodies:
		skip.append(c.get_rid())
	var doors_seen := 0
	for dp: Vector3 in MissionDorm.BUS_DOORS:
		var q := PhysicsRayQueryParameters3D.create(gun.global_position + Vector3.UP * 1.3, bus.global_transform * dp + Vector3.UP * 1.0, Game.LAYER_WORLD, skip)
		if bus_space.intersect_ray(q).is_empty():
			doors_seen += 1
	_check(bus.global_position.distance_to(md._bus_stop) < 0.3 and to_bus.length() > 35.0 and to_bus.length() < 65.0
		and bus_ang > MissionDorm.SPAWN_ANG.x and bus_ang < MissionDorm.SPAWN_ANG.y and doors_seen == MissionDorm.BUS_DOORS.size(),
		"the bus stops in front, in sight of the minigun", "%.0f m, %.0f°, doors seen %d" % [to_bus.length(), bus_ang, doors_seen])
	var from_bus := 0
	for g: Granny in md.bus_grannies:
		if is_instance_valid(g) and g.home.distance_to(bus.global_position) < 4.5:
			from_bus += 1
	_check(from_bus == MissionDorm.BUS_GRANNIES and _alive().size() <= MissionDorm.BUS_GRANNIES,
		"the first grannies run out of the bus, nobody else yet", "from the bus %d, alive %d" % [from_bus, _alive().size()])
	var skid := rad_to_deg(absf(wrapf(bus.global_rotation.y - md._bus_yaw0, -PI, PI)))
	_check(absf(skid - MissionDorm.BUS_SKID) < 4.0, "it skids to a halt, turned to the minigun", "%.1f°" % skid)
	var solid := false
	for c: CollisionObject3D in md._bus_bodies:
		solid = solid or (c.collision_layer & Game.LAYER_WORLD) != 0
	_check(solid, "the stopped bus is solid")
	_kill_all()
	await _step(int(60 * (MissionDorm.BUS_LULL + 1.5)))
	var sector := _alive().size() > 0
	var worst := 0.0
	for g in _alive():
		var to: Vector3 = (g.global_position - gun.global_position) * Vector3(1, 0, 1)
		var ang := rad_to_deg(face.signed_angle_to(to, Vector3.UP))
		worst = maxf(worst, absf(ang - (MissionDorm.SPAWN_ANG.x + MissionDorm.SPAWN_ANG.y) * 0.5))
		sector = sector and to.length() > 35.0 and ang > MissionDorm.SPAWN_ANG.x - 15.0 and ang < MissionDorm.SPAWN_ANG.y + 15.0 \
			and not md.behind_bus(g.home)
	_check(sector, "the raid runs in from the front (and a little from the right)", "alive=%d worst=%.0f°" % [_alive().size(), worst])
	# a granny in the wire is slowed down
	var wg: Granny = _alive()[0] if _alive().size() > 0 else null
	if wg:
		var coil: Array = md.wire[3]
		wg.global_position = coil[0] + Vector3(0, 0.1, 0)
		await _step(2)
		_check(is_equal_approx(wg.slow, MissionDorm.WIRE_SLOW) and not md.in_wire(gun.global_position), "barbed wire slows grannies down")
	# [E] at the minigun
	_put(gun.seat_position())
	await _step(1)
	_d.on_interact()
	await _step(2)
	_check(gun.user == _p and _p.mount == gun and not _p.weapons.visible and Game.hud._obj_text.text == "Отбей рейд бабок",
		"[E] takes the minigun", "user=%s" % gun.user)
	_check(_p.global_position.distance_to(gun.seat_position()) < 0.05, "he stands behind it")
	Input.action_press("piss")
	await _step(30)
	_check(not _p.piss.visible and not _p.weapons.visible, "F does nothing at the minigun, the guns stay away")
	Input.action_release("piss")
	gun.aim_input(Vector2(-5000.0, 0.0))   # a mouse flick far to the left
	var y0 := gun.yaw
	await _step(12)
	var turned := rad_to_deg(gun.yaw - y0)
	var expect := rad_to_deg(Minigun.TURN_RATE) * 12.0 / 60.0
	_check(turned > expect * 0.8 and turned < expect * 1.15, "the gun turns slower than the mouse", "%.1f° in 0.2 s (rate %.0f°/s)" % [turned, rad_to_deg(Minigun.TURN_RATE)])
	_check(absf(wrapf(_p._yaw - gun.view_yaw(), -PI, PI)) < 0.02, "the view goes with the gun")
	# shooting: one granny in front, nobody else comes meanwhile
	_kill_all()
	_d.arena_cap = 1
	var tp := _d._snap_nav(gun.global_position + face * 22.0)
	var target := _d.spawn_granny(tp if tp != Vector3.INF else gun.global_position + face * 22.0)
	target.arena = true
	var shots0 := gun.shots
	Input.action_press("fire")
	for i in 150:
		if not target.is_alive():
			break
		gun.aim_at(target.global_position + Vector3.UP * 1.0)
		await _step(1)
	Input.action_release("fire")
	_check(not target.is_alive() and gun.shots > shots0, "the minigun mows the granny down", "shots=%d alive=%s" % [gun.shots - shots0, target.is_alive()])
	# a crawler (both legs shot off) close in front of the minigun: Ildar finishes her with his pistol;
	# one far out is the minigun's
	_kill_all()
	var cp := _d._snap_nav(gun.global_position + face * 6.0)
	var crawler := _d.spawn_granny(cp if cp != Vector3.INF else gun.global_position + face * 6.0)
	var fp := _d._snap_nav(gun.global_position + face * 30.0)
	var far := _d.spawn_granny(fp if fp != Vector3.INF else gun.global_position + face * 30.0)
	for g: Granny in [crawler, far]:
		g.arena = true
		g.take_hit("Leg_L", 100.0, -face, g.global_position)
		g.take_hit("Leg_R", 100.0, -face, g.global_position)
	var pistol_t := 0
	while crawler.is_alive() and pistol_t < 120:
		await _step(1)
		pistol_t += 1
	_check(crawler.legs_left() == 0 and not crawler.is_alive() and far.is_alive(), "Ildar shoots a crawler that got close",
		"%.1f s, far alive=%s" % [pistol_t / 60.0, far.is_alive()])
	# A survivor below the world and one trapped behind the bus must re-enter the firing lane.
	_kill_all()
	var fallen := _d.spawn_granny(AkademTerrain.ground(gun.global_position, -5.0))
	var trapped := _d.spawn_granny(bus.global_position + (bus.global_position - gun.global_position).normalized() * 5.0)
	for survivor in [fallen, trapped]:
		survivor.arena = true
		survivor.set_physics_process(false)
	var kills_before_recovery := Game.kills
	await _step(60 * 10)
	for survivor in [fallen, trapped]:
		_check(survivor.is_alive() and absf(survivor.global_position.y - AkademTerrain.at(survivor.global_position)) < 0.5 and md._in_fire_lane(md._aim_point(survivor)),
			"stranded survivor returns to the firing lane")
	_check(Game.kills == kills_before_recovery and _d.arena_active, "recovering survivors does not grant kills or end the raid")
	_kill_all()
	var low := Vector3.INF
	var space := _map.get_world_3d().direct_space_state
	for x in range(-700, 701, 16):
		if low != Vector3.INF:
			break
		for z in range(-700, 701, 16):
			var point := AkademTerrain.ground(Vector3(x + 3.0, 0, z + 3.0))
			if point.y >= -2.2 or not _map.in_town(point) or _map.in_building(point, 1.0):
				continue
			var ray := space.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.2, point + Vector3.DOWN * 0.2, Game.LAYER_WORLD))
			if not ray.is_empty() and ray.collider == _map.world._body and absf(ray.position.y - point.y) < 0.05:
				low = ray.position
				break
	_check(low != Vector3.INF, "found real ground below y=-2 for the survivor regression")
	if low != Vector3.INF:
		var standing := _d.spawn_granny(low + Vector3.UP * 0.05, 1, Granny.S.AMBUSH)
		await _step(15)
		_check(standing.is_on_floor() and standing.global_position.y < -2.0
			and absf(standing.global_position.y - AkademTerrain.at(standing.global_position)) < 0.1,
			"survivor is actually standing on the low ground", str(standing.global_position))
		standing.set_physics_process(false)
		var others := []
		for g: Granny in _d._living:
			if g != standing and g.arena:
				others.append(g)
				g.arena = false
		standing.arena = true
		var stood_at := standing.global_position
		md._best_distance[standing.spawn_order] = Vector2(stood_at.x - md._spawn_from.x, stood_at.z - md._spawn_from.z).length()
		md._last_progress[standing.spawn_order] = _d.elapsed
		for i in 6:
			md._return_strays()
		_check(standing.is_alive() and standing.global_position.distance_to(stood_at) < 0.01,
			"survivor standing on ground below y=-2 is not teleported", "before=%s after=%s" % [stood_at, standing.global_position])
		for g: Granny in others:
			g.arena = true
		standing.take_hit("Head", 100.0, Vector3.FORWARD, standing.global_position + Vector3.UP)
	_d.arena_cap = MissionDorm.RAID_CAP
	_d.arena_budget = mini(_d.arena_budget, 10)
	await _clear_arena(60 * 60)
	_check(md.state == MissionDorm.St.FAREWELL_WALK and gun.user == null and _p.mount == null and _p.weapons.visible,
		"after the raid he leaves the minigun", "state=%d" % md.state)
	var head := Models.find_prefix(ildar, "Head")
	var head0 := head.global_basis.y if head else Vector3.UP
	_put(md.ildar_pos + face * 2.0)
	await _step(3)
	_check(md.state == MissionDorm.St.FAREWELL, "the farewell with Ildar")
	await _skip_dialogue(md)
	await _step(60 * 3)
	_check(head != null and head.global_basis.y.dot(head0) < 0.9, "Ildar dies", "head tilt %.0f°" % (rad_to_deg(acos(clampf(head.global_basis.y.dot(head0), -1, 1))) if head else 0.0))
	await _skip_dialogue(md)
	await _step(3)
	_check(_d.wp_index == 4 and _d.mission is MissionBar, "the route goes on to Co.Mein", "wp=%d" % _d.wp_index)

	var bar := _d.mission as MissionBar
	_put(bar._kit.door_out)
	await _step(3)
	_check(Game.hud.subtitle_text().contains("Камин"), "Anton notices the bar")
	await _skip_dialogue(bar)
	bar.interact()
	_p.global_position = bar._kit.drink_at
	_p.velocity = Vector3.ZERO
	bar.interact()
	await _step(55)
	_check(Game.hud.subtitle_text().contains("грех") and bar._gulps == 0, "glass raised before the first gulp")
	await _skip_dialogue(bar)
	await _step(80)
	_check(bar._gulps == 3 and bar._glass.basis.y.y < -0.2, "base of the glass rises above the rim at the last gulp")
	await _step(55)
	_check(bar.state == MissionBar.St.TIPSY and Game.hud.subtitle_text().contains("штормит"), "dizzy after the last gulp")
	await _skip_dialogue(bar)
	_p.sober_up(0.1)

	# --- 4. билет утрачен
	ticket.show()
	_d.skip_intro(2)
	await _step(2)
	ma = _d.mission as MissionAltar
	_put(center + Vector3(4.0, 0, 0))
	await _step(3)
	await _skip_dialogue(ma)
	await _step(60)
	_put(center + Vector3(MissionAltar.ZONE_R + 8.0, 0, 0))
	await _step(2)
	var thief: Granny = null
	for g in _alive():
		thief = g
	if thief == null:
		thief = _d.spawn_granny(_d._snap_nav(center + Vector3(-20, 0, 0)))
		thief.arena = true
		await _step(2)
	thief.global_position = center + Vector3(0.95, 0.1, 0.0)
	for i in 90:   # MissionAltar.AWAY_GRACE after he left the ring
		if _p.is_dead:
			break
		await _step(1)
	_check(Game.deaths == 1, "one death counted for the failed mission")
	_check(_p.is_dead and _death_cause == "fail" and ticket.get_parent() == thief, "a granny takes the ticket while he is away: game over",
		"dead=%s cause=%s" % [_p.is_dead, _death_cause])
	await _step(60 * 3)
	_check(Game.hud._big.text == "Билет утрачен, всё пропало", "«Билет утрачен, всё пропало»", "'%s'" % Game.hud._big.text)
	_finish()


func _nav_bodies(root: Node) -> int:
	var n := 0
	for c in root.find_children("*", "CollisionObject3D", true, false):
		if (c as CollisionObject3D).collision_layer & Game.LAYER_NAV:
			n += 1
	return n


## A path from out in front on the right to the minigun crosses the line of the front barricade only in the
## open gap on its left.
func _barricade_path_ok(kit: Dictionary) -> bool:
	var root: Node3D = kit["root"]
	var from := root.global_transform * Vector3(6.0, 0, -20.0)   # 20 m out, 6 m to the right
	var to := root.global_transform * Vector3(1.0, 0, -4.5)
	var path := NavigationServer3D.map_get_path(_map.get_world_3d().navigation_map, from, to, true)
	if path.size() < 2:
		return false
	var inv := root.global_transform.affine_inverse()
	for i in path.size() - 1:
		var a := inv * path[i]
		var b := inv * path[i + 1]
		# barricade line: u = 10 (local z = -10), v from 2.2 to 9.6 (local x)
		if (a.z + 10.0) * (b.z + 10.0) < 0.0:
			var t := (a.z + 10.0) / (a.z - b.z)
			var x := lerpf(a.x, b.x, t)
			if x > 2.2 and x < 9.6:
				print("    path crosses the barricade at v=%.1f" % x)
				return false
	return true


## From the right side, behind the line of the barricade, the way to the minigun goes round the far end of
## the right wall (u > 16.5), never between the dormitory's corner and the wall.
func _side_path_ok(kit: Dictionary) -> bool:
	var root: Node3D = kit["root"]
	var from := root.global_transform * Vector3(18.0, 0, -2.0)   # 2 m out, 18 m to the right
	var to := root.global_transform * Vector3(1.0, 0, -4.5)
	var path := NavigationServer3D.map_get_path(_map.get_world_3d().navigation_map, from, to, true)
	if path.size() < 2:
		return false
	var inv := root.global_transform.affine_inverse()
	for i in path.size() - 1:
		var a := inv * path[i]
		var b := inv * path[i + 1]
		if (a.x - 9.7) * (b.x - 9.7) < 0.0:   # crosses the line of the right wall (v = 9.7)
			var t := (a.x - 9.7) / (a.x - b.x)
			var u := -lerpf(a.z, b.z, t)
			if u < 16.5:
				print("    side path crosses the right wall at u=%.1f; path (u, v): %s" % [u, Array(path).map(func(q): var l: Vector3 = inv * q; return "(%.1f, %.1f)" % [-l.z, l.x])])
				return false
	return true


func _finish() -> void:
	print("MISSIONS %s: %d checks, failed: %s" % ["PASS" if _failed.is_empty() else "FAIL", _checks, ", ".join(_failed)])
	TestExit.quit(get_tree(), 0 if _failed.is_empty() else 1, _p)
