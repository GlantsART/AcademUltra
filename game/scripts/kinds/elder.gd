extends GrannyKind
## Elder (variant 6): keeps 16-24 m behind the crowd and shouts through a megaphone. Grannies within 14 m run
## 30 % faster for 5 s. She turns into an ordinary granny when alone for 3 s, after 40 s of chase, or without
## her right arm: then she runs and jumps like the others.

const RallyFx := preload("res://scripts/kinds/rally_fx.gd")
const CRY_TIME := 0.9               # s from the megaphone going up to the rally
const CRY_EVERY := 6.0              # s between shouts
const CRY_RANGE := 14.0             # m: who the rally reaches
const CRY_SOUND := "megaphone"
const RALLY := 1.3
const RALLY_PACE := 1.45            # the level's pace and the rally together at most: on the hardest one he could not walk away
const RALLY_TIME := 5.0             # s
const HOLD_MIN := 16.0              # m from him
const HOLD_MAX := 24.0
const HOLD_FAR := 12.0              # m: farther than this from her place, the navigation takes her
const ASIDE := 4.5                  # m off the line through the crowd: he must be able to see and shoot her
const BACK_OFF := 12.0              # m: closer than this she walks away from him
const GROUP_RANGE := 10.0           # m: the crowd she stands behind
const WALK := 2.2                   # m/s: a stroll, not a stand
const SEE_RANGE := 30.0
const UNSEEN_MAX := 4.0             # s without sight: the ordinary run
const ALONE_MAX := 3.0              # s without grannies within 25 m: the ordinary rush
const PURSUIT_MAX := 40.0           # s of chase in all, never reset
const SCAN_T := 0.25                # s between looks for neighbours and sight
const TORSO_HP_ELDER := 150.0
const RAISE_T := 0.25               # s for the megaphone to go up or down
const LEAN_BACK := 0.2              # rad: her body tips back while she shouts
const RING_AT := [0.25, 0.4, 0.55]  # s into the shout
const MIC := Vector3(0.0, 0.105, -0.1)    # mouthpiece, in the axes of her Weapon node
const BELL := Vector3(0.0, -0.255, -0.1)  # centre of the bell

var _retired := false
var _shouting := false
var _cry_t := 0.0                   # s into the last shout (CRY_TIME: it reached the crowd)
var _rings := 0
var _cry_cd := randf_range(0.3, 1.0)
var _pursuit := 0.0
var _alone_t := 0.0
var _unseen_t := 0.0
var _scan_t := 0.0
var _seen := false
var _near := 0                      # rallyable grannies within CRY_RANGE at the last look
var _mates: Array = []              # other living grannies within 25 m at the last look
var _hold := Vector3.ZERO           # flat: the place she keeps to
var _aside := ASIDE if randf() < 0.5 else -ASIDE
var _dir := Vector3.FORWARD         # flat: from him to that place
var _rallied := {}                  # Granny -> s left of her rally
var _pose := 0.0                    # 0..1: the megaphone is up
var _sway := 0.0
var _clock := 0.0
var _weapon: Node3D
var _rest := Basis()                # the megaphone's turn in the arm at rest


func setup() -> void:
	g.torso_hp = TORSO_HP_ELDER
	g.leap_range = 0.0
	_weapon = Models.find(g.model, "Weapon")
	if _weapon == null:
		_retire()   # no megaphone: an ordinary granny
		return
	# the bell points down in the model: turn the megaphone to the front
	_rest = Basis(Vector3.RIGHT, PI * 0.5)
	_weapon.transform = Transform3D(_rest, _weapon.transform.origin)
	g.tree_exiting.connect(_release_all)


func joined_raid() -> void:
	g.leap_range = 0.0


