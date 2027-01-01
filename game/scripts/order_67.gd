class_name Order67
extends Node3D
## SUNC locks him in. He walks into the hall, the glass doors slam shut behind him, the agent calls: "Выполнить
## приказ 67". From then on the guns are away: all he has is the blue light sword lying on the reception desk
## (LightSaber). One ordinary granny stands in every numbered classroom from the second floor up, with fifteen dwarfs
## round her that run away from him (DwarfGranny). On the third and the fourth floor the classrooms are shut and they
## all walk about in the corridors. When the last ordinary one is dead the doors open, and outside he
## gets his guns back and the school is locked for good. The dwarfs are only counted: nobody has to hunt hundreds of them down.
## Not a route point: it starts on the route whenever he comes in between the fights, once a game. The director calls
## tick() first and does nothing else on the route while it returns true (no street grannies, no arrow, no stage).

const Kit := preload("res://scripts/akadem/sunc_kit.gd")
const Structure := preload("res://scripts/akadem/sunc_structure.gd")
const Classes := preload("res://scripts/akadem/sunc_classes.gd")
const LINE := "Выполнить приказ 67."
const VOICE := "voice/agent_order67"
const HALL_X := 7.3            # past the glass air lock: the doors can close without touching him
const LOCK_TIME := 1.3         # the slam, then the phone
const RING_TIME := 3.2         # answers by himself after that
const DESK := Vector3(6.05, Kit.GROUND + 1.185, 5.05)   # the sword on the reception desk (the school's frame)
const TAKE_R := 2.6
const WAKE_R := 10.0           # she notices him this close, if she sees him
const NOTICE := 0.4            # s before she charges: he has only just come in...
const LEAP_WAIT := 1.0         # ...and no leap in the first second after that
const LEVELS := 5
const STAIRS := LEVELS         # the last list of dwarfs: those between two floors
const PARK := Vector3(13.8, 0.084, 13.0)   # the scooter he came in on waits here, on the square beside the entrance
const CLEAR_R := 1.3           # this far from the glass doors they can shut behind him without touching him
const EMPTY := ["2.2", "2.3"]   # nobody in these: the first pair of the straight corridor, right of the stairs
const DWARFS := 15            # to one ordinary granny...
const DWARFS_HALLS := 0.7     # ...but so much of that on the floors where they all walk in the corridors
const DWARFS_ACTIVE := 50     # the nearest ones move, the others stand still: each costs physics
const DWARF_R := 16.0         # no further than this
const TRIES := 400            # random places tried in a room: then it has as many as fit
const DWARFS_A_FRAME := 4     # built at once on his own floor (0.25 ms each), one a frame on the next

enum St { WAIT, LOCK, RING, CALL, TAKE, HUNT, CLEARED, DONE }

var director: Director
var state := St.WAIT
var total := 0
var squad: Array[Granny] = []  # those of the order, alive
var dwarfs: Array = [[], [], [], [], [], []]   # alive, by the floor they are on, then STAIRS
var dwarfs_total := 0
var dwarfs_killed := 0
var _nests: Array = [[], [], [], [], []]   # by floor: rooms whose dwarfs are not all there yet
var _here := 0                 # his floor
var _shown: Array[int] = [0]   # the floors whose dwarfs are drawn and moved
var _moved := []               # [dwarf, her new list], within _herd
var awake := 0                 # those after him or running from him: the mutter of the crowd
var saber: LightSaber
var _sunc: Node3D
var _entry: Area3D
var _prop: Node3D              # the sword on the desk
var _lamp: Node3D              # red light over the locked doors
var _queue: Array[Dictionary] = []   # rooms still without their granny
var _t := 0.0
var _line_len := 3.7
var _watch_t := 0.0
var _goal := Vector3.ZERO       # where the arrow points in the hunt
var _ui := {}                  # the route's objective and marker, put back afterwards


func setup(d: Director, sunc: Node3D) -> void:
	director = d
	_sunc = sunc
	_entry = sunc.get_node("Entrance")


