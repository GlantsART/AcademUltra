class_name MissionAltar
extends Node3D
## Stage 3, the new NSU building. In the middle of its inner courtyard stands an altar with an exam ticket on
## it: «Автомат по ОРГ». A few grannies wait on the approach. At the altar Anton reads the ticket and swears
## to keep it, then the ambush runs in through the four passages. He has to stay by the altar (the ring): while he is out
## of it, every granny runs for the ticket, and the one that gets there takes it — "Билет утрачен, всё
## пропало", which counts as a death (the game starts again). When the ambush is dead he takes the ticket.
## The director hands the route point to this node (route "mission": "altar") and calls tick() every frame.
## The set itself (altar, ticket, light) is built with the map, before the navigation bake: build_set().

const TICKET_Y := 1.14          # top of the altar cloth (blender/scripts/build_missions.py, ALTAR_TOP)
const ZONE_R := 10.0            # he must stay this close to the altar while the ambush lasts
const GRAB_R := 1.7             # a granny this close to the altar takes the ticket (only while he is away)
const AWAY_GRACE := 0.6         # ... and only once he has been out of the ring this long (a slip over the line is free)
const READ_R := 6.0             # he reads the ticket from this close
const TAKE_R := 2.3             # and takes it from this close once the yard is clear
const GUARDS_R := 130.0         # the grannies on the approach appear when he is this close
const GUARDS := 6
const NEAR_R := 70.0            # closer than this no stray grannies spawn (the yard is the ambush's)
# the ambush (how many: the route point's arena_kills)
const AMBUSH_CAP := 5           # alive at once
const AMBUSH_PACK := Vector2i(1, 2)
const AMBUSH_WAVE := Vector2(3.2, 4.8)   # seconds between packs
const AMBUSH_FIRST := 2         # the pack that comes when the ambush starts
const AMBUSH_ON_WAY := 3        # and this many more while they are still outside: the run from there is long
const OUTSIDE_R := 45.0         # farther from the altar than this is not in the yard yet
const FRONT_COS := -0.1         # a pack comes through a passage no farther than ~95° from where he looks
## The ways into the courtyard: where each opens into it, and the corners outside, out of sight from the ring.
const PASSAGES := [
	[Vector2(-463.8, -231.7), [Vector2(-484, -235), Vector2(-480, -219)]],   # the arch of the west wing
	[Vector2(-438.5, -279.5), [Vector2(-451, -298), Vector2(-437, -301)]],   # the arch of the north wing
	[Vector2(-371, -245), [Vector2(-347, -266), Vector2(-344, -212)]],       # under the gallery, north of the tower
	[Vector2(-391, -190), [Vector2(-355, -192), Vector2(-404, -163)]],       # under the gallery, south of it
]
const SCATTER := 1.2            # m round a corner
const CLEAR_R := 20.0           # no granny appears this close to him

enum St { APPROACH, READING, AMBUSH, TAKE, DONE }

var director: Director
var state := St.APPROACH
var center := Vector3.ZERO
var total := 34
var ticket: Node3D
var away := false               # he is out of the ring during the ambush
var _away_t := 0.0
var _kit: Dictionary
var _guards_done := false
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var passage := -1               # the one the last pack came through
var _pack_base := INF           # the director's angle of the pack being placed: a new value is a new pack
var _pack_from: Array = []      # corners to start from, the best first


## Altar facing "face" (towards the courtyard's open side) with the ticket on the cloth, and a warm light.
static func build_set(parent: Node3D, wp: Dictionary) -> Dictionary:
	var c := MapBuilder.v3(wp["pos"])
	var f := MapBuilder.v3(wp.get("face", [1, 0])).normalized()
	var root := Node3D.new()
	root.name = "AltarSet"
	parent.add_child(root)
	root.transform = Transform3D(Basis(Vector3.UP, atan2(-f.x, -f.z)), c)   # model front (-Z) looks along f
	var altar := Models.instance("altar")
	root.add_child(altar)
	Models.ensure_box_collision(altar)
	var t := Models.instance("exam_ticket")
	root.add_child(t)
	t.position = Vector3(0.0, TICKET_Y, 0.0)
	t.rotation.y = 0.08
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.82, 0.5)
	light.light_energy = 1.6
	light.omni_range = 7.0
	light.position = Vector3(0.0, 2.6, -0.8)
	root.add_child(light)
	return {"root": root, "altar": altar, "ticket": t, "pos": c, "ring": _build_ring(root, c)}