## Walking behind the crowd, or the shout. False: the ordinary run.
func chase(delta: float, _goal: Vector3, _dist: float) -> bool:
	if _retired:
		return false
	_scan_t -= delta
	if _scan_t <= 0.0:
		_look()
	if _alone_t > ALONE_MAX:
		_retire()
		return false
	if _unseen_t > UNSEEN_MAX or (g.raider and not _seen):
		return false   # has lost him, or a raider still on the route
	var me := g.global_position
	var to_p := _flat(g.target.global_position - me)
	if _cry_cd <= 0.0 and _seen and _near > 0:
		_start_cry()
		return true
	_sway += delta
	var at := _hold + Vector3(-_dir.z, 0.0, _dir.x) * sin(_sway * 0.7)
	var to := _flat(at - me)
	var d := to.length()
	var close := to_p.length() < BACK_OFF
	if d > HOLD_FAR and not close:
		return false   # a long way round the houses: the ordinary run
	var step := Vector3.ZERO
	var walk := WALK * g.pace * g.slow
	if d > 0.4:
		step = to / d + g._separation() * 0.5
		if close:
			step -= _norm(to_p) * 1.5   # away from him first
		if step.length() > 0.01:
			step = step.normalized()
		if not g._clear_to(me + step):
			return false   # a wall in the way: the navigation takes her round
	g.velocity.x = lerpf(g.velocity.x, step.x * walk, delta * 6.0)
	g.velocity.z = lerpf(g.velocity.z, step.z * walk, delta * 6.0)
	g._face(step if step != Vector3.ZERO else to_p, delta * 6.0)
	g._grab(to_p)
	return true


func act(delta: float, _goal: Vector3, _dist: float) -> float:
	g.velocity.x = lerpf(g.velocity.x, 0.0, delta * 8.0)
	g.velocity.z = lerpf(g.velocity.z, 0.0, delta * 8.0)
	g._face(_flat(g.target.global_position - g.global_position), delta * 8.0)
	if not is_instance_valid(_weapon) or g.lost.has("Arm_R"):
		_retire()
		return 0.0
	if _cry_t == 0.0:
		Audio.play_at(Audio.pick(CRY_SOUND, 2), _weapon.global_transform * MIC, 0.0)
	_cry_t += delta
	while _rings < RING_AT.size() and _cry_t >= RING_AT[_rings]:
		_rings += 1
		RallyFx.ring(_weapon.global_transform * BELL, (_weapon.global_basis * Vector3.DOWN).normalized())
	if _cry_t >= CRY_TIME:
		_shouting = false
		_cry_cd = CRY_EVERY
		g.state = Granny.S.CHASE
		g._state_t = 0.0
		_cry_done()
	return Vector2(g.velocity.x, g.velocity.z).length()


func blinded() -> void:
	_release_all()
	if _weapon:
		_weapon.visible = false   # both hands at her eyes


func died() -> void:
	_release_all()


func animate(delta: float) -> void:
	if not g.is_alive():
		return   # also called in the tick of her death
	if not _retired and g.lost.has("Arm_R"):
		_release_all()
		_retire()
	if _shouting and g.state != Granny.S.ACT:
		_shouting = false   # knocked back mid-shout: no rally, she tries again soon
		_cry_cd = 2.0
	_cry_cd -= delta
	_clock += delta
	if g.state != Granny.S.WANDER and g.state != Granny.S.AMBUSH:
		_pursuit += delta
		if _pursuit >= PURSUIT_MAX and not _retired:
			_retire()
	for o in _rallied.keys():
		if not is_instance_valid(o):
			_rallied.erase(o)
		elif not o.is_alive():
			_release(o)
		else:
			_rallied[o] -= delta
			if _rallied[o] <= 0.0:
				_release(o)
			else:
				RallyFx.beat(o, _clock)
	_pose = move_toward(_pose, 1.0 if g.state == Granny.S.ACT else 0.0, delta / RAISE_T)
	_raise()   # every tick: at rest it puts the arm and the megaphone back as they are


# ------------------------------------------------------------------ the shout

func _start_cry() -> void:
	_shouting = true
	_cry_t = 0.0
	_rings = 0
	g.state = Granny.S.ACT
	g._state_t = 0.0


func _cry_done() -> void:
	for o: Granny in Game.director.nearby_grannies(g.global_position, CRY_RANGE):
		if o != g and _rallyable(o):
			_rally(o)


func _rallyable(o: Granny) -> bool:
	return o.is_alive() and not o.steroid and o.variant != GrannyKind.ELDER


## The last elder to shout owns the rally: only she takes it back.
func _rally(o: Granny) -> void:
	o.set_meta("rally_owner", g.get_instance_id())
	o.rally = minf(RALLY, RALLY_PACE / o.pace)
	_rallied[o] = RALLY_TIME
	RallyFx.show_mark(o, true)