func _ready() -> void:
	name = "Order67"
	_prop = LightSaber.build(false)
	_prop.transform = _sunc.global_transform * Transform3D(Basis(Vector3.BACK, PI / 2), DESK + Vector3(0.45, 0, 0))
	_prop.rotate_object_local(Vector3.RIGHT, 0.12)
	add_child(_prop)
	var glow := LightSaber.lamp(1.3, 3.2)
	glow.position = Vector3(0, 0.6, 0.35)
	glow.distance_fade_enabled = true
	glow.distance_fade_begin = 30.0
	_prop.add_child(glow)
	_lamp = Node3D.new()
	_lamp.transform = _sunc.global_transform * Transform3D(Basis.IDENTITY, Vector3(7.80, Kit.GROUND + Kit.DOOR_H + 0.44, Kit.DOOR_Z))
	_lamp.visible = false
	add_child(_lamp)
	var bar := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 0.07, Kit.DOOR_W)
	box.material = Models.mat(Color(1.0, 0.07, 0.04), 0.6, 4.0)
	bar.mesh = box
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lamp.add_child(bar)
	var red := OmniLight3D.new()
	red.light_color = Color(1.0, 0.12, 0.08)
	red.light_energy = 2.2
	red.omni_range = 6.0
	red.position = Vector3(-0.7, -0.5, 0)
	_lamp.add_child(red)


func is_done() -> bool:
	return state == St.DONE


func is_running() -> bool:
	return state != St.WAIT and state != St.DONE


## Done before (a saved game): the school is locked, the desk is empty.
func skip() -> void:
	state = St.DONE
	_prop.visible = false
	_entry.locked = true
	_lamp.visible = true


## Over for good: nobody gets in again. If he is inside after all (slipped back before the leaves met), they let him out.
func _keep_locked() -> void:
	var at := director.player.global_position
	if _entry.locked:
		if _sunc.contains(at):
			_shut(false)
	elif _outside(at):
		_shut(true)


func _outside(at: Vector3) -> bool:
	return not _sunc.contains(at) and _flat(at, _entry.global_position) > CLEAR_R


# ------------------------------------------------------------------ the stage

## Runs the stage; true: the route waits.
func tick(delta: float) -> bool:
	if state == St.DONE:
		_keep_locked()
		return false
	var p := director.player
	var at := _sunc.to_local(p.global_position)
	var inside: bool = _sunc.contains(p.global_position)
	if state == St.WAIT:
		if not inside or at.x > HALL_X or not _free():
			return false
		_lock_in()
	if state < St.HUNT and not inside:   # (a rescue flight) out before he has the sword: from the start next time
		_reset()
		return false
	_t += delta
	_spawn_next()
	if state >= St.TAKE and inside:
		_look_round(at)
		_hatch()
	match state:
		St.LOCK:
			if _t > LOCK_TIME:
				_go(St.RING)
				Audio.play("phone_ring", -2.0, 0.0)
				Game.hud.show_phone_ringing()
		St.RING:
			if _t > RING_TIME:
				_answer()
		St.CALL:
			if _t > _line_len or (Input.is_action_just_pressed("skip") and _t > 0.3):
				_order_given()
		St.TAKE:
			var d := _flat(p.global_position, _prop.global_position)
			Game.hud.set_prompt("[{interact}] Взять световой меч" if d < TAKE_R else "")
			Game.hud.set_objective_sub("%d м" % int(d) if d >= TAKE_R else "")
			_arrow(_prop.global_position)
		St.HUNT:
			_hunt(delta, inside, at)
		St.CLEARED:
			_arrow(_sunc.to_global(Vector3(Kit.HALF + 3.0, 0, Kit.DOOR_Z)))
			_watch_t -= delta
			if _watch_t <= 0.0:
				_watch_t = 0.1
				_herd(p.global_position)
			if _outside(p.global_position):
				_finish()
				return false
	return true


## E: answers the phone, takes the sword. The sword itself reads E for the choke.
func interact() -> bool:
	match state:
		St.WAIT, St.DONE:
			return false
		St.RING:
			_answer()
		St.TAKE:
			if _flat(director.player.global_position, _prop.global_position) < TAKE_R and absf(_sunc.to_local(director.player.global_position).y) < 1.5:
				_take()
	return true