## The ring he has to stay in. Its first draw data takes up to 30 ms: made here it is behind the loading screen.
static func _build_ring(parent: Node3D, at: Vector3) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = ZONE_R - 0.12
	tm.outer_radius = ZONE_R + 0.12
	tm.rings = 64
	tm.ring_segments = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.8, 0.15, 0.7)
	tm.material = mat
	ring.mesh = tm
	ring.scale = Vector3(1.0, 0.15, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visible = false
	parent.add_child(ring)
	ring.global_position = at + Vector3(0, 0.04, 0)
	return ring


func setup(d: Director, wp: Dictionary, kit: Dictionary) -> void:
	director = d
	_kit = kit
	center = kit["pos"]
	ticket = kit["ticket"]
	total = int(wp.get("arena_kills", total))


func _ready() -> void:
	name = "MissionAltar"
	_ring = _kit["ring"]
	_ring_mat = _ring.mesh.surface_get_material(0)


## Stray grannies spawn as usual until he is close to the courtyard.
func wants_ambient() -> bool:
	return state == St.APPROACH and _dist() > NEAR_R


func tick(delta: float) -> void:
	var d := _dist()
	match state:
		St.APPROACH:
			Game.hud.set_objective_sub("%d м" % int(d))
			if not _guards_done and d < GUARDS_R:
				_spawn_guards()
			if d < READ_R:
				_start_reading()
		St.AMBUSH:
			_watch_ticket(d, delta)
		St.TAKE:
			if d < TAKE_R:
				_take_ticket()


func interact() -> bool:
	return false


func _dist() -> float:
	var p := director.player.global_position
	return Vector2(p.x - center.x, p.z - center.z).length()


## A few grannies loiter on his way into the courtyard, in two or three groups.
func _spawn_guards() -> void:
	_guards_done = true
	var to_p := director.player.global_position - center
	var base := atan2(to_p.z, to_p.x)
	var made := 0
	var guards := Game.crowd(GUARDS)
	for attempt in guards * 4:
		if made >= guards:
			break
		var a := base + randf_range(-0.7, 0.7)
		var p := center + Vector3(cos(a), 0, sin(a)) * randf_range(20.0, 48.0)
		if p.distance_to(director.player.global_position) < 30.0:
			continue
		var s := director._snap_nav(p)
		if s == Vector3.INF:
			continue
		var g := director.spawn_granny(s, 0, Granny.S.WANDER)
		g.aggro_radius = 20.0
		g.leash = 90.0
		made += 1


func _start_reading() -> void:
	director.reach_mission()
	state = St.READING
	director._marker.visible = false
	Game.hud.set_objective("Что это на алтаре?")
	Game.hud.set_objective_sub("")
	Dialogue.play(self, ["anton_ngu_1", "anton_ngu_2", "anton_ngu_3"], _start_ambush)


func _start_ambush() -> void:
	state = St.AMBUSH
	director.start_arena(center, total, {"cap": AMBUSH_CAP, "pack": AMBUSH_PACK, "wave": AMBUSH_WAVE,
		"first": AMBUSH_FIRST, "hurry": 0, "spawner": _spawn_one})
	Game.hud.flash_message("ЗАСАДА, ЗАЩИТИТЕ АВТОМАТ!", 3.5)
	Game.hud.set_objective("Защити автомат по ОРГ")
	Game.hud.set_objective_sub("Не отходи от алтаря")
	_ring.visible = true
	away = false
	_watch_ticket(_dist(), 0.0)


## One granny of the ambush. The whole pack comes through one passage, picked in front of him (not at his back) and
## not the last one again: it starts round the corner behind it and runs in.
func _spawn_one(base: float) -> bool:
	if base != _pack_base:
		_pack_base = base
		_pick_passage()
	for from: Vector2 in _pack_from:
		for attempt in 4:
			var p := Vector3(from.x, 0.0, from.y) + Vector3(randf_range(-SCATTER, SCATTER), 0.0, randf_range(-SCATTER, SCATTER))
			if p.distance_to(director.player.global_position) < CLEAR_R or director._visible_from_player(p):
				continue   # he has walked out there himself: round another corner
			var s := director._snap_nav(p)
			if s == Vector3.INF or not director.nearby_grannies(s, 0.9).is_empty():
				continue
			var g := director.spawn_granny(s, director.pick_variant())
			g.arena = true
			return true
	return false


## Fills _pack_from: the corners of the chosen passage, then those of the others in case he stands there.
func _pick_passage() -> void:
	var look := director.player.forward() * Vector3(1, 0, 1)
	var order := range(PASSAGES.size())
	var score := {}
	for i: int in order:
		var ahead := look.normalized().dot(mouth_dir(i))
		score[i] = ahead + randf() * 0.6 - (0.9 if i == passage else 0.0) - (10.0 if ahead < FRONT_COS else 0.0)
	order.sort_custom(func(a: int, b: int) -> bool: return score[a] > score[b])
	passage = order[0]
	_pack_from.clear()
	for i: int in order:
		var corners: Array = PASSAGES[i][1].duplicate()
		corners.shuffle()
		_pack_from.append_array(corners)


## From the altar to where passage i opens into the courtyard.
func mouth_dir(i: int) -> Vector3:
	var at: Vector2 = PASSAGES[i][0]
	return (Vector3(at.x, 0.0, at.y) - center * Vector3(1, 0, 1)).normalized()

## While he is out of the ring every granny runs for the ticket; the first one there takes it.
func _watch_ticket(d: float, delta: float) -> void:
	var out := d > ZONE_R and Game.intervention != "rescue"   # carried off by the rescue is not leaving
	_away_t = _away_t + delta if out else 0.0
	if out != away:
		away = out
		_ring_mat.albedo_color = Color(1.0, 0.15, 0.1, 0.85) if out else Color(1.0, 0.8, 0.15, 0.7)
		Game.hud.set_objective_sub("Вернись к алтарю!" if out else "Не отходи от алтаря")
		if out:
			Game.hud.flash_message("БАБКИ БЕГУТ К БИЛЕТУ!", 2.0)
			Audio.play("heartbeat", -2.0, 0.0)
	var on_way := 0
	for g in director.grannies:
		if not is_instance_valid(g) or not g.is_alive():
			continue
		on_way += int(Director._flat_dist(g.global_position, center) > OUTSIDE_R)
		g.goal_override = center if out else Vector3.INF
		# developer immortality: the ticket stays in his hands, the grannies only run at it
		if out and not g.blinded and _away_t >= AWAY_GRACE and not Game.cheat(&"god") \
				and Vector2(g.global_position.x - center.x, g.global_position.z - center.z).length() < GRAB_R:
			_lose(g)
			return
	director.arena_cap = AMBUSH_CAP + mini(on_way, AMBUSH_ON_WAY)


## She grabs the ticket and runs off with it; for him it is the end.
func _lose(thief: Granny) -> void:
	state = St.DONE
	_ring.visible = false
	var hold := Vector3(0.0, 1.05, -0.4)
	ticket.reparent(thief, true)
	var tw := ticket.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(ticket, "position", hold, 0.35)
	var off := thief.global_position - center
	off.y = 0.0
	off = off.normalized() if off.length() > 0.1 else Vector3.RIGHT
	thief.goal_override = center + off * 90.0
	thief.speed = 7.0
	Audio.play_at(Audio.pick("granny_cackle", 2), thief.global_position, 4.0, 0.0)
	director.player.fail("Билет утрачен, всё пропало", thief.global_position + Vector3.UP)


## The director's arena is over: every granny of the ambush is dead.
func arena_cleared() -> void:
	state = St.TAKE
	_ring.visible = false
	for g in director.grannies:
		if is_instance_valid(g):
			g.goal_override = Vector3.INF
	Achievements.unlock(&"ticket")
	Game.hud.flash_message("АВТОМАТ СПАСЁН!", 3.0)
	Game.hud.set_objective("Забери билет с алтаря")
	Game.hud.set_objective_sub("")


func _take_ticket() -> void:
	state = St.DONE
	Audio.play("hint", -2.0, 0.0)
	var cam := director.player.camera
	var tw := ticket.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(ticket, "global_position", cam.global_position - cam.global_basis.z * 0.4 - cam.global_basis.y * 0.25, 0.45)
	tw.tween_callback(ticket.hide)
	Game.hud.set_objective("Автомат по ОРГ у тебя")
	Dialogue.play(self, ["anton_ngu_4"], director.finish_mission)