func _release(o: Granny) -> void:
	_rallied.erase(o)
	if o.get_meta("rally_owner", 0) == g.get_instance_id():
		o.remove_meta("rally_owner")
		o.rally = 1.0
		RallyFx.show_mark(o, false)


func _release_all() -> void:
	for o in _rallied.keys():
		if is_instance_valid(o):
			_release(o)
	_rallied.clear()
	_shouting = false


## The megaphone goes up to her mouth (the right arm reaches there), she leans back a little.
## The arm only aims, so the megaphone is turned after it: the bell forward, its underside down.
func _raise() -> void:
	var torso: Node3D = g.parts.get("Torso")
	var head: Node3D = g.parts.get("Head")
	var arm: Node3D = g.parts.get("Arm_R")
	if torso == null or head == null or arm == null or not is_instance_valid(_weapon):
		return
	torso.transform = Transform3D(Basis.from_euler(Vector3(LEAN_BACK * _pose, 0.0, 0.0)) * torso.transform.basis, torso.transform.origin)
	var base := arm.transform
	var b: AABB = g.boxes.get("Head", AABB())
	var face := head.to_global(Vector3(b.get_center().x, b.position.y + b.size.y * 0.3, b.position.z))
	var fwd := -g.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	g.reach("Arm_R", face + fwd * 0.2 + Vector3.DOWN * 0.1)
	arm.transform = base.interpolate_with(arm.transform, _pose)
	# world axes of the megaphone: its axis (mouthpiece to bell) is -Y, its underside is -Z in the model
	var yw := -fwd
	var zw := Vector3.DOWN
	var aim := Basis(yw.cross(zw), yw, zw)
	var local := arm.global_basis.orthonormalized().transposed() * aim
	var wt := _weapon.transform
	wt.basis = Basis(Quaternion(_rest).slerp(Quaternion(local), _pose))
	_weapon.transform = wt


# ------------------------------------------------------------------ the look

## Every SCAN_T s, not every tick: the neighbours, the sight and the place to keep to.
func _look() -> void:
	_scan_t = randf_range(0.2, 0.3)
	var me := g.global_position
	var p := g.target.global_position
	_seen = _flat(p - me).length() <= SEE_RANGE and not g._wall_between()
	_unseen_t = 0.0 if _seen else _unseen_t + SCAN_T
	_mates.clear()
	_near = 0
	if Game.director != null:
		for o: Granny in Game.director.nearby_grannies(me, 25.0):
			if o != g:
				_mates.append(o)
				if _rallyable(o) and _flat(o.global_position - me).length() <= CRY_RANGE:
					_near += 1
	if _mates.is_empty():
		if _alone_t <= 0.0:   # first look of this spell: she stands where she is
			_dir = _norm(_flat(me - p))
			_hold = _flat(me)
		_alone_t += SCAN_T
	else:
		_alone_t = 0.0
		# the mate nearest to him, the crowd round it, and the place 2.5 m behind that crowd and to one side of it
		var anchor: Granny = _mates[0]
		var best := INF
		for o: Granny in _mates:
			var dd := _flat(o.global_position - p).length()
			if dd < best:
				best = dd
				anchor = o
		var c := Vector3.ZERO
		var n := 0
		for o: Granny in _mates:
			if _flat(o.global_position - anchor.global_position).length() <= GROUP_RANGE:
				c += _flat(o.global_position)
				n += 1
		c /= float(n)
		var out := _flat(c - p)
		_dir = _norm(out) if out.length() > 0.5 else _norm(_flat(me - p))
		_hold = _flat(p) + _dir * clampf(out.length() + 2.5, HOLD_MIN, HOLD_MAX - 1.0) + Vector3(-_dir.z, 0.0, _dir.x) * _aside


## No more shouting, no more hold: she is an ordinary granny from now on.
func _retire() -> void:
	_retired = true
	_shouting = false
	g.leap_range = 4.5 if g.raider else Granny.LEAP_RANGE
	if g.state == Granny.S.ACT:
		g.state = Granny.S.CHASE
		g._state_t = 0.0


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _norm(v: Vector3) -> Vector3:
	return v.normalized() if v.length() > 0.001 else Vector3.FORWARD