## Nothing else is going on: no arena, no story stage under way, no rescue and no drone.
func _free() -> bool:
	var m := director.mission
	var raid := director.raid
	if raid and raid.guards_alerted and not director._front_cleared:
		return false
	if director.has_node("Dialogue"):   # a call or a talk: one at a time
		return false
	return not director.arena_active and (m == null or m.wants_ambient()) and Game.intervention == "" and not director.player.is_dead


func _go(s: St) -> void:
	state = s
	_t = 0.0


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _lock_in() -> void:
	_go(St.LOCK)
	awake = 0
	director.player.dismount()
	_ui = {"text": Game.hud._obj_text.get_meta("raw", ""), "sub": Game.hud._obj_sub.get_meta("raw", ""), "marker": director._marker.visible}
	director._marker.visible = false
	Game.hud.set_prompt("")
	Game.hud.set_arrow(false, 0.0, 0.0)
	Game.hud.set_objective("Двери заблокированы")
	Game.hud.set_objective_sub("")
	_shut(true)
	_sunc.shut_classes(true)
	director.player.add_trauma(0.35)
	Audio.stop_music()
	# whoever was after him in the street is gone, and it is not he who let her go (no Achievements.let_go); the story's own wait
	for g: Granny in director.grannies.duplicate():
		if is_instance_valid(g) and g.is_alive() and not (g.arena or g.raider or g.wreck_target or director._meeting.has(g)):
			g.queue_free()


## The school is locked for good in the end: the scooter left in the hall would be lost in there.
func _park_scooter() -> void:
	var s := director.scooter
	if s and _sunc.contains(s.global_position):
		s.global_transform = _sunc.global_transform * Kit.at(PARK, -PI / 2)


func _shut(on: bool) -> void:
	_entry.locked = on
	_lamp.visible = on
	Audio.play_at("door_bang" if on else "door_open", _entry.global_position + Vector3.UP, 4.0, 0.0)


func _answer() -> void:
	_go(St.CALL)
	Audio.play("phone_pickup", -4.0, 0.0)
	Audio.play(VOICE, 1.0, 0.0)
	var s := Audio.get_stream(VOICE)
	_line_len = s.get_length() + 0.2 if s else 3.0
	Game.hud.show_phone_line(LINE, "СПЕЦАГЕНТ", false)
	_queue.clear()
	for r: Dictionary in _sunc.rooms:
		if r.numbered and r.level >= 1 and not r.id in EMPTY:
			_queue.append(r)
	total = _queue.size()
	dwarfs_total = 0
	dwarfs_killed = 0
	for l in LEVELS:
		var rooms := _queue.filter(func(r): return r.level == l)
		var all := roundi(rooms.size() * DWARFS * (DWARFS_HALLS if l in Classes.SHUT_LEVELS else 1.0))
		dwarfs_total += all
		_nests[l] = []
		for i in rooms.size():   # shared out evenly
			_nests[l].append({"room": rooms[i], "pack": [] as Array[DwarfGranny], "tries": 0,
				"want": floori(all * (i + 1.0) / rooms.size()) - floori(all * float(i) / rooms.size())})


func _order_given() -> void:
	_go(St.TAKE)
	Audio.stop_sound(VOICE)
	Audio.play("phone_hangup", -6.0, 0.0)
	Game.hud.hide_phone()
	director.player.sword_only = true
	Game.hud.set_objective("Возьми световой меч на ресепшене")
	Audio.play("hint", -4.0, 0.0)


func _take() -> void:
	_go(St.HUNT)
	_prop.visible = false
	saber = LightSaber.new()
	saber.player = director.player
	director.player.camera.add_child(saber)
	Game.hud.set_prompt("")
	Game.hud.set_objective("Выполни приказ 67")
	Game.hud.flash_message("ПРИКАЗ 67", 3.0)
	Audio.play_music("music_combat_loop", true, -11.0)


# ------------------------------------------------------------------ the classrooms

## One room a frame, during the call: her model is not built in the middle of a fight.
func _spawn_next() -> void:
	if _queue.is_empty():
		return
	var r: Dictionary = _queue.pop_back()
	var xf: Transform3D = _sunc.global_transform * (r.xf as Transform3D)
	# by the teacher's desk, facing the door: the navigation mesh reaches no further into the room than this
	var pos := xf * Vector3(1.5 if r.side > 0 else -2.45, 0.06, 1.9)
	var walks: bool = r.level in Classes.SHUT_LEVELS
	if walks:
		pos = xf * _before_door(r)
	var g := director.spawn_granny(pos, randi_range(1, 3), Granny.S.WANDER)
	g.standing = not walks
	if walks:
		g.beat = _beat(r.level)
	g.lone = true
	g.aggro_radius = 0.0   # the order decides when she notices him (_wake)
	g.leash = INF
	var to := xf * Vector3(r.side * 3.86, 0, 1.6) - pos
	g.rotation.y = atan2(to.x, to.z) + PI
	g.set_meta("room", r.id)
	squad.append(g)


## In the corridor in front of a classroom's door, in the room's frame.
static func _before_door(r: Dictionary) -> Vector3:
	return Vector3(r.side * 5.2, 0.06, 1.6)


## The places the grannies of a floor with shut classrooms walk between: every door, and the hall by the stairs.
func _beat(level: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for r: Dictionary in _sunc.rooms:
		if r.level == level:
			out.append(_sunc.to_global((r.xf as Transform3D) * _before_door(r)))
	for p: Vector2 in [Vector2(1.5, 4.0), Vector2(0.5, 9.5), Vector2(3.5, 14.5)]:
		out.append(_sunc.to_global(Vector3(p.x, Kit.GROUND + level * Kit.RISE, p.y)))
	return out


## Where he is now: his floor, and the floors whose dwarfs are drawn and moved (on the stairs he sees two).
func _look_round(at: Vector3) -> void:
	_here = _level(at.y)
	var shown: Array[int] = [_here]
	if _in_stairwell(at):
		shown = [_flight(at.y), _flight(at.y) + 1]
	if shown == _shown:
		return
	var before := _shown
	_shown = shown
	for l in dwarfs.size():
		if l != STAIRS and (l in shown) == (l in before):
			continue
		# those choked or cut down after he left the floor are long gone: freed bodies must not stay in the list
		dwarfs[l] = dwarfs[l].filter(func(d): return is_instance_valid(d) and d.is_alive())
		for d in dwarfs[l]:
			if d.state != Granny.S.CHOKED:
				d.visible = _drawn(l, _sunc.to_local(d.global_position))
				d.set_physics_process(false)   # _herd wakes those close to him


## at: in the school's frame. Nothing but the two flights and the half landings is there.
static func _in_stairwell(at: Vector3) -> bool:
	return at.x < Structure.FRONT and absf(at.z - Kit.DOOR_Z) < Structure.WIDTH


## The floor the flights at this height lead up from.
static func _flight(y: float) -> int:
	return clampi(floori((y - Kit.GROUND + 0.1) / Kit.RISE), 0, LEVELS - 2)


## Is a dwarf of this list drawn? One on the stairs is, from either of the two floors they join.
func _drawn(list: int, at: Vector3) -> bool:
	if list != STAIRS:
		return list in _shown
	return _flight(at.y) in _shown or _flight(at.y) + 1 in _shown


## The dwarfs of his floor, the nearest rooms first, then ahead of time those of the next one up.
func _hatch() -> void:
	var level := _here
	var n := DWARFS_A_FRAME
	while level < LEVELS and _nests[level].is_empty():
		level += 1
		n = 1
	if level >= LEVELS:
		return
	var pp := _sunc.to_local(director.player.global_position)
	var best: Dictionary = {}
	var best_d := INF
	for nest: Dictionary in _nests[level]:
		var d := _flat((nest.room.xf as Transform3D) * Vector3(0, 0, 3.8), pp) - (100.0 if nest.pack else 0.0)   # one begun is finished
		if d < best_d:
			best_d = d
			best = nest
	for i in n:
		_hatch_one(best, level)
		if best.pack.size() >= best.want or best.tries >= TRIES:
			_nests[level].erase(best)
			return


func _hatch_one(nest: Dictionary, level: int) -> void:
	var xf: Transform3D = _sunc.global_transform * (nest.room.xf as Transform3D)
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = DwarfGranny.RADIUS + 0.04
	body.height = DwarfGranny.HEIGHT
	q.shape = body
	q.collision_mask = Game.LAYER_WORLD | Game.LAYER_ENEMY
	var halls := level in Classes.SHUT_LEVELS
	while nest.tries < TRIES:
		nest.tries += 1
		var at := Vector3(randf_range(-3.5, 3.5), 0.06, randf_range(0.6, 7.3))
		if halls:
			at.x = nest.room.side * randf_range(4.3, 8.0)   # along the corridor by this room
		var pos := xf * at
		if nest.pack.any(func(d): return is_instance_valid(d) and _flat(d.global_position, pos) < 0.5):
			continue
		q.transform.origin = pos + Vector3.UP * (DwarfGranny.HEIGHT * 0.5 + 0.04)
		if not space.intersect_shape(q, 1).is_empty():
			continue   # a desk, somebody
		var d := director.spawn_granny(pos, 0, Granny.S.WANDER, DwarfGranny.new()) as DwarfGranny
		d.pack = nest.pack
		d.stroll = halls
		d.visible = level in _shown
		d.set_physics_process(false)
		d.set_meta("room", nest.room.id)
		d.killed.connect(func(): dwarfs_killed += 1)
		nest.pack.append(d)
		dwarfs[level].append(d)
		return


## Every 0.1 s: which of the dwarfs round him move, and who has run to another floor.
func _herd(pp: Vector3) -> void:
	var near := []
	awake = 0
	for l: int in _shown + ([STAIRS] as Array[int]):
		var stay := []
		for d in dwarfs[l]:
			if not is_instance_valid(d) or not d.is_alive():
				continue
			var at := _sunc.to_local(d.global_position)
			var list := STAIRS if _in_stairwell(at) else _level(at.y)
			if list != l:
				_moved.append([d, list])
			else:
				stay.append(d)
			if d.state == Granny.S.CHOKED:
				continue
			d.visible = _drawn(list, at)
			if not d.visible:
				d.set_physics_process(false)
				continue
			if d.state == Granny.S.FLEE:
				awake += 1
			var dist := _flat(d.global_position, pp)
			if dist < DWARF_R or d.state == Granny.S.FLEE:
				near.append([dist, d])
			else:
				d.set_physics_process(false)
		dwarfs[l] = stay
	for m in _moved:
		dwarfs[m[1]].append(m[0])
	_moved.clear()
	near.sort_custom(func(a, b): return a[0] < b[0])
	for i in near.size():
		near[i][1].set_physics_process(i < DWARFS_ACTIVE)


func _remove_dwarfs() -> void:
	for l in dwarfs.size():
		for d in dwarfs[l]:
			if is_instance_valid(d) and d.is_alive():
				d.queue_free()
		dwarfs[l] = []
	for l in LEVELS:
		_nests[l] = []


func _level(y: float) -> int:
	return clampi(floori((y - Kit.GROUND + 0.9) / Kit.RISE), 0, LEVELS - 1)


func _hunt(delta: float, inside: bool, at: Vector3) -> void:
	squad = squad.filter(func(g): return is_instance_valid(g) and g.is_alive())
	if squad.is_empty() and _queue.is_empty():
		_cleared()
		return
	if not inside:   # carried out by a rescue: the doors wait for him
		if _entry.locked:
			_shut(false)
		Game.hud.set_objective_sub("Вернись в СУНЦ: осталось %d" % (squad.size() + _queue.size()))
		_arrow(_sunc.to_global(Vector3(Kit.HALF, 0, Kit.DOOR_Z)))
		return
	if not _entry.locked and at.x < HALL_X:
		_shut(true)
	_watch_t -= delta
	if _watch_t > 0.0:
		_arrow(_goal)
		return
	_watch_t = 0.1
	var pp := director.player.global_position
	var here := _here
	_herd(pp)
	var left: Array[int] = [0, 0, 0, 0, 0]
	var nearest: Granny = null
	for g in squad:
		var level := _level(g.global_position.y - _sunc.global_position.y)
		left[level] += 1
		_wake(g, pp, level == here)
		if g.state != Granny.S.WANDER:
			awake += 1
		if level == here and (nearest == null or _flat(g.global_position, pp) < _flat(nearest.global_position, pp)):
			nearest = g
	var sub := "Осталось бабок: %d" % (squad.size() + _queue.size())
	if nearest:
		sub += " · на этаже: %d" % left[here]
		_goal = nearest.global_position
	else:
		var goal := _next_level(here, left)
		sub += " · иди на этаж %d" % (goal + 1)
		# the flight up starts on one side of the stairwell, the flight down on the other
		_goal = _sunc.to_global(Vector3(-2.5, 0, Kit.DOOR_Z + (1.45 if goal > here else -1.45)))
	_arrow(_goal)
	sub += "\nКарликов убито: %d из %d" % [dwarfs_killed, dwarfs_total]
	Game.hud.set_objective_sub(sub)


## The closest floor with somebody left, the lower one of two.
static func _next_level(here: int, left: Array[int]) -> int:
	for d in range(1, LEVELS):
		for l: int in [here - d, here + d]:
			if l >= 0 and l < LEVELS and left[l] > 0:
				return l
	return here


## Those on the other floors stand frozen: fifty bodies need no physics. She wakes when she sees him close by.
func _wake(g: Granny, pp: Vector3, same_floor: bool) -> void:
	if g.state != Granny.S.WANDER:
		return
	if g.is_physics_processing() != same_floor:
		g.set_physics_process(same_floor)
	if same_floor and g.wake_delay <= 0.0 and _flat(g.global_position, pp) < WAKE_R and director._visible_from_player(g.global_position):
		g.wake_delay = NOTICE
		g._leap_cd = NOTICE + LEAP_WAIT


func _arrow(target: Vector3) -> void:
	var to := target - director.player.global_position
	to.y = 0.0
	var fwd := director.player.forward()
	fwd.y = 0.0
	Game.hud.set_arrow(true, -fwd.normalized().signed_angle_to(to.normalized(), Vector3.UP), to.length())


# ------------------------------------------------------------------ the way out

func _cleared() -> void:
	_go(St.CLEARED)
	_shut(false)
	_park_scooter()
	Audio.play("hint", -2.0, 0.0)
	Game.hud.flash_message("ПРИКАЗ 67 ВЫПОЛНЕН", 3.5)
	Game.hud.set_objective("Двери открыты. Выйди из СУНЦ")
	Game.hud.set_objective_sub("Карликов убито: %d из %d" % [dwarfs_killed, dwarfs_total])


func _finish() -> void:
	_go(St.DONE)
	Audio.play("saber_off", -2.0, 0.0)
	_shut(true)
	Game.hud.flash_message("СУНЦ ЗАКРЫТ НАВСЕГДА", 3.0)
	_remove_dwarfs()   # the street's fights end when nobody is left alive
	_give_back()
	director._save_route()


func _reset() -> void:
	_go(St.WAIT)
	_queue.clear()
	for g in squad:
		if is_instance_valid(g):
			g.queue_free()
	squad.clear()
	_remove_dwarfs()
	_shut(false)
	_park_scooter()
	Audio.stop_sound(VOICE)
	Game.hud.hide_phone()
	Audio.play_music("music_combat_loop", true, -11.0)
	_give_back()


## The guns, the route's objective and its marker again.
func _give_back() -> void:
	if is_instance_valid(saber):
		saber.queue_free()
	saber = null
	director.player.sword_only = false
	_sunc.shut_classes(false)
	Game.hud.set_prompt("")
	Game.hud.set_objective(_ui.text)
	Game.hud.set_objective_sub(_ui.sub)
	director._marker.visible = _ui.marker
